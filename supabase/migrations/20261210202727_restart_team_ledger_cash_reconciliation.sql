-- Keep team restart's financial reset in the double-entry ledger.
-- Update the two existing cleanup functions without changing their grants.
DO $migration$
DECLARE
  v_name text;
  v_def text;
  v_old_target text := $old$  select
    case lower(coalesce(c.club_tier::text, ''))
      when 'worldteam' then 1750000
      when 'world_team' then 1750000
      when 'world tour' then 1750000
      when 'proteam' then 1000000
      when 'pro_team' then 1000000
      when 'continental' then 600000
      when 'amateur' then 300000
      else coalesce(c.cash_balance, 0)
    end
  into v_expected_cash
  from public.clubs c
  where c.id = p_club_id;$old$;
  v_new_target text := $new$  select tbp.starting_cash_user
  into v_expected_cash
  from public.team_tier_balance_profiles tbp
  where tbp.tier_key = public._get_club_balance_tier_key(p_club_id);

  if v_expected_cash is null or v_expected_cash < 0 then
    raise exception 'Missing or invalid starter cash profile for club %', p_club_id;
  end if;$new$;
  v_old_update text := $old$  update public.clubs c
  set
    cash_balance = v_expected_cash,
    season_points = 0,$old$;
  v_new_update text := $new$  update public.clubs c
  set
    season_points = 0,$new$;
  v_reconcile text := $ledger$  -- Only a signed-in owner can reconcile a restarted club. Use the actual
  -- ledger balance, not the cash mirror, and a distinct key for each restart.
  if auth.uid() is distinct from p_user_id then
    raise exception 'You can only reset finances for your own restarted club';
  end if;
  select h.id into v_restart_id
  from public.club_restart_history h
  where h.club_id = p_club_id and h.user_id = p_user_id
  order by h.created_at desc, h.id desc limit 1;
  if v_restart_id is null then
    raise exception 'Missing restart history for club %', p_club_id;
  end if;

  v_account_id := public.finance_get_or_create_club_account(p_club_id, 'CASH', 'main');
  select b.balance into v_ledger_balance
  from finance.account_balances b
  where b.account_id = v_account_id
  for update;
  if v_ledger_balance is null then
    raise exception 'Missing ledger balance for restarted club %', p_club_id;
  end if;

  if v_ledger_balance < v_expected_cash then
    v_tx := public.finance_credit_to_club(
      p_club_id, (v_expected_cash - v_ledger_balance)::bigint, 'opening_balance', 'TREASURY',
      'team_restart_cash:' || v_restart_id::text,
      jsonb_build_object('reason', 'team_restart_cash_reset', 'restart_id', v_restart_id,
                         'previous_balance', v_ledger_balance, 'target_balance', v_expected_cash));
  elsif v_ledger_balance > v_expected_cash then
    v_tx := public.finance_spend_from_club(
      p_club_id, (v_ledger_balance - v_expected_cash)::bigint, 'opening_balance', 'TREASURY',
      'team_restart_cash:' || v_restart_id::text,
      jsonb_build_object('reason', 'team_restart_cash_reset', 'restart_id', v_restart_id,
                         'previous_balance', v_ledger_balance, 'target_balance', v_expected_cash));
  end if;

  -- Ledger triggers maintain the cash mirror and finance summary. Never
  -- bypass the guard or overwrite the ledger-derived summary directly.
  if not exists (
    select 1 from finance.account_balances b
    join public.clubs c on c.id = p_club_id
    where b.account_id = v_account_id
      and b.balance = v_expected_cash and c.cash_balance = v_expected_cash
  ) then
    raise exception 'Restart cash reconciliation did not reach the tier starting balance';
  end if;

$ledger$;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'restart_cleanup_finance_sponsor_visible_state_v1',
    'restart_cleanup_final_visible_sources_v1'
  ] LOOP
    SELECT replace(pg_get_functiondef(('public.' || v_name || '(uuid,uuid)')::regprocedure), chr(13), '')
    INTO v_def;
    IF strpos(v_def,v_old_target)=0 OR strpos(v_def,v_old_update)=0 THEN
      RAISE EXCEPTION 'Unexpected restart cleanup definition: %', v_name;
    END IF;
    v_def := replace(v_def,v_old_target,v_new_target);
    v_def := replace(v_def,v_old_update,v_new_update);
    IF v_name = 'restart_cleanup_final_visible_sources_v1' THEN
      IF strpos(v_def,'  v_summary_updates integer := 0;')=0
         OR strpos(v_def,'  v_summary_updates := v_summary_updates + public._restart_update_summary_numeric_column_if_exists_v1(')=0 THEN
        RAISE EXCEPTION 'Unexpected final restart finance summary definition';
      END IF;
      v_def := replace(v_def,'  v_summary_updates integer := 0;',
        '  v_summary_updates integer := 0;' || chr(10) ||
        '  v_account_id uuid;' || chr(10) || '  v_restart_id uuid;' || chr(10) ||
        '  v_ledger_balance bigint;' || chr(10) || '  v_tx uuid;');
      v_def := regexp_replace(v_def,
        '  v_summary_updates := v_summary_updates \+ public\._restart_(update_summary_numeric_column_if_exists_v1|touch_updated_at_if_exists_v1)\([^\n]*\);\n',
        '', 'g');
      IF strpos(v_def,'v_summary_updates := v_summary_updates +')<>0 THEN
        RAISE EXCEPTION 'Unexpected direct finance summary update remains';
      END IF;
      v_def := replace(v_def,v_new_update,v_reconcile || v_new_update);
      v_def := replace(v_def,'Final restart cleanup removed race preview caches, transfer history rows, and synced finance summary to starter cash.',
        'Final restart cleanup removed race preview caches and transfer history; starter cash reconciled through the finance ledger.');
    END IF;
    EXECUTE v_def;
  END LOOP;
END;
$migration$;

-- The core is an internal helper, not a second client restart endpoint.
REVOKE EXECUTE ON FUNCTION public.restart_my_team_core_v1(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.restart_my_team_core_v1(text) TO service_role;
REVOKE EXECUTE ON FUNCTION public.restart_my_team_v1(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.restart_my_team_v1(text) TO authenticated, service_role;
