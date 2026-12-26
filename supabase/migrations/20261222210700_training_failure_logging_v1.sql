-- Persist training failures without replaying unrelated daily operations.
create table if not exists private.training_processor_failures_v1 (
 id bigint generated always as identity primary key,
 game_date date not null,
 operation text not null,
 error_state text not null,
 error_message text not null,
 recorded_at timestamptz not null default clock_timestamp()
);
revoke all on private.training_processor_failures_v1 from public, anon, authenticated;
grant select on private.training_processor_failures_v1 to service_role;
do $migration$
declare
 f text;
 op text;
 needle text;
 replacement text;
begin
 f := pg_get_functiondef('public.process_daily_tick()'::regprocedure);
 if position('private.training_processor_failures_v1' in f)=0 then
  foreach op in array array['process_daily_training_camp_activities','process_daily_regular_training','process_daily_training_camps','process_weekly_rider_development','process_daily_coach_training_plans_v1'] loop
   needle := format('raise warning ''%s failed: %%'',sqlerrm;',op);
   replacement := format('insert into private.training_processor_failures_v1(game_date,operation,error_state,error_message) values (v_date,%L,sqlstate,sqlerrm); ',op)||needle;
   if (length(f)-length(replace(f,needle,'')))/length(needle) <> 1 then
    raise exception 'Unexpected daily processor definition: %',op;
   end if;
   f := replace(f,needle,replacement);
  end loop;
  execute f;
 end if;
 f := pg_get_functiondef('public.process_daily_regular_training()'::regprocedure);
 if position('private.training_processor_failures_v1' in f)=0 then
  needle := '''process_daily_coach_regular_training_v1 failed; legacy regular training will continue: %''';
  if (length(f)-length(replace(f,needle,'')))/length(needle) <> 1 then
   raise exception 'Unexpected coach training wrapper definition';
  end if;
  -- Match the warning statement independent of CRLF formatting.
  f := regexp_replace(f, 'raise warning[[:space:]]+''process_daily_coach_regular_training_v1 failed; legacy regular training will continue: %''', 'insert into private.training_processor_failures_v1(game_date,operation,error_state,error_message) values (public.get_current_game_date_date(),''process_daily_coach_regular_training_v1'',sqlstate,sqlerrm); raise warning ''process_daily_coach_regular_training_v1 failed; legacy regular training will continue: %''');
  if position('private.training_processor_failures_v1' in f)=0 then raise exception 'Coach warning patch failed'; end if;
  execute f;
 end if;
end;
$migration$;
