// Offline only: no network or database connection. Run against an authorized local
// export for one official stage already requested in the LECO pilot.
import {readFileSync,statSync} from 'node:fs';
import {compactReportSections} from './compactReportSections.mjs';
import {projectCompactTeamEvidence,buildCompactTeamReport} from './compactTeamEvidence.mjs';
const [path,explicitRun]=process.argv.slice(2);
if(!path||statSync(path).size>100*1024*1024)throw Error('Provide one local authorized JSON export (max 100 MiB).');
const input=JSON.parse(readFileSync(path,'utf8'));
const runId=input.runId??explicitRun;
if(input.runId&&explicitRun&&input.runId!==explicitRun)throw Error('run mismatch');
if(!input.report&&(!Array.isArray(input.results)||input.results.length>16||!Array.isArray(input.incidentRows)||input.incidentRows.length>64))throw Error('invalid or oversized official rows');
const report=input.report??buildCompactTeamReport({...input,runId,projection:projectCompactTeamEvidence({...input,runId})});
const teamId=report.teamId;
if(teamId!=='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7')throw Error('LECO pilot only');
const sections=compactReportSections({stageId:input.stageId,runId,teamId,report});
const hex=Buffer.from(JSON.stringify(sections),'utf8').toString('hex');
// UUIDs validated by compactReportSections; data encoded as hex, not interpolated SQL text.
console.log("BEGIN;\nSET LOCAL statement_timeout='5s';\nSET LOCAL lock_timeout='100ms';\nSELECT private.adopt_stage_report_compact_sections_v1('"+input.stageId+"'::uuid,'"+teamId+"'::uuid,'"+runId+"'::uuid,convert_from(decode('"+hex+"','hex'),'UTF8')::jsonb) AS adopted;\nCOMMIT;");
