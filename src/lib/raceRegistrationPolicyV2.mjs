// Isolated policy reference; not wired into the production race lifecycle.
// Game dates are synthetic UTC calendar dates, never real-world deadlines.
function gameDayAdd(day,offset){
  if(!/^\d{4}-\d{2}-\d{2}$/.test(day)||!Number.isInteger(offset))throw new Error("Invalid game day");
  const d=new Date(day+"T00:00:00Z");
  if(!Number.isFinite(d.getTime())||d.toISOString().slice(0,10)!==day)throw new Error("Invalid game day");
  d.setUTCDate(d.getUTCDate()+offset);
  return d.toISOString().slice(0,10);
}

export function getRaceRegistrationPolicy(stage1Start){
  if(typeof stage1Start!=="string"||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/.test(stage1Start))throw new Error("Expected UTC game timestamp");
  const instant=new Date(stage1Start);
  if(!Number.isFinite(instant.getTime())||instant.toISOString()!==stage1Start.replace("Z",".000Z"))throw new Error("Invalid game timestamp");
  const day=stage1Start.slice(0,10),seasonStart=day.slice(0,4)+"-01-01";
  const early=day.slice(5,7)==="01"&&Number(day.slice(8,10))<=15;
  const opens=early?seasonStart:[seasonStart,gameDayAdd(day,-30)].sort()[1];
  const finalDay=[seasonStart,gameDayAdd(day,early?-1:-14)].sort()[1];
  const preliminary=early?null:gameDayAdd(day,-21);
  const lock=new Date(instant.getTime()-(early?3:24)*3600000).toISOString();
  return {opens,preliminary:preliminary&&preliminary>opens&&preliminary<finalDay?preliminary:null,applicationCloses:finalDay,finalTeamList:finalDay,lock,earlyJanuary:early};
}

export function shortlistCapacity(targetTeams){
  if(!Number.isSafeInteger(targetTeams)||targetTeams<1||targetTeams>Math.floor(Number.MAX_SAFE_INTEGER/6))throw new Error("Invalid target team capacity");
  return targetTeams+Math.floor(targetTeams/5);
}

export function partitionPreliminaryCandidates(rankedCandidateIds,targetTeams,alreadyAccepted=0){
  if(!Number.isSafeInteger(alreadyAccepted)||alreadyAccepted<0||alreadyAccepted>targetTeams)throw new Error("Invalid existing accepted count");
  if(!Array.isArray(rankedCandidateIds)||rankedCandidateIds.some(x=>typeof x!=="string"||!x)||new Set(rankedCandidateIds).size!==rankedCandidateIds.length)throw new Error("Expected unique ranked candidate IDs");
  const available=Math.max(0,shortlistCapacity(targetTeams)-alreadyAccepted);
  return {retained:rankedCandidateIds.slice(0,available),rejected:rankedCandidateIds.slice(available)};
}

export function transitionRegistrationPolicy(policy,{gameDay,applicationStatus,oldOpen,oldClose,hasFinalDecisions=false,raceStarted=false,existingPreliminaryCompleted=false}){
  gameDayAdd(gameDay,0);gameDayAdd(oldOpen,0);gameDayAdd(oldClose,0);
  if(oldOpen>oldClose)throw new Error("Invalid old window");
  if(raceStarted||hasFinalDecisions||applicationStatus==="closed")return {changeApplicationWindow:false,opens:oldOpen,applicationCloses:oldClose,finalTeamList:oldClose,preliminary:null,reason:"preserve_existing_decisions"};
  if(policy.earlyJanuary)return {changeApplicationWindow:false,opens:oldOpen,applicationCloses:oldClose,finalTeamList:oldClose,preliminary:null,reason:"preserve_early_january"};
  const preserveOpen=applicationStatus==="open";
  const opens=preserveOpen?oldOpen:policy.opens;
  if(policy.applicationCloses<=gameDay)return {changeApplicationWindow:false,opens:oldOpen,applicationCloses:oldClose,finalTeamList:oldClose,preliminary:null,reason:"grandfather_elapsed_cutoff"};
  return {changeApplicationWindow:opens!==oldOpen||policy.applicationCloses!==oldClose,opens,applicationCloses:policy.applicationCloses,finalTeamList:policy.finalTeamList,preliminary:!existingPreliminaryCompleted&&policy.preliminary&&policy.preliminary>gameDay&&policy.preliminary>opens?policy.preliminary:null,reason:"standard_or_future_cutoff"};
}
