-- Forward safety only. Historical recovery is deliberately separate.
-- Preserve the existing development formula and current completion records.
do $migration$
declare
  src text;
  needle text := '  if exists (';
  replacement text;
begin
  select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into src;
  if src is null or strpos(src, needle)=0 then
    raise exception 'Unexpected weekly development baseline';
  end if;
  if strpos(src,'weekly_development_guard_v1')>0 then return; end if;
  replacement := '  -- weekly_development_guard_v1
  perform pg_advisory_xact_lock(hashtextextended(''weekly_rider_development'',0));
  if coalesce(p_force,false) then
    raise exception ''Unsafe forced weekly replay disabled; use audited recovery'';
  end if;
  if p_week_end >= public.get_current_game_date_date() then
    raise exception ''Cannot settle an incomplete development week'';
  end if;

  if exists (';
  if (length(src)-length(replace(src,needle,'')))/length(needle) <> 1 then
    raise exception 'Ambiguous weekly development baseline';
  end if;
  execute replace(src,needle,replacement);
end
$migration$;
