-- AMA race category and ranking-point foundation.
-- This migration is intentionally limited to category/ranking configuration.
-- Do not deploy until the separate AMA application-eligibility and prize-award
-- migrations are complete and verified. In particular, one-day AMA cash
-- classification buckets are not supported by the current prize generator.
--
-- AMA is a single user-facing category with separate one-day and stage formats.
-- Team eligibility is enforced separately using clubs.club_tier = 'amateur';
-- never infer AMA eligibility from world_tier or division text.
--
-- Prize fund: $20,000-$50,000 per race.
-- Team counts and roster sizes follow the closest existing low-category
-- settings pending dedicated AMA team-capacity integration.
begin;

insert into public.race_category_rules (
  race_class_code, display_name, race_format,
  target_teams, min_teams, max_teams,
  min_riders_per_team, max_riders_per_team,
  application_open_days_before, application_close_days_before,
  prize_fund_min_cash, prize_fund_max_cash, ranking_points_enabled
)
values
  ('1.AMA', 'AMA – Amateur One-Day Race', 'one_day',
   14, 8, 18, 4, 6, 90, 3, 20000, 50000, true),
  ('2.AMA', 'AMA – Amateur Stage Race', 'stage_race',
   12, 8, 16, 4, 6, 90, 3, 20000, 50000, true)
on conflict (race_class_code) do nothing;

-- One-day AMA: 5 / 3 / 2 / 1 / 1 for places 1–5.
insert into public.race_ranking_point_rules
  (race_class_code, source_type, rank, points)
values
  ('1.AMA', 'oneday_finish', 1, 5),
  ('1.AMA', 'oneday_finish', 2, 3),
  ('1.AMA', 'oneday_finish', 3, 2),
  ('1.AMA', 'oneday_finish', 4, 1),
  ('1.AMA', 'oneday_finish', 5, 1),

  -- Stage-race GC: 10 / 6 / 4 / 3 / 2; places 6–10 receive 1.
  ('2.AMA', 'final_gc', 1, 10),
  ('2.AMA', 'final_gc', 2, 6),
  ('2.AMA', 'final_gc', 3, 4),
  ('2.AMA', 'final_gc', 4, 3),
  ('2.AMA', 'final_gc', 5, 2),
  ('2.AMA', 'final_gc', 6, 1),
  ('2.AMA', 'final_gc', 7, 1),
  ('2.AMA', 'final_gc', 8, 1),
  ('2.AMA', 'final_gc', 9, 1),
  ('2.AMA', 'final_gc', 10, 1),

  -- AMA stage win and jersey points deliberately sit below 2.2.
  ('2.AMA', 'stage_finish', 1, 1),
  ('2.AMA', 'leader_day', 1, 0),
  ('2.AMA', 'final_mountain', 1, 2),
  ('2.AMA', 'final_points', 1, 2),
  ('2.AMA', 'final_young', 1, 1)
on conflict (race_class_code, source_type, rank) do nothing;

-- Fail fast if an existing row conflicts with the agreed AMA schedule.
do $$
begin
  if not exists (
    select 1 from public.race_category_rules
    where race_class_code='1.AMA' and race_format='one_day'
      and prize_fund_min_cash=20000 and prize_fund_max_cash=50000
  ) or not exists (
    select 1 from public.race_category_rules
    where race_class_code='2.AMA' and race_format='stage_race'
      and prize_fund_min_cash=20000 and prize_fund_max_cash=50000
  ) then
    raise exception 'AMA category rules are missing or conflict with required settings';
  end if;

  if exists (
    select 1
    from public.race_ranking_point_rules ama
    join public.race_ranking_point_rules baseline
      on baseline.source_type=ama.source_type
     and baseline.rank=ama.rank
     and baseline.race_class_code=case
       when ama.race_class_code='1.AMA' then '1.2'
       when ama.race_class_code='2.AMA' then '2.2'
     end
    where ama.race_class_code in ('1.AMA','2.AMA')
      and ama.points >= baseline.points
  ) then
    raise exception 'AMA ranking points must remain strictly below the corresponding 1.2/2.2 points';
  end if;

  if (select count(*) from public.race_ranking_point_rules
      where race_class_code='1.AMA') <> 5
     or (select count(*) from public.race_ranking_point_rules
      where race_class_code='2.AMA') <> 15 then
    raise exception 'AMA ranking-point schedule is incomplete';
  end if;
end $$;

commit;
