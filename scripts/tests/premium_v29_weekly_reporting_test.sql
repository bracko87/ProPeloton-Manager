\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'ppm_v29_full_integration_test' then raise exception 'Local test database required'; end if;
 begin
 perform public.premium_get_rider_v29_weekly_report_v1('00000000-0000-4000-8000-000000000001');
 raise exception 'Expected authentication rejection';
 exception when sqlstate '28000' then raise notice 'PASS: unauthenticated access rejected'; end;
end $$;
-- Isolate read-model behavior from unrelated fixture provisioning and triggers.
create or replace function public.premium_assert_manager_access_v1(p_club_id uuid) returns uuid language plpgsql stable security definer as $$ begin return p_club_id; end $$;
set local session_replication_role = replica;
do $$
declare
 t uuid := gen_random_uuid(); c uuid := gen_random_uuid(); r uuid;
 ids uuid[] := array[]::uuid[]; i integer;
 d date := public.get_current_game_date_date() - ((extract(isodow from public.get_current_game_date_date())::integer+4)%7);
 role_value public.rider_role := (enum_range(null::public.rider_role))[1];
begin
 update public.season_transition_timeline_history_v1 set closed_at=now() where closed_at is null;
 insert into public.season_transition_timeline_history_v1(timeline_id,opened_game_date) values(t,d-7);
 insert into public.season_transition_control_v1(id,timeline_id) values(true,t) on conflict(id) do update set timeline_id=excluded.timeline_id;
 insert into private.development_v29_handoff values(t,d-7);
 insert into private.development_v29_boundary_control values(t,d,false);
 for i in 1..4 loop
 r:=gen_random_uuid(); ids:=array_append(ids,r);
 insert into public.riders(id,country_code,first_name,last_name,role,sprint,climbing,time_trial,endurance,flat,recovery,resistance,race_iq,teamwork,potential,birth_date) values(r,'DE','Test','Rider '||i,role_value,50,50,50,50,50,50,50,50,50,70,date '1975-01-01');
 insert into public.club_riders(club_id,rider_id,assigned_role) values(c,r,role_value);
 if i<4 then
 insert into public.rider_weekly_skill_changes(rider_id,week_start_date,week_end_date,attribute_code,old_value,new_value,delta_value,total_net_change,source_summary) values(r,d-7,d-1,'__summary__',0,0,0,(array[3,-2,0])[i],'{"engine":"v29"}');
 insert into private.development_v29_settlement(timeline_id,settlement_date,rider_id) values(t,d,r);
 end if;
 end loop;
 if exists(select 1 from public.premium_get_rider_v29_weekly_report_v1(c) where period_end is not null or net_change is not null) then raise exception 'Incomplete period leaked'; end if;
 raise notice 'PASS: incomplete period hidden';
 update private.development_v29_boundary_control set completed=true where timeline_id=t;
 if (select count(*) from public.premium_get_rider_v29_weekly_report_v1(c))<>4 then raise exception 'Wrong roster'; end if;
 for i in 1..4 loop
 if not exists(select 1 from public.premium_get_rider_v29_weekly_report_v1(c) q where q.rider_id=ids[i] and q.net_change is not distinct from (array[3,-2,0,null::integer])[i] and q.period_start=d-7 and q.period_end=d and q.full_name='Test Rider '||i) then raise exception 'Incorrect report for fixture %',i; end if;
 end loop;
 raise notice 'PASS: positive, negative, zero, missing, names and period';
 update private.development_v29_boundary_control set completed=false,due_date=d+7 where timeline_id=t;
 if (select net_change from public.premium_get_rider_v29_weekly_report_v1(c) where rider_id=ids[1]) is distinct from 3 then raise exception 'Advanced boundary lost report'; end if;
 raise notice 'PASS: advanced boundary retains completed report';
end $$;
rollback;
