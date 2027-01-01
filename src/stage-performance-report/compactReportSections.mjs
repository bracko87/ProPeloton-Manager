// Private server/offline use: create only the additional sections from a trusted,
// official, team-scoped detailed report. No saved result or replay duplication.
const uuid = v => typeof v==='string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const keys=['commands','tactics','energy','objectives','recovery','resources','suitability','recommendations'];
const limits={commands:16,tactics:64,energy:64,objectives:64,recovery:16,resources:1,suitability:16,recommendations:64};
export function compactReportSections({stageId,runId,teamId,report}){
 if(![stageId,runId,teamId].every(uuid)||report?.teamId!==teamId||report?.reportVersion!==1||!Array.isArray(report.results))throw Error('official_scope_required');
 const ids=report.results.map(r=>r.rider_id).sort();
 if(ids.length<1||ids.length>16||!ids.every(uuid)||new Set(ids).size!==ids.length)throw Error('invalid_roster');
 const allowed=new Set(ids);
 const sections={version:1,stageId,runId,teamId,participantIds:ids};
 for(const k of keys){
  const rows=report[k];
  if(!Array.isArray(rows)||rows.length>limits[k])throw Error('invalid_section_'+k);
  if(k!=='resources'&&rows.some(r=>!r||typeof r!=='object'||(!allowed.has(r.riderId)&&!(k==='recommendations'&&r.riderId==null))))throw Error('rider_scope_'+k);
  if(k==='commands'&&rows.some(r=>!Array.isArray(r.phases)||r.phases.length>4))throw Error('phase_limit');
  sections[k]=k==='recovery'?rows.map(r=>({riderId:r.riderId,estimatedDaysToFullRecovery:r.estimatedDaysToFullRecovery??null})):rows;
 }
 if(!sections.tactics.length&&!sections.resources.length&&!sections.recovery.some(r=>r.estimatedDaysToFullRecovery!=null))throw Error('no_additional_evidence');
 if(new TextEncoder().encode(JSON.stringify(sections)).byteLength>65536)throw Error('compact_section_byte_limit');
 return sections;
}
