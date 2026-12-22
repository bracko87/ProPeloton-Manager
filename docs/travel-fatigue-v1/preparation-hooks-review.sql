-- Disposable database review only. Requires all previous travel review files.
-- Do not apply to production or enable the feature: scheduler and reservations pending.
begin;
do $patch$
declare r record; d text; needle text; replacement text;
begin
 for r in select * from (values
 ('public.save_race_preparation_draft_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)','24145e01e1c1ee1e144276c64e7f26e7','v_exact_deadline'),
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
commit;
-- Existing function ownership, signature and grants remain unchanged.
-- Requires regression testing of caller privileges, disabled path, and scheduler.
