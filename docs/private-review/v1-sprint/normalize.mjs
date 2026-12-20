// Offline copy of Safe Resume step 9. Always record strict raw sync first.
export function normalizeWorkerStep9(replayTimelineInput, commands, incidents, calculationInput) {
 const checkpoint={replayTimeline:replayTimelineInput,roadCommandResolution:commands,phase10Incidents:incidents};
 const finite=(value,fallback)=>Number.isFinite(Number(value))?Number(value):fallback;
    const replayTimeline=checkpoint.replayTimeline;
    const step9CommandsByPhase=new Map();
    const step9CommandRiders=Array.isArray((checkpoint.roadCommandResolution)?.riders)
      ? (checkpoint.roadCommandResolution).riders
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
      bucket.sort((a,b)=>String(a.riderId).localeCompare(String(b.riderId)));
      step9CommandsByPhase.set(phaseNumber,bucket);
    });
    const normalizeCheckpointPhysicalGroups=(replayCheckpoint)=>{
      if(!Array.isArray(replayCheckpoint?.groups)||replayCheckpoint.groups.length===0) return;
      const originalGroups=replayCheckpoint.groups;
      const originalGaps=Array.isArray(replayCheckpoint?.gaps)?replayCheckpoint.gaps:[];

      const usedCodes=new Set();
      const nextAvailableChaseCode=()=>{
        let number=1;
        while(usedCodes.has(`C${number}`)) number+=1;
        const code=`C${number}`;
        usedCodes.add(code);
        return code;
      };

      const records=originalGroups.map((group)=>{
        const originalCode=String(group?.displayCode??"");
        let newCode=originalCode;
        if(originalCode&&usedCodes.has(originalCode)&&/^C\d+$/.test(originalCode)){
          newCode=nextAvailableChaseCode();
        }else if(originalCode){
          usedCodes.add(originalCode);
        }
        const sourceGap=
          originalGaps.find((gap)=>
            String(gap?.displayCode??"")===originalCode&&
            String(gap?.groupCode??"")===String(group?.groupCode??"")
          ) ??
          originalGaps.find((gap)=>
            String(gap?.displayCode??"")===originalCode
          ) ??
          null;
        return {group,originalCode,newCode,sourceGap};
      });

      const changed=records.some((record)=>record.newCode!==record.originalCode);
      if(!changed) return;

      replayCheckpoint.groups=records.map((record)=>({
        ...record.group,
        displayCode:record.newCode,
      }));

      replayCheckpoint.gaps=records.map((record)=>({
        ...(record.sourceGap??{
          groupCode:record.group?.groupCode,
          gapSeconds:0,
          officialTimeSeconds:null,
        }),
        displayCode:record.newCode,
        groupCode:record.group?.groupCode,
      }));

      const recordByRiderId=new Map();
      for(const record of records){
        for(const riderId of (Array.isArray(record.group?.riderIds)?record.group.riderIds:[])){
          recordByRiderId.set(String(riderId),record);
        }
      }
      if(Array.isArray(replayCheckpoint?.riderStates)){
        replayCheckpoint.riderStates=replayCheckpoint.riderStates.map((state)=>{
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

    if(Array.isArray((replayTimeline)?.checkpoints)){
      const incidents=Array.isArray((checkpoint.phase10Incidents)?.incidents)
        ? (checkpoint.phase10Incidents).incidents
        : [];
      const step9TeamIds=(Array.isArray(calculationInput?.teams)?calculationInput.teams:[])
        .map((team)=>String(team?.teamId??""))
        .filter(Boolean);
      const step9ReplayCheckpoints=(replayTimeline).checkpoints;
      const step9Start=Math.max(0,Math.trunc(finite(checkpoint.step9ReplayCursor,0)));
      const step9End=Math.min(step9ReplayCheckpoints.length,step9ReplayCheckpoints.length);
      let step9PreviousCheckpoint=step9Start>0?step9ReplayCheckpoints[step9Start-1]:null;
      for(let step9Index=step9Start;step9Index<step9End;step9Index++){
        const replayCheckpoint=step9ReplayCheckpoints[step9Index];
        normalizeCheckpointPhysicalGroups(replayCheckpoint);
        const checkpointKm=finite(replayCheckpoint?.raceProgress?.kmFromStart,0);
        const dnfRiderIds=new Set(
          incidents
            .filter((incident)=>finite(incident?.kmFromStart,Number.POSITIVE_INFINITY)<=checkpointKm+0.000001)
            .flatMap((incident)=>
              (Array.isArray(incident?.riderConsequences)?incident.riderConsequences:[])
                .filter((row)=>row?.statusImpact==="dnf")
                .map((row)=>String(row?.riderId??""))
            )
            .filter(Boolean)
        );
        replayCheckpoint.activeCommands=(step9CommandsByPhase.get(Number(replayCheckpoint?.phase))??[])
          .filter((command)=>!dnfRiderIds.has(String(command?.riderId??"")));

        if(Array.isArray(replayCheckpoint?.riderStates)){
          // Single-pass team aggregation: avoid rescanning every rider for every
          // team and status at each replay kilometre (large mountain stages).
          const teamStatesById=new Map();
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
            })[status];
            if(counter) aggregate[counter]+=1;
          }
          replayCheckpoint.teamStates=step9TeamIds.map((teamId)=>{
            const aggregate=teamStatesById.get(teamId);
            aggregate.activeRiderIds.sort();
            return aggregate;
          });
        }

        if(step9PreviousCheckpoint&&Array.isArray(replayCheckpoint?.riderStates)){
          const previousByRider=new Map(
            (Array.isArray(step9PreviousCheckpoint?.riderStates)?step9PreviousCheckpoint.riderStates:[])
              .map((row)=>[String(row?.riderId??""),row])
          );
          const changedRiderIds=replayCheckpoint.riderStates
            .filter((row)=>{
              const previous=previousByRider.get(String(row?.riderId??""));
              const before=previous?.displayCode??null;
              const after=row?.displayCode??null;
              return before!==after&&before!==null&&after!==null&&
                !String(before).startsWith("I")&&!String(after).startsWith("I");
            })
            .map((row)=>String(row?.riderId??""))
            .filter(Boolean);
          const hasPublishedPhysicalTransition=(Array.isArray(replayCheckpoint?.commentary)
            ? replayCheckpoint.commentary
            : []
          ).some((entry)=>
            entry?.eventType==="group_split"||
            entry?.eventType==="group_merge"||
            entry?.eventType==="incident"
          );
          if(changedRiderIds.length>0&&!hasPublishedPhysicalTransition){
            const riderTeamIds=Array.from(new Set(
              changedRiderIds
                .map((riderId)=>
                  replayCheckpoint.riderStates.find((row)=>String(row?.riderId??"")===riderId)?.teamId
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
    }

}
