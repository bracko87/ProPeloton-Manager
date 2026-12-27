-- Synthetic finalization fixture. Uses actual production ledger debit, balance and
-- participant sync functions; the quote and account initialization are fixture stubs.
CREATE SCHEMA finance;
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('fixture.uid',true),'')::uuid $$;
ALTER TABLE public.clubs ADD COLUMN is_ai boolean DEFAULT false,ADD COLUMN club_type text DEFAULT 'main',ADD COLUMN parent_club_id uuid;
ALTER TABLE public.race_team_entries ADD COLUMN missed_startlist_at timestamptz;
ALTER TABLE public.race_preparations ADD COLUMN participating_club_id uuid, ADD COLUMN status text DEFAULT 'draft', ADD COLUMN startlist_status text DEFAULT 'draft', ADD COLUMN submitted_at timestamptz, ADD COLUMN setup_window_opens_on date, ADD COLUMN rider_submission_deadline_on date, ADD COLUMN default_equipment_setup_id uuid, ADD COLUMN participation_cost_cash bigint, ADD COLUMN travel_cost_cash bigint, ADD COLUMN staff_travel_cost_cash bigint, ADD COLUMN asset_transport_cost_cash bigint, ADD COLUMN supplies_cost_cash bigint, ADD COLUMN operations_cost_cash bigint, ADD COLUMN total_cost_cash bigint, ADD COLUMN finance_transaction_id uuid, ADD COLUMN cost_breakdown_json jsonb DEFAULT '{}', ADD COLUMN team_policies_snapshot_json jsonb DEFAULT '{}', ADD COLUMN validation_snapshot_json jsonb DEFAULT '{}', ADD COLUMN metadata jsonb DEFAULT '{}', ADD COLUMN updated_at timestamptz DEFAULT now(), ADD UNIQUE(race_id,club_id);
CREATE TABLE public.race_preparation_riders(id uuid DEFAULT gen_random_uuid() UNIQUE,race_preparation_id uuid,rider_id uuid,start_number int,race_role text,rider_snapshot_json jsonb DEFAULT '{}',created_at timestamptz DEFAULT now(),PRIMARY KEY(race_preparation_id,rider_id));
CREATE TABLE public.race_preparation_staff(race_preparation_id uuid,staff_id uuid,role_type text,assignment_scope text,staff_snapshot_json jsonb DEFAULT '{}'::jsonb,effect_snapshot_json jsonb DEFAULT '{}'::jsonb,metadata jsonb DEFAULT '{}'::jsonb);
CREATE TABLE public.race_preparation_assets(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),race_preparation_id uuid,asset_key text,asset_slot_key text,asset_id uuid,display_name text,asset_snapshot_json jsonb DEFAULT '{}'::jsonb,effect_snapshot_json jsonb DEFAULT '{}'::jsonb,metadata jsonb DEFAULT '{}'::jsonb,updated_at timestamptz DEFAULT now());
CREATE TABLE public.race_preparation_supplies(race_preparation_id uuid,supply_key text,quantity_reserved int);
CREATE TABLE public.race_stage_plans(race_preparation_id uuid,race_id uuid,stage_id uuid,stage_number int,stage_date date,status text,opens_on_game_date date,locks_on_game_date date,stage_objective text,team_strategy text,risk_level text,stage_profile_snapshot_json jsonb,metadata jsonb DEFAULT '{}',updated_at timestamptz DEFAULT now(),rider_equipment_json jsonb DEFAULT '{}',rider_roles_json jsonb DEFAULT '{}',rider_individual_tactics_json jsonb DEFAULT '{}',rider_supplies_json jsonb DEFAULT '{}',team_tactic_json jsonb DEFAULT '{}',PRIMARY KEY(race_preparation_id,stage_number));
CREATE TABLE public.club_team_buses(id uuid PRIMARY KEY,club_id uuid,status text DEFAULT 'available',condition_percent int DEFAULT 100,current_assignment_type text,current_assignment_id uuid,current_assignment_label text,assignment_locked boolean DEFAULT false,assignment_start_game_date date,assignment_end_game_date date,updated_at timestamptz DEFAULT now());
CREATE TABLE public.club_equipment_vans(LIKE public.club_team_buses INCLUDING ALL);
CREATE TABLE public.club_mobile_workshops(LIKE public.club_team_buses INCLUDING ALL);
CREATE TABLE public.club_medical_vans(LIKE public.club_team_buses INCLUDING ALL);
CREATE TABLE public.club_team_cars(LIKE public.club_team_buses INCLUDING ALL);
CREATE TABLE public.club_race_supplies(club_id uuid,supply_key text,quantity_available int,metadata jsonb DEFAULT '{}',updated_at timestamptz DEFAULT now(),PRIMARY KEY(club_id,supply_key));
CREATE TABLE public.riders(id uuid PRIMARY KEY,first_name text,last_name text,age int,overall int,country_code text);
CREATE TABLE public.club_riders(club_id uuid,rider_id uuid,PRIMARY KEY(club_id,rider_id));
CREATE TABLE public.race_participant_teams(race_id uuid,team_id uuid,status text,team_name_snapshot text,logo_url_snapshot text,country_code_snapshot text,ranking_snapshot int,submitted_at timestamptz,accepted_at timestamptz,PRIMARY KEY(race_id,team_id));
CREATE TABLE public.race_participant_riders(race_id uuid,team_id uuid,rider_id uuid,rider_name_snapshot text,team_name_snapshot text,country_code_snapshot text,age_snapshot int,is_young_rider boolean,start_number int,role_snapshot text,overall_snapshot int,can_view_exact_overall boolean,overall_range_label text,PRIMARY KEY(race_id,team_id,rider_id));
CREATE TABLE finance.accounts(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),club_id uuid,currency text,kind text,system_code text,UNIQUE(club_id,currency,kind));
CREATE TABLE finance.account_balances(account_id uuid PRIMARY KEY REFERENCES finance.accounts(id),balance bigint DEFAULT 0,updated_at timestamptz DEFAULT now());
CREATE TABLE finance.transactions(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),type text,created_by uuid,idempotency_key text,metadata jsonb,created_at timestamptz DEFAULT now(),UNIQUE(created_by,idempotency_key));
CREATE TABLE finance.entries(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),transaction_id uuid REFERENCES finance.transactions(id),account_id uuid REFERENCES finance.accounts(id),amount bigint,memo text);
CREATE FUNCTION public.finance_get_or_create_club_account(p_club_id uuid,p_currency text,p_kind text) RETURNS uuid LANGUAGE plpgsql AS $$ DECLARE v uuid; BEGIN INSERT INTO finance.accounts(club_id,currency,kind) VALUES(p_club_id,p_currency,p_kind) ON CONFLICT(club_id,currency,kind) DO NOTHING; SELECT id INTO v FROM finance.accounts WHERE club_id=p_club_id AND currency=p_currency AND kind=p_kind; RETURN v; END $$;
CREATE FUNCTION finance.can_spend_from_club(uuid,uuid) RETURNS boolean LANGUAGE sql AS $$ SELECT EXISTS(SELECT 1 FROM public.clubs WHERE id=$1 AND owner_user_id=$2) $$;
CREATE FUNCTION public.season_from_game_timestamp(timestamptz) RETURNS int LANGUAGE sql AS $$ SELECT extract(year from $1 AT TIME ZONE 'UTC')::int-1999 $$;
CREATE FUNCTION public.get_current_game_date_date() RETURNS date LANGUAGE sql STABLE AS $$ SELECT (public.get_current_game_timestamp() AT TIME ZONE 'UTC')::date $$;
CREATE OR REPLACE FUNCTION finance._immutable_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
  raise exception 'Ledger tables are immutable';
end;
$function$;

CREATE OR REPLACE FUNCTION finance._apply_entry_to_balance()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
begin
  insert into finance.account_balances(account_id, balance, updated_at)
  values (new.account_id, new.amount, now())
  on conflict (account_id) do update
    set balance = finance.account_balances.balance + excluded.balance,
        updated_at = now();
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION finance._check_tx_balanced()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
declare s bigint;
begin
  select coalesce(sum(amount),0) into s
  from finance.entries
  where transaction_id = new.transaction_id;

  if s <> 0 then
    raise exception 'Transaction % not balanced (sum=%)', new.transaction_id, s;
  end if;

  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION public.can_read_club_v1(p_club_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user_id uuid := auth.uid();
  v_jwt_role text := current_setting('request.jwt.claim.role', true);
  v_allowed boolean := false;
begin
  if p_club_id is null then
    return false;
  end if;

  -- Service role/backend processors may read.
  if v_jwt_role = 'service_role' then
    return true;
  end if;

  if v_user_id is null then
    return false;
  end if;

  -- Main rule: club owner can read.
  select exists (
    select 1
    from public.clubs c
    where c.id = p_club_id
      and c.owner_user_id = v_user_id
  )
  into v_allowed;

  if coalesce(v_allowed, false) then
    return true;
  end if;

  -- Optional future/team membership support, only if table exists.
  if to_regclass('public.club_members') is not null then
    execute
      'select exists (
         select 1
         from public.club_members cm
         where cm.club_id = $1
           and cm.user_id = $2
       )'
    into v_allowed
    using p_club_id, v_user_id;

    if coalesce(v_allowed, false) then
      return true;
    end if;
  end if;

  return false;
end;
$function$;

CREATE OR REPLACE FUNCTION public.sync_submitted_race_preparation_to_participants_v1(p_race_preparation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prep record;

  v_inserted_riders integer := 0;
  v_removed_riders integer := 0;
  v_removed_teams integer := 0;
begin
  /*
   * Owner club:
   *   Main club controlling staff, assets, supplies, finance and user ownership.
   *
   * Participating club:
   *   First Squad or Developing Team used as the sporting race identity.
   */
  select
    rp.id,
    rp.race_id,

    rp.club_id
      as owner_club_id,

    coalesce(
      rp.participating_club_id,
      rp.club_id
    ) as participating_club_id,

    rp.status,
    rp.startlist_status,

    owner_club.name
      as owner_club_name,

    participating_club.name
      as participating_club_name,

    participating_club.club_type
      as participating_club_type,

    participating_club.parent_club_id
      as participating_parent_club_id,

    to_jsonb(owner_club)
      as owner_club_json,

    to_jsonb(participating_club)
      as participating_club_json

  into v_prep

  from public.race_preparations rp

  join public.clubs owner_club
    on owner_club.id =
      rp.club_id

  join public.clubs participating_club
    on participating_club.id =
      coalesce(
        rp.participating_club_id,
        rp.club_id
      )

  where rp.id =
    p_race_preparation_id;


  if v_prep.id is null then
    raise exception
      'Race preparation not found: %',
      p_race_preparation_id;
  end if;


  if coalesce(
       v_prep.status,
       ''
     ) not in (
       'submitted',
       'locked',
       'sent_to_engine'
     )

     and coalesce(
       v_prep.startlist_status,
       ''
     ) not in (
       'submitted',
       'locked',
       'sent_to_engine'
     )
  then
    raise exception
      'Race preparation is not submitted/locked: %',
      p_race_preparation_id;
  end if;


  /*
   * The participating squad must be either:
   *
   * 1. the main club itself, or
   * 2. a Developing Team belonging to the main club.
   */
  if v_prep.participating_club_id <>
       v_prep.owner_club_id

     and not (
       v_prep.participating_club_type =
         'developing'

       and v_prep.participating_parent_club_id =
         v_prep.owner_club_id
     )
  then
    raise exception
      'Participating club % does not belong to owner club %.',
      v_prep.participating_club_id,
      v_prep.owner_club_id;
  end if;


  /*
   * Every selected rider must still belong to the selected
   * participating squad.
   */
  if exists (
    select 1

    from public.race_preparation_riders
      preparation_rider

    where preparation_rider.race_preparation_id =
        v_prep.id

      and not exists (
        select 1

        from public.club_riders club_rider

        where club_rider.club_id =
            v_prep.participating_club_id

          and club_rider.rider_id =
            preparation_rider.rider_id
      )
  )
  then
    raise exception
      'One or more selected riders do not belong to participating squad %.',
      v_prep.participating_club_name;
  end if;


  /*
   * Keep the accepted race entry linked to the owner/main club,
   * but store the actual competing squad separately.
   */
  update public.race_team_entries
  set
    participating_club_id =
      v_prep.participating_club_id,

    updated_at = now()

  where race_id =
      v_prep.race_id

    and club_id =
      v_prep.owner_club_id;


  /*
   * Remove any earlier participant snapshot belonging to this
   * main-club organization.
   *
   * This prevents duplicate First Squad and Developing Team cards
   * when the user changes squad before final submission.
   */
  delete from public.race_participant_riders
  where race_id =
      v_prep.race_id

    and team_id in (
      select organization_club.id

      from public.clubs organization_club

      where organization_club.id =
          v_prep.owner_club_id

         or organization_club.parent_club_id =
          v_prep.owner_club_id
    );

  get diagnostics
    v_removed_riders = row_count;


  delete from public.race_participant_teams
  where race_id =
      v_prep.race_id

    and team_id in (
      select organization_club.id

      from public.clubs organization_club

      where organization_club.id =
          v_prep.owner_club_id

         or organization_club.parent_club_id =
          v_prep.owner_club_id
    );

  get diagnostics
    v_removed_teams = row_count;


  /*
   * Create the public race-team snapshot using the selected
   * sporting squad.
   */
  insert into public.race_participant_teams (
    race_id,
    team_id,
    status,
    team_name_snapshot,
    logo_url_snapshot,
    country_code_snapshot,
    ranking_snapshot,
    submitted_at,
    accepted_at
  )
  values (
    v_prep.race_id,

    v_prep.participating_club_id,

    'accepted',

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'name',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'team_name',
        ''
      ),

      'Team'
    ),

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'logo_path',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'logo_url',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'crest_url',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'badge_url',
        ''
      )
    ),

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'country_code',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'country_iso2',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'nation_code',
        ''
      )
    ),

    case
      when coalesce(
        nullif(
          v_prep.participating_club_json
            ->> 'world_ranking',
          ''
        ),

        nullif(
          v_prep.participating_club_json
            ->> 'ranking',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          v_prep.participating_club_json
            ->> 'world_ranking',
          ''
        ),

        nullif(
          v_prep.participating_club_json
            ->> 'ranking',
          ''
        )
      )::integer

      else null
    end,

    now(),
    now()
  );


  /*
   * Participant riders inherit the selected squad as team_id.
   *
   * This team_id will later flow into:
   *   - stage results
   *   - classifications
   *   - team ranking points
   *   - replay team identity
   */
  insert into public.race_participant_riders (
    race_id,
    team_id,
    rider_id,
    rider_name_snapshot,
    team_name_snapshot,
    country_code_snapshot,
    age_snapshot,
    is_young_rider,
    start_number,
    role_snapshot,
    overall_snapshot,
    can_view_exact_overall,
    overall_range_label
  )
  select
    v_prep.race_id,

    v_prep.participating_club_id,

    preparation_rider.rider_id,

    coalesce(
      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'full_name',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'rider_name',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'name',
        ''
      ),

      nullif(
        trim(
          concat_ws(
            ' ',

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'first_name',
              ''
            ),

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'last_name',
              ''
            )
          )
        ),
        ''
      ),

      nullif(
        trim(
          concat_ws(
            ' ',

            nullif(
              to_jsonb(rider)
                ->> 'first_name',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'last_name',
              ''
            )
          )
        ),
        ''
      ),

      'Unknown rider'
    ) as rider_name_snapshot,

    coalesce(
      nullif(
        v_prep.participating_club_json
          ->> 'name',
        ''
      ),

      nullif(
        v_prep.participating_club_json
          ->> 'team_name',
        ''
      ),

      'Team'
    ) as team_name_snapshot,

    coalesce(
      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'country_code',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'nationality_code',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'country_iso2',
        ''
      ),

      nullif(
        to_jsonb(rider)
          ->> 'country_code',
        ''
      ),

      nullif(
        to_jsonb(rider)
          ->> 'nationality_code',
        ''
      ),

      nullif(
        to_jsonb(rider)
          ->> 'country_iso2',
        ''
      )
    ) as country_code_snapshot,

    case
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      )::integer

      else null
    end as age_snapshot,

    case
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'age',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'age',
          ''
        )
      )::integer <= 21

      else false
    end as is_young_rider,

    coalesce(
      preparation_rider.start_number,

      row_number() over (
        order by
          preparation_rider.created_at,
          preparation_rider.rider_id
      )
    )::integer as start_number,

    coalesce(
      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'assigned_role',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'role_label',
        ''
      ),

      nullif(
        preparation_rider.rider_snapshot_json
          ->> 'specialty',
        ''
      ),

      nullif(
        preparation_rider.race_role,
        ''
      ),

      'Rider'
    ) as role_snapshot,

    case
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall',
          ''
        ),

        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall_rating',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall_rating',
          ''
        )
      ) ~ '^\d+$'
      then coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall',
          ''
        ),

        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall_rating',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall_rating',
          ''
        )
      )::integer

      else null
    end as overall_snapshot,

    false as can_view_exact_overall,

    case
      when coalesce(
        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall',
          ''
        ),

        nullif(
          preparation_rider.rider_snapshot_json
            ->> 'overall_rating',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall',
          ''
        ),

        nullif(
          to_jsonb(rider)
            ->> 'overall_rating',
          ''
        )
      ) ~ '^\d+$'
      then
        case
          when coalesce(
            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall',
              ''
            ),

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall_rating',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall_rating',
              ''
            )
          )::integer >= 80
          then 'OVR 80+'

          when coalesce(
            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall',
              ''
            ),

            nullif(
              preparation_rider.rider_snapshot_json
                ->> 'overall_rating',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall',
              ''
            ),

            nullif(
              to_jsonb(rider)
                ->> 'overall_rating',
              ''
            )
          )::integer >= 60
          then 'OVR 60-80'

          else 'OVR 40-60'
        end

      else null
    end as overall_range_label

  from public.race_preparation_riders
    preparation_rider

  left join public.riders rider
    on rider.id =
      preparation_rider.rider_id

  where preparation_rider.race_preparation_id =
    v_prep.id

  order by
    preparation_rider.start_number nulls last,
    preparation_rider.created_at,
    preparation_rider.rider_id;


  get diagnostics
    v_inserted_riders = row_count;


  return jsonb_build_object(
    'success',
      true,

    'race_preparation_id',
      v_prep.id,

    'race_id',
      v_prep.race_id,

    'owner_club_id',
      v_prep.owner_club_id,

    'owner_club_name',
      v_prep.owner_club_name,

    'participating_club_id',
      v_prep.participating_club_id,

    'participating_club_name',
      v_prep.participating_club_name,

    'participant_team_synced',
      true,

    'removed_old_participant_team_rows',
      v_removed_teams,

    'removed_old_participant_rider_rows',
      v_removed_riders,

    'participant_riders_inserted',
      v_inserted_riders
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.finance_spend_from_club(p_club_id uuid, p_amount bigint, p_type text DEFAULT 'expense'::text, p_sink_code text DEFAULT 'SINK'::text, p_idempotency_key text DEFAULT NULL::text, p_metadata jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_is_ai boolean := false;
  v_club_acct uuid;
  v_existing uuid;
begin
  select coalesce(c.is_ai,false)
    into v_is_ai
  from public.clubs c
  where c.id=p_club_id;

  if not v_is_ai then
    return public.finance_spend_from_club_non_ai_core_v1(
      p_club_id,p_amount,p_type,p_sink_code,p_idempotency_key,p_metadata
    );
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be > 0';
  end if;

  if p_idempotency_key is not null then
    select t.id
      into v_existing
    from finance.transactions t
    where t.idempotency_key=p_idempotency_key
    order by t.created_at desc
    limit 1;

    if v_existing is not null then
      return public.finance_spend_from_club_non_ai_core_v1(
        p_club_id,p_amount,p_type,p_sink_code,p_idempotency_key,p_metadata
      );
    end if;
  end if;

  perform public.finance_get_or_create_club_account(p_club_id,'CASH','main');

  select a.id
    into v_club_acct
  from finance.accounts a
  where a.club_id=p_club_id
    and a.currency='CASH'
    and a.kind='main'
  limit 1;

  insert into finance.account_balances(account_id,balance)
  values (v_club_acct,0)
  on conflict (account_id) do nothing;

  update finance.account_balances
  set balance=greatest(balance,p_amount)
  where account_id=v_club_acct;

  return public.finance_spend_from_club_non_ai_core_v1(
    p_club_id,p_amount,p_type,p_sink_code,p_idempotency_key,p_metadata
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.finance_spend_from_club_non_ai_core_v1(p_club_id uuid, p_amount bigint, p_type text DEFAULT 'expense'::text, p_sink_code text DEFAULT 'SINK'::text, p_idempotency_key text DEFAULT NULL::text, p_metadata jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$declare
  v_uid uuid;
  v_role text;
  v_internal boolean := coalesce(current_setting('finance.internal', true), '') = '1';
  v_club_acct uuid;
  v_sink uuid;
  v_tx uuid;
  v_balance bigint;
  v_game_ts timestamptz;
  v_game_metadata jsonb;
  v_metadata jsonb;
begin
  v_uid := auth.uid();
  v_role := current_setting('request.jwt.claim.role', true);

  if v_internal and v_uid is null then
    select c.owner_user_id
    into v_uid
    from public.clubs c
    where c.id = p_club_id
    limit 1;
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Amount must be > 0';
  end if;

  if v_uid is not null and coalesce(v_role, '') <> 'service_role' and not v_internal then
    if not finance.can_spend_from_club(p_club_id, v_uid) then
      raise exception 'Not allowed to spend from this club';
    end if;
  end if;

  v_game_ts := public.get_current_game_timestamp();

  v_game_metadata := jsonb_build_object(
    'game_date',
    jsonb_build_object(
      'season', public.season_from_game_timestamp(v_game_ts),
      'month', extract(month from v_game_ts at time zone 'UTC')::int,
      'day', extract(day from v_game_ts at time zone 'UTC')::int,
      'hour', extract(hour from v_game_ts at time zone 'UTC')::int,
      'minute', extract(minute from v_game_ts at time zone 'UTC')::int
    )
  );

  v_metadata := coalesce(p_metadata, '{}'::jsonb) || v_game_metadata;

  perform public.finance_get_or_create_club_account(p_club_id, 'CASH', 'main');

  select a.id
  into v_club_acct
  from finance.accounts a
  where a.club_id = p_club_id
    and a.currency = 'CASH'
    and a.kind = 'main';

  select a.id
  into v_sink
  from finance.accounts a
  where a.system_code = p_sink_code
    and a.currency = 'CASH'
    and a.kind = 'main';

  if v_sink is null then
    raise exception 'Unknown sink_code: %', p_sink_code;
  end if;

  if p_idempotency_key is not null then
    insert into finance.transactions(type, created_by, idempotency_key, metadata)
    values (p_type, v_uid, p_idempotency_key, v_metadata)
    on conflict (created_by, idempotency_key) do nothing
    returning id into v_tx;

    if v_tx is null then
      select t.id
      into v_tx
      from finance.transactions t
      where t.created_by is not distinct from v_uid
        and t.idempotency_key = p_idempotency_key
      order by t.created_at desc
      limit 1;

      if v_tx is not null then
        return v_tx;
      end if;

      select t.id
      into v_tx
      from finance.transactions t
      where t.idempotency_key = p_idempotency_key
      order by t.created_at desc
      limit 1;

      if v_tx is not null then
        return v_tx;
      end if;
    end if;
  else
    insert into finance.transactions(type, created_by, metadata)
    values (p_type, v_uid, v_metadata)
    returning id into v_tx;
  end if;

  insert into finance.account_balances(account_id, balance)
  values (v_club_acct, 0)
  on conflict (account_id) do nothing;

  select b.balance
  into v_balance
  from finance.account_balances b
  where b.account_id = v_club_acct
  for update;

  if v_balance < p_amount then
    raise exception 'Insufficient funds: have %, need %', v_balance, p_amount;
  end if;

  insert into finance.entries(transaction_id, account_id, amount, memo)
  values
    (v_tx, v_club_acct, -p_amount, 'expense debit'),
    (v_tx, v_sink,       p_amount, 'expense credit');

  return v_tx;
end;$function$;

CREATE TRIGGER fixture_apply_balance AFTER INSERT ON finance.entries FOR EACH ROW EXECUTE FUNCTION finance._apply_entry_to_balance();
CREATE TRIGGER fixture_immutable BEFORE DELETE OR UPDATE ON finance.entries FOR EACH ROW EXECUTE FUNCTION finance._immutable_guard();
CREATE CONSTRAINT TRIGGER fixture_balanced AFTER INSERT ON finance.entries DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION finance._check_tx_balanced();
INSERT INTO finance.accounts(system_code,currency,kind) VALUES('SINK','CASH','main');
-- Fixed synthetic price; tests actual submit orchestration, not the full game quote calculation.
CREATE FUNCTION public.quote_race_preparation_with_bonus_v1(p_race_id uuid,p_club_id uuid,p_rider_ids uuid[],p_staff_ids uuid[],p_assets jsonb,p_supplies jsonb,p_default uuid) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('is_valid',cardinality(p_rider_ids)>=2 AND NOT private.registration_v2_quote_closed(public.get_current_game_timestamp() AT TIME ZONE 'UTC',(SELECT rider_submission_deadline_game_at FROM public.race_entry_rules WHERE race_id=p_race_id),private.registration_v2_stage1_at(p_race_id),coalesce(current_setting('request.jwt.claim.role',true),'')='service_role' AND auth.uid() IS NULL),'cost_breakdown',jsonb_build_object('total_cost_cash',1250,'participation_cost_cash',1000,'rider_travel_cost_cash',250),'errors','[]'::jsonb)
$$;
