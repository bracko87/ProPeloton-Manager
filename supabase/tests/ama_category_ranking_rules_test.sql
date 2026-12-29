-- Read-only verification for the AMA category/ranking migration.
-- Run only against an isolated database after applying the migration.
do $$
declare
  v_reserve_count integer;
  v_ama_count integer;
begin
  select count(*) into v_reserve_count
  from public.race_reserve_pool
  where active is true and is_calendar_public is false;
  if v_reserve_count <> 70 then
    raise exception 'Expected 70 active unpublished reserve templates; found %', v_reserve_count;
  end if;

  if not exists (select 1 from public.race_category_rules
    where race_class_code='1.AMA' and race_format='one_day'
      and prize_fund_min_cash=20000 and prize_fund_max_cash=50000)
    then raise exception '1.AMA category configuration missing'; end if;

  if not exists (select 1 from public.race_category_rules
    where race_class_code='2.AMA' and race_format='stage_race'
      and prize_fund_min_cash=20000 and prize_fund_max_cash=50000)
    then raise exception '2.AMA category configuration missing'; end if;

  if not exists (select 1 from public.race_category_rules
    where race_class_code='2.AMA' and race_format='stage_race'
      and max_teams=18 and target_teams between 12 and 18)
    then raise exception '2.AMA team cap must support up to 18 teams'; end if;

  select count(*) into v_ama_count from public.race_ranking_point_rules where race_class_code='1.AMA';
  if v_ama_count <> 5 then raise exception 'Expected 5 one-day AMA ranking rows; found %', v_ama_count; end if;

  select count(*) into v_ama_count from public.race_ranking_point_rules where race_class_code='2.AMA';
  if v_ama_count <> 15 then raise exception 'Expected 15 stage AMA ranking rows; found %', v_ama_count; end if;

  if exists (
    select 1 from public.race_ranking_point_rules ama
    join public.race_ranking_point_rules baseline
      on baseline.source_type=ama.source_type and baseline.rank=ama.rank
     and baseline.race_class_code=case when ama.race_class_code='1.AMA' then '1.2' when ama.race_class_code='2.AMA' then '2.2' end
    where ama.race_class_code in ('1.AMA','2.AMA') and ama.points >= baseline.points
  ) then raise exception 'AMA points are not strictly lower than 1.2/2.2'; end if;

  if (select count(*) from public.race_reserve_pool where active is true and is_calendar_public is false) <> 70
    then raise exception 'Active unpublished reserve template count changed'; end if;

  if not exists (select 1 from pg_trigger where tgrelid='public.race_team_entries'::regclass
      and tgname='zz_ama_amateur_team_eligibility_v1' and not tgisinternal)
    then raise exception 'AMA amateur-only write guard trigger is missing'; end if;

  raise notice 'PASS: AMA category rules, point schedules and reserve-template preservation';
end $$;
