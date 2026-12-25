\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'ppm_weekly_training_test' or inet_server_port() is distinct from 55432 then raise exception 'Isolated test database required'; end if;
end $$;
create schema if not exists private;
create table public.rider_attribute_progress_bank(rider_id uuid,attribute_code text,progress_points numeric,primary key(rider_id,attribute_code));
create function private.training_bank_snapshot_v1(p_rider uuid)
returns jsonb language sql stable set search_path = '' as $$
 select coalesce(jsonb_object_agg(attribute_code,progress_points),'{}'::jsonb)
 from public.rider_attribute_progress_bank where rider_id=p_rider
$$;
create function private.training_bank_accumulate_v1(p_total jsonb,p_before jsonb,p_after jsonb)
returns jsonb language sql immutable set search_path = '' as $$
 select coalesce(jsonb_object_agg(k,coalesce((p_total->>k)::numeric,0)+greatest(0,coalesce((p_after->>k)::numeric,0)-coalesce((p_before->>k)::numeric,0))),'{}'::jsonb)
 from (select distinct k from jsonb_object_keys(p_total || p_before || p_after) as keys(k)) s
$$;
do $$
declare r uuid := '00000000-0000-0000-0000-000000000001'; b jsonb; t jsonb := '{}';
begin
 insert into public.rider_attribute_progress_bank values(r,'sprint',0.2),(r,'climbing',0.3);
 b:=private.training_bank_snapshot_v1(r);
 update public.rider_attribute_progress_bank set progress_points=progress_points+0.04 where rider_id=r and attribute_code='sprint';
 t:=private.training_bank_accumulate_v1(t,b,private.training_bank_snapshot_v1(r));
 update public.rider_attribute_progress_bank set progress_points=progress_points+0.5 where rider_id=r and attribute_code='climbing';
 b:=private.training_bank_snapshot_v1(r);
 update public.rider_attribute_progress_bank set progress_points=progress_points+0.08 where rider_id=r and attribute_code='sprint';
 insert into public.rider_attribute_progress_bank values(r,'endurance',0.02);
 t:=private.training_bank_accumulate_v1(t,b,private.training_bank_snapshot_v1(r));
 if (t->>'sprint')::numeric is distinct from 0.12 or (t->>'climbing')::numeric is distinct from 0 or (t->>'endurance')::numeric is distinct from 0.02 then raise exception 'Unexpected training delta: %',t; end if;
 raise notice 'PASS: regular + camp fractional deltas, race exclusion, new attribute';
end $$;
rollback;
