CREATE OR REPLACE FUNCTION public.run_finances_rewards_season_transition_v1(p_transition_run_id uuid, p_source_season integer, p_target_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_preview_count integer;
  v_cash bigint;
  v_user_coins integer;
  v_bad_promo integer;
  v_structural_promo integer;
  v_expected_playoff integer;
  v_all_sporting_playoff integer;
  v_removed_playoff integer;
  v_actual_playoff integer;
begin
  if p_target_season<>p_source_season+1 then raise exception 'run_finances_rewards_season_transition_v1: target must equal source+1'; end if;
  if not exists(select 1 from public.season_transition_runs_v1 where id=p_transition_run_id and source_season=p_source_season and target_season=p_target_season and status='running') then
    raise exception 'run_finances_rewards_season_transition_v1: transition run is not running/matching';
  end if;
  if exists(select 1 from public.season_reward_guard where source_season=p_source_season)
     or exists(select 1 from public.club_season_reward_grants where source_season=p_source_season) then
    raise exception 'run_finances_rewards_season_transition_v1: source season rewards were already applied before transition completion';
  end if;

  select count(*),coalesce(sum(cash_total),0),coalesce(sum(coin_total) filter(where owner_user_id is not null),0)
  into v_preview_count,v_cash,v_user_coins
  from public.run_competition_rewards_v2(p_source_season,true);

  select count(*) into v_actual_playoff
  from public.run_competition_rewards_v2(p_source_season,true) r
  where exists(select 1 from jsonb_array_elements(r.reward_details) d where d->>'code' in ('PRO_PLAYOFF_PROMOTION','CONTINENTAL_PLAYOFF_PROMOTION','AMATEUR_PLAYOFF_PROMOTION'));

  select count(*) into v_all_sporting_playoff
  from public.competition_transition_movements_v1 m
  where m.transition_run_id=p_transition_run_id and m.phase='sporting' and m.movement_type='playoff_promotion';

  -- A club removed for season-end inactivity is not a payable reward recipient even if its
  -- sporting result qualified for promotion. The sporting movement remains in history.
  select count(*) into v_expected_playoff
  from public.competition_transition_movements_v1 m
  join public.clubs c on c.id=m.club_id
  where m.transition_run_id=p_transition_run_id and m.phase='sporting' and m.movement_type='playoff_promotion'
    and c.deleted_at is null;

  v_removed_playoff:=v_all_sporting_playoff-v_expected_playoff;

  select count(*) into v_bad_promo
  from public.run_competition_rewards_v2(p_source_season,true) r
  where exists(select 1 from jsonb_array_elements(r.reward_details) d where d->>'code' in ('PRO_PLAYOFF_PROMOTION','CONTINENTAL_PLAYOFF_PROMOTION','AMATEUR_PLAYOFF_PROMOTION'))
    and not exists(select 1 from public.competition_transition_movements_v1 m where m.transition_run_id=p_transition_run_id and m.club_id=r.club_id and m.phase='sporting' and m.movement_type='playoff_promotion');

  select count(*) into v_structural_promo
  from public.run_competition_rewards_v2(p_source_season,true) r
  join public.competition_transition_movements_v1 m on m.transition_run_id=p_transition_run_id and m.club_id=r.club_id and m.phase in ('structural_fill','structural_trim')
  where exists(select 1 from jsonb_array_elements(r.reward_details) d where d->>'code' in ('PRO_PLAYOFF_PROMOTION','CONTINENTAL_PLAYOFF_PROMOTION','AMATEUR_PLAYOFF_PROMOTION'));

  if v_preview_count=0 or v_bad_promo<>0 or v_structural_promo<>0 or v_actual_playoff<>0 then
    raise exception 'run_finances_rewards_season_transition_v1: reward preview failed integrity checks (preview %, actual_playoff %, payable_expected %, all_sporting %, removed %, bad %, structural %)',
      v_preview_count,v_actual_playoff,v_expected_playoff,v_all_sporting_playoff,v_removed_playoff,v_bad_promo,v_structural_promo;
  end if;

  return jsonb_build_object('ok',true,'source_season',p_source_season,'target_season',p_target_season,
    'reward_status','pending_post_transition_apply','preview_reward_rows',v_preview_count,'preview_gross_cash',v_cash,
    'preview_user_coin_total',v_user_coins,'sporting_playoff_promotions_all',v_all_sporting_playoff,
    'sporting_playoff_promotions_payable',v_expected_playoff,'sporting_playoff_promotions_removed_inactive',v_removed_playoff);
end;
$function$
