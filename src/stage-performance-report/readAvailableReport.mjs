// Trusted server query adapter only. Identity must come from verified session.
// Requires retention-review.sql. Never returns raw simulation evidence.
export async function readAvailableReport({query,identity,teamId,raceId,stageId,reportVersion=1}){
 if(!identity?.userId||!teamId||!raceId||!stageId||!Number.isInteger(reportVersion)||reportVersion<1)throw Error('authorization_required');
 const {rows}=await query(`select r.report_data
 from public.race_stage_team_reports r
 join public.clubs c on c.id=r.team_id
 join auth.users u on u.id=c.owner_user_id
 where r.team_id=$1 and r.race_id=$2 and r.stage_id=$3 and r.report_version=$4
 and c.owner_user_id=$5 and c.deleted_at is null and c.is_ai is false and u.is_anonymous is false
 and r.expires_game_at > public._get_current_game_clock_ts()
 and exists(select 1 from public.race_stage_results s where s.race_id=r.race_id and s.stage_id=r.stage_id and s.team_id=r.team_id and s.simulation_run_id=r.simulation_run_id)
 and not exists(select 1 from public.race_stage_results s where s.race_id=r.race_id and s.stage_id=r.stage_id and s.simulation_run_id is distinct from r.simulation_run_id)
 limit 2`,[teamId,raceId,stageId,reportVersion,identity.userId]);
 return rows.length===1?rows[0].report_data:null;
}
