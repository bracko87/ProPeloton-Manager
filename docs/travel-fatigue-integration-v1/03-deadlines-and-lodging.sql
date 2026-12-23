-- Travel deadline and lodging integration, current production fingerprint baseline.
-- Does not replace resource reservation rules. Local review only.
begin;
-- Review only. No public RPC or production activation.

create or replace function private.ppm_set_travel_option_v1(p_preparation_id uuid,p_days integer)
returns void language plpgsql set search_path=pg_catalog as $$
declare p public.race_preparations%rowtype; v_now timestamp; v_start timestamp; v_lock timestamp; v_new_lock timestamp;
begin
 if p_days is null or p_days not in (1,2,3) then raise exception 'Invalid travel option'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then raise exception 'Early travel disabled'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id;
 perform pg_advisory_xact_lock(hashtextextended('regular-auto-lineup:' || p.club_id::text,0));
 perform 1 from public.race_team_entries where id=p.race_team_entry_id and status='accepted' for update;
 if not found then raise exception 'Accepted entry required'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id for update;
 if p.status is distinct from 'draft' or p.startlist_status is distinct from 'draft' or p.finance_transaction_id is not null then raise exception 'Preparation already finalised'; end if;
 if not private.registration_v2_enabled(p.race_id) then raise exception 'Registration V2 required'; end if;
 if not exists(select 1 from public.races where id=p.race_id and status='scheduled') then raise exception 'Race not scheduled'; end if;
 v_now:=public.get_current_game_timestamp() at time zone 'UTC';
 v_start:=private.registration_v2_stage1_at(p.race_id);
 v_lock:=public.get_exact_rider_submission_deadline_game_at_v1(p.race_id);
 if v_now is null or v_start is null or v_lock is null or v_lock>=v_start then raise exception 'Race clock unavailable'; end if;
 if v_now>=private.ppm_effective_composition_deadline_v1(p.id,v_lock) then raise exception 'Existing composition deadline passed'; end if;
 select composition_lock_game_at into v_new_lock from private.ppm_travel_schedule_v1(v_start,v_lock,p_days);
 if v_new_lock is null or v_now>=v_new_lock then raise exception 'Selected travel deadline passed'; end if;
 if exists(select 1 from private.ppm_race_travel_plans_v1 where preparation_id=p.id and actual_departure_game_at is not null) then raise exception 'Departure already recorded'; end if;
 if p_days=1 then delete from private.ppm_race_travel_plans_v1 where preparation_id=p.id;
 else insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values(p.id,p_days,v_start)
 on conflict(preparation_id) do update set travel_days=excluded.travel_days,race_start_game_at=excluded.race_start_game_at;
 end if;
 -- The existing reservation checker sees the proposed plan within this transaction.
 -- An exception rolls back the plan change together with any conflicting selection.
 if exists (
   select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b
   where (b.resource_type='rider' and exists(select 1 from public.race_preparation_riders x where x.race_preparation_id=p.id and x.rider_id=b.resource_id))
      or (b.resource_type='staff' and exists(select 1 from public.race_preparation_staff x where x.race_preparation_id=p.id and x.staff_id=b.resource_id))
      or (b.resource_type='asset' and exists(select 1 from public.race_preparation_assets x where x.race_preparation_id=p.id and x.asset_id=b.resource_id))
 ) then raise exception 'Travel option conflicts with resources reserved for another race'; end if;
end $$;
revoke all on function private.ppm_set_travel_option_v1(uuid,integer) from public,anon,authenticated;

-- Internal routine only: requires authenticated ownership wrapper, supported
-- entry category checks, atomic reservation lifecycle and rescheduling protection.
-- Never expose directly to clients. No production execution authorized.


-- Disposable database review only. Requires all previous travel review files.
-- Do not apply to production or enable the feature: scheduler and reservations pending.

do $patch$
declare r record; d text; needle text; replacement text;
begin
 for r in select * from (values
 ('public.save_race_preparation_draft_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)','43c59ed48e0c0b12c352937e92d43ac7','v_exact_deadline'),
 ('public.submit_race_preparation_v1(uuid,uuid,text)','d2abba61b2b38814fe2b1bc0c1b7e80a','v_exact_deadline'),
 ('public.quote_race_preparation_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)','d75c57931c3074af8ae97a99729f0f52','v_v2_lock')
 ) as x(signature,expected_hash,variable_name)
 loop
  d:=pg_get_functiondef(to_regprocedure(r.signature));
  if d is null or md5(d) is distinct from r.expected_hash then
   raise exception 'Travel hook baseline mismatch: %',r.signature;
  end if;
  needle:=r.variable_name||' := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);';
  replacement:=r.variable_name||' := private.ppm_team_composition_deadline_v1(p_race_id,p_club_id,public.get_exact_rider_submission_deadline_game_at_v1(p_race_id));';
  if (length(d)-length(replace(d,needle,'')))/length(needle) <> 1 then
   raise exception 'Unexpected deadline assignment count: %',r.signature;
  end if;
  execute replace(d,needle,replacement);
 end loop;
end
$patch$;

-- Existing function ownership, signature and grants remain unchanged.
-- Requires regression testing of caller privileges, disabled path, and scheduler.


-- Disposable review only. Feature must remain disabled.

do $patch$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure);
 if md5(d) is distinct from '773555c4fed0752c8f15c4498f535300' then raise exception 'Lineup baseline changed'; end if;
 needle:='>= rr.rider_submission_deadline_game_at';
 replacement:='>= private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,rr.rider_submission_deadline_game_at)';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected lineup deadline count'; end if;
 execute replace(d,needle,replacement);
 d:=pg_get_functiondef('public.process_due_race_startlist_deadlines_v1()'::regprocedure);
 if md5(d) is distinct from '12ecfca1294bf9a7bc2c80370ff87193' then raise exception 'Scheduler baseline changed'; end if;
 needle:='coalesce(rr.rider_submission_deadline_game_at,rr.rider_submission_deadline::date::timestamp)';
 replacement:='private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,'||needle||')';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>3 then raise exception 'Unexpected reminder deadline count'; end if;
 d:=replace(d,needle,replacement);
 needle:='rer.rider_submission_deadline_game_at as rider_deadline_game_at';
 replacement:='private.ppm_team_composition_deadline_v1(rte.race_id,rte.club_id,rer.rider_submission_deadline_game_at) as rider_deadline_game_at';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected scheduler deadline count'; end if;
 execute replace(d,needle,replacement);
end
$patch$;

-- Existing automatic lineup eligibility and financial idempotency retained.
-- Before activation: enforce eligible early-plan writers, atomic reservations,
-- recheck deadline under entry lock, handle missed departure and postponement,
-- verify reminder deduplication and normal/early mixed-race fixtures.



create or replace function private.ppm_race_extra_lodging_days_v1(p_race uuid,p_club uuid)
returns integer language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then coalesce((select t.travel_days-1 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.race_id=p_race and p.club_id=p_club),0)
 else 0 end
$$;
revoke all on function private.ppm_race_extra_lodging_days_v1(uuid,uuid) from public,anon,authenticated;
do $patch$
declare d text; a text := '    v_race_days,'||chr(10)||'    v_rider_count,'||chr(10)||'    v_staff_count'||chr(10)||'  );';
begin
 select pg_get_functiondef('public.quote_race_preparation_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure) into d;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected race quote lodging anchor'; end if;
 d:=replace(d,a,replace(a,'v_race_days,','v_race_days + private.ppm_race_extra_lodging_days_v1(p_race_id,p_club_id),'));
 execute d;
end $patch$;

select 'EARLY TRAVEL LODGING QUOTE INSTALLED' as result;

commit;
