// Normalization from production safe-resume v95. Only top-level frame fields are replaced.
type JsonObject=Record<string,unknown>
function object(value: unknown): JsonObject {
  return value && typeof value === "object" && !Array.isArray(value) ? value as JsonObject : {};
}
function rows(value: unknown): JsonObject[] {
  return Array.isArray(value) ? value.map(object) : [];
}
function text(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}
function finite(value: unknown, fallback = 0): number {
  const n = Number(value);
  return Number.isFinite(n) ? n : fallback;
}
function same(a:any,b:any):boolean {
  if(a===b)return true
  if(!a||!b||typeof a!=="object"||typeof b!=="object"||Array.isArray(a)!==Array.isArray(b))return false
  const keys=Object.keys(a)
  return keys.length===Object.keys(b).length && keys.every(k=>Object.hasOwn(b,k)&&same(a[k],b[k]))
}
export function normalize(checkpoint:any,frames:any[]){
  const before={...checkpoint}
  const replayFrames=frames.map(f=>({...f}))
  const calculationInput=checkpoint.calculationInput
  checkpoint={...checkpoint,replayTimeline:{...checkpoint.replayTimeline}}
  {
    const replayTimeline=checkpoint.replayTimeline
    // synchronization contract compares JSON.stringify on replay commands and
    // final physical groups, so restore their engine-defined property order
    // WITHOUT changing any actual field values or masking mismatches.
    for(const frame of replayFrames){
      if(Array.isArray(frame?.activeCommands)){
        frame.activeCommands=frame.activeCommands.map((command:any)=>({
          riderId:command.riderId,
          teamId:command.teamId,
          phaseNumber:command.phaseNumber,
          stageRole:command.stageRole,
          savedCommand:command.savedCommand,
          resolvedCommand:command.resolvedCommand,
          resolvedSource:command.resolvedSource,
          behaviour:command.behaviour,
        }));
      }
    }
    const finalFrame=replayFrames[replayFrames.length-1];
    if(finalFrame&&Array.isArray(finalFrame.groups)){
      finalFrame.groups=finalFrame.groups.map((group:any)=>({
        groupCode:group.groupCode,
        displayCode:group.displayCode,
        physicalLineageId:group.physicalLineageId??null,
        physicalPosition:group.physicalPosition,
        colorKey:group.colorKey,
        riderIds:group.riderIds,
      }));
    }
    replayTimeline.checkpoints=replayFrames;
    checkpoint.replayTimeline=replayTimeline;
  }
  let next:any
  {
    // Drop construction-only payloads before final validation. They are no
    // longer needed and can otherwise keep a second full replay in memory.
    delete checkpoint.baseReplayTimeline;
    delete checkpoint.baseFinishResolution;
    delete checkpoint.provisionalIntermediatePointBattles;
    delete checkpoint.provisionalIntermediatePointFinalization;
    delete checkpoint.phase1RoadRaceResolution;
    delete checkpoint.phase2RoadRaceResolution;
    delete checkpoint.phase3RoadRaceResolution;

    const replayTimeline=checkpoint.replayTimeline as any;
    const step9CommandsByPhase=new Map<number,any[]>();
    const step9CommandRiders=Array.isArray((checkpoint.roadCommandResolution as any)?.riders)
      ? (checkpoint.roadCommandResolution as any).riders
      : [];
    for(const rider of step9CommandRiders){
      if(rider?.eligibleToStart===false) continue;
      for(const phase of (Array.isArray(rider?.phases)?rider.phases:[])){
        const phaseNumber=Number(phase?.phaseNumber);
        if(!Number.isFinite(phaseNumber)) continue;
        const bucket=step9CommandsByPhase.get(phaseNumber)??[];
        bucket.push({
          riderId:rider.riderId,
          teamId:rider.teamId,
          phaseNumber,
          stageRole:rider.stageRole,
          savedCommand:phase.savedCommand,
          resolvedCommand:phase.resolvedCommand,
          resolvedSource:phase.resolvedSource,
          behaviour:phase.behaviour,
        });
        step9CommandsByPhase.set(phaseNumber,bucket);
      }
    }
    step9CommandsByPhase.forEach((bucket,phaseNumber)=>{
      bucket.sort((a:any,b:any)=>String(a.riderId).localeCompare(String(b.riderId)));
      step9CommandsByPhase.set(phaseNumber,bucket);
    });
    const normalizeCheckpointPhysicalGroups=(replayCheckpoint:any)=>{
      if(!Array.isArray(replayCheckpoint?.groups)||replayCheckpoint.groups.length===0) return;
      const originalGroups=replayCheckpoint.groups;
      const originalGaps=Array.isArray(replayCheckpoint?.gaps)?replayCheckpoint.gaps:[];

      const usedCodes=new Set<string>();
      const nextAvailableChaseCode=()=>{
        let number=1;
        while(usedCodes.has(`C${number}`)) number+=1;
        const code=`C${number}`;
        usedCodes.add(code);
        return code;
      };

      const records=originalGroups.map((group:any)=>{
        const originalCode=String(group?.displayCode??"");
        let newCode=originalCode;
        if(originalCode&&usedCodes.has(originalCode)&&/^C\d+$/.test(originalCode)){
          newCode=nextAvailableChaseCode();
        }else if(originalCode){
          usedCodes.add(originalCode);
        }
        const sourceGap=
          originalGaps.find((gap:any)=>
            String(gap?.displayCode??"")===originalCode&&
            String(gap?.groupCode??"")===String(group?.groupCode??"")
          ) ??
          originalGaps.find((gap:any)=>
            String(gap?.displayCode??"")===originalCode
          ) ??
          null;
        return {group,originalCode,newCode,sourceGap};
      });

      const changed=records.some((record:any)=>record.newCode!==record.originalCode);
      if(!changed) return;

      replayCheckpoint.groups=records.map((record:any)=>({
        ...record.group,
        displayCode:record.newCode,
      }));

      replayCheckpoint.gaps=records.map((record:any)=>({
        ...(record.sourceGap??{
          groupCode:record.group?.groupCode,
          gapSeconds:0,
          officialTimeSeconds:null,
        }),
        displayCode:record.newCode,
        groupCode:record.group?.groupCode,
      }));

      const recordByRiderId=new Map<string,any>();
      for(const record of records){
        for(const riderId of (Array.isArray(record.group?.riderIds)?record.group.riderIds:[])){
          recordByRiderId.set(String(riderId),record);
        }
      }
      if(Array.isArray(replayCheckpoint?.riderStates)){
        replayCheckpoint.riderStates=replayCheckpoint.riderStates.map((state:any)=>{
          const record=recordByRiderId.get(String(state?.riderId??""));
          if(!record) return state;
          return {
            ...state,
            groupCode:record.group?.groupCode,
            displayCode:record.newCode,
            gapSeconds:record.sourceGap
              ? finite(record.sourceGap?.gapSeconds,state?.gapSeconds??0)
              : state?.gapSeconds,
          };
        });
      }
    };

    if(Array.isArray((replayTimeline as any)?.checkpoints)){
      const incidents=Array.isArray((checkpoint.phase10Incidents as any)?.incidents)
        ? (checkpoint.phase10Incidents as any).incidents
        : [];
      const step9TeamIds=(Array.isArray(calculationInput?.teams)?calculationInput.teams:[])
        .map((team:any)=>String(team?.teamId??""))
        .filter(Boolean);
      const step9ReplayCheckpoints=(replayTimeline as any).checkpoints as any[];
      const step9Start=Math.max(0,Math.trunc(finite(checkpoint.step9ReplayCursor,0)));
      const step9End=Math.min(step9ReplayCheckpoints.length,step9Start+step9ReplayCheckpoints.length);
      let step9PreviousCheckpoint:any=step9Start>0?step9ReplayCheckpoints[step9Start-1]:null;
      for(let step9Index=step9Start;step9Index<step9End;step9Index++){
        const replayCheckpoint=step9ReplayCheckpoints[step9Index];
        normalizeCheckpointPhysicalGroups(replayCheckpoint);
        const checkpointKm=finite(replayCheckpoint?.raceProgress?.kmFromStart,0);
        const dnfRiderIds=new Set(
          incidents
            .filter((incident:any)=>finite(incident?.kmFromStart,Number.POSITIVE_INFINITY)<=checkpointKm+0.000001)
            .flatMap((incident:any)=>
              (Array.isArray(incident?.riderConsequences)?incident.riderConsequences:[])
                .filter((row:any)=>row?.statusImpact==="dnf")
                .map((row:any)=>String(row?.riderId??""))
            )
            .filter(Boolean)
        );
        replayCheckpoint.activeCommands=(step9CommandsByPhase.get(Number(replayCheckpoint?.phase))??[])
          .filter((command:any)=>!dnfRiderIds.has(String(command?.riderId??"")));

        if(Array.isArray(replayCheckpoint?.riderStates)){
          // Single-pass team aggregation: avoid rescanning every rider for every
          // team and status at each replay kilometre (large mountain stages).
          const teamStatesById=new Map<string,any>();
          for(const teamId of step9TeamIds){
            teamStatesById.set(teamId,{
              teamId,activeRiderIds:[],racingRiderCount:0,finishedRiderCount:0,
              dnsRiderCount:0,dnfRiderCount:0,otlRiderCount:0,
            });
          }
          for(const rider of replayCheckpoint.riderStates){
            const aggregate=teamStatesById.get(String(rider?.teamId??""));
            if(!aggregate) continue;
            const status=String(rider?.status??"");
            if(status==="racing"||status==="finished"){
              aggregate.activeRiderIds.push(String(rider?.riderId??""));
            }
            const counter=({
              racing:"racingRiderCount",finished:"finishedRiderCount",
              dns:"dnsRiderCount",dnf:"dnfRiderCount",otl:"otlRiderCount",
            } as Record<string,string>)[status];
            if(counter) aggregate[counter]+=1;
          }
          replayCheckpoint.teamStates=step9TeamIds.map((teamId:string)=>{
            const aggregate=teamStatesById.get(teamId);
            aggregate.activeRiderIds.sort();
            return aggregate;
          });
        }

        if(step9PreviousCheckpoint&&Array.isArray(replayCheckpoint?.riderStates)){
          const previousByRider=new Map(
            (Array.isArray(step9PreviousCheckpoint?.riderStates)?step9PreviousCheckpoint.riderStates:[])
              .map((row:any)=>[String(row?.riderId??""),row] as const)
          );
          const changedRiderIds=replayCheckpoint.riderStates
            .filter((row:any)=>{
              const previous=previousByRider.get(String(row?.riderId??"")) as any;
              const before=previous?.displayCode??null;
              const after=row?.displayCode??null;
              return before!==after&&before!==null&&after!==null&&
                !String(before).startsWith("I")&&!String(after).startsWith("I");
            })
            .map((row:any)=>String(row?.riderId??""))
            .filter(Boolean);
          const hasPublishedPhysicalTransition=(Array.isArray(replayCheckpoint?.commentary)
            ? replayCheckpoint.commentary
            : []
          ).some((entry:any)=>
            entry?.eventType==="group_split"||
            entry?.eventType==="group_merge"||
            entry?.eventType==="incident"
          );
          if(changedRiderIds.length>0&&!hasPublishedPhysicalTransition){
            const riderTeamIds=Array.from(new Set(
              changedRiderIds
                .map((riderId:string)=>
                  replayCheckpoint.riderStates.find((row:any)=>String(row?.riderId??"")===riderId)?.teamId
                )
                .filter(Boolean)
                .map(String)
            )).sort();
            replayCheckpoint.commentary=[
              ...(Array.isArray(replayCheckpoint?.commentary)?replayCheckpoint.commentary:[]),
              {
                commentaryId:`${String(replayCheckpoint?.checkpointId??"checkpoint")}:physical-group-transition`,
                eventType:"group_split",
                title:"Road groups reorganize",
                description:"The race formation changes as riders move between road groups.",
                riderIds:[...changedRiderIds].sort(),
                teamIds:riderTeamIds,
              },
            ];
          }
        }
        step9PreviousCheckpoint=replayCheckpoint;
      }
      if(step9End<step9ReplayCheckpoints.length){
        checkpoint.step9ReplayCursor=step9End;
      }else{
        delete checkpoint.step9ReplayCursor;
      }
    }
    // Checkpoint normalized replay separately from final validation/publication.
    // This bounds each Edge invocation's CPU work and permits deterministic resume.
    next={...checkpoint};
  }
  next.replayTimeline.checkpoints=[]
  if(!same(before,next))throw Error("Metadata change requires normal save")
  const changed:Record<string,any>={}
  for(let i=0;i<frames.length;i++) if(!same(frames[i],replayFrames[i])) changed[i]=replayFrames[i]
  return changed
}