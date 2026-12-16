-- Clear pending and error fields only when an official publication succeeds.
-- Retain prior failure times and the independent incident and monitoring history.
do $migration$
declare
  target regprocedure := 'public.universal_race_stage_finalize_core_survival_v1(uuid)'::regprocedure;
  original text := pg_get_functiondef(target);
  anchor constant text := $anchor$      details = coalesce(details, '{}'::jsonb) || jsonb_build_object(
        'results_published', true,$anchor$;
  replacement constant text := $patch$      details = (coalesce(details, '{}'::jsonb) - array['publication_last_error','publication_retry_error','publication_retry_sqlstate'])
        || jsonb_build_object(
        'publication_pending', false,
        'results_published', true,$patch$;
begin
  if strpos(original, replacement) > 0 then
    return;
  end if;
  if (select md5(prosrc) from pg_proc where oid = target) is distinct from '92cc82c049cf059080d1b82f16a6abfc'
     or array_length(string_to_array(original, anchor), 1) is distinct from 2 then
    raise exception 'Unexpected Phase 11 finalizer version. Review the publication status update before applying.';
  end if;
  execute replace(original, anchor, replacement);
  if strpos(pg_get_functiondef(target), replacement) = 0 then
    raise exception 'Retry state change did not install';
  end if;
end;
$migration$;
