-- Enforce AMA eligibility centrally at the race-team-entry write boundary.
-- AMA applications are restricted to clubs.club_tier = 'amateur'.
-- This trigger protects every existing submission path without duplicating
-- eligibility logic across security-definer application functions.
begin;

create or replace function public.enforce_ama_amateur_team_eligibility_v1()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_race_class_code text;
  v_club_tier text;
begin
  select coalesce(rer.race_class_code, r.category::text)
    into v_race_class_code
  from public.races r
  left join public.race_entry_rules rer on rer.race_id = r.id
  where r.id = new.race_id;

  if coalesce(v_race_class_code, '') not in ('1.AMA', '2.AMA') then
    return new;
  end if;

  select c.club_tier::text
    into v_club_tier
  from public.clubs c
  where c.id = coalesce(new.participating_club_id, new.club_id);

  if v_club_tier is distinct from 'amateur' then
    raise exception using
      errcode = '23514',
      message = 'AMA_ELIGIBILITY_REQUIRES_AMATEUR_TIER',
      detail = format(
        'AMA race %s accepts amateur-tier clubs only; club %s has tier %s.',
        new.race_id, coalesce(new.participating_club_id, new.club_id), coalesce(v_club_tier, 'unknown')
      );
  end if;

  return new;
end;
$$;

drop trigger if exists zz_ama_amateur_team_eligibility_v1
  on public.race_team_entries;

create trigger trg_ama_amateur_team_eligibility_v1
before insert or update of race_id, club_id, participating_club_id
on public.race_team_entries
for each row
execute function public.enforce_ama_amateur_team_eligibility_v1();

comment on function public.enforce_ama_amateur_team_eligibility_v1() is
  'Blocks non-amateur clubs from entering 1.AMA and 2.AMA races at the database write boundary.';

commit;
