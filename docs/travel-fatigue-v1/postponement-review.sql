-- Local review only. Preserve original deadline independently of generated dates.
begin;
alter table private.ppm_race_travel_plans_v1 add column original_lock_game_at timestamp;
update private.ppm_race_travel_plans_v1 set original_lock_game_at=composition_lock_game_at;
create or replace function private.ppm_preserve_travel_lock_v1()
returns trigger language plpgsql set search_path=pg_catalog as $$
declare candidate timestamp;
begin
 candidate:=new.race_start_game_at-(new.travel_days+1)*interval '1 day';
 if tg_op='INSERT' then new.original_lock_game_at:=candidate;
 elsif new.race_start_game_at is distinct from old.race_start_game_at then
   new.original_lock_game_at:=least(old.original_lock_game_at,candidate);
 elsif new.travel_days is distinct from old.travel_days then
   new.original_lock_game_at:=candidate;
 else new.original_lock_game_at:=old.original_lock_game_at;
 end if;
 return new;
end $$;
revoke all on function private.ppm_preserve_travel_lock_v1() from public,anon,authenticated;
create trigger ppm_preserve_travel_lock_v1 before insert or update on private.ppm_race_travel_plans_v1
for each row execute function private.ppm_preserve_travel_lock_v1();
alter table private.ppm_race_travel_plans_v1 alter column original_lock_game_at set not null;
do $$
declare d text; needle text:='plan.composition_lock_game_at';
begin
 d:=pg_get_functiondef('private.ppm_effective_composition_deadline_v1(uuid,timestamp)'::regprocedure);
 -- Avoid assuming an alias: replace the column token, which is unique.
 needle:='composition_lock_game_at';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected effective deadline anchor'; end if;
 execute replace(d,needle,'original_lock_game_at');
end $$;
commit;
-- This establishes a preserved lock field only. Schedule synchronization,
-- immutable actual departure, reservation extension and conflict resolution
-- must be integrated and tested before enabling.
