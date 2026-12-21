import assert from 'node:assert/strict'

// Tiny metadata fixtures exercise the real assembly function without any
// captured rider data. A genuine transition must never disappear.
export function testBridge(core){
  function fixture(){
    const frames=['C1','C2','F2','B1','C2'].map((displayCode,i)=>({
      checkpointIndex:i,checkpointKind:'event',finalResultsVisible:false,
      checkpointId:'s|replay|'+['late-terrain-contact-loss-1','status','phase-3-front-contact-x','phase-3-front-merge-x','next'][i],
      raceProgress:{kmFromStart:[30,42,44,44,45][i]},
      riderStates:[{riderId:'x',displayCode}],
      groups:[{physicalLineageId:'x',displayCode,riderIds:['x']}],
      incidents:[{incidentId:'older'}],
      commentary:[{commentaryId:String(i),eventType:['group_split','race_status','bridge_contact','bridge_merge','race_status'][i],
        physicalLineageId:'x',riderIds:['x']}]
    }))
    return {frames,events:[]}
  }
  function assemble({frames,events}){
    return core.reconcileReplayTimelineIntermediatePointsV1(
      {active:true,checkpoints:frames,eventCheckpointCount:frames.length},
      {active:true,replayEvents:events,commentaryEntries:[]})
  }
  const sample=fixture()
  const before=structuredClone(sample)
  const result=assemble(sample)
  assert.deepEqual(sample,before)
  assert.deepEqual(result.checkpoints.map(c=>c.checkpointIndex),[0,1,2])
  assert.equal(result.eventCheckpointCount,3)
  assert.deepEqual(result.checkpoints.map(c=>c.checkpointId),[0,1,4].map(i=>sample.frames[i].checkpointId))
  for(const change of [
    f=>f[2].incidents.push({incidentId:'new'}),
    f=>f[3].incidents.push({incidentId:'new'}),
    f=>{f[0].commentary[0].riderIds=['someone-else']},
    f=>{f[1].riderStates[0].displayCode='P'},
    f=>{f[4].riderStates[0].displayCode='B1'},
    f=>{f[2].groups[0].riderIds.push('second')},
    f=>{f[3].commentary[0].physicalLineageId='different'},
    f=>{f[3].raceProgress.kmFromStart=44.01},
    f=>f[3].commentary.push({eventType:'incident',commentaryId:'id'}),
    (_,events)=>events.push({eventId:'s|point-event|1',kmFromStart:44,rankings:[]})
  ]){
    const test=fixture()
    change(test.frames,test.events)
    assert.equal(assemble(test).checkpoints.length,5)
  }
  console.log('PASS isolated false bridge, genuine moves, incident and point protections')
}
