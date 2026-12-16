-- Synthetic reproduction of the existing permissive browser write grants.
-- Guest lifecycle is represented by explicit fixture flags, not actual accounts.
ALTER TABLE public.race_team_entries ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE ON public.race_team_entries TO anon,authenticated,service_role;
CREATE POLICY fixture_public_read ON public.race_team_entries FOR SELECT TO anon,authenticated USING(true);
CREATE POLICY fixture_old_insert ON public.race_team_entries FOR INSERT TO authenticated WITH CHECK(true);
CREATE POLICY fixture_old_update ON public.race_team_entries FOR UPDATE TO authenticated USING(true) WITH CHECK(true);
CREATE POLICY fixture_old_delete ON public.race_team_entries FOR DELETE TO authenticated USING(true);
ALTER ROLE service_role BYPASSRLS;
CREATE OR REPLACE FUNCTION public.get_my_primary_club_id() RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER AS $$ SELECT id FROM public.clubs WHERE owner_user_id=auth.uid() AND club_type='main' LIMIT 1 $$;
CREATE OR REPLACE FUNCTION public.saturn_test_account_requires_guard_v1() RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT coalesce(current_setting('fixture.trial',true),'')='yes' $$;
CREATE OR REPLACE FUNCTION public.saturn_test_account_can_mutate_v1(uuid) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT coalesce(current_setting('fixture.trial_active',true),'')='yes' AND EXISTS(SELECT 1 FROM public.clubs WHERE id=$1 AND owner_user_id=auth.uid()) $$;
-- Original cancellation function captured read-only. Exact production fingerprint
-- checked by the candidate before replacing it.
CREATE OR REPLACE FUNCTION public.cancel_race_application_v1(p_race_id uuid, p_club_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user_id uuid;
  v_club_id uuid;
  v_race record;
  v_existing record;
  v_deleted_riders integer := 0;
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'auth_required'
    );
  end if;

  v_club_id := p_club_id;

  if v_club_id is null then
    select public.get_my_primary_club_id()
    into v_club_id;
  end if;

  if v_club_id is null then
    return jsonb_build_object(
      'success', false,
      'error', 'club_not_found'
    );
  end if;

  -- A temporary test manager may withdraw only an application for the
  -- precise club attached to its own ACTIVE 14-day lifecycle. This rejects
  -- expired test users and cross-club references. Permanent-user behavior
  -- remains untouched for compatibility with existing game workflows.
  if public.saturn_test_account_requires_guard_v1()
     and not public.saturn_test_account_can_mutate_v1(v_club_id) then
    return jsonb_build_object(
      'success',false,'error','test_account_ineligible_or_expired'
    );
  end if;

  select *
  into v_race
  from public.races
  where id = p_race_id;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'race_not_found'
    );
  end if;

  if coalesce(v_race.status::text, 'scheduled') in ('active', 'completed', 'archived', 'cancelled') then
    return jsonb_build_object(
      'success', false,
      'error', 'race_locked',
      'race_status', v_race.status
    );
  end if;

  perform pg_advisory_xact_lock(
    hashtext(p_race_id::text),
    hashtext(v_club_id::text)
  );

  select *
  into v_existing
  from public.race_team_entries
  where race_id = p_race_id
    and club_id = v_club_id
  order by created_at desc nulls last, id desc
  limit 1
  for update;

  if not found then
    return jsonb_build_object(
      'success', true,
      'already_cancelled', true,
      'race_id', p_race_id,
      'club_id', v_club_id,
      'entry_status', null,
      'message', 'No application found.'
    );
  end if;

  if v_existing.status not in ('applied', 'accepted') then
    return jsonb_build_object(
      'success', true,
      'already_cancelled', true,
      'race_id', p_race_id,
      'club_id', v_club_id,
      'entry_id', v_existing.id,
      'entry_status', v_existing.status,
      'message', 'Application is already not active.'
    );
  end if;

  update public.race_team_entries
  set
    status = 'withdrawn',
    decision_reason = 'Application cancelled by user',
    withdrawn_at = now(),
    updated_at = now()
  where id = v_existing.id;

  if to_regclass('public.race_participant_riders') is not null then
    delete from public.race_participant_riders
    where race_id = p_race_id
      and team_id = v_club_id;

    get diagnostics v_deleted_riders = row_count;
  end if;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'club_id', v_club_id,
    'entry_id', v_existing.id,
    'entry_status', 'withdrawn',
    'deleted_riders', v_deleted_riders,
    'message', 'Application cancelled.'
  );
end;
$function$;
GRANT EXECUTE ON FUNCTION public.cancel_race_application_v1(uuid,uuid) TO anon,authenticated,service_role;
INSERT INTO public.races(id,name,category,start_date,end_date,planned_start_hour_number,planned_start_minute)
VALUES(md5('access-v2')::uuid,'Fixture access v2','1.1','2000-05-20','2000-05-20',14,30),
(md5('access-legacy')::uuid,'Fixture access legacy','1.1','2000-05-20','2000-05-20',14,30);
INSERT INTO public.race_entry_rules(race_id,applications_open_game_date,applications_close_game_date,applications_status)
SELECT id,'2000-04-20','2000-05-13','open' FROM public.races WHERE id IN (md5('access-v2')::uuid,md5('access-legacy')::uuid);
UPDATE private.fixture_clock SET now_game='2000-04-25 12:00+00';
SELECT private.assert_fixture((private.registration_v2_enable_race(md5('access-v2')::uuid)->>'enabled')::boolean,'access fixture race opts in');
INSERT INTO public.clubs(id,owner_user_id,name,club_type,is_active,is_ai)
SELECT md5('access-club'||n)::uuid,md5('access-user'||n)::uuid,'Access fixture '||n,'main',true,false FROM generate_series(1,6) n;
INSERT INTO public.race_team_entries(race_id,club_id,participating_club_id,status)
SELECT md5('access-v2')::uuid,id,id,CASE WHEN name IN ('Access fixture 1','Access fixture 2','Access fixture 6') THEN 'under_review' ELSE 'accepted' END FROM public.clubs WHERE name LIKE 'Access fixture %';
INSERT INTO public.race_team_entries(race_id,club_id,participating_club_id,status) VALUES(md5('access-legacy')::uuid,md5('access-club1')::uuid,md5('access-club1')::uuid,'applied');
SELECT private.assert_fixture(has_table_privilege('authenticated','public.race_team_entries','UPDATE'),'baseline fixture reproduces permissive direct write grant');
