import { CurrentClubName } from '@/components/shared/CurrentClubName'
import { createRaceReplayLoader, readRaceReplayStatus } from './raceReplayPages'
'use client'

/*
 * TEAM LOGO CONSISTENCY FIX:
 * - public.clubs.logo_path is authoritative for current team branding.
 * - logo_path is resolved before all legacy/default logo URL fields.
 * - Bare logo_path values are resolved through the club-logos bucket.
 * - Race-team-entry ids are resolved to real club ids before loading branding.
 * - Current club logos override race-entry logo snapshots/default logos.
 * - Historical/default snapshots remain fallback only when no current logo exists.
 */

// Phase 9 remains engine-owned: this page consumes the completed deterministic
// result, exposes its verification report, and never recalculates modifiers.
import { previewRegistrationSchedule } from '../../lib/raceRegistrationPolicyV2.mjs'
import { readRegistrationTimelineV2 } from './race-preparation/RaceRegistrationTimelineV2'
import { parseRegistrationGameTime, registrationLabels, formatRegistrationGameTime } from '../../lib/raceRegistrationPresentationV2'
import React, { useEffect, useId, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { useTranslation } from 'react-i18next'
import {
  Link,
  useLocation,
  useNavigate,
  useParams,
  useSearchParams,
} from 'react-router'
import { supabase } from '../../lib/supabase'
import StagePerformanceReportButton, { StagePerformanceReportEntry } from '../../components/StagePerformanceReportButton'
import { resolveClubLogoDisplayUrl } from '../../lib/clubLogoDisplay'
import { getRiderImageUrl } from '../../features/squad/utils/rider-ui'
import { getClubDisplayName, useClubDisplayIdentities } from '../../lib/clubDisplayIdentity'
import { isClubApplicationRestrictedRace } from '../../lib/raceClubApplicationPolicy'
import { WorldChampionshipExpectedField } from './WorldChampionshipExpectedField'
import { WorldChampionshipPastWinners } from './WorldChampionshipPastWinners'
import i18n from '@/i18n'
import {
  PPM_UNIVERSAL_RACE_ENGINE_KEY,
  PPM_UNIVERSAL_RACE_ENGINE_VERSION,
  ROAD_COMMAND_INPUTS,
  ROAD_TEAM_TACTICS,
  RIDER_STAGE_ROLES,
  type AvailabilityStatus,
  type FinishType,
  type RoadCommandInput,
  type RiderStageRole,
  type StageFormat,
  type TerrainType,
  type UniversalPreparationInput,
  type UniversalRaceEngineInput,
  type UniversalRaceEngineResult,
  type UniversalReplayCheckpoint,
} from '../../universal-race-engine/runRaceEngine'
import TutorialOverlay from '../../components/tutorial/TutorialOverlay'
import TutorialTargetFrame from '../../components/tutorial/TutorialTargetFrame'
import { tourName, tourSteps } from '../../lib/indonesiaTour.mjs'
import { raceDetailTutorialSteps } from '../../lib/tutorials'
import {
  getTutorialProgress,
  saveTutorialProgress,
} from '../../lib/tutorialProgress'
import {
  createDeterministicStageResults,
} from '../../race-simulator-v2/core/deterministicStageResults'
import {
  buildStagePlanRoadStageDefinition,
  type StagePlanSimulationPlanSource,
  type StagePlanSimulationRiderSource,
} from '../../race-simulator-v2/core/buildStagePlanRoadStageDefinition'
import type {
  B1RoadStageSimulationDefinition,
} from '../../race-simulator-v2/core/runB1RoadStageSimulation'
import type {
  BreakawayOutcome,
} from '../../race-simulator-v2/core/breakawayOutcomeCheckpointSequence'
import {
  createCanonicalRoadStageProfile,
} from '../../race-simulator-v2/core/canonicalRoadStageProfile'
import {
  calculateTerrainMovement,
  calculateTerrainSpeedMultiplier,
} from '../../race-simulator-v2/core/terrainMovement'
import {
  calculateRiderEnergyStep,
} from '../../race-simulator-v2/core/riderEnergy'
import {
  createRoadStageProfile,
  getTerrainPhaseAtKm,
} from '../../race-simulator-v2/core/roadStageProfile'
import type {
  Checkpoint,
} from '../../race-simulator-v2/types/checkpoint'
import type {
  CanonicalRoadStageProfileKey,
  CanonicalRoadStageProfileSnapshot,
  CanonicalRoadStageReference,
} from '../../race-simulator-v2/types/canonicalRoadStageProfile'
import type {
  RoadStageFinishType,
  RoadStageProfile,
  RoadStageType,
} from '../../race-simulator-v2/types/stageProfile'
import {
  flatStageFixture,
} from '../../race-simulator-v2/fixtures/flatStage1'
import {
  RIO_TOUR_RACE_ID,
} from '../../race-simulator-v2/fixtures/rioCanonicalRoadStages'


declare const __PPM_PUBLIC_PRODUCTION__: boolean

type JsonValue = string | number | boolean | null | JsonObject | JsonValue[]
type JsonObject = { [key: string]: JsonValue }

type ClassificationView = 'general' | 'points' | 'mountain' | 'young' | 'team'
type StageResultView = 'stage_general' | 'stage_sprint' | 'stage_mountain'
type StagePointAggregateView = 'sprint' | 'mountain'
type RaceInfoTab = 'participants' | 'results'

type Race = {
  id: string
  name: string
  short_name?: string | null
  start_date: string | null
  end_date: string | null
  country_code?: string | null
  host_city?: string | null
  category: string
  race_type: 'one_day' | 'stage_race' | string
  is_stage_race: boolean
  stage_count: number
  status: string
  start_time_region_code?: string | null
  planned_start_hour_number?: number | string | null
  planned_start_minute?: number | string | null
  planned_start_time_label?: string | null
  profile_image_url?: string | null
  logo_url?: string | null
  description?: string | null
  metadata?: JsonObject | null
  applications_status?: string | null
  applications_open_game_date?: string | null
  applications_open_display?: string | null
  applications_open_season_number?: number | null
  applications_open_month_number?: number | null
  applications_open_day_number?: number | null
  applications_close_game_date?: string | null
  applications_close_display?: string | null
  applications_close_season_number?: number | null
  applications_close_month_number?: number | null
  applications_close_day_number?: number | null
  min_teams?: number | null
  target_teams?: number | null
  max_teams?: number | null
  min_riders_per_team?: number | null
  max_riders_per_team?: number | null
  prize_fund_cash?: number | null
  accepted_teams?: number | null
  existing_application_status?: string | null
  team_list_announcement_game_date?: string | null
  team_list_announcement_display?: string | null
  team_list_announcement_season_number?: number | null
  team_list_announcement_month_number?: number | null
  team_list_announcement_day_number?: number | null
  rider_submission_deadline_game_at?: string | null
  rider_submission_deadline_game_date?: string | null
  rider_submission_deadline_display?: string | null
  rider_submission_deadline_season_number?: number | null
  rider_submission_deadline_month_number?: number | null
  rider_submission_deadline_day_number?: number | null
}

type RaceStagePoint = {
  id: string
  stage_id: string
  point_type: 'START' | 'INTERMEDIATE_SPRINT' | 'KOM' | 'BONUS_SPRINT' | 'FINISH' | string
  km_from_start: number | string
  name?: string | null
  kom_category?: 'HC' | '1' | '2' | '3' | '4' | string | null
  points_scheme?: JsonValue[] | null
  time_bonus_seconds?: JsonValue[] | null
  is_finish_point: boolean
  sort_order: number
  metadata?: JsonObject | null
}

type RaceStageSprint = {
  number?: number | string | null
  km?: number | string | null
  points?: number | string | null
}

type RaceStageMountainClimb = {
  number?: number | string | null
  name?: string | null
  category?: string | null
  km?: number | string | null
  length_km?: number | string | null
  avg_gradient?: number | string | null
}

type RaceTerrainSplit = {
  flat?: number | string | null
  hilly?: number | string | null
  mountain?: number | string | null
  cobbled?: number | string | null
}

const DEFAULT_TERRAIN_SPLIT: Required<RaceTerrainSplit> = {
  flat: 0,
  hilly: 0,
  mountain: 0,
  cobbled: 0,
}

type RaceStage = {
  id: string
  race_id: string
  stage_number: number
  stage_date?: string | null
  name?: string | null
  route_label?: string | null
  notes?: string | null
  profile_type?: string | null
  stage_format?: string | null
  intermediate_sprints_json?: RaceStageSprint[] | null
  mountain_climbs_json?: RaceStageMountainClimb[] | null
  weather_summary?: string | null
  weather_cancelled?: boolean | null
  weather_cancellation_reason?: string | null
  weather_cancelled_at?: string | null
  start_city: string
  finish_city: string
  host_city?: string | null
  host_country_code?: string | null
  start_time_region_code?: string | null
  planned_start_hour_number?: number | string | null
  planned_start_minute?: number | string | null
  planned_start_time_label?: string | null
  distance_km: number | string
  terrain_type:
    | 'flat'
    | 'hilly'
    | 'mountain'
    | 'individual_time_trial'
    | 'team_time_trial'
    | 'prologue'
    | 'cobbled'
    | string
  finish_type: string
  is_summit_finish: boolean
  flat_pct: number | string
  hilly_pct: number | string
  mountain_pct: number | string
  cobbled_pct: number | string
  elevation_gain_m?: number | null
  profile_image_url?: string | null
  weather_snapshot?: JsonObject | null
  weather_v2_reference?: JsonObject | null
  rules_snapshot?: JsonObject | null
  metadata?: JsonObject | null
  points?: RaceStagePoint[]
}

type RaceStageStartTimeRow = {
  id: string
  start_time_region_code?: string | null
  planned_start_hour_number?: number | string | null
  planned_start_minute?: number | string | null
  planned_start_time_label?: string | null
  weather_summary?: string | null
  weather_snapshot?: JsonObject | null
  weather_cancelled?: boolean | null
  weather_cancellation_reason?: string | null
  weather_cancelled_at?: string | null
}

type RaceDetailResponse = {
  race: Race | null
  entry?: RaceRewardsEntryOverview | null
  stages: RaceStage[]
  terrain_split?: RaceTerrainSplit | null
  applications_status?: string | null
  accepted_teams?: number | null
  existing_application_status?: string | null
}

type RaceEntryRulesRow = Pick<
  RaceRewardsEntryOverview,
  | 'metadata'
  | 'applications_status'
  | 'applications_open_season_number'
  | 'applications_open_month_number'
  | 'applications_open_day_number'
  | 'applications_close_season_number'
  | 'applications_close_month_number'
  | 'applications_close_day_number'
  | 'team_list_announcement_season_number'
  | 'team_list_announcement_month_number'
  | 'team_list_announcement_day_number'
  | 'rider_submission_deadline_game_at'
  | 'rider_submission_deadline_season_number'
  | 'rider_submission_deadline_month_number'
  | 'rider_submission_deadline_day_number'
  | 'min_riders_per_team'
  | 'max_riders_per_team'
  | 'min_teams'
  | 'target_teams'
  | 'max_teams'
  | 'prize_fund_cash'
>

type RaceParticipantRider = {
  id: string
  race_id: string
  team_id: string
  rider_id: string
  rider_name_snapshot: string | null
  rider_full_name?: string | null
  first_name?: string | null
  last_name?: string | null
  display_name?: string | null
  team_name_snapshot: string | null
  country_code_snapshot: string | null
  country_code?: string | null
  age_snapshot: number | null
  is_young_rider: boolean | null
  start_number: number | null
  display_start_number?: number | null
  role_snapshot?: string | null
  overall_snapshot?: number | null
  can_view_exact_overall?: boolean | null
  overall_range_label?: string | null
}

type RacePreparationSimulationRow = {
  id: string
  club_id: string | null
  participating_club_id: string | null
  status: string | null
  startlist_status: string | null
}

type RaceStagePlanSimulationRow = {
  id: string
  race_preparation_id: string
  race_id: string
  stage_id: string | null
  stage_number: number | null
  status: string | null
  team_tactic_json: JsonObject | null
  rider_roles_json: JsonObject | null
  rider_individual_tactics_json: JsonObject | null
}

type RoadStageReplayInputMode =
  | 'real_stage_orders'
  | 'controlled_catch'
  | 'controlled_survival'

type RaceParticipantTeam = {
  id: string
  race_id: string
  team_id: string
  club_id?: string | null
  owner_club_id?: string | null
  participating_club_id?: string | null
  parent_club_id?: string | null
  club_type?: string | null
  race_team_entry_id?: string | null
  status: string
  club_name: string | null
  country_code: string | null
  club_tier: string | null
  world_tier: string | null
  assigned_riders_count: number | null
  team_name_snapshot: string | null
  logo_url_snapshot: string | null
  jersey_url_snapshot?: string | null
  primary_color?: string | null
  secondary_color?: string | null
  country_code_snapshot: string | null
  ranking_snapshot: number | null
  competition_display?: string | null
  competition_rank?: number | null
  competition_points?: number | null
  division_key?: string | null
  riders: RaceParticipantRider[]
}

type RaceFavoriteRow = {
  favorite_rank: number | null
  rider_id: string | null
  rider_name: string | null
  team_id: string | null
  team_name: string | null
  country_code: string | null
  start_number: number | null
  role_snapshot: string | null
  favorite_score: number | string | null
  skill_score: number | string | null
  season_points: number | string | null
  reason: string | null
}

type RaceStageResultRow = {
  rank: number | null
  rider_id: string | null
  team_id: string | null
  rider_name_snapshot: string | null
  team_name_snapshot: string | null
  elapsed_seconds: number | null
  gap_seconds: number | null
  bonus_seconds: number | null
  penalty_seconds: number | null
  finish_points: number | null
  sprint_points: number | null
  mountain_points: number | null
  status: string | null
  full_name?: string | null
  rider_full_name?: string | null
  display_name?: string | null
  rider_name?: string | null
  rider_country_code?: string | null
  nationality_code?: string | null
  country_code?: string | null
}

type RacePointResultRow = {
  point_id: string | null
  point_type: string | null
  point_name: string | null
  km_from_start: number | string | null
  kom_category: string | null
  sort_order: number | null
  rank: number | null
  rider_id: string | null
  team_id: string | null
  rider_name_snapshot: string | null
  team_name_snapshot: string | null
  points_awarded: number | null
  bonus_seconds_awarded: number | null
}

type RaceStageReportEvent = {
  id: string
  race_id: string
  stage_id: string
  event_order: number
  km_marker: number | null
  race_time_label: string | null
  event_type: string
  title: string
  description: string
  rider_id: string | null
  team_id: string | null
  rider_name_snapshot: string | null
  team_name_snapshot: string | null
  metadata: Record<string, unknown> | null
}


const RACE_DETAIL_FORBIDDEN_ENGINE_RPC_NAMES = new Set([
  'run_race_stage_simulation_v1',
  'run_race_stage_road_race_v1',
  'run_race_stage_individual_time_trial_v1',
  'run_race_stage_team_time_trial_v1',

  'race_engine_admin_scheduler_tick_v1',
  'race_engine_admin_process_next_due_stage_once_v1',
  'race_engine_admin_process_stage_once_v1',
  'race_engine_admin_process_stage_once_unlocked_v1',

  'race_engine_process_stage_runner_only_v1',
  'race_engine_process_stage_tail_repair_v1',
  'race_engine_closeout_stage_after_tail_v1',
  'race_engine_process_time_trial_stage_once_v1',

  'race_engine_write_replay_frames_v1',
  'race_engine_write_stage_results_v1',
  'race_engine_write_stage_point_results_v1',
  'race_engine_write_cumulative_classifications_v1',
  'race_engine_write_replay_commentary_v1',

  'race_engine_apply_stage_fatigue_v1',
  'race_engine_finalize_time_trial_stage_v1',

  'generate_race_ranking_point_awards_v1',
  'generate_race_prize_awards_v1',
  'race_engine_pay_prize_awards_v1',
])

function assertRaceDetailReadOnlyRpc(functionName: string) {
  const normalizedName = functionName.trim()

  const looksLikeForbiddenEngineMutation =
    normalizedName.startsWith('run_race_stage_') ||
    normalizedName.startsWith('race_engine_admin_') ||
    normalizedName.startsWith('race_engine_process_') ||
    normalizedName.startsWith('race_engine_closeout_') ||
    normalizedName.startsWith('race_engine_write_') ||
    normalizedName.startsWith('race_engine_apply_') ||
    normalizedName.startsWith('race_engine_finalize_') ||
    normalizedName.startsWith('race_engine_pay_') ||
    normalizedName.startsWith('generate_race_ranking_') ||
    normalizedName.startsWith('generate_race_prize_') ||
    normalizedName === 'sync_race_stage_points_from_stage_json_v1'

  if (
    RACE_DETAIL_FORBIDDEN_ENGINE_RPC_NAMES.has(normalizedName) ||
    looksLikeForbiddenEngineMutation
  ) {
    throw new Error(
      `RaceDetailPage is read-only. Forbidden race-engine RPC blocked: ${normalizedName}`
    )
  }
}

function raceDetailReadRpc(
  functionName: string,
  args?: Record<string, unknown>
) {
  assertRaceDetailReadOnlyRpc(functionName)

  return (supabase['rpc'] as unknown as (
    fn: string,
    rpcArgs?: Record<string, unknown>
  ) => any)(functionName, args)
}


type RaceStageLiveState = {
  stage_id: string
  has_simulation: boolean
  simulation_run_id: string | null
  live_started_at: string | null
  live_ends_at: string | null
  is_live: boolean
  results_visible: boolean
  speed_locked: boolean
  publication_pending: boolean
  publication_error: string | null
  progress: number
}


type AggregatedStagePointResultRow = {
  rank: number | null
  rider_id: string | null
  team_id: string | null
  rider_name_snapshot: string | null
  team_name_snapshot: string | null
  points_awarded: number
  bonus_seconds_awarded: number
}

type RaceClassificationRow = {
  classification_type: ClassificationView | string
  entity_type: 'rider' | 'team' | string
  rank: number | null
  previous_rank: number | null
  rider_id: string | null
  team_id: string | null
  display_name_snapshot: string | null
  team_name_snapshot: string | null
  total_time_seconds: number | null
  gap_seconds: number | null
  points: number | null
}

type RaceFullStandingRow = {
  rider_id: string | null
  team_id: string | null
  rider_name_snapshot: string | null
  team_name_snapshot: string | null
  country_code_snapshot: string | null
  start_number: number | null
  rank: number | null
  previous_rank: number | null
  total_time_seconds: number | null
  gap_seconds: number | null
  status: string
  status_from_stage_number: number | null
  status_reason_code: string | null
  required_jersey_units: number | null
  available_jersey_units: number | null
  missing_jersey_units: number | null
  last_result_stage_number: number | null
  last_result_rank: number | null
  last_result_status: string | null
  last_result_elapsed_seconds: number | null
  last_result_gap_seconds: number | null
}

type RaceFieldSummary = {
  started: number
  active: number
  dsq: number
  dnf: number
  dns: number
  otl: number
  not_classified: number
}

type FullRaceStandingsPayload = {
  race_id?: string | null
  stage_id?: string | null
  stage_number?: number | null
  rows: RaceFullStandingRow[]
  summary: RaceFieldSummary
}


type ReplayPreStageStanding = {
  generalRank: number | null
  generalGapSeconds: number | null
  generalTotalTimeSeconds: number | null
  mountainPoints: number
  sprintPoints: number
}


type RaceResultsViewPayload = {
  race_id?: string | null
  stage_id?: string | null
  stage_results: RaceStageResultRow[]
  point_results: RacePointResultRow[]
  classifications: RaceClassificationRow[]
  leader_snapshot: Record<string, unknown>
  full_race_standings?: RaceFullStandingRow[]
  field_summary?: RaceFieldSummary | null
}


type RaceStageResultsOverride = {
  readonly stageId: string
  readonly rows: readonly RaceStageResultRow[]
  readonly pointRows?: readonly RacePointResultRow[]
  readonly classifications?: readonly RaceClassificationRow[]
  readonly leaderSnapshot?: Readonly<Record<string, unknown>>
}

const TERRAIN_TRANSLATION_KEYS: Record<string, string> = {
  flat: 'stage.flat',
  hilly: 'stage.hilly',
  mountain: 'stage.mountain',
  individual_time_trial: 'stage.individualTimeTrial',
  team_time_trial: 'stage.teamTimeTrial',
  prologue: 'stage.prologue',
  cobbled: 'stage.cobbled',
}

const DEFAULT_TEAM_JERSEY_URL =
  'https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/AI%20Teams%20Kits/Genkit34.png'
// Individual national champions race in their current club kit; riders without
// a current club receive the same neutral kit as the dedicated NC event page.
const NATIONAL_FREE_AGENT_JERSEY_URL =
  'https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/AI%20Teams%20Kits/Genkit53.png'

const DEFAULT_TEAM_LOGO_URL =
  'https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/AI%20Teams%20Logo/default%20logo.png'

const RACE_PROFILE_RETURN_STORAGE_KEY = 'pro_peloton_race_profile_return_state_v1'
const RACE_DETAIL_SOURCE_RETURN_STORAGE_KEY =
  'pro_peloton_race_detail_source_return_state_v1'

type RaceDetailReturnState = {
  from?: string
  returnTo?: string
  returnLabel?: string
  returnScrollY?: number
  returnScrollX?: number
  restoreScrollY?: number
  restoreScrollX?: number
  returnRaceId?: string
  returnCalendarView?: string
  returnMonthNumber?: number
  raceInfoExpanded?: boolean
  restoreRaceInfoExpanded?: boolean
  raceInfoTab?: RaceInfoTab
  sourceRaceId?: string
  createdAtMs?: number
}

const VIEWER_TEAM_ROW_HIGHLIGHT_CLASS =
  // Own-team status must take precedence over the shell's zebra and hover backgrounds.
  '!bg-yellow-100/80 shadow-[inset_4px_0_0_rgba(234,179,8,0.65)]'

const RESULT_TEAM_NAME_TRUNCATE_CLASS =
  'block max-w-full truncate whitespace-nowrap text-left'

const RESULT_RIDER_NAME_ONE_LINE_CLASS =
  'block whitespace-nowrap text-left font-semibold text-slate-900 transition hover:text-slate-950'

type ViewerTeamComparableRow = {
  team_id?: string | null
  club_id?: string | null
  teamId?: string | null
  clubId?: string | null
  race_team_entry_id?: string | null
  team?: { id?: string | null } | null
}

type ViewerTeamIdSource =
  | string
  | null
  | undefined
  | Array<string | null | undefined>
  | Set<string>

function getViewerTeamId(currentClubId?: string | null): string | null {
  const normalizedClubId = currentClubId?.trim()
  return normalizedClubId || null
}

function normalizeViewerTeamIds(
  viewerTeamIds?: ViewerTeamIdSource
): Set<string> {
  const rawValues =
    viewerTeamIds instanceof Set
      ? Array.from(viewerTeamIds)
      : Array.isArray(viewerTeamIds)
        ? viewerTeamIds
        : [viewerTeamIds]

  return new Set(
    rawValues
      .map((value) => value?.trim())
      .filter((value): value is string => Boolean(value))
  )
}

function getViewerTeamIds(
  currentClubId?: string | null,
  viewerClubFamilyIds?: Array<string | null | undefined>
): string[] {
  return Array.from(
    normalizeViewerTeamIds([
      currentClubId,
      ...(viewerClubFamilyIds ?? []),
    ])
  )
}

function getComparableTeamIds(row: ViewerTeamComparableRow): string[] {
  return Array.from(
    normalizeViewerTeamIds([
      row.team_id,
      row.club_id,
      row.teamId,
      row.clubId,
      row.race_team_entry_id,
      row.team?.id,
    ])
  )
}

function isViewerTeamRow(
  row: ViewerTeamComparableRow,
  viewerTeamIds?: ViewerTeamIdSource
): boolean {
  const viewerIds = normalizeViewerTeamIds(viewerTeamIds)
  if (viewerIds.size === 0) return false

  return getComparableTeamIds(row).some((rowTeamId) => viewerIds.has(rowTeamId))
}

function viewerTeamRowClass(
  row: ViewerTeamComparableRow,
  viewerTeamIds?: ViewerTeamIdSource
): string {
  return isViewerTeamRow(row, viewerTeamIds)
    ? VIEWER_TEAM_ROW_HIGHLIGHT_CLASS
    : 'bg-white'
}


function CollapsibleRaceSection({
  eyebrow,
  title,
  description,
  defaultOpen = false,
  children,
}: {
  eyebrow: string
  title: string
  description?: string
  defaultOpen?: boolean
  children: React.ReactNode
}) {
  const [open, setOpen] = useState(defaultOpen)
  const { t } = useTranslation('raceDetail')

  return (
    <section className="rounded-3xl border border-slate-200 bg-white shadow-sm">
      <button
        type="button"
        onClick={() => setOpen((value) => !value)}
        className="flex w-full items-center justify-between gap-4 px-6 py-5 text-left"
      >
        <div>
          <div className="text-xs font-semibold uppercase tracking-[0.18em] text-slate-500">
            {eyebrow}
          </div>
          <h3 className="mt-1 text-lg font-semibold text-slate-950">{title}</h3>
          {description ? (
            <p className="mt-1 text-sm text-slate-500">{description}</p>
          ) : null}
        </div>

        <span className="rounded-full border border-slate-200 bg-slate-50 px-3 py-1 text-xs font-semibold text-slate-600">
          {open ? t('participants.hide') : t('participants.show')}
        </span>
      </button>

      {open ? <div className="border-t border-slate-100 p-6">{children}</div> : null}
    </section>
  )
}


function isUuid(value: unknown): value is string {
  return (
    typeof value === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
      value,
    )
  )
}

function extractUuidFromText(value: unknown): string | null {
  if (typeof value !== 'string') return null

  const match = value.match(
    /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i,
  )

  return isUuid(match?.[0]) ? match[0] : null
}

function useRaceIdFromRoute(): string | null {
  const params = useParams()
  const location = useLocation()
  const [searchParams] = useSearchParams()

  const candidates = [
    params.raceId,
    searchParams.get('raceId'),
    location.pathname,
    location.search,
    location.hash,
  ]

  if (typeof window !== 'undefined') {
    candidates.push(
      window.location.pathname,
      window.location.search,
      window.location.hash,
      window.location.href,
    )
  }

  for (const candidate of candidates) {
    if (isUuid(candidate)) return candidate

    const extracted = extractUuidFromText(candidate)
    if (extracted) return extracted
  }

  return null
}

function formatShortDate(value?: string | null): string {
  if (!value) return '—'

  const date = new Date(`${value}T00:00:00`)

  if (Number.isNaN(date.getTime())) return value

  return date.toLocaleDateString(undefined, {
    month: 'short',
    day: 'numeric',
  })
}

function normalizeCountryCode(code?: string | null): string | null {
  if (!code) return null

  const normalized = code.trim().toUpperCase()

  if (normalized === 'UK') return 'GB'
  if (!/^[A-Z]{2}$/.test(normalized)) return null

  return normalized
}

function getFlagImageUrl(code?: string | null): string | null {
  const normalized = normalizeCountryCode(code)
  if (!normalized) return null

  return `https://flagcdn.com/w40/${normalized.toLowerCase()}.png`
}

function CountryFlag({ code }: { code?: string | null }) {
  const flagUrl = getFlagImageUrl(code)
  const normalized = normalizeCountryCode(code)
  const [hasError, setHasError] = useState(false)

  useEffect(() => {
    setHasError(false)
  }, [normalized])

  if (!flagUrl || !normalized || hasError) {
    return (
      <span
        className="inline-block h-4 w-6 shrink-0 rounded-sm border border-slate-200 bg-slate-100 align-middle"
        title={normalized ?? 'Unknown country'}
        aria-label={normalized ?? 'Unknown country'}
      />
    )
  }

  return (
    <img
      src={flagUrl}
      alt={normalized}
      title={normalized}
      className="inline-block h-4 w-6 shrink-0 rounded-sm border border-slate-200 object-cover align-middle"
      loading="lazy"
      onError={() => setHasError(true)}
    />
  )
}

function ReportCountry({ code }: { code?: string | null }) {
  const normalized = normalizeCountryCode(code)
  if (!normalized) return null
  let name = normalized
  try {
    name = new Intl.DisplayNames([i18n.resolvedLanguage || i18n.language || 'en'], { type: 'region' }).of(normalized) || normalized
  } catch { /* Keep the recorded country code if a locale is unsupported. */ }
  return <span className="inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap text-xs font-normal text-slate-600"><CountryFlag code={normalized} />{name}</span>
}

function RaceTitleFlag({ code }: { code?: string | null }) {
  const flagUrl = getFlagImageUrl(code)
  const normalized = normalizeCountryCode(code)
  const [hasError, setHasError] = useState(false)

  useEffect(() => {
    setHasError(false)
  }, [normalized])

  if (!flagUrl || !normalized || hasError) {
    return (
      <span className="inline-block h-7 w-11 shrink-0 rounded border border-slate-200 bg-slate-100" />
    )
  }

  return (
    <img
      src={flagUrl}
      alt={normalized}
      title={normalized}
      className="inline-block h-7 w-11 shrink-0 rounded border border-slate-200 object-cover"
      loading="lazy"
      onError={() => setHasError(true)}
    />
  )
}

function SmallCountryFlag({ code }: { code?: string | null }) {
  const flagUrl = getFlagImageUrl(code)
  const normalized = normalizeCountryCode(code)
  const [hasError, setHasError] = useState(false)

  useEffect(() => {
    setHasError(false)
  }, [normalized])

  if (!flagUrl || !normalized || hasError) {
    return (
      <span
        className="inline-block h-4 w-6 shrink-0 rounded-[2px] border border-slate-200 bg-slate-100 align-middle"
        title={normalized ?? 'Unknown country'}
        aria-label={normalized ?? 'Unknown country'}
      />
    )
  }

  return (
    <img
      src={flagUrl}
      alt={normalized}
      title={normalized}
      className="inline-block h-4 w-6 shrink-0 rounded-[2px] border border-slate-200 object-cover align-middle"
      loading="lazy"
      onError={() => setHasError(true)}
    />
  )
}

function getTeamInitials(name?: string | null): string {
  const cleanName = name?.trim()

  if (!cleanName) return 'TM'

  const words = cleanName
    .split(/\s+/)
    .filter(Boolean)

  if (words.length === 1) {
    return words[0].slice(0, 2).toUpperCase()
  }

  return `${words[0][0] ?? ''}${words[1][0] ?? ''}`.toUpperCase()
}

function getParticipantTeamName(team: RaceParticipantTeam): string {
  return team.club_name?.trim() || team.team_name_snapshot?.trim() || 'Team'
}

// Public storage can temporarily return 503 while PostgreSQL restarts. An
// image tag does not use the Supabase client fetch retry, so retry its original
// asset before falling back to a generic logo/jersey.
function useResilientRaceAsset(preferredUrl: string, fallbackUrl: string, preserveIdentity = false) {
  const [imageUrl, setImageUrl] = useState(preferredUrl)
  const [imageFailed, setImageFailed] = useState(false)
  const retryCountRef = useRef(0)
  const retryTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null)

  // Reset the previous artwork before the browser paints a changed source.
  useLayoutEffect(() => {
    retryCountRef.current = 0
    setImageFailed(false)
    setImageUrl(preferredUrl)
    return () => {
      if (retryTimerRef.current !== null) {
        clearTimeout(retryTimerRef.current)
        retryTimerRef.current = null
      }
    }
  }, [preferredUrl])

  function handleError() {
    setImageFailed(true)
    if (preserveIdentity && preferredUrl && /^https:\/\//i.test(preferredUrl)) {
      if (retryTimerRef.current !== null) return
      const delays = [2000, 5000, 10000, 20000, 60000]
      if (retryCountRef.current >= delays.length) return
      const attempt = retryCountRef.current++
      retryTimerRef.current = setTimeout(() => {
        retryTimerRef.current = null
        try {
          const url = new URL(preferredUrl)
          url.searchParams.set('ppm_retry', String(attempt + 1))
          setImageUrl(url.toString())
          setImageFailed(false)
        } catch { setImageUrl('') }
      }, delays[Math.min(attempt, delays.length - 1)])
      return
    }
    if (!imageUrl || imageUrl === fallbackUrl || preferredUrl === fallbackUrl) {
      setImageUrl('')
      return
    }

    const delaysMs = [2000, 5000, 10000, 20000]
    const attempt = retryCountRef.current
    if (attempt < delaysMs.length && /^https:\/\//i.test(preferredUrl)) {
      retryCountRef.current = attempt + 1
      if (retryTimerRef.current !== null) clearTimeout(retryTimerRef.current)
      retryTimerRef.current = setTimeout(() => {
        try {
          const url = new URL(preferredUrl)
          url.searchParams.set('ppm_retry', String(attempt + 1))
          setImageUrl(url.toString())
        } catch {
          setImageUrl(fallbackUrl)
        }
        setImageFailed(false)
        retryTimerRef.current = null
      }, delaysMs[attempt])
      return
    }

    setImageUrl(fallbackUrl)
    setImageFailed(false)
  }

  return { imageUrl, handleError, imageFailed }
}

function TeamLogo({
  team,
  className = 'h-12 w-12',
}: {
  team: RaceParticipantTeam
  className?: string
}) {
  const teamName = getParticipantTeamName(team)
  const savedLogoUrl = resolveClubLogoDisplayUrl(team.logo_url_snapshot)
  const preferredLogoUrl = savedLogoUrl || DEFAULT_TEAM_LOGO_URL
  const { imageUrl: logoUrl, handleError: onLogoError, imageFailed } =
    useResilientRaceAsset(preferredLogoUrl, DEFAULT_TEAM_LOGO_URL, Boolean(savedLogoUrl && savedLogoUrl !== DEFAULT_TEAM_LOGO_URL))

  return (
    <div
      className={`flex shrink-0 items-center justify-center overflow-hidden rounded-2xl border border-slate-200 bg-white p-2 text-sm font-bold text-slate-700 ${className}`}
    >
      {logoUrl && !imageFailed ? (
        <img
          src={logoUrl}
          alt={`${teamName} logo`}
          className="h-full w-full rounded-xl object-contain"
          loading="lazy"
          referrerPolicy="no-referrer"
          onError={onLogoError}
        />
      ) : (
        <span>{getTeamInitials(teamName)}</span>
      )}
    </div>
  )
}

function TeamJerseyImage({
  team,
  className = 'h-12 w-12',
}: {
  team: RaceParticipantTeam
  className?: string
}) {
  const teamName = getParticipantTeamName(team)
  const preferredJerseyUrl =
    raceJerseyAssetUrl(normalizeTeamLogoUrl(team.jersey_url_snapshot), team.logo_url_snapshot) || DEFAULT_TEAM_JERSEY_URL
  const { imageUrl: jerseyUrl, handleError: onJerseyError, imageFailed } =
    useResilientRaceAsset(preferredJerseyUrl, DEFAULT_TEAM_JERSEY_URL)

  return (
    <div
      className={`flex shrink-0 items-center justify-center overflow-hidden rounded-2xl border border-slate-200 bg-white p-2 text-center text-xs font-semibold text-slate-400 ${className}`}
    >
      {jerseyUrl && !imageFailed ? (
        <img
          src={jerseyUrl}
          alt={`${teamName} jersey`}
          className="h-full w-full scale-[1.12] object-contain"
          loading="lazy"
          referrerPolicy="no-referrer"
          onError={onJerseyError}
        />
      ) : (
        <span>{getTeamInitials(teamName)}</span>
      )}
    </div>
  )
}

// Logo and jersey URLs can share a storage bucket, so distinguish the object
// path and the known club logo, not the bucket name alone.
function raceJerseyAssetUrl(value?: string | null, logoUrl?: string | null): string | null {
  const url = value?.trim()
  if (!url) return null
  const identity = (raw: string) => {
    let path = raw.split(/[?#]/)[0]
    try { path = decodeURIComponent(path) } catch { /* keep original */ }
    return path.replace(/^https?:\/\/[^/]+\/storage\/v1\/object\/public\//i, '').replace(/^\/+/, '').toLowerCase()
  }
  const path = identity(url)
  if (logoUrl?.trim() && path === identity(logoUrl.trim())) return null
  if (/(?:^|\/)(?:ai teams logo|team[-_]logos|logos|club[-_]crests|crests|badges)(?:\/|$)/i.test(path)) return null
  if (/(?:^|\/)(?:default[ _-]?logo|logo|crest|badge)(?:[._-]|$)/i.test(path)) return null
  return url
}

function normalizeResultTeamLookupName(value?: string | null): string {
  return value?.trim().replace(/\s+/g, ' ').toLowerCase() ?? ''
}

const ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL = DEFAULT_TEAM_JERSEY_URL

function getResultParticipantTeam(
  participantTeams: RaceParticipantTeam[],
  teamId?: string | null,
  teamName?: string | null
): RaceParticipantTeam | null {
  const normalizedTeamId = teamId?.trim() ?? ''
  const normalizedTeamName = normalizeResultTeamLookupName(teamName)

  if (normalizedTeamId) {
    const teamById = participantTeams.find((team) =>
      [
        team.id,
        team.team_id,
        team.club_id,
        team.owner_club_id,
        team.participating_club_id,
        team.parent_club_id,
        team.race_team_entry_id,
      ]
        .map((value) => value?.trim())
        .filter((value): value is string => Boolean(value))
        .includes(normalizedTeamId)
    )

    if (teamById) return teamById
  }

  if (!normalizedTeamName) return null

  return (
    participantTeams.find((team) =>
      [
        getParticipantTeamName(team),
        team.club_name,
        team.team_name_snapshot,
      ]
        .map((value) => normalizeResultTeamLookupName(value))
        .filter(Boolean)
        .includes(normalizedTeamName)
    ) ?? null
  )
}

// These overlays are intentional artwork, not decorative application gradients.
// Share the original cropped jersey and white fade with all race result types.
function RaceJerseyArtworkOverlay({name}: {name: string}) {
  return <>
    <span aria-hidden="true" data-race-jersey-artwork="shade" className="pointer-events-none absolute inset-0" style={{ backgroundImage: 'linear-gradient(to bottom, rgba(255,255,255,.05), transparent, rgba(2,6,23,.05))' }} />
    <span aria-hidden="true" data-race-jersey-artwork="fade" className="pointer-events-none absolute inset-y-0 right-0 w-[38%] transition-all duration-500 ease-out group-hover:w-[90%] group-focus-visible:w-[90%]" style={{ backgroundImage: 'linear-gradient(to left, #fff, rgba(255,255,255,.95), transparent)' }} />
    <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 left-[10%] right-0 flex translate-x-3 items-center justify-end px-3 text-right text-xs font-semibold text-slate-900 opacity-0 transition-all duration-500 ease-out group-hover:translate-x-0 group-hover:opacity-100 group-focus-visible:translate-x-0 group-focus-visible:opacity-100">
      <span className="block max-w-full truncate">{name}</span>
    </span>
    <span className="sr-only">{name}</span>
  </>
}

function ResultTeamJerseyCell({
  teamId,
  teamName,
  participantTeams,
  onOpenTeamProfile,
}: {
  teamId?: string | null
  teamName?: string | null
  participantTeams: RaceParticipantTeam[]
  onOpenTeamProfile: (teamId: string) => void
}) {
  const participantTeam = getResultParticipantTeam(
    participantTeams,
    teamId,
    teamName
  )
  const isOrphanResultTeam =
    !participantTeam && Boolean(teamId?.trim() || teamName?.trim())
  const resolvedTeamName =
    teamName?.trim() ||
    (participantTeam ? getParticipantTeamName(participantTeam) : '') ||
    '—'
  /*
   * Result rows can carry a race-entry id, a snapshot team id or the real
   * club id. A profile link is allowed only after the row resolves to a team
   * from the official Teams & riders participant list. Never trust the raw
   * result team_id as a profile destination on its own.
   */
  const resolvedTeamId = participantTeam
    ? participantTeam.participating_club_id?.trim() ||
      participantTeam.club_id?.trim() ||
      participantTeam.owner_club_id?.trim() ||
      participantTeam.team_id?.trim() ||
      participantTeam.id?.trim() ||
      participantTeam.parent_club_id?.trim() ||
      null
    : null
  /*
   * Defensive fallback for old/test race data: a result can reference a team
   * that is not present in the official Teams & riders participant list.
   * Such a row gets the neutral generic jersey and deliberately receives no
   * team-profile link, even when the result contains a raw team_id.
   */
  const preferredJerseyUrl =
    raceJerseyAssetUrl(participantTeam?.jersey_url_snapshot, participantTeam?.logo_url_snapshot) ||
    (participantTeam ? ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL : null)
  const teamCellTitle = isOrphanResultTeam
    ? `${resolvedTeamName} · profile unavailable because this team is not in the race participant list`
    : resolvedTeamName
  const { imageUrl: jerseyUrl, handleError: onJerseyError, imageFailed } =
    useResilientRaceAsset(preferredJerseyUrl ?? '', ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL, true)
  const [loadedJerseyUrl, setLoadedJerseyUrl] = useState<string | null>(null)
  const jerseyReady = Boolean(jerseyUrl && !imageFailed && loadedJerseyUrl === jerseyUrl)
  const primaryColor = participantTeam?.primary_color
  const secondaryColor = participantTeam?.secondary_color
  const fallbackSwatch = primaryColor && /^#[0-9a-f]{6}$/i.test(primaryColor)
    ? <span aria-hidden="true" className="h-5 w-5 shrink-0 rounded border border-slate-200" style={{ background: secondaryColor && /^#[0-9a-f]{6}$/i.test(secondaryColor) ? `linear-gradient(135deg, ${primaryColor} 50%, ${secondaryColor} 50%)` : primaryColor }} />
    : null

  if (!jerseyUrl || imageFailed) {
    if (!resolvedTeamId) {
      return (
        <span className="flex items-center gap-2" title={teamCellTitle}>
          {fallbackSwatch}<span className={RESULT_TEAM_NAME_TRUNCATE_CLASS}>{resolvedTeamName}</span>
        </span>
      )
    }

    return (
      <button
        type="button"
        onClick={() => onOpenTeamProfile(resolvedTeamId)}
        className="flex w-full items-center gap-2 text-left text-slate-600 transition hover:text-slate-950"
        title={teamCellTitle}
      >
        {fallbackSwatch}<span className={RESULT_TEAM_NAME_TRUNCATE_CLASS}>{resolvedTeamName}</span>
      </button>
    )
  }

  const jerseyPreview = (
    <>
      <img
        key={jerseyUrl}
        src={jerseyUrl}
        alt=""
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 h-full w-full scale-[5] object-contain opacity-95 transition-transform duration-500 ease-out group-hover:scale-[5.2] group-focus-visible:scale-[5.2]"
        style={{
          objectPosition: '50% 37%',
          transformOrigin: '50% 37%',
        }}
        loading="lazy"
        referrerPolicy="no-referrer"
        onLoad={() => setLoadedJerseyUrl(jerseyUrl)}
        onError={() => {
          setLoadedJerseyUrl(null)
          onJerseyError()
        }}
      />

      {!jerseyReady && (
        <span className="pointer-events-none absolute inset-0 z-10 flex items-center gap-2 bg-white px-3 text-xs font-semibold text-slate-700">
          {fallbackSwatch}<span className="truncate">{resolvedTeamName}</span>
        </span>
      )}
      <RaceJerseyArtworkOverlay name={resolvedTeamName} />
    </>
  )

  const sharedClassName =
    'group relative block h-9 w-full overflow-hidden rounded-lg border border-slate-200 bg-white text-left shadow-sm outline-none transition duration-300 hover:border-slate-300 hover:shadow-md focus-visible:border-sky-400 focus-visible:ring-2 focus-visible:ring-sky-200'

  if (!resolvedTeamId) {
    return (
      <div data-race-jersey-strip="true" className={`${sharedClassName} cursor-default`} title={teamCellTitle}>
        {jerseyPreview}
      </div>
    )
  }

  return (
    <button
      type="button"
      onClick={() => onOpenTeamProfile(resolvedTeamId)}
      data-race-jersey-strip="true"
      className={sharedClassName}
      title={teamCellTitle}
      aria-label={`Open ${resolvedTeamName} team profile`}
    >
      {jerseyPreview}
    </button>
  )
}

function parseDateOnly(value?: string | null): Date | null {
  if (!value) return null

  const date = new Date(`${value}T00:00:00`)
  if (Number.isNaN(date.getTime())) return null

  return date
}

function formatDateOnly(date: Date): string {
  const year = date.getFullYear()
  const month = `${date.getMonth() + 1}`.padStart(2, '0')
  const day = `${date.getDate()}`.padStart(2, '0')

  return `${year}-${month}-${day}`
}

function addDaysToDateOnly(value: string | null | undefined, days: number): string | null {
  const startDate = parseDateOnly(value)
  if (!startDate) return null

  const nextDate = new Date(startDate)
  nextDate.setDate(nextDate.getDate() + days)

  return formatDateOnly(nextDate)
}

function getStageDateOrFallback(stage: RaceStage, race: Race | null): string | null {
  const existingStageDate = stage.stage_date?.trim()
  if (existingStageDate) return existingStageDate

  const stageNumber = Number(stage.stage_number)
  if (!Number.isFinite(stageNumber) || stageNumber < 1) return null

  return addDaysToDateOnly(race?.start_date, stageNumber - 1)
}

function hydrateStageDates(race: Race | null, stages: RaceStage[]): RaceStage[] {
  return stages.map((stage) => {
    const stageDate = getStageDateOrFallback(stage, race)

    return stageDate && stageDate !== stage.stage_date
      ? { ...stage, stage_date: stageDate }
      : stage
  })
}

function getStageForCurrentGameDate(
  race: Race | null,
  stages: RaceStage[],
  currentGameDateValue: string | null | undefined
): RaceStage | null {
  if (stages.length === 0) return null

  const hydratedStages = hydrateStageDates(
    race,
    [...stages].sort(
      (a, b) => Number(a.stage_number) - Number(b.stage_number)
    )
  )

  const currentDate = parseDateOnly(currentGameDateValue)

  if (!currentDate) return hydratedStages[0] ?? null

  const exactStage = hydratedStages.find((stage) => {
    const stageDate = parseDateOnly(stage.stage_date)
    return stageDate?.getTime() === currentDate.getTime()
  })

  if (exactStage) return exactStage

  const firstUpcomingStage = hydratedStages.find((stage) => {
    const stageDate = parseDateOnly(stage.stage_date)
    return stageDate ? stageDate > currentDate : false
  })

  if (firstUpcomingStage) return firstUpcomingStage

  return hydratedStages[hydratedStages.length - 1] ?? null
}

function startOfDay(value: string | null | undefined): Date | null {
  if (!value) return null

  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return null

  date.setHours(0, 0, 0, 0)
  return date
}

function shouldShowStageWeather(
  stageDateValue: string | null | undefined,
  currentGameDateValue: string | null | undefined
): boolean {
  const stageDate = startOfDay(stageDateValue)
  const currentGameDate = startOfDay(currentGameDateValue)

  if (!stageDate || !currentGameDate) return false

  const revealDate = new Date(stageDate)
  revealDate.setDate(revealDate.getDate() - 7)

  return currentGameDate >= revealDate
}

function differenceInDays(a: Date, b: Date): number {
  const left = new Date(a.getFullYear(), a.getMonth(), a.getDate()).getTime()
  const right = new Date(b.getFullYear(), b.getMonth(), b.getDate()).getTime()
  return Math.round((left - right) / 86400000)
}

const GAME_MONTH_LENGTH = 30

const GAME_MONTH_NAMES = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
]

const GAME_MONTH_SHORT_NAMES = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
]

function getGameDatePartsFromCanonical(
  canonicalDate: string,
  currentMonthStart: Date,
  currentSeasonNumber: number,
  currentMonthNumber: number
) {
  const target = parseDateOnly(canonicalDate)
  if (!target) {
    return {
      seasonNumber: currentSeasonNumber,
      monthNumber: currentMonthNumber,
      dayNumber: 1,
    }
  }

  const diff = differenceInDays(target, currentMonthStart)
  const monthOffset = Math.floor(diff / GAME_MONTH_LENGTH)
  const absoluteMonthIndex =
    (currentSeasonNumber - 1) * 12 + (currentMonthNumber - 1) + monthOffset

  const seasonNumber = Math.floor(absoluteMonthIndex / 12) + 1
  const monthNumber = ((absoluteMonthIndex % 12) + 12) % 12 + 1
  const dayNumber = diff - monthOffset * GAME_MONTH_LENGTH + 1

  return {
    seasonNumber,
    monthNumber,
    dayNumber,
  }
}

function formatGameDateDisplay(
  seasonNumber: number,
  monthNumber: number,
  dayNumber: number
): string {
  const monthName = GAME_MONTH_NAMES[monthNumber - 1] ?? `Month ${monthNumber}`
  return `Season ${seasonNumber} - ${monthName} ${dayNumber}`
}

function getRaceDetailLocale(): string {
  const language = String(i18n.resolvedLanguage || i18n.language || 'en').toLowerCase()
  if (language.startsWith('sr')) return 'sr-Latn-RS'
  if (language.startsWith('de')) return 'de-DE'
  if (language.startsWith('hr')) return 'hr-HR'
  if (language.startsWith('es')) return 'es-ES'
  if (language.startsWith('it')) return 'it-IT'
  if (language.startsWith('fr')) return 'fr-FR'
  if (language.startsWith('ru')) return 'ru-RU'
  return 'en-GB'
}

function getGameMonthShortName(monthNumber: number): string {
  if (monthNumber < 1 || monthNumber > 12) return `M${monthNumber}`

  return new Intl.DateTimeFormat(getRaceDetailLocale(), {
    month: 'short',
    timeZone: 'UTC',
  })
    .format(new Date(Date.UTC(2000, monthNumber - 1, 1)))
    .replace(/\.$/, '')
}

function formatCompactGameDateDisplay(
  seasonNumber: number,
  monthNumber: number,
  dayNumber: number
): string {
  return `S${seasonNumber} · ${getGameMonthShortName(monthNumber)} ${String(dayNumber).padStart(2, '0')}`
}

function getWeekdayShortName(date: Date): string {
  return date
    .toLocaleDateString(getRaceDetailLocale(), { weekday: 'short' })
    .replace(/\.$/, '')
}

const BASE_GAME_SEASON_YEAR = 2000

function getGameDatePartsFromStoredRaceDate(
  canonicalDate?: string | null
): GameDateParts | null {
  const date = parseDateOnly(canonicalDate)

  if (!date) return null

  return {
    seasonNumber: Math.max(1, date.getFullYear() - BASE_GAME_SEASON_YEAR + 1),
    monthNumber: date.getMonth() + 1,
    dayNumber: date.getDate(),
  }
}

function formatRaceDateRangeLabel(
  race: Race | null,
  currentMonthStart: Date | null,
  currentSeasonNumber: number,
  currentMonthNumber: number
): string {
  void currentMonthStart
  void currentSeasonNumber
  void currentMonthNumber

  if (!race) return `${trRaceDetail('summary.raceDates')}: —`

  if (!race.start_date && !race.end_date) {
    return 'Schedule: Reserve · No scheduled date'
  }

  const startParts = getGameDatePartsFromStoredRaceDate(race.start_date)
  const endParts = getGameDatePartsFromStoredRaceDate(race.end_date ?? race.start_date)

  if (!startParts || !endParts) return `${trRaceDetail('summary.raceDates')}: —`

  const startLabel = formatCompactGameDateDisplay(
    startParts.seasonNumber,
    startParts.monthNumber,
    startParts.dayNumber
  )

  const endLabel = formatCompactGameDateDisplay(
    endParts.seasonNumber,
    endParts.monthNumber,
    endParts.dayNumber
  )

  const sameDay =
    startParts.seasonNumber === endParts.seasonNumber &&
    startParts.monthNumber === endParts.monthNumber &&
    startParts.dayNumber === endParts.dayNumber

  return sameDay
    ? `${trRaceDetail('summary.raceDate')}: ${startLabel}`
    : `${trRaceDetail('summary.raceDates')}: ${startLabel} → ${endLabel}`
}

function formatRaceHeaderHostLine(
  race: Race | null,
  currentMonthStart: Date | null,
  currentSeasonNumber: number,
  currentMonthNumber: number
): string {
  const raceDateLabel = formatRaceDateRangeLabel(
    race,
    currentMonthStart,
    currentSeasonNumber,
    currentMonthNumber
  )

  const host = race?.host_city?.trim()

  return host ? `${raceDateLabel} — ${host}` : raceDateLabel
}

type GameDateParts = {
  seasonNumber: number
  monthNumber: number
  dayNumber: number
}

function normalizeGameDateParts(parts: GameDateParts): GameDateParts {
  const rawOrdinal = getGameDateOrdinal(parts)
  return getGameDatePartsFromOrdinal(rawOrdinal)
}

function getGameDateOrdinal(parts: GameDateParts): number {
  return (
    (parts.seasonNumber - 1) * 12 * GAME_MONTH_LENGTH +
    (parts.monthNumber - 1) * GAME_MONTH_LENGTH +
    (parts.dayNumber - 1)
  )
}

function getGameDatePartsFromOrdinal(ordinal: number): GameDateParts {
  const monthIndex = Math.floor(ordinal / GAME_MONTH_LENGTH)
  const dayNumber = ordinal - monthIndex * GAME_MONTH_LENGTH + 1

  return {
    seasonNumber: Math.floor(monthIndex / 12) + 1,
    monthNumber: ((monthIndex % 12) + 12) % 12 + 1,
    dayNumber,
  }
}

function subtractGameDays(parts: GameDateParts, days: number): GameDateParts {
  return getGameDatePartsFromOrdinal(getGameDateOrdinal(parts) - days)
}

function getCurrentGameDateParts(
  currentSeasonNumber: number,
  currentMonthNumber: number,
  currentDayNumber: number
): GameDateParts {
  return normalizeGameDateParts({
    seasonNumber: currentSeasonNumber,
    monthNumber: currentMonthNumber,
    dayNumber: currentDayNumber,
  })
}

function getRaceApplicationOpenParts(raceStartParts: GameDateParts): GameDateParts {
  if (raceStartParts.monthNumber >= 4) {
    return subtractGameDays(raceStartParts, 90)
  }

  return {
    seasonNumber: raceStartParts.seasonNumber,
    monthNumber: 1,
    dayNumber: 1,
  }
}

function getRaceApplicationWindowParts(
  race: Race | null,
  currentMonthStart: Date | null,
  currentSeasonNumber: number,
  currentMonthNumber: number
): { openParts: GameDateParts; closeParts: GameDateParts; startParts: GameDateParts } | null {
  if (!race || !currentMonthStart || !race.start_date) return null

  const startParts = getGameDatePartsFromCanonical(
    race.start_date,
    currentMonthStart,
    currentSeasonNumber,
    currentMonthNumber
  )

  return {
    openParts: getRaceApplicationOpenParts(startParts),
    closeParts: startParts,
    startParts,
  }
}

function formatApplicationWindowDate(parts?: GameDateParts | null): string {
  if (!parts) return '—'

  return formatGameDateDisplay(parts.seasonNumber, parts.monthNumber, parts.dayNumber)
}

function getMonthStartFromGameDate(currentGameDate: string, currentDayNumber: number): Date {
  const current = parseDateOnly(currentGameDate) ?? new Date()
  const next = new Date(current)
  next.setDate(next.getDate() - (currentDayNumber - 1))
  return next
}

function asNumber(value: number | string | null | undefined): number | null {
  if (value === null || value === undefined) return null

  const parsed = typeof value === 'number' ? value : Number(value)

  return Number.isFinite(parsed) ? parsed : null
}

function toKmNumber(value: unknown): number {
  const n = Number(value)
  return Number.isFinite(n) ? n : 0
}

function formatKm(value: number | string | null | undefined): string {
  const parsed = asNumber(value)

  if (parsed === null) return '—'

  return `${parsed.toFixed(parsed % 1 === 0 ? 0 : 1)} km`
}

function formatPct(value: number | string | null | undefined): string {
  const parsed = asNumber(value)

  if (parsed === null) return '0%'

  return `${parsed.toFixed(0)}%`
}

function formatMeters(value?: number | null): string {
  if (value === null || value === undefined) return '—'

  return `${value.toLocaleString()} m`
}

function raceDetailLanguageCode(): string {
  return String(i18n.resolvedLanguage || i18n.language || 'en').toLowerCase()
}

function isRaceDetailEnglish(): boolean {
  const language = raceDetailLanguageCode()
  return language === 'en' || language.startsWith('en-')
}

function trRaceDetail(key: string, options?: Record<string, unknown>): string {
  return String(i18n.t(`raceDetail:${key}`, options))
}

function getLocalizedTerrainLabel(value?: string | null): string {
  const normalized = String(value ?? '').trim().toLowerCase().replace(/[\s-]+/g, '_')
  const keys: Record<string, string> = {
    flat: 'stage.flat',
    hilly: 'stage.hilly',
    mountain: 'stage.mountain',
    cobbled: 'stage.cobbled',
    individual_time_trial: 'stage.individualTimeTrial',
    team_time_trial: 'stage.teamTimeTrial',
    time_trial: 'stage.timeTrial',
    prologue: 'stage.prologue',
  }
  const key = keys[normalized]
  if (key) return trRaceDetail(key)
  return value ? humanizeCode(value) : '—'
}

function getLocalizedRiderProfileLabel(value?: string | null): string {
  const normalized = String(value ?? '').trim().toLowerCase().replace(/[\s-]+/g, '_')
  const keys: Record<string, string> = {
    sprinter: 'stage.profileSprinter',
    puncheur: 'stage.profilePuncheur',
    puncher: 'stage.profilePuncheur',
    climber: 'stage.profileClimber',
    all_rounder: 'stage.profileAllRounder',
    allrounder: 'stage.profileAllRounder',
    time_trialist: 'stage.profileTimeTrialist',
    time_trial: 'stage.profileTimeTrialist',
    tt: 'stage.profileTimeTrialist',
  }
  const key = keys[normalized]
  if (key) return trRaceDetail(key)
  return value ? humanizeCode(value) : '—'
}

function getLocalizedApplicationChanceLabel(raw?: string | null, fallbackKey = 'application.estimatedChance'): string {
  if (!raw?.trim()) return trRaceDetail(fallbackKey)
  if (isRaceDetailEnglish()) return raw.trim()
  const normalized = raw.toLowerCase().replace(/[_-]+/g, ' ').replace(/\s+/g, ' ').trim()
  if (normalized.includes('very low')) return trRaceDetail('application.chanceVeryLow')
  if (normalized.includes('very high')) return trRaceDetail('application.chanceVeryHigh')
  if (normalized.includes('medium') || normalized.includes('moderate')) return trRaceDetail('application.chanceMedium')
  if (normalized.includes('low')) return trRaceDetail('application.chanceLow')
  if (normalized.includes('high')) return trRaceDetail('application.chanceHigh')
  return trRaceDetail(fallbackKey)
}

function getLocalizedCompetitionPressure(raw?: string | null): string {
  if (!raw?.trim()) return trRaceDetail('application.competitionPressure')
  if (isRaceDetailEnglish()) return raw.trim()
  const normalized = raw.toLowerCase().replace(/[_-]+/g, ' ').trim()
  if (normalized.includes('low')) return trRaceDetail('application.competitionLow')
  if (normalized.includes('medium') || normalized.includes('moderate')) return trRaceDetail('application.competitionMedium')
  if (normalized.includes('high')) return trRaceDetail('application.competitionHigh')
  return trRaceDetail('application.competitionPressure')
}

function getLocalizedApplicationChanceSummary(raw?: string | null): string {
  if (isRaceDetailEnglish() && raw?.trim()) return raw.trim()
  return trRaceDetail('application.estimateExplanation')
}

function getLocalizedRouteMarkerLabel(label?: string | null, type?: string | null): string {
  const raw = String(label ?? '').trim()
  const normalizedType = String(type ?? '').trim().toLowerCase().replace(/[\s-]+/g, '_')
  const normalizedLabel = raw.toLowerCase().replace(/[\s_-]+/g, ' ').trim()
  if (normalizedType === 'start' || normalizedLabel === 'start') return trRaceDetail('stage.start')
  if (normalizedType === 'finish' || normalizedLabel === 'finish') return trRaceDetail('stage.finish')
  if (normalizedLabel === 'finish sprint') return trRaceDetail('stage.finishSprint').replace(/^🏁\s*/, '')
  const sprint = normalizedLabel.match(/^(?:intermediate )?sprint\s*(\d+)$/)
  if (sprint) return trRaceDetail('stage.sprintNumber', { number: sprint[1] })
  return raw || (type ? humanizeCode(type) : '—')
}

function getLocalizedStageSummary(profile: {
  stage_summary?: string | null
  distance_km?: number | null
  elevation_gain_m?: number | null
  terrain_type?: string | null
  profile_type?: string | null
}): string | null {
  if (isRaceDetailEnglish()) return profile.stage_summary?.trim() || null
  const distanceValue = Number(profile.distance_km)
  const elevationValue = Number(profile.elevation_gain_m)
  const distance = Number.isFinite(distanceValue)
    ? (Number.isInteger(distanceValue) ? String(distanceValue) : distanceValue.toFixed(1))
    : '—'
  const elevation = Number.isFinite(elevationValue) ? String(Math.round(elevationValue)) : '—'
  return trRaceDetail('stage.localizedProfileSummary', {
    distance,
    elevation,
    terrain: getLocalizedTerrainLabel(profile.terrain_type),
    profile: getLocalizedRiderProfileLabel(profile.profile_type),
  })
}

function humanizeCode(value?: string | null): string {
  if (!value) return '—'

  return value
    .replace(/_/g, ' ')
    .replace(/\b\w/g, (char) => char.toUpperCase())
}

function formatRiderRole(role?: string | null): string {
  if (!role) return 'Role —'

  if (/^tt$/i.test(role.trim())) return 'TT'
  if (/^ttt$/i.test(role.trim())) return 'TTT'
  return humanizeCode(role)
}


function hasWeather(stage: RaceStage): boolean {
  const weather = stage.weather_snapshot ?? {}

  return (
    Object.keys(weather).length > 0 &&
    weather.source !== 'missing_country_code' &&
    weather.source !== 'missing_weather_normals'
  )
}


function getRaceWeatherCancellationStatus(race?: Race | null): string | null {
  const metadata = race?.metadata ?? {}
  const value = metadata.weather_cancellation_status

  return typeof value === 'string' && value.trim() !== ''
    ? value.trim()
    : null
}

function getRaceWeatherCanceledStageCount(race?: Race | null): number {
  const metadata = race?.metadata ?? {}
  const value = metadata.weather_cancelled_stage_count

  if (typeof value === 'number' && Number.isFinite(value)) return value

  if (typeof value === 'string' && value.trim() !== '') {
    const parsed = Number(value)
    return Number.isFinite(parsed) ? parsed : 0
  }

  return 0
}

function getRaceWeatherTotalStageCount(race?: Race | null): number {
  const metadata = race?.metadata ?? {}
  const value = metadata.weather_total_stage_count

  if (typeof value === 'number' && Number.isFinite(value)) return value

  if (typeof value === 'string' && value.trim() !== '') {
    const parsed = Number(value)
    return Number.isFinite(parsed) ? parsed : 0
  }

  return Number(race?.stage_count ?? 0)
}

function isRaceAllWeatherCanceled(race?: Race | null): boolean {
  const metadata = race?.metadata ?? {}
  const explicitValue = metadata.weather_all_stages_cancelled

  if (typeof explicitValue === 'boolean') return explicitValue
  if (typeof explicitValue === 'string') return explicitValue.toLowerCase() === 'true'

  return getRaceWeatherCancellationStatus(race) === 'all_stages_weather_cancelled'
}

function isRacePartlyWeatherCanceled(race?: Race | null): boolean {
  return getRaceWeatherCancellationStatus(race) === 'partly_weather_cancelled'
}

function getRaceWeatherCancellationDisplayStatus(race?: Race | null): string | null {
  if (isRaceAllWeatherCanceled(race)) return trRaceDetail('status.raceCanceled')
  if (isRacePartlyWeatherCanceled(race)) return 'Weather affected'

  return null
}

function isStageWeatherCanceled(stage?: RaceStage | null): boolean {
  return stage?.weather_cancelled === true
}

function getWeatherCancellationReasonLabel(reason?: string | null): string {
  switch (reason) {
    case 'snow':
      return i18n.t('weather.snow', { ns: 'raceDetail' })
    case 'temperature_below_5c':
      return i18n.t('weather.temperatureBelow5', { ns: 'raceDetail' })
    default:
      return reason ? humanizeCode(reason) : i18n.t('weather.unsafe', { ns: 'raceDetail' })
  }
}

function getStageWeatherCancellationReasonLabel(stage?: RaceStage | null): string {
  return getWeatherCancellationReasonLabel(stage?.weather_cancellation_reason ?? null)
}

function getStageWeatherCancellationRiskReason(stage?: RaceStage | null): string | null {
  if (!stage || !hasWeather(stage)) return null

  const finalDecisionStatus = String(
    stage.metadata?.weather_final_decision_status ?? ''
  )
    .trim()
    .toLowerCase()

  // A forecast can remain cold/snowy after the 24h race-organization check has
  // explicitly cleared the stage. Do not keep showing "cancellation likely"
  // once the authoritative final decision says the stage may proceed.
  if (finalDecisionStatus === 'cleared') return null

  const weather = stage.weather_snapshot ?? {}
  const conditionText = String(
    weather.condition ??
      weather.condition_label ??
      weather.label ??
      weather.name ??
      ''
  )
    .trim()
    .toLowerCase()

  const avgTemp = asNumber(
    (weather.avg_temp_c ??
      weather.average_temp_c ??
      weather.temperature_c ??
      weather.temp_c) as number | string | null | undefined
  )

  if (conditionText === 'snow' || conditionText.includes('snow')) {
    return 'snow'
  }

  if (avgTemp !== null && avgTemp < 5) {
    return 'temperature_below_5c'
  }

  return null
}

function getStageWeatherDecisionText(stage?: RaceStage | null): string {
  if (isStageWeatherCanceled(stage)) {
    return i18n.t('weather.stageAlreadyCanceled', { ns: 'raceDetail' })
  }

  if (!stage || !hasWeather(stage)) {
    return i18n.t('weather.decisionUnavailable', { ns: 'raceDetail' })
  }

  return i18n.t('weather.decisionRule', { ns: 'raceDetail' })
}

function getWeatherCancellationNoticeText(stage?: RaceStage | null, race?: Race | null): string {
  if (!stage) {
    if (isRaceAllWeatherCanceled(race)) {
      return i18n.t('weather.raceCanceledNoResult', { ns: 'raceDetail' })
    }

    return i18n.t('weather.raceHasCancellationMetadata', { ns: 'raceDetail' })
  }

  const reason = getStageWeatherCancellationReasonLabel(stage)

  if (race?.is_stage_race) {
    return i18n.t('weather.stageCanceledDetails', {
      ns: 'raceDetail',
      stage: stage.stage_number,
      reason,
    })
  }

  return i18n.t('weather.oneDayCanceledDetails', {
    ns: 'raceDetail',
    reason,
  })
}

function WeatherCancellationNotice({
  stage,
  race,
  compact = false,
}: {
  stage?: RaceStage | null
  race?: Race | null
  compact?: boolean
}) {
  const { t } = useTranslation('raceDetail')
  const raceStatus = getRaceWeatherCancellationStatus(race)
  const shouldRender =
    isStageWeatherCanceled(stage) ||
    raceStatus === 'all_stages_weather_cancelled' ||
    raceStatus === 'partly_weather_cancelled'

  if (!shouldRender) return null

  const title = isStageWeatherCanceled(stage)
    ? t('weather.noticeStageCanceled')
    : raceStatus === 'all_stages_weather_cancelled'
      ? t('weather.noticeRaceCanceled')
      : t('weather.noticeRacePartlyCanceled')

  return (
    <div
      className={[
        'rounded-2xl border border-red-200 bg-red-50 text-red-900',
        compact ? 'px-3 py-2 text-xs' : 'px-4 py-3 text-sm',
      ].join(' ')}
    >
      <div className="font-semibold">{title}</div>
      <div className={compact ? 'mt-1 leading-5' : 'mt-1 leading-6'}>
        {getWeatherCancellationNoticeText(stage, race)}
      </div>
    </div>
  )
}

function StageWeatherRiskNotice({ stage }: { stage: RaceStage }) {
  const { t } = useTranslation('raceDetail')
  if (isStageWeatherCanceled(stage)) return null

  const riskReason = getStageWeatherCancellationRiskReason(stage)
  if (!riskReason) return null

  return (
    <div className="mt-4 rounded-2xl border border-orange-200 bg-orange-50 px-4 py-3 text-sm text-orange-800">
      <div className="font-semibold">
        {t('stage.weatherCancellationReason', { reason: getWeatherCancellationReasonLabel(riskReason) })}
      </div>
      <div className="mt-1 leading-6">
        {t('stage.weatherCancellationExplanation')}
      </div>
    </div>
  )
}

function normalizeWeatherCondition(value: unknown): string | null {
  if (typeof value !== 'string') return null
  const code = value.trim().toLowerCase().replace(/[-\s]+/g, '_')
  switch (code) {
    case 'sunny':
    case 'sun':
      return 'clear'
    case 'sunny_windy':
    case 'windy':
      return code
    case 'partly_cloudy':
    case 'partly_sunny':
    case 'cloud_sun':
      return 'partly_cloudy'
    case 'cloudy':
    case 'cloud':
      return 'overcast'
    case 'mist':
    case 'misty':
    case 'fog':
      return 'foggy'
    case 'light_rain':
    case 'showers':
    case 'rain_showers':
      return 'rain'
    case 'light_snow':
    case 'snowy':
    case 'snow_showers':
      return 'snow'
    case 'heavy_rain':
    case 'thunderstorm':
    case 'clear':
    case 'overcast':
    case 'foggy':
    case 'drizzle':
    case 'rain':
    case 'snow':
    case 'sleet':
      return code
    default:
      // Stage titles and geographic narratives are not sky conditions.
      return null
  }
}

function getWeatherIcon(condition: string | null | undefined): string {
  switch (normalizeWeatherCondition(condition)) {
    case 'clear':
      return '☀️'
    case 'sunny_windy':
      return '🌤️'
    case 'windy':
      return '💨'
    case 'partly_cloudy':
      return '⛅'
    case 'overcast':
      return '☁️'
    case 'foggy':
      return '🌫️'
    case 'drizzle':
      return '🌦️'
    case 'rain':
      return '🌧️'
    case 'heavy_rain':
      return '🌧️'
    case 'thunderstorm':
      return '⛈️'
    case 'snow':
      return '❄️'
    case 'sleet':
      return '🌨️'
    default:
      // Unknown sky condition: thermometer rather than a misleading cloud.
      return '🌡️'
  }
}

function getRaceApplicationBadgeLabel(status?: string | null): string {
  switch (status) {
    case 'not_open':
      return trRaceDetail('status.applicationsNotOpen')
    case 'open':
      return trRaceDetail('status.openApplications')
    case 'closed':
      return trRaceDetail('status.applicationsClosed')
    case 'race_active':
      return trRaceDetail('status.raceActive')
    case 'race_finished':
      return trRaceDetail('status.raceFinished')
    case 'cancelled':
      return trRaceDetail('status.raceCanceled')
    default:
      return trRaceDetail('status.applicationsClosed')
  }
}

function canApplyForRace(
  applicationsStatus?: string | null,
  existingApplicationStatus?: string | null,
  raceStatus?: string | null
): boolean {
  const normalizedRaceStatus = raceStatus?.toLowerCase() ?? null
  const normalizedEntryStatus = existingApplicationStatus?.toLowerCase() ?? null

  if (
    normalizedRaceStatus === 'active' ||
    normalizedRaceStatus === 'completed' ||
    normalizedRaceStatus === 'archived' ||
    normalizedRaceStatus === 'cancelled'
  ) {
    return false
  }

  if (applicationsStatus !== 'open') return false

  return !normalizedEntryStatus || normalizedEntryStatus === 'withdrawn'
}

function getTeamRaceEntryStatusLabel(status?: string | null): string | null {
  switch (status?.toLowerCase()) {
    case 'under_review':
    case 'provisionally_accepted':
      return trRaceDetail('status.underReview')
    case 'applied':
    case 'application_submitted':
    case 'application submitted':
    case 'pending':
      return trRaceDetail('status.applicationSubmitted')
    case 'accepted':
      return trRaceDetail('status.accepted')
    case 'declined':
      return trRaceDetail('status.declined')
    case 'withdrawn':
      return trRaceDetail('status.withdrawn')
    case 'missed_startlist':
      return trRaceDetail('status.missedStartlist')
    case 'cancelled':
      return 'Canceled'
    default:
      return null
  }
}

function isPendingRaceApplicationStatus(status?: string | null): boolean {
  const normalized = status?.toLowerCase().trim() ?? ''

  return (
    normalized === 'under_review' ||
    normalized === 'provisionally_accepted' ||
    normalized === 'applied' ||
    normalized === 'pending' ||
    normalized === 'application_submitted' ||
    normalized === 'application submitted'
  )
}

function getRaceDetailStatusLabel(
  applicationsStatus?: string | null,
  raceStatus?: string | null,
  existingApplicationStatus?: string | null
): string {
  const normalizedRaceStatus = raceStatus?.toLowerCase() ?? null

  if (normalizedRaceStatus === 'active') return trRaceDetail('status.raceActive')
  if (normalizedRaceStatus === 'completed' || normalizedRaceStatus === 'archived') {
    return trRaceDetail('status.raceFinished')
  }
  if (normalizedRaceStatus === 'cancelled') return 'Canceled'

  return (
    getTeamRaceEntryStatusLabel(existingApplicationStatus) ??
    getRaceApplicationBadgeLabel(applicationsStatus)
  )
}

function isRaceStartlistLocked(raceStatus?: string | null): boolean {
  const normalizedRaceStatus = raceStatus?.toLowerCase() ?? null

  return (
    normalizedRaceStatus === 'active' ||
    normalizedRaceStatus === 'completed' ||
    normalizedRaceStatus === 'archived' ||
    normalizedRaceStatus === 'cancelled'
  )
}

function getRaceLifecycleNotice(raceStatus?: string | null): string | null {
  const normalizedRaceStatus = raceStatus?.toLowerCase() ?? null

  if (normalizedRaceStatus === 'active') {
    return 'Race active. The startlist is locked and this race is awaiting race simulation.'
  }

  if (normalizedRaceStatus === 'completed' || normalizedRaceStatus === 'archived') {
    return 'Race finished. Applications and rider submissions are closed.'
  }

  if (normalizedRaceStatus === 'cancelled') {
    return 'Race cancelled. Applications and rider submissions are closed.'
  }

  return null
}

function getRaceDetailStatusBadgeClass(status: string): string {
  switch (status) {
    case 'Open for Applications':
      return 'bg-sky-100 text-sky-700'
    case 'Applications not open':
      return 'bg-slate-100 text-slate-600'
    case 'Applications closed':
      return 'bg-gray-100 text-gray-600'
    case 'Application submitted':
      return 'bg-sky-100 text-sky-700'
    case 'Accepted':
      return 'bg-green-100 text-green-700'
    case 'Declined':
      return 'bg-red-100 text-red-700'
    case 'Withdrawn':
      return 'bg-slate-100 text-slate-600'
    case 'Missed startlist':
      return 'bg-orange-100 text-orange-700'
    case 'Race active':
      return 'bg-green-100 text-green-700'
    case 'Race finished':
      return 'bg-gray-200 text-gray-700'
    case 'Race canceled':
    case 'Canceled':
      return 'bg-red-100 text-red-700 ring-1 ring-red-200'
    case 'Partly canceled':
    case 'Weather affected':
      return 'bg-orange-100 text-orange-700 ring-1 ring-orange-200'
    default:
      return 'bg-slate-100 text-slate-600'
  }
}

function getStageDateLabel(
  stage: RaceStage,
  race: Race | null,
  currentMonthStart: Date | null,
  currentSeasonNumber: number,
  currentMonthNumber: number
): string {
  void currentMonthStart
  void currentSeasonNumber
  void currentMonthNumber

  let stageDate = stage.stage_date

  if (!stageDate && race?.start_date && stage.stage_number) {
    stageDate = addDaysToDateOnly(race.start_date, Number(stage.stage_number) - 1)
  }

  const stageDateObject = parseDateOnly(stageDate)
  const parts = getGameDatePartsFromStoredRaceDate(stageDate)

  if (!stageDateObject || !parts) return '—'

  const weekdayLabel = getWeekdayShortName(stageDateObject)
  const monthLabel = getGameMonthShortName(parts.monthNumber)
  const dayLabel = String(parts.dayNumber).padStart(2, '0')

  const seasonLabel = i18n.t('dates.compactSeason', {
    ns: 'raceDetail',
    season: parts.seasonNumber,
  })

  return `${seasonLabel} · ${weekdayLabel} · ${monthLabel} ${dayLabel}`
}

function formatTimeLabelFromParts(
  hourValue?: number | string | null,
  minuteValue?: number | string | null
): string | null {
  const hour = asNumber(hourValue)
  const minute = asNumber(minuteValue)

  if (hour === null || minute === null) return null

  return `${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`
}

function getStageStartTimeLabel(stage: RaceStage, race: Race | null): string | null {
  const storedStageLabel = stage.planned_start_time_label?.trim()

  if (storedStageLabel) return storedStageLabel

  const stageTimeLabel = formatTimeLabelFromParts(
    stage.planned_start_hour_number,
    stage.planned_start_minute
  )

  if (stageTimeLabel) return stageTimeLabel

  const stageNumber = Number(stage.stage_number)

  if (stageNumber === 1) {
    const storedRaceLabel = race?.planned_start_time_label?.trim()

    if (storedRaceLabel) return storedRaceLabel

    return formatTimeLabelFromParts(
      race?.planned_start_hour_number,
      race?.planned_start_minute
    )
  }

  return null
}

function getStageDateTimeLabel(
  stage: RaceStage,
  race: Race | null,
  currentMonthStart: Date | null,
  currentSeasonNumber: number,
  currentMonthNumber: number
): string {
  const dateLabel = getStageDateLabel(
    stage,
    race,
    currentMonthStart,
    currentSeasonNumber,
    currentMonthNumber
  )
  const timeLabel = getStageStartTimeLabel(stage, race)

  return timeLabel ? `${dateLabel} · ${timeLabel}` : dateLabel
}

function formatReplayGameDateTimeLabel(value?: string | null): string | null {
  const normalized = value?.trim()
  if (!normalized) return null

  const match = normalized.match(
    /^(\d{4})-(\d{2})-(\d{2})[T\s](\d{2}):(\d{2})/
  )
  if (!match) return null

  const [, year, month, day, hour, minute] = match
  const parts = getGameDatePartsFromStoredRaceDate(`${year}-${month}-${day}`)
  if (!parts) return null

  return `Season ${parts.seasonNumber} · ${getGameMonthShortName(parts.monthNumber)} ${parts.dayNumber} · ${hour}:${minute}`
}

function formatStageRoute(stage: RaceStage): string {
  const routeLabel = stage.route_label?.trim()

  if (routeLabel) return routeLabel

  const start = stage.start_city?.trim() || 'Start TBD'
  const finish = stage.finish_city?.trim() || 'Finish TBD'

  if (start === finish) return `${start} circuit`

  return `${start} → ${finish}`
}

function getStageProfileLabel(stage: RaceStage): string {
  const terrainKey = stage.terrain_type === 'individual_time_trial'
    ? 'individualTimeTrial'
    : stage.terrain_type === 'team_time_trial'
      ? 'teamTimeTrial'
      : stage.terrain_type === 'time_trial'
        ? 'timeTrial'
        : stage.terrain_type

  return i18n.t(`stage.${terrainKey}`, {
    ns: 'raceDetail',
    defaultValue: humanizeCode(stage.terrain_type),
  })
}

type StageProfilePoint = {
  km: number
  elevation_m: number
}

/**
 * Third independent display-only profile layer.
 *
 * Set this to false to restore the exact axis/perception behaviour that was
 * present before the low-elevation scaling + spike-softening pass.
 *
 * This switch never changes authoritative elevation data or race logic.
 */
const ENABLE_DISPLAY_ONLY_ABSOLUTE_ELEVATION_SCALING = true

function getTerrainMinimumVerticalSpanMeters(terrainType: string | null | undefined): number {
  switch (terrainType) {
    case 'mountain':
      return 1400

    case 'hilly':
      return 800

    case 'cobbled':
      return 600

    case 'individual_time_trial':
    case 'team_time_trial':
    case 'prologue':
    case 'flat':
    default:
      return 500
  }
}

function getNiceElevationAxisBounds(
  points: StageProfilePoint[],
  terrainType: string | null | undefined,
  minimumVerticalSpanOverride?: number | null
): { minElevation: number; maxElevation: number } {
  const rawMin = Math.min(...points.map((point) => point.elevation_m))
  const rawMax = Math.max(...points.map((point) => point.elevation_m))

  const dataSpan = Math.max(rawMax - rawMin, 1)
  const legacyMinimumSpan =
    minimumVerticalSpanOverride != null
      ? Math.max(20, minimumVerticalSpanOverride)
      : getTerrainMinimumVerticalSpanMeters(terrainType)

  // Exact pre-change behaviour remains available behind the new switch.
  if (!ENABLE_DISPLAY_ONLY_ABSOLUTE_ELEVATION_SCALING) {
    const targetSpan = Math.max(dataSpan * 1.25, legacyMinimumSpan)
    const midpoint = (rawMin + rawMax) / 2

    const minElevation = Math.max(
      0,
      Math.floor((midpoint - targetSpan / 2) / 100) * 100
    )
    const maxElevation =
      Math.ceil((midpoint + targetSpan / 2) / 100) * 100

    return {
      minElevation,
      maxElevation: Math.max(maxElevation, minElevation + 100),
    }
  }

  const normalizedTerrain = String(terrainType ?? '').toLowerCase()
  const lowAltitudeStage = rawMin <= 300

  /*
   * Low-altitude stages must use an absolute scale from zero even when the
   * route only reaches 80–150 m. Otherwise a tiny local ridge fills the chart
   * and visually looks comparable to a 500–700 m climb on another stage.
   *
   * The terrain-specific minimum below therefore controls the first-glance
   * scale: flat lowland stages use at least 600 m, while hilly/cobbled and
   * other non-flat lowland stages use at least 800 m.
   */

  let perceptionMinimumSpan = legacyMinimumSpan

  switch (normalizedTerrain) {
    case 'cobbled':
      perceptionMinimumSpan = Math.max(perceptionMinimumSpan, 800)
      break

    case 'hilly':
      perceptionMinimumSpan = Math.max(perceptionMinimumSpan, 800)
      break

    case 'mountain':
      perceptionMinimumSpan = Math.max(perceptionMinimumSpan, 1500)
      break

    case 'flat':
      perceptionMinimumSpan = Math.max(perceptionMinimumSpan, 600)
      break

    case 'individual_time_trial':
    case 'team_time_trial':
    case 'time_trial':
    case 'prologue':
      perceptionMinimumSpan = Math.max(perceptionMinimumSpan, 500)
      break

    default:
      perceptionMinimumSpan = Math.max(perceptionMinimumSpan, 600)
      break
  }

  // Low-altitude stages always use an absolute zero baseline. This keeps a
  // 100–150 m ridge visually small and a ~600 m climb clearly larger, instead
  // of auto-zooming every stage to roughly the same apparent height.
  if (lowAltitudeStage) {
    const lowAltitudeMinimumSpan =
      normalizedTerrain === 'hilly' ||
      normalizedTerrain === 'cobbled' ||
      normalizedTerrain === 'mountain'
        ? 800
        : 600

    const targetMax = Math.max(
      rawMax * 1.08,
      lowAltitudeMinimumSpan
    )
    const maxElevation = Math.ceil(targetMax / 100) * 100

    return {
      minElevation: 0,
      maxElevation: Math.max(maxElevation, lowAltitudeMinimumSpan),
    }
  }

  // High-altitude stages should not waste most of the card on sea level.
  const targetSpan = Math.max(
    dataSpan * 1.25,
    perceptionMinimumSpan
  )
  const midpoint = (rawMin + rawMax) / 2
  const minElevation = Math.max(
    0,
    Math.floor((midpoint - targetSpan / 2) / 100) * 100
  )
  const maxElevation =
    Math.ceil((midpoint + targetSpan / 2) / 100) * 100

  return {
    minElevation,
    maxElevation: Math.max(maxElevation, minElevation + 100),
  }
}

function getElevationTickValues(minElevation: number, maxElevation: number): number[] {
  const values: number[] = []

  for (let value = maxElevation; value >= minElevation; value -= 100) {
    values.push(value)
  }

  return values
}

function buildStageProfilePath(
  points: StageProfilePoint[],
  width: number,
  height: number,
  padding: { top: number; right: number; bottom: number; left: number },
  terrainType: string | null | undefined,
  minimumVerticalSpanOverride?: number | null
) {
  if (points.length < 2) return ''

  const innerWidth = width - padding.left - padding.right
  const innerHeight = height - padding.top - padding.bottom

  const minKm = Math.min(...points.map((point) => point.km))
  const maxKm = Math.max(...points.map((point) => point.km))

  const { minElevation, maxElevation } = getNiceElevationAxisBounds(
    points,
    terrainType,
    minimumVerticalSpanOverride
  )

  const kmSpan = Math.max(maxKm - minKm, 1)
  const elevationSpan = Math.max(maxElevation - minElevation, 1)

  const coordinates = points.map((point) => {
    const x = padding.left + ((point.km - minKm) / kmSpan) * innerWidth
    const y =
      padding.top +
      innerHeight -
      ((point.elevation_m - minElevation) / elevationSpan) * innerHeight

    return { x, y, km: point.km, elevation_m: point.elevation_m }
  })

  const linePath = coordinates.reduce((path, point, index) => {
    if (index === 0) {
      return `M ${point.x} ${point.y}`
    }

    const previous = coordinates[index - 1]
    const controlX = (previous.x + point.x) / 2

    return `${path} C ${controlX} ${previous.y}, ${controlX} ${point.y}, ${point.x} ${point.y}`
  }, '')

  const areaPath = [
    linePath,
    `L ${coordinates[coordinates.length - 1].x} ${height - padding.bottom}`,
    `L ${coordinates[0].x} ${height - padding.bottom}`,
    'Z',
  ].join(' ')

  return JSON.stringify({
    linePath,
    areaPath,
    coordinates,
    minElevation,
    maxElevation,
    minKm,
    maxKm,
  })
}


/*
 * Visual-only gap scaling for the profile replay.
 *
 * This does not change race data, standings, timing, or backend groups.
 * It only prevents groups with real gaps like +1:18 from being drawn
 * almost on top of the front group.
 */


function getRoadGroupVisualGapKm(gapSeconds: number, currentKm: number, maxKm: number): number {
  if (!Number.isFinite(gapSeconds) || gapSeconds <= 0) return 0

  /*
   * Visual-only road gap spacing.
   * The database km_marker stays unchanged. This only separates markers on the
   * stage profile so a B1/P group with +30–40s does not render as one dot.
   */
  const rawGapKm = gapSeconds * 0.035
  const minimumVisibleGapKm =
    gapSeconds >= 90 ? 2.25 :
    gapSeconds >= 45 ? 1.45 :
    gapSeconds >= 20 ? 0.9 :
    0.35

  const cappedGapKm = Math.min(8, Math.max(minimumVisibleGapKm, rawGapKm))

  /*
   * Near the start, do not push the group fully outside the visible profile.
   * Keep at least a small part of the actual progress visible.
   */
  const earlyRaceCap = currentKm < 8 ? Math.max(0.25, currentKm * 0.65) : cappedGapKm
  const safeGapKm = Math.min(cappedGapKm, earlyRaceCap)

  return Math.max(0, Math.min(safeGapKm, Math.max(0, maxKm)))
}


function getRoadGroupProfileKmFromGap({
  actualKm,
  leaderKm,
  gapSeconds,
  avgSpeedKmh,
  previousGroupKm,
  maxKm,
  backendNormalized = false,
}: {
  actualKm: number
  leaderKm: number
  gapSeconds: number
  avgSpeedKmh?: number
  previousGroupKm?: number | null
  maxKm: number
  backendNormalized?: boolean
}): number {
  if (!Number.isFinite(actualKm)) return 0

  /*
   * V13 visual-only profile spacing.
   *
   * Backend v12 now keeps rider gaps, km movement, Peloton identity, and
   * internal group span stable. The remaining problem is visual: a group with
   * +10 to +25 minutes can still look too close to the leader if the profile
   * marker trusts backend km too much or caps the visible offset too tightly.
   *
   * This function does not rewrite race data. It only places the dot on the
   * stage profile so the marker distance better matches the displayed time gap.
   */
  if (!Number.isFinite(gapSeconds) || gapSeconds <= 0) {
    return Math.max(0, Math.min(maxKm, actualKm))
  }

  const speedKmh = Math.max(22, Math.min(50, Number(avgSpeedKmh ?? 38)))
  const physicalGapKm = (gapSeconds * speedKmh) / 3600

  const minimumVisibleGapKm =
    gapSeconds >= 1500 ? 14.0 :
    gapSeconds >= 1200 ? 11.5 :
    gapSeconds >= 900 ? 9.0 :
    gapSeconds >= 600 ? 6.5 :
    gapSeconds >= 420 ? 4.8 :
    gapSeconds >= 300 ? 3.5 :
    gapSeconds >= 180 ? 2.2 :
    gapSeconds >= 90 ? 1.2 :
    gapSeconds >= 30 ? 0.5 :
    0.15

  const maximumVisibleGapKm = Math.max(
    0.4,
    Math.min(
      // Keep the dot on the visible profile but allow very large gaps to look
      // genuinely far behind, especially around 90–140 km.
      Math.max(0.4, leaderKm - 0.35),
      gapSeconds >= 1500 ? 24.0 :
      gapSeconds >= 1200 ? 20.0 :
      gapSeconds >= 900 ? 16.0 :
      gapSeconds >= 600 ? 12.0 :
      gapSeconds >= 420 ? 9.0 :
      gapSeconds >= 300 ? 7.0 :
      gapSeconds >= 180 ? 5.0 :
      gapSeconds >= 90 ? 3.2 :
      gapSeconds >= 30 ? 1.8 :
      0.8
    )
  )

  const gapKm = Math.min(
    maximumVisibleGapKm,
    Math.max(minimumVisibleGapKm, physicalGapKm)
  )

  let displayKm = leaderKm - gapKm

  if (previousGroupKm !== null && previousGroupKm !== undefined) {
    // Maintain visual order and prevent groups with similar marker positions
    // from drawing on top of each other.
    displayKm = Math.min(displayKm, previousGroupKm - 0.28)
  }

  return Math.max(0, Math.min(maxKm, displayKm))
}


function isTimeTrialLikeStage(
  stage: RaceStage | null | undefined
): boolean {
  if (!stage) return false

  const stageFormat = String(
    (stage as RaceStage & { stage_format?: string | null }).stage_format ?? ''
  ).toLowerCase()

  const values = [
    stageFormat,
    stage.profile_type,
    stage.terrain_type,
    stage.finish_type,
    stage.name,
  ]
    .map((value) => String(value ?? '').toLowerCase())
    .join(' ')

  return (
    values.includes('prologue') ||
    values.includes('individual_time_trial') ||
    values.includes('team_time_trial') ||
    values.includes('individual time trial') ||
    values.includes('team time trial') ||
    values.includes('time_trial')
  )
}

function isTeamTimeTrialLikeStage(
  stage: RaceStage | null | undefined
): boolean {
  if (!stage) return false

  const stageFormat = String(
    (stage as RaceStage & { stage_format?: string | null }).stage_format ?? ''
  ).toLowerCase()

  const values = [
    stageFormat,
    stage.profile_type,
    stage.terrain_type,
    stage.finish_type,
    stage.name,
  ]
    .map((value) => String(value ?? '').toLowerCase())
    .join(' ')

  return (
    values.includes('team_time_trial') ||
    values.includes('team time trial')
  )
}

function isPrologueOrIndividualTimeTrialStage(
  stage: RaceStage | null | undefined
): boolean {
  return isTimeTrialLikeStage(stage) && !isTeamTimeTrialLikeStage(stage)
}




function WeatherCard({ stage }: { stage: RaceStage }) {
  const { t } = useTranslation('raceDetail')
  const v2Reference = getRecord(stage.weather_v2_reference)
  const hasV2Reference =
    v2Reference.status === 'historical_reference_only' &&
    v2Reference.weather_v2_display_only === true
  // Display-only reference never changes stage.weather_snapshot or game engine data.
  const weather = hasV2Reference ? v2Reference : stage.weather_snapshot ?? {}
  const weatherCondition =
    normalizeWeatherCondition(weather.weather_condition) ??
    normalizeWeatherCondition(weather.sky_condition) ??
    normalizeWeatherCondition(weather.condition) ??
    normalizeWeatherCondition(weather.icon_key)
  const conditionLabel = weatherCondition === null
    ? null
    : t(`weather.${weatherCondition === 'partly_cloudy'
      ? 'partlyCloudy'
      : weatherCondition === 'heavy_rain'
        ? 'heavyRain'
        : weatherCondition === 'sunny_windy'
          ? 'sunnyWindy'
          : weatherCondition}`, {
        defaultValue: humanizeCode(weatherCondition),
      })

  // Both generated stage weather and curated stage-profile weather are valid.
  // Curated profiles use temperature_c, wind_kmh and rain_probability_percent;
  // never show their rain *chance* as millimetres of measured precipitation.
  const avgTemp = asNumber(
    (weather.avg_temp_c ?? weather.average_temp_c ?? weather.temperature_c ?? weather.temp_c) as number | string | undefined
  )
  const minTemp = asNumber(
    (weather.avg_min_temp_c ?? weather.min_temp_c) as number | string | undefined
  )
  const maxTemp = asNumber(
    (weather.avg_max_temp_c ?? weather.max_temp_c) as number | string | undefined
  )
  const wind = asNumber(
    (weather.avg_wind_kmh ?? weather.wind_kmh) as number | string | undefined
  )
  const rainMm = asNumber(
    (weather.avg_precip_mm ?? weather.precipitation_mm ?? weather.rain_mm) as number | string | undefined
  )
  const rainChance = asNumber(
    (weather.rain_probability_percent ?? weather.rain_probability_pct ?? weather.rain_chance_percent) as number | string | undefined
  )

  const avgTempLabel = avgTemp === null ? '—' : `${Math.round(avgTemp)}°C`
  const hasMinMax = minTemp !== null && maxTemp !== null
  const minMaxTempLabel = hasMinMax
    ? `${Math.round(minTemp)} / ${Math.round(maxTemp)}°C`
    : null
  const windKmhLabel = wind === null ? '—' : `${Math.round(wind)} km/h`
  const rainMmLabel = rainMm !== null
    ? `${rainMm.toFixed(1)} mm`
    : rainChance !== null
      ? `${Math.round(Math.max(0, Math.min(100, rainChance)))}%`
      : '—'

  if (!hasV2Reference && !hasWeather(stage)) {
    return (
      <div className="w-full rounded-3xl border border-slate-200 bg-white p-6 text-sm text-slate-600 shadow-sm">
        {t('weather.notGenerated')}
      </div>
    )
  }

  return (
    <div className="w-full rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
      <WeatherCancellationNotice stage={stage} compact />
      <div className={isStageWeatherCanceled(stage) ? 'mt-4 flex items-start justify-between gap-4' : 'flex items-start justify-between gap-4'}>
        <div>
          <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
            {t('weather.title')}
          </div>

          {(hasV2Reference || conditionLabel) && (
            <div className="mt-3 text-lg font-semibold text-slate-950">
              {hasV2Reference ? 'Historical local weather' : conditionLabel}
            </div>
          )}
        </div>

        <div className="flex h-14 w-14 items-center justify-center text-4xl leading-none">
          {getWeatherIcon(weatherCondition)}
        </div>
      </div>

      <div className={`mt-5 grid ${hasMinMax ? 'grid-cols-4' : 'grid-cols-3'} gap-x-3 text-xs`}>
        <div className="min-w-0">
          <div className="text-slate-500">{t('weather.average')}</div>
          <div className="mt-1 whitespace-nowrap text-[13px] font-semibold text-slate-950">
            {avgTempLabel}
          </div>
        </div>

        {hasMinMax && (
          <div className="min-w-0">
            <div className="text-slate-500">{t('weather.minMax')}</div>
            <div className="mt-1 whitespace-nowrap text-[12px] font-semibold text-slate-950">
              {minMaxTempLabel}
            </div>
          </div>
        )}

        <div className="min-w-0">
          <div className="text-slate-500">{t('weather.wind')}</div>
          <div className="mt-1 whitespace-nowrap text-[13px] font-semibold text-slate-950">
            {windKmhLabel}
          </div>
        </div>

        <div className="min-w-0">
          <div className="text-slate-500">{t('weather.rain')}</div>
          <div className="mt-1 whitespace-nowrap text-[13px] font-semibold text-slate-950">
            {rainMmLabel}
          </div>
        </div>
      </div>

      {hasV2Reference ? (
        <div className="mt-4 rounded-2xl border border-slate-200 bg-slate-50 px-4 py-3 text-xs leading-5 text-slate-600">
          Historical reference: {String(weather.historical_date ?? '')} (Season {String(weather.game_season ?? '')}).
          NASA POWER modelled local-area weather, not a weather-station measurement.
          Temperature, wind, and rainfall are from an illustrative four-hour local-time sample
          around the scheduled start. This reference is not yet used for race simulation
          or cancellation decisions.
        </div>
      ) : (
        <>
          <StageWeatherRiskNotice stage={stage} />
          <div className="mt-4 rounded-2xl border border-slate-200 bg-slate-50 px-4 py-3 text-xs leading-5 text-slate-600">
            {getStageWeatherDecisionText(stage)}
          </div>
        </>
      )}
    </div>
  )
}
function TerrainBars({ stage }: { stage: RaceStage }) {
  const { t } = useTranslation('raceDetail')
  const rows = [
    [t('stage.flat'), stage.flat_pct],
    [t('stage.hilly'), stage.hilly_pct],
    [t('stage.mountain'), stage.mountain_pct],
    [t('stage.cobbled'), stage.cobbled_pct],
  ] as const

  return (
    <div className="space-y-3">
      {rows.map(([label, value]) => {
        const pct = Math.max(0, Math.min(100, asNumber(value) ?? 0))

        return (
          <div key={label}>
            <div className="mb-1 flex items-center justify-between text-xs text-slate-500">
              <span>{label}</span>
              <span>{pct.toFixed(0)}%</span>
            </div>

            <div className="h-2 overflow-hidden rounded-full bg-slate-100">
              <div className="h-full rounded-full bg-slate-700" style={{ width: `${pct}%` }} />
            </div>
          </div>
        )
      })}
    </div>
  )
}


function TerrainSplitCard({
  terrainSplit,
}: {
  terrainSplit: RaceTerrainSplit
}) {
  const { t } = useTranslation('raceDetail')
  const terrainRows = [
    { label: t('stage.flat'), value: terrainSplit.flat ?? 0 },
    { label: t('stage.hilly'), value: terrainSplit.hilly ?? 0 },
    { label: t('stage.mountain'), value: terrainSplit.mountain ?? 0 },
    { label: t('stage.cobbled'), value: terrainSplit.cobbled ?? 0 },
  ]

  return (
    <div className="w-full rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
      <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
        {t('stage.terrainSplit')}
      </div>

      <div className="mt-4 space-y-3">
        {terrainRows.map((row) => {
          const value = Math.max(0, Math.min(100, asNumber(row.value) ?? 0))

          return (
            <div key={row.label}>
              <div className="mb-1 flex justify-between text-xs text-slate-600">
                <span>{row.label}</span>
                <span>{value.toFixed(0)}%</span>
              </div>

              <div className="h-2 rounded-full bg-slate-100">
                <div
                  className="h-2 rounded-full bg-slate-800"
                  style={{ width: `${value}%` }}
                />
              </div>
            </div>
          )
        })}
      </div>
    </div>
  )
}


function StageWeatherCard({
  stage,
  currentGameDate,
}: {
  stage: RaceStage
  currentGameDate: string | null
}) {
  const { t } = useTranslation('raceDetail')
  if (shouldShowStageWeather(stage.stage_date, currentGameDate)) {
    return <WeatherCard stage={stage} />
  }

  return (
    <div className="w-full rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
      <div className="text-sm font-semibold uppercase tracking-wide text-slate-500">
        {t('weather.title')}
      </div>

      <div className="mt-4 text-sm text-slate-600">
        {t('weather.forecastLater')}
      </div>
    </div>
  )
}


type StageProfileEventPoint = RaceStagePoint & {
  km: number
}


function getStagePointPointsLabel(point: StageProfileEventPoint): string {
  if (point.point_type === 'INTERMEDIATE_SPRINT') return 'Sprint points'
  if (point.point_type === 'BONUS_SPRINT') return 'Bonus sprint bonuses'
  if (point.point_type === 'KOM') return 'KOM points'
  if (point.point_type === 'FINISH') return 'Finish points'
  return 'Points'
}


function getStagePointCounts(points: StageProfileEventPoint[]) {
  return {
    komCount: points.filter((point) => point.point_type === 'KOM').length,
    sprintCount: points.filter(
      (point) =>
        point.point_type === 'INTERMEDIATE_SPRINT' ||
        point.point_type === 'BONUS_SPRINT'
    ).length,
  }
}

function renderScheme(value: unknown): string {
  if (value === null || value === undefined) return '—'

  if (Array.isArray(value)) {
    return value.length ? value.map(String).join(' / ') : '—'
  }

  if (typeof value === 'object') {
    return Object.entries(value as Record<string, unknown>)
      .map(([key, entryValue]) => `${humanizeCode(key)}: ${renderScheme(entryValue)}`)
      .join(' · ')
  }

  return String(value)
}


function getRecord(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return {}
  return value as Record<string, unknown>
}

function arrayOrEmpty<T>(value: unknown): T[] {
  return Array.isArray(value) ? (value as T[]) : []
}

const EMPTY_RACE_FIELD_SUMMARY: RaceFieldSummary = {
  started: 0,
  active: 0,
  dsq: 0,
  dnf: 0,
  dns: 0,
  otl: 0,
  not_classified: 0,
}

function normalizeRaceFieldSummary(value: unknown): RaceFieldSummary {
  const record = getRecord(value)
  const count = (key: keyof RaceFieldSummary) => {
    const parsed = Number(record[key])
    return Number.isFinite(parsed) ? Math.max(0, Math.round(parsed)) : 0
  }

  return {
    started: count('started'),
    active: count('active'),
    dsq: count('dsq'),
    dnf: count('dnf'),
    dns: count('dns'),
    otl: count('otl'),
    not_classified: count('not_classified'),
  }
}

function normalizeFullRaceStandingsPayload(value: unknown): FullRaceStandingsPayload {
  const record = getRecord(value)
  const stageNumber = Number(record.stage_number)

  return {
    race_id: typeof record.race_id === 'string' ? record.race_id : null,
    stage_id: typeof record.stage_id === 'string' ? record.stage_id : null,
    stage_number: Number.isFinite(stageNumber) ? stageNumber : null,
    rows: arrayOrEmpty<RaceFullStandingRow>(record.rows),
    summary: normalizeRaceFieldSummary(record.summary),
  }
}

function normalizeRaceResultsPayload(value: unknown): RaceResultsViewPayload {
  const record = getRecord(value)

  return {
    race_id: typeof record.race_id === 'string' ? record.race_id : null,
    stage_id: typeof record.stage_id === 'string' ? record.stage_id : null,
    stage_results: arrayOrEmpty<RaceStageResultRow>(record.stage_results),
    point_results: arrayOrEmpty<RacePointResultRow>(record.point_results),
    classifications: arrayOrEmpty<RaceClassificationRow>(record.classifications),
    leader_snapshot: getRecord(record.leader_snapshot),
  }
}

function formatRaceClock(seconds?: number | null): string {
  if (seconds === null || seconds === undefined || Number.isNaN(Number(seconds))) {
    return '—'
  }

  const total = Math.max(0, Math.round(Number(seconds)))
  const hours = Math.floor(total / 3600)
  const minutes = Math.floor((total % 3600) / 60)
  const secs = total % 60

  return `${hours}:${String(minutes).padStart(2, '0')}:${String(secs).padStart(2, '0')}`
}


function formatPreciseRaceClock(seconds?: number | null): string {
  if (seconds === null || seconds === undefined || Number.isNaN(Number(seconds))) {
    return '—'
  }

  const totalMilliseconds = Math.max(0, Math.round(Number(seconds) * 1000))
  const wholeSeconds = Math.floor(totalMilliseconds / 1000)
  const milliseconds = totalMilliseconds % 1000
  const hours = Math.floor(wholeSeconds / 3600)
  const minutes = Math.floor((wholeSeconds % 3600) / 60)
  const secs = wholeSeconds % 60

  return `${hours}:${String(minutes).padStart(2, '0')}:${String(secs).padStart(2, '0')}.${String(milliseconds).padStart(3, '0')}`
}

function formatTerrainModelLabel(value: string): string {
  return value.length === 0
    ? value
    : `${value.charAt(0).toUpperCase()}${value.slice(1)}`
}

function formatSignedTerrainValue(value: number, digits = 1): string {
  const prefix = value > 0 ? '+' : ''

  return `${prefix}${value.toFixed(digits)}`
}


function formatGapValue(seconds?: number | null): string {
  if (seconds === null || seconds === undefined || Number.isNaN(Number(seconds))) {
    return '—'
  }

  const total = Math.max(0, Math.round(Number(seconds)))

  if (total === 0) return '0s'
  if (total < 60) return `${total}s`

  const minutes = Math.floor(total / 60)
  const secs = total % 60

  if (minutes < 60) return `${minutes}:${String(secs).padStart(2, '0')}`

  return formatRaceClock(total)
}

function formatStageGap(seconds?: number | null): string {
  if (seconds === null || seconds === undefined) return '—'
  if (Number(seconds) === 0) return 's.t.'
  return `+${formatGapValue(seconds)}`
}

/**
 * Match the stage-results timing convention in general classification:
 * leader = total elapsed time, same-time finishers = s.t., others = +gap.
 * When the backend omits a gap, derive it from cumulative elapsed times.
 */
function formatGeneralClassificationTime(
  row: RaceClassificationRow,
  leaderSeconds: number | null
): string {
  if (row.rank === 1) return formatRaceClock(row.total_time_seconds)
  const explicitGap = row.gap_seconds == null ? null : Number(row.gap_seconds)
  const parsedTime = row.total_time_seconds == null ? null : Number(row.total_time_seconds)
  const calculatedGap = leaderSeconds !== null &&
    parsedTime !== null && Number.isFinite(parsedTime)
      ? Math.max(0, parsedTime - leaderSeconds)
      : null
  const gap = explicitGap !== null && Number.isFinite(explicitGap)
    ? Math.max(0, explicitGap)
    : calculatedGap
  if (gap === 0) return 's.t.'
  if (gap !== null) return `+${formatGapValue(gap)}`
  return formatRaceClock(row.total_time_seconds)
}

function formatClassificationGap(seconds?: number | null): string {
  if (seconds === null || seconds === undefined) return '—'
  if (Number(seconds) === 0) return 's.t.'
  return `+${formatGapValue(seconds)}`
}


function formatResultPoints(points?: number | null): string {
  if (points === null || points === undefined) return '0'
  return String(points)
}

function sortRankedRows<T extends { rank: number | null }>(rows: T[]): T[] {
  return [...rows].sort((a, b) => {
    const rankA = a.rank ?? Number.MAX_SAFE_INTEGER
    const rankB = b.rank ?? Number.MAX_SAFE_INTEGER
    return rankA - rankB
  })
}

const ROAD_REPLAY_NON_PARTICIPATING_STATUSES = new Set([
  'dns',
  'did_not_start',
  'did-not-start',
  'dnf',
  'did_not_finish',
  'did-not-finish',
  'otl',
  'out_of_time_limit',
  'out-of-time-limit',
  'dq',
  'dsq',
  'disqualified',
  'withdrawn',
  'retired',
  'abandoned',
  'out',
])

function isRoadReplayParticipatingStatus(value?: string | null): boolean {
  const normalized = String(value ?? '').trim().toLowerCase()
  if (!normalized) return true
  return !ROAD_REPLAY_NON_PARTICIPATING_STATUSES.has(normalized)
}

function isRoadReplayWithdrawnStatus(value?: string | null): boolean {
  const normalized = String(value ?? '').trim().toLowerCase()
  return normalized === 'dnf' || normalized === 'did_not_finish' ||
    normalized === 'did-not-finish' || normalized === 'withdrawn' ||
    normalized === 'retired' || normalized === 'abandoned'
}

function isDnsLikeStatus(value?: string | null): boolean {
  const normalized = String(value ?? '').trim().toLowerCase()
  return normalized === 'dns' || normalized === 'did_not_start' || normalized === 'did-not-start'
}

function getStageResultStatusReason(row: RaceStageResultRow): string {
  const record = row as unknown as Record<string, unknown>
  const metadata = getRecord(record.metadata)
  const candidates = [
    record.status_reason,
    record.reason,
    record.disqualification_reason,
    record.withdrawal_reason,
    record.dnf_reason,
    metadata.status_reason,
    metadata.reason,
    metadata.disqualification_reason,
    metadata.withdrawal_reason,
    metadata.dnf_reason,
  ]

  for (const candidate of candidates) {
    if (typeof candidate === 'string' && candidate.trim()) return candidate.trim()
  }

  return '—'
}


function getPositiveNumber(value?: number | null): number {
  if (value === null || value === undefined) return 0

  const parsed = Number(value)

  return Number.isFinite(parsed) && parsed > 0 ? parsed : 0
}

function getStageResultPointTotals(
  row: RaceStageResultRow,
  view: StagePointAggregateView
): { points: number; bonusSeconds: number } {
  if (view === 'mountain') {
    return {
      points: getPositiveNumber(row.mountain_points),
      bonusSeconds: 0,
    }
  }

  return {
    points:
      getPositiveNumber(row.finish_points) +
      getPositiveNumber(row.sprint_points),
    bonusSeconds: getPositiveNumber(row.bonus_seconds),
  }
}

type StagePointAggregateSeed = Omit<AggregatedStagePointResultRow, 'rank'> & {
  bestSourceRank: number
}

function getStagePointAggregateKey(
  riderId?: string | null,
  teamId?: string | null,
  riderName?: string | null,
  teamName?: string | null
): string {
  return [
    riderId || 'no-rider-id',
    teamId || 'no-team-id',
    riderName || 'no-rider-name',
    teamName || 'no-team-name',
  ].join('|')
}

function addStagePointAggregateSeed(
  map: Map<string, StagePointAggregateSeed>,
  entry: {
    rider_id: string | null
    team_id: string | null
    rider_name_snapshot: string | null
    team_name_snapshot: string | null
    points_awarded: number
    bonus_seconds_awarded: number
    source_rank: number | null
  }
) {
  if (entry.points_awarded <= 0 && entry.bonus_seconds_awarded <= 0) return

  const key = getStagePointAggregateKey(
    entry.rider_id,
    entry.team_id,
    entry.rider_name_snapshot,
    entry.team_name_snapshot
  )
  const existing = map.get(key)
  const sourceRank = entry.source_rank ?? Number.MAX_SAFE_INTEGER

  if (!existing) {
    map.set(key, {
      rider_id: entry.rider_id,
      team_id: entry.team_id,
      rider_name_snapshot: entry.rider_name_snapshot,
      team_name_snapshot: entry.team_name_snapshot,
      points_awarded: entry.points_awarded,
      bonus_seconds_awarded: entry.bonus_seconds_awarded,
      bestSourceRank: sourceRank,
    })
    return
  }

  existing.points_awarded += entry.points_awarded
  existing.bonus_seconds_awarded += entry.bonus_seconds_awarded
  existing.bestSourceRank = Math.min(existing.bestSourceRank, sourceRank)
}

function rankStagePointAggregates(
  rows: StagePointAggregateSeed[]
): AggregatedStagePointResultRow[] {
  const sortedRows = [...rows].sort((a, b) => {
    if (b.points_awarded !== a.points_awarded) {
      return b.points_awarded - a.points_awarded
    }

    if (b.bonus_seconds_awarded !== a.bonus_seconds_awarded) {
      return b.bonus_seconds_awarded - a.bonus_seconds_awarded
    }

    if (a.bestSourceRank !== b.bestSourceRank) {
      return a.bestSourceRank - b.bestSourceRank
    }

    return String(a.rider_name_snapshot ?? '').localeCompare(
      String(b.rider_name_snapshot ?? '')
    )
  })

  let previousScore: string | null = null
  let previousRank = 0

  return sortedRows.map((row, index) => {
    const score = `${row.points_awarded}|${row.bonus_seconds_awarded}`
    const rank = score === previousScore ? previousRank : index + 1

    previousScore = score
    previousRank = rank

    return {
      rank,
      rider_id: row.rider_id,
      team_id: row.team_id,
      rider_name_snapshot: row.rider_name_snapshot,
      team_name_snapshot: row.team_name_snapshot,
      points_awarded: row.points_awarded,
      bonus_seconds_awarded: row.bonus_seconds_awarded,
    }
  })
}

function aggregateStagePointRowsFromStageResults(
  rows: RaceStageResultRow[],
  view: StagePointAggregateView
): AggregatedStagePointResultRow[] {
  const map = new Map<string, StagePointAggregateSeed>()

  sortRankedRows(rows).forEach((row) => {
    const totals = getStageResultPointTotals(row, view)

    addStagePointAggregateSeed(map, {
      rider_id: row.rider_id,
      team_id: row.team_id,
      rider_name_snapshot: row.rider_name_snapshot,
      team_name_snapshot: row.team_name_snapshot,
      points_awarded: totals.points,
      bonus_seconds_awarded: totals.bonusSeconds,
      source_rank: row.rank,
    })
  })

  return rankStagePointAggregates(Array.from(map.values()))
}

function aggregateStagePointRowsFromPointGates(
  rows: RacePointResultRow[],
  view: StagePointAggregateView
): AggregatedStagePointResultRow[] {
  const map = new Map<string, StagePointAggregateSeed>()
  const pointTypes =
    view === 'mountain'
      ? ['KOM']
      : ['FINISH', 'INTERMEDIATE_SPRINT', 'BONUS_SPRINT']

  rows
    .filter((row) => pointTypes.includes(row.point_type ?? ''))
    .forEach((row) => {
      addStagePointAggregateSeed(map, {
        rider_id: row.rider_id,
        team_id: row.team_id,
        rider_name_snapshot: row.rider_name_snapshot,
        team_name_snapshot: row.team_name_snapshot,
        points_awarded: getPositiveNumber(row.points_awarded),
        bonus_seconds_awarded:
          view === 'sprint' ? getPositiveNumber(row.bonus_seconds_awarded) : 0,
        source_rank: row.rank,
      })
    })

  return rankStagePointAggregates(Array.from(map.values()))
}

function buildAggregatedStagePointRows(
  stageRows: RaceStageResultRow[],
  pointGateRows: RacePointResultRow[],
  view: StagePointAggregateView
): AggregatedStagePointResultRow[] {
  const fromPointGates =
    aggregateStagePointRowsFromPointGates(
      pointGateRows,
      view
    )

  if (fromPointGates.length > 0) {
    return fromPointGates
  }

  return aggregateStagePointRowsFromStageResults(
    stageRows,
    view
  )
}

function getStageResultGapSeconds(
  row: RaceStageResultRow,
  winnerElapsedSeconds: number | null
): number | null {
  if (row.gap_seconds !== null && row.gap_seconds !== undefined) {
    const parsedGap = Number(row.gap_seconds)
    return Number.isFinite(parsedGap) ? Math.max(0, parsedGap) : null
  }

  if (
    winnerElapsedSeconds !== null &&
    row.elapsed_seconds !== null &&
    row.elapsed_seconds !== undefined
  ) {
    const elapsed = Number(row.elapsed_seconds)

    if (Number.isFinite(elapsed)) {
      return Math.max(0, elapsed - winnerElapsedSeconds)
    }
  }

  return null
}

function formatStageResultTime(
  row: RaceStageResultRow,
  winnerElapsedSeconds: number | null
): string {
  if (row.rank === 1) return formatRaceClock(row.elapsed_seconds)

  const gapSeconds = getStageResultGapSeconds(row, winnerElapsedSeconds)

  if (gapSeconds === 0) return 's.t.'
  if (gapSeconds !== null) return `+${formatGapValue(gapSeconds)}`

  return formatRaceClock(row.elapsed_seconds)
}

function getUserParticipantTeams(
  participantTeams: RaceParticipantTeam[],
  viewerTeamIds?: ViewerTeamIdSource
): RaceParticipantTeam[] {
  const viewerIds = normalizeViewerTeamIds(viewerTeamIds)
  if (viewerIds.size === 0) return []

  return participantTeams.filter((team) => isViewerTeamRow(team, viewerIds))
}

function getUserParticipantTeam(
  participantTeams: RaceParticipantTeam[],
  viewerTeamIds?: ViewerTeamIdSource
): RaceParticipantTeam | null {
  return getUserParticipantTeams(participantTeams, viewerTeamIds)[0] ?? null
}

function getUserRiderIdSet(
  participantTeams: RaceParticipantTeam[],
  viewerTeamIds?: ViewerTeamIdSource
): Set<string> {
  const userTeams = getUserParticipantTeams(participantTeams, viewerTeamIds)

  return new Set(
    userTeams
      .flatMap((team) => team.riders)
      .map((rider) => rider.rider_id)
      .filter((value): value is string => Boolean(value))
  )
}

function buildTopRowsWithUserExtras<T extends { rank: number | null }>(
  rows: T[],
  isUserRow: (row: T) => boolean,
  limit = 15
): { topRows: T[]; extraUserRows: T[] } {
  const sortedRows = sortRankedRows(rows)
  const topRows = sortedRows.slice(0, limit)
  const extraUserRows = sortedRows.slice(limit).filter(isUserRow)

  return { topRows, extraUserRows }
}

function EllipsisTableRow({ colSpan }: { colSpan: number }) {
  return (
    <tr className="border-b border-slate-100">
      <td colSpan={colSpan} className="px-3 py-2 text-center text-slate-400">
        …
      </td>
    </tr>
  )
}

function getLeaderSnapshot(race: Race): Record<string, unknown> {
  const raceRecord = race as unknown as Record<string, unknown>
  const direct = getRecord(raceRecord.leaders_snapshot)
  const metadata = getRecord(raceRecord.metadata)
  const fromMetadata = getRecord(metadata.leaders_snapshot)

  return Object.keys(direct).length > 0 ? direct : fromMetadata
}

function getLeaderRow(
  snapshot: Record<string, unknown>,
  key: string
): { name: string; team?: string; value?: string } | null {
  const row = getRecord(snapshot[key])
  const name = typeof row.name === 'string' ? row.name : ''
  const team = typeof row.team === 'string' ? row.team : ''
  const value = typeof row.value === 'string' ? row.value : ''

  if (!name && !team && !value) return null

  return { name, team, value }
}

function RaceLeadersCard({
  race,
  classificationResultsStageId,
}: {
  race: Race
  classificationResultsStageId?: string | null
}) {
  const { t } = useTranslation('raceDetail')
  const [snapshot, setSnapshot] = useState<Record<string, unknown>>(() =>
    getLeaderSnapshot(race)
  )
  const [loading, setLoading] = useState(false)

  useEffect(() => {
    let mounted = true

    async function loadLeaderSnapshot() {
      if (!race.id || !classificationResultsStageId) {
        setSnapshot(getLeaderSnapshot(race))
        return
      }

      setLoading(true)

      const { data, error } = await raceDetailReadRpc('get_race_results_view_v1', {
        p_race_id: race.id,
        p_after_stage_id: classificationResultsStageId,
      })

      if (!mounted) return

      if (error) {
        console.warn('Could not load current race leader snapshot:', error.message)
        setSnapshot(getLeaderSnapshot(race))
      } else {
        const payload = normalizeRaceResultsPayload(data)
        setSnapshot(payload.leader_snapshot)
      }

      setLoading(false)
    }

    loadLeaderSnapshot()

    return () => {
      mounted = false
    }
  }, [race, race.id, classificationResultsStageId])

  const rows = [
    { key: 'general', label: t('leaders.general') },
    { key: 'sprinter', label: t('leaders.sprinter') },
    { key: 'mountain', label: t('leaders.climber') },
    { key: 'young', label: t('leaders.young') },
    { key: 'team', label: t('leaders.team') },
  ]

  return (
    <div className="w-full rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
      <div className="flex items-center justify-between gap-3">
        <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
          {t('leaders.title')}
        </div>

        {loading ? (
          <div className="text-xs text-slate-400">{t('leaders.updating')}</div>
        ) : null}
      </div>

      <div className="mt-4 space-y-3">
        {rows.map((row) => {
          const leader = getLeaderRow(snapshot, row.key)

          return (
            <div
              key={row.key}
              className="flex items-center justify-between gap-3 rounded-2xl border border-slate-200 bg-white px-3 py-2"
            >
              <div className="min-w-0">
                <div className="text-xs text-slate-500">{row.label}</div>

                <div className="truncate text-sm font-semibold text-slate-950">
                  {leader?.name || '—'}
                </div>

                {leader?.team ? (
                  <div className="truncate text-xs text-slate-500">
                    {leader.team}
                  </div>
                ) : (
                  <div className="text-xs text-slate-400">—</div>
                )}
              </div>

              <div className="shrink-0 whitespace-nowrap text-right text-xs font-semibold text-slate-700">
                {leader?.value || '—'}
              </div>
            </div>
          )
        })}
      </div>
    </div>
  )
}

type RaceRewardsEntryOverview = {
  metadata?: JsonObject | null
  race_id?: string | null
  race_class_code?: string | null
  display_name?: string | null
  race_format?: string | null
  target_teams?: number | null
  min_teams?: number | null
  max_teams?: number | null
  min_riders_per_team?: number | null
  max_riders_per_team?: number | null
  applications_open_game_date?: string | null
  applications_close_game_date?: string | null
  applications_open_display?: string | null
  applications_close_display?: string | null
  applications_status?: string | null
  accepted_teams?: number | null
  participant_teams?: number | null
  accepted_application_teams?: number | null
  submitted_application_teams?: number | null
  available_target_slots?: number | null
  available_max_slots?: number | null
  prize_fund_cash?: number | null
  prize_fund_min_cash?: number | null
  prize_fund_max_cash?: number | null
  prize_fund_source?: string | null
  applications_open_season_number?: number | null
  applications_open_month_number?: number | null
  applications_open_day_number?: number | null
  applications_close_season_number?: number | null
  applications_close_month_number?: number | null
  applications_close_day_number?: number | null
  team_list_announcement_game_date?: string | null
  team_list_announcement_display?: string | null
  team_list_announcement_season_number?: number | null
  team_list_announcement_month_number?: number | null
  team_list_announcement_day_number?: number | null
  rider_submission_deadline_game_at?: string | null
  rider_submission_deadline_game_date?: string | null
  rider_submission_deadline_display?: string | null
  rider_submission_deadline_season_number?: number | null
  rider_submission_deadline_month_number?: number | null
  rider_submission_deadline_day_number?: number | null
  existing_application_status?: string | null
}


type RaceApplicationQuote = {
  success?: boolean
  error?: string | null
  message?: string | null
  race_id?: string | null
  club_id?: string | null
  race_name?: string | null
  race_status?: string | null
  applications_status?: string | null
  existing_application_status?: string | null
  race_class_code?: string | null
  race_format?: string | null
  commitment_score?: number | null
  acceptance_score_preview?: number | null
  estimated_acceptance_chance_pct?: number | null
  chance_label?: string | null
  chance_summary?: string | null
  competition_pressure_label?: string | null
  accepted_teams?: number | null
  submitted_application_teams?: number | null
  applied_teams?: number | null
  target_teams?: number | null
  min_teams?: number | null
  max_teams?: number | null
  available_target_slots?: number | null
  available_max_slots?: number | null
  min_riders_per_team?: number | null
  max_riders_per_team?: number | null
  applications_open_label?: string | null
  applications_close_label?: string | null
  team_list_announcement_label?: string | null
  rider_submission_deadline_label?: string | null
  can_apply?: boolean | null
}

type RacePrizeAwardRow = {
  id: string
  race_id: string
  stage_id: string | null
  bucket_key: string
  source_type: string
  classification_type: string | null
  rank: number
  recipient_type: 'team' | 'rider' | string
  rider_id: string | null
  team_id: string | null
  display_name_snapshot: string | null
  team_name_snapshot: string | null
  amount_cash: number
  status: string
}

type RaceRankingAwardRow = {
  id: string
  race_id: string
  stage_id: string | null
  source_type: string
  classification_type: string | null
  rank: number
  rider_id: string | null
  team_id: string | null
  display_name_snapshot: string | null
  team_name_snapshot: string | null
  rider_points: number
  team_points: number
}

type RacePrizeBucketSummaryRow = {
  bucket_key: string
  total_amount_cash: number
}

type RaceRewardsOverviewPayload = {
  race_id?: string | null
  stage_id?: string | null
  entry: RaceRewardsEntryOverview
  prize_awards: RacePrizeAwardRow[]
  ranking_awards: RaceRankingAwardRow[]
  prize_bucket_summary: RacePrizeBucketSummaryRow[]
}

function normalizeRaceRewardsOverview(value: unknown): RaceRewardsOverviewPayload {
  const record = getRecord(value)

  return {
    race_id: typeof record.race_id === 'string' ? record.race_id : null,
    stage_id: typeof record.stage_id === 'string' ? record.stage_id : null,
    entry: getRecord(record.entry) as RaceRewardsEntryOverview,
    prize_awards: arrayOrEmpty<RacePrizeAwardRow>(record.prize_awards),
    ranking_awards: arrayOrEmpty<RaceRankingAwardRow>(record.ranking_awards),
    prize_bucket_summary: arrayOrEmpty<RacePrizeBucketSummaryRow>(
      record.prize_bucket_summary
    ),
  }
}

function formatCash(value?: number | null): string {
  if (value === null || value === undefined || Number.isNaN(Number(value))) return '—'
  const amount = Math.round(Number(value))
  const sign = amount < 0 ? '-' : ''
  return sign + String.fromCharCode(36) + Math.abs(amount).toLocaleString('en-US')
}

function formatGameDateFromParts(
  season?: number | null,
  month?: number | null,
  day?: number | null
): string {
  if (!season || !month || !day) return '—'

  const monthNames = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ]

  const monthLabel = monthNames[month] ?? `Month ${month}`

  return `Season ${season} · ${monthLabel} ${String(day).padStart(2, '0')}`
}

function formatSeasonChipDate(
  seasonNumber?: number | null,
  monthNumber?: number | null,
  dayNumber?: number | null,
  fallback?: string | null
): string {
  const formattedDate = formatGameDateFromParts(seasonNumber, monthNumber, dayNumber)

  if (formattedDate !== '—') return formattedDate

  if (fallback) {
    const match = fallback.match(/(?:S|Season\s*)(\d+)\D+(\d{2})\.(\d{2})/i)

    if (match) {
      const [, season, day, month] = match
      return formatGameDateFromParts(Number(season), Number(month), Number(day))
    }
  }

  return fallback || '—'
}

function formatSeasonChipLabel(value?: string | null): string {
  if (!value) return '—'

  const match = value.match(/^S(\d+)\s+(\d{2})\.(\d{2})$/)

  if (!match) return value

  return `Season ${match[1]} · ${match[2]}.${match[3]}`
}

function getRaceFormatChipLabel(race: Race | null, entry?: RaceRewardsEntryOverview | null): string {
  const category = String(entry?.race_class_code ?? race?.category ?? '')
  const stageCount = Number(race?.stage_count ?? 0)

  if (category.startsWith('2.') || stageCount > 1 || race?.is_stage_race) {
    return stageCount > 1 ? `${stageCount} stages` : 'Stage race'
  }

  return 'One-day race'
}

function formatBucketLabel(value?: string | null): string {
  switch (value) {
    case 'stage_finish':
      return 'Stage finish'
    case 'oneday_finish':
      return 'Race finish'
    case 'final_gc':
      return 'Final GC'
    case 'final_points':
      return 'Final points'
    case 'final_mountain':
      return 'Final mountain'
    case 'final_young':
      return 'Final young rider'
    case 'final_team':
      return 'Final team'
    case 'oneday_team':
      return 'Team result'
    default:
      return value || '—'
  }
}

function formatSourceLabel(value?: string | null): string {
  switch (value) {
    case 'stage_finish':
      return 'Stage finish'
    case 'oneday_finish':
      return 'Race result'
    case 'final_gc':
      return 'Final GC'
    case 'leader_day':
      return 'Leader jersey day'
    default:
      return value || '—'
  }
}

function RaceEntryHeaderSummary({
  race,
  entry,
  acceptedTeamsCount,
}: {
  race?: Race | null
  entry?: RaceRewardsEntryOverview | null
  acceptedTeamsCount?: number | null
}) {
  const { t } = useTranslation('raceDetail')
  const acceptedTeams = acceptedTeamsCount ?? race?.accepted_teams ?? entry?.accepted_teams ?? 0
  const maxTeams = race?.max_teams ?? entry?.max_teams ?? '—'
  const minRidersPerTeam = race?.min_riders_per_team ?? entry?.min_riders_per_team ?? '—'
  const maxRidersPerTeam = race?.max_riders_per_team ?? entry?.max_riders_per_team ?? '—'
  const prizeFundCash = race?.prize_fund_cash ?? entry?.prize_fund_cash ?? null

  const topRowItems = [
    {
      label: t('summary.teams'),
      value: t('summary.acceptedMax', { accepted: acceptedTeams, max: maxTeams }),
    },
    {
      label: t('summary.ridersMinMax'),
      value: `${minRidersPerTeam}–${maxRidersPerTeam}`,
    },
    {
      label: t('summary.prizeFund'),
      value: formatCash(prizeFundCash),
    },
  ]

  return (
    <div className="mt-4 space-y-2">
      <div className="flex flex-wrap gap-2">
        {topRowItems.map((item) => (
          <div
            key={item.label}
            className="rounded-full border border-slate-200 bg-white px-3 py-2 text-xs shadow-sm"
          >
            <span className="font-medium text-slate-500">{item.label}: </span>
            <span className="font-semibold text-slate-950">{item.value}</span>
          </div>
        ))}
      </div>
    </div>
  )
}

function RaceEntryTimeline({race,entry,stages,today,now,acceptedTeams}: {
  race: Race
  entry: RaceRewardsEntryOverview | null
  stages: RaceStage[]
  today: string | null
  now: number | null
  acceptedTeams: number
}) {
  const { t, i18n } = useTranslation('raceDetail')
  const labels = registrationLabels(i18n.resolvedLanguage ?? i18n.language)
  const [showLive, setShowLive] = useState(false)
  const withGameTime = (date: string, exact?: string | null) => {
    // Game timestamps are wall-clock simulation times, never browser-local time.
    const timestamp = exact?.match(/^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?/)
    if (timestamp) {
      const [, year, month, day, hour, minute, second = '00'] = timestamp
      const exactDate = formatGameDateFromParts(Number(year) - 1999, Number(month), Number(day))
      return `${exactDate} · ${hour}:${minute}:${second}`
    }
    return date === '—' ? date : `${date} · 00:00:00`
  }
  const registrationTimeline = race && !isClubApplicationRestrictedRace(race) ? readRegistrationTimelineV2(entry?.metadata) : null
  const preview = typeof window !== 'undefined' && ['localhost','127.0.0.1','[::1]'].includes(window.location.hostname)
    && !registrationTimeline && race && !isClubApplicationRestrictedRace(race) && !acceptedTeams
    && ['open','scheduled','not_open'].includes(entry?.applications_status ?? '')
    ? previewRegistrationSchedule(stages,today,entry?.applications_status==='open',
        entry?.applications_open_season_number && entry?.applications_open_month_number && entry?.applications_open_day_number
          ? [1999+Number(entry.applications_open_season_number),String(entry.applications_open_month_number).padStart(2,'0'),String(entry.applications_open_day_number).padStart(2,'0')].join('-') : null) : null
  function dayStart(season?: number | null, month?: number | null, day?: number | null, fallback?: string | null) {
    const date = season && month && day
      ? [1999 + Number(season), String(month).padStart(2,'0'), String(day).padStart(2,'0')].join('-')
      : fallback?.slice(0,10)
    return date ? parseRegistrationGameTime(date+'T00:00:00') : null
  }
  const bottomRowItems = [
    {
      label: t('summary.applicationsOpen'),
      at: dayStart(
        race?.applications_open_season_number ?? entry?.applications_open_season_number,
        race?.applications_open_month_number ?? entry?.applications_open_month_number,
        race?.applications_open_day_number ?? entry?.applications_open_day_number,
        race?.applications_open_game_date ?? entry?.applications_open_game_date
      ),
      value: withGameTime(formatSeasonChipDate(
        race?.applications_open_season_number ?? entry?.applications_open_season_number,
        race?.applications_open_month_number ?? entry?.applications_open_month_number,
        race?.applications_open_day_number ?? entry?.applications_open_day_number,
        race?.applications_open_display ??
          race?.applications_open_game_date ??
          entry?.applications_open_display ??
          entry?.applications_open_game_date
      )),
    },
    {
      label: t('summary.applicationsClose'),
      at: dayStart(
        race?.applications_close_season_number ?? entry?.applications_close_season_number,
        race?.applications_close_month_number ?? entry?.applications_close_month_number,
        race?.applications_close_day_number ?? entry?.applications_close_day_number,
        race?.applications_close_game_date ?? entry?.applications_close_game_date
      ),
      value: withGameTime(formatSeasonChipDate(
        race?.applications_close_season_number ?? entry?.applications_close_season_number,
        race?.applications_close_month_number ?? entry?.applications_close_month_number,
        race?.applications_close_day_number ?? entry?.applications_close_day_number,
        race?.applications_close_display ??
          race?.applications_close_game_date ??
          entry?.applications_close_display ??
          entry?.applications_close_game_date
      )),
    },
    {
      label: t('summary.teamListAnnouncement'),
      at: dayStart(
        race?.team_list_announcement_season_number ?? entry?.team_list_announcement_season_number,
        race?.team_list_announcement_month_number ?? entry?.team_list_announcement_month_number,
        race?.team_list_announcement_day_number ?? entry?.team_list_announcement_day_number
      ),
      value: withGameTime(formatGameDateFromParts(
        race?.team_list_announcement_season_number ??
          entry?.team_list_announcement_season_number,
        race?.team_list_announcement_month_number ??
          entry?.team_list_announcement_month_number,
        race?.team_list_announcement_day_number ?? entry?.team_list_announcement_day_number
      )),
    },
    {
      label: t('summary.riderSubmissionDeadline'),
      at: parseRegistrationGameTime(entry?.rider_submission_deadline_game_at ?? race?.rider_submission_deadline_game_at) ?? dayStart(
        race?.rider_submission_deadline_season_number ?? entry?.rider_submission_deadline_season_number,
        race?.rider_submission_deadline_month_number ?? entry?.rider_submission_deadline_month_number,
        race?.rider_submission_deadline_day_number ?? entry?.rider_submission_deadline_day_number
      ),
      value: withGameTime(formatGameDateFromParts(
        race?.rider_submission_deadline_season_number ??
          entry?.rider_submission_deadline_season_number,
        race?.rider_submission_deadline_month_number ??
          entry?.rider_submission_deadline_month_number,
        race?.rider_submission_deadline_day_number ??
          entry?.rider_submission_deadline_day_number
      ), entry?.rider_submission_deadline_game_at ?? race?.rider_submission_deadline_game_at),
    },
  ]

  const restricted = isClubApplicationRestrictedRace(race)
  const schedule: Record<string, unknown> | null = registrationTimeline ?? (showLive ? null : preview?.timeline ?? null)
  const time = (at: unknown) => formatRegistrationGameTime(at, i18n.resolvedLanguage ?? i18n.language)
  const starts = stages.flatMap(stage => {
    const date = getStageDateOrFallback(stage, race)
    const clock = getStageStartTimeLabel(stage, race)?.match(/^(\d{1,2}):(\d{2})/)
    const at = date && clock ? parseRegistrationGameTime(date.slice(0,10)+'T'+clock[1].padStart(2,'0')+':'+clock[2]+':00') : null
    return at === null ? [] : [{number:stage.stage_number, at}]
  })
  const first = starts.find(s => Number(s.number) === 1)
  const steps = schedule ? [
    {label:labels.opens, at:parseRegistrationGameTime(schedule.application_open_game_at),value:time(schedule.application_open_game_at)},
    ...(schedule.preliminary_game_at ? [{label:labels.preliminary,at:parseRegistrationGameTime(schedule.preliminary_game_at),value:time(schedule.preliminary_game_at)}] : []),
    {label:labels.closes,at:parseRegistrationGameTime(schedule.application_close_game_at),value:time(schedule.application_close_game_at)},
    {label:labels.final,at:parseRegistrationGameTime(schedule.final_team_list_game_at),value:time(schedule.final_team_list_game_at)},
    {label:labels.preparation,at:parseRegistrationGameTime(schedule.final_team_list_game_at),value:labels.uponAcceptance},
    {label:labels.lock,at:parseRegistrationGameTime(schedule.rider_lock_game_at),value:time(schedule.rider_lock_game_at)},
    {label:labels.start,at:parseRegistrationGameTime(schedule.stage1_start_game_at),value:time(schedule.stage1_start_game_at)}
  ] : [
    ...(restricted ? bottomRowItems.slice(2) : bottomRowItems),
    {label:labels.start,at:first?.at ?? null,value:first ? time(new Date(first.at).toISOString()) : formatSeasonChipDate(null,null,null,race.start_date)}
  ].filter(item => item.value && item.value !== '—')
  if (!steps.length) return null
  const clockNow = now ?? (today ? parseRegistrationGameTime(today.slice(0,10)+'T00:00:00') : null)
  const reached = (at: number | null) => at !== null && clockNow !== null && clockNow >= at
  const active = steps.reduce((last,step,index)=>reached(step.at) ? index : last,-1)
  const lang = (i18n.resolvedLanguage ?? i18n.language).split('-')[0]
  const tactics = ({de:'Taktikschluss',fr:'Clôture des tactiques',es:'Cierre de tácticas',it:'Blocco tattiche',hr:'Zaključavanje taktike',sr:'Zaključavanje taktike',ru:'Блокировка тактики'} as Record<string,string>)[lang] ?? 'Tactics lock'
  return (
    <section className="overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-sm" aria-label={labels.timeline}>
      <div className="flex flex-wrap items-center justify-between gap-2 px-4 py-3">
        <h2 className="text-sm font-semibold text-slate-900">{labels.timeline}</h2>
        <div className="flex items-center gap-3 text-xs text-slate-500">
          {preview && <button type="button" className="rounded-full border border-slate-200 px-3 py-1 font-medium text-slate-700 hover:bg-slate-50"
            onClick={()=>setShowLive(!showLive)}>{showLive ? 'Live · Show preview' : 'Preview · Show live deadlines'}</button>}
          {labels.gameTime}
        </div>
      </div>
      <ol className="grid grid-cols-1 gap-px border-t border-slate-100 bg-slate-100 sm:grid-cols-2 lg:grid-cols-3 xl:grid-flow-col xl:auto-cols-fr xl:grid-cols-none">
        {steps.map((step,i)=>(
          <li key={i} className={`flex min-w-0 items-center gap-1.5 px-2 py-3 ${reached(step.at) ? 'bg-yellow-50' : 'bg-white'}`} aria-current={active===i?'step':undefined}>
            <span className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full border text-xs font-semibold ${reached(step.at)?'border-yellow-400 bg-yellow-300 text-slate-950':'border-slate-200 text-slate-600'}`}>{reached(step.at) ? '✓' : i+1}</span>
            <div className="min-w-0 text-xs leading-5">
              <div className="text-[10px] leading-4 font-medium text-slate-800">{step.label}</div>
              <div className="whitespace-nowrap text-[10px] leading-4 font-bold tabular-nums text-slate-900">{step.value}</div>
            </div>
          </li>
        ))}
      </ol>
      {!restricted && starts.length>0 && <div className="flex gap-5 overflow-x-auto whitespace-nowrap border-t border-slate-100 px-4 py-3 text-xs text-slate-600">
        <span className="font-medium">{tactics}</span>
        {starts.map(s=>{
          const lock = s.at - 3 * 3600000
          return <span key={s.number} className={reached(lock) ? 'rounded bg-yellow-100 px-2 text-slate-900' : ''}>
            {reached(lock) && '✓ '}{t('stage.stageNumber', { stage: s.number })} · <strong className="font-bold tabular-nums">{time(new Date(lock).toISOString())}</strong>
          </span>
        })}
      </div>}
      {!restricted && /^(1|2)\.(1|2|HC|Pro|UWT)$/.test(race.category) && (
        <p className="px-4 pb-3 pt-1 text-[11px] text-slate-500">{t('summary.autoLineupDeadlineNote')}</p>
      )}
    </section>
  )
}

function useRaceRewardsOverview(
  raceId?: string | null,
  selectedStageId?: string | null
) {
  const [payload, setPayload] = useState<RaceRewardsOverviewPayload | null>(null)
  const [loading, setLoading] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)

  useEffect(() => {
    let mounted = true

    async function load() {
      if (!raceId) {
        setPayload(null)
        return
      }

      setLoading(true)
      setErrorMessage(null)

      const { data, error } = await raceDetailReadRpc('get_race_rewards_overview_v1', {
        p_race_id: raceId,
        p_stage_id: selectedStageId ?? null,
      })

      if (!mounted) return

      if (error) {
        setPayload(null)
        setErrorMessage(error.message)
      } else {
        setPayload(normalizeRaceRewardsOverview(data))
      }

      setLoading(false)
    }

    load()

    return () => {
      mounted = false
    }
  }, [raceId, selectedStageId])

  return { payload, loading, errorMessage }
}

type RaceRewardsTotalsPayload = {
  race_id: string
  prize_team_totals: Array<{
    rank: number
    team_id: string
    team_name: string
    total_prize_cash: number
    award_rows: number
    is_viewer_team: boolean
  }>
  ranking_team_totals: Array<{
    rank: number
    team_id: string
    team_name: string
    total_team_points: number
    award_rows: number
    is_viewer_team: boolean
  }>
  ranking_rider_totals: Array<{
    rank: number
    rider_id: string
    team_id: string
    rider_name: string
    team_name: string
    total_rider_points: number
    award_rows: number
    is_viewer_team: boolean
  }>
}

function normalizeRaceRewardsTotalsPayload(
  value: unknown
): RaceRewardsTotalsPayload | null {
  const record = getRecord(value)
  const raceId = typeof record.race_id === 'string' ? record.race_id : ''

  if (!raceId) return null

  return {
    race_id: raceId,
    prize_team_totals: arrayOrEmpty<
      RaceRewardsTotalsPayload['prize_team_totals'][number]
    >(record.prize_team_totals),
    ranking_team_totals: arrayOrEmpty<
      RaceRewardsTotalsPayload['ranking_team_totals'][number]
    >(record.ranking_team_totals),
    ranking_rider_totals: arrayOrEmpty<
      RaceRewardsTotalsPayload['ranking_rider_totals'][number]
    >(record.ranking_rider_totals),
  }
}

type PositionReward = { kind: string; pos: number; prize: number; points: number }
const rewardLabels: Record<string, string[]> = {
  "en": [
    "Rewards by position",
    "Race finish",
    "Per stage",
    "GC leader after each stage",
    "International points",
    "Rider and team each receive the points shown. Final top-three finishes in points, mountains and young rider classifications count separately and can be combined."
  ],
  "de": [
    "Prämien nach Platzierung",
    "Zieleinlauf",
    "Pro Etappe",
    "Gesamtführender nach jeder Etappe",
    "Internationale Punkte",
    "Fahrer und Team erhalten jeweils die angezeigten Punkte. Podestplätze in der Punkte-, Berg- und Nachwuchswertung zählen am Ende der Rundfahrt einzeln und können kombiniert werden."
  ],
  "sr": [
    "Nagrade po plasmanu",
    "Cilj trke",
    "Po etapi",
    "Lider posle svake etape",
    "Međunarodni bodovi",
    "Vozač i tim dobijaju prikazane bodove. Prva tri mesta u konačnom plasmanu po bodovima, na brdima i među mladima boduju se zasebno i sabiraju."
  ],
  "hr": [
    "Nagrade po plasmanu",
    "Cilj utrke",
    "Po etapi",
    "Vodeći nakon svake etape",
    "Međunarodni bodovi",
    "Vozač i tim dobivaju prikazane bodove. Prva tri mjesta u konačnom bodovnom, brdskom i poretku mladih boduju se zasebno i zbrajaju."
  ],
  "es": [
    "Premios por puesto",
    "Llegada",
    "Por etapa",
    "Líder de la general tras cada etapa",
    "Puntos internacionales",
    "El ciclista y el equipo reciben los puntos indicados. Los podios finales de puntos, montaña y jóvenes se acumulan."
  ],
  "it": [
    "Premi per posizione",
    "Arrivo",
    "Per tappa",
    "Leader della generale dopo ogni tappa",
    "Punti internazionali",
    "Corridore e squadra ricevono i punti indicati. I podi finali nelle classifiche a punti, scalatori e giovani si sommano."
  ],
  "fr": [
    "Récompenses par place",
    "Arrivée",
    "Par étape",
    "Leader du général après chaque étape",
    "Points internationaux",
    "Le coureur et son équipe reçoivent chacun les points indiqués. Les podiums finaux des classements par points, de la montagne et des jeunes se cumulent."
  ],
  "ru": [
    "Награды по местам",
    "Финиш гонки",
    "За этап",
    "Лидер общего зачёта после каждого этапа",
    "Международные очки",
    "Гонщик и команда получают по указанному числу очков. Награды за первые три места в итоговом спринтерском, горном и молодёжном зачётах суммируются."
  ]
}

type RaceRewardTotalsView =
  | 'schedule'
  | 'prize_team'
  | 'ranking_team'
  | 'ranking_rider'

function RaceRewardsTotalsPanel({
  raceId,
  viewerTeamId,
}: {
  raceId: string
  viewerTeamId?: string | null
}) {
  const { t, i18n } = useTranslation('raceDetail')
  const [payload, setPayload] = useState<RaceRewardsTotalsPayload | null>(null)
  const [loading, setLoading] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [view, setView] = useState<RaceRewardTotalsView>('schedule')
  const [schedule, setSchedule] = useState<PositionReward[]>([])

  useEffect(() => {
    let cancelled = false

    async function loadRewards() {
      setLoading(true)
      setErrorMessage(null)

      const { data, error } = await raceDetailReadRpc('get_race_rewards_totals_v1', {
        p_race_id: raceId,
        p_viewer_team_id: viewerTeamId ?? null,
      })

      if (cancelled) return

      if (error) {
        setPayload(null)
        setErrorMessage(error.message)
      } else {
        const rows = Array.isArray(data?.position_rewards) ? data.position_rewards : []
        setSchedule(rows)
        setView(rows.length ? 'schedule' : 'prize_team')
        setPayload(normalizeRaceRewardsTotalsPayload(data))
      }

      setLoading(false)
    }

    loadRewards()

    return () => {
      cancelled = true
    }
  }, [raceId, viewerTeamId])

  if (loading) {
    return <div className="text-sm text-slate-500">{t('rewards.loading')}</div>
  }

  if (errorMessage) {
    return <div className="text-sm text-rose-700">{errorMessage}</div>
  }

  if (!payload) {
    return <div className="text-sm text-slate-500">{t('rewards.noData')}</div>
  }

  const [title, finish, stage, leader, international, note] =
    rewardLabels[(i18n.resolvedLanguage || i18n.language || 'en').split('-')[0]] || rewardLabels.en
  const groups: Record<string, string> = {
    oneday_finish: finish, final_gc: t('results.general'), stage_finish: stage, leader_day: leader,
    final_points: t('results.points'), final_mountain: t('results.mountain'),
    final_young: t('results.young'), final_team: t('results.teamClassification'),
    oneday_team: t('results.teamClassification'),
  }
  const rowClass = (row: ViewerTeamComparableRow) =>
    viewerTeamRowClass(row, viewerTeamId)

  return (
    <div>
      <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
        <div className="text-sm text-slate-500">
          {view === 'schedule' ? note : t('rewards.select')}
        </div>

        <select
          value={view}
          onChange={(event) => setView(event.target.value as RaceRewardTotalsView)}
          className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm"
        >
          {schedule.length > 0 && <option value="schedule">{title}</option>}
          <option value="prize_team">{t('rewards.prizeByTeam')}</option>
          <option value="ranking_team">{t('rewards.pointsByTeam')}</option>
          <option value="ranking_rider">{t('rewards.pointsByRider')}</option>
        </select>
      </div>

      <div className="overflow-hidden rounded-2xl border border-slate-200">
        {view === 'schedule' ? (
          <div className="max-h-96 overflow-auto">
            <table className="w-full text-sm tabular-nums">
              <thead className="sticky top-0 bg-slate-50 text-xs uppercase text-slate-600">
                <tr>
                  <th className="px-4 py-3 text-left">#</th>
                  <th className="px-4 py-3 text-right">{t('rewards.prize')}</th>
                  <th className="px-4 py-3 text-right">{international}</th>
                </tr>
              </thead>
              {Object.entries(groups).map(([kind, label]) => {
                const rows = schedule.filter(row => row.kind === kind)
                return rows.length ? (
                  <tbody key={kind}>
                    <tr><th scope="rowgroup" colSpan={3} className="bg-slate-100 px-4 py-2 text-left">{label}</th></tr>
                    {rows.map(row => (
                      <tr key={row.pos} className="border-t border-slate-100">
                        <th scope="row" className="px-4 py-2 text-left font-medium">{row.pos}</th>
                        <td className="px-4 py-2 text-right">{formatCash(row.prize)}</td>
                        <td className="px-4 py-2 text-right">{row.points}</td>
                      </tr>
                    ))}
                  </tbody>
                ) : null
              })}
            </table>
          </div>
        ) : view === 'prize_team' ? (
          <table className="w-full text-sm">
            <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500">
              <tr>
                <th className="px-4 py-3 text-left">#</th>
                <th className="px-4 py-3 text-left">{t('results.team')}</th>
                <th className="px-4 py-3 text-right">{t('rewards.prize')}</th>
              </tr>
            </thead>
            <tbody>
              {payload.prize_team_totals.map((row) => (
                <tr key={row.team_id} className={`border-t border-slate-100 ${rowClass(row)}`}>
                  <td className="px-4 py-3 font-semibold">{row.rank}</td>
                  <td className="px-4 py-3 font-semibold text-slate-950"><CurrentClubName clubId={row.team_id} fallbackName={row.team_name}>{row.team_name}</CurrentClubName></td>
                  <td className="px-4 py-3 text-right font-semibold">
                    {formatCash(row.total_prize_cash)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        ) : view === 'ranking_team' ? (
          <table className="w-full text-sm">
            <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500">
              <tr>
                <th className="px-4 py-3 text-left">#</th>
                <th className="px-4 py-3 text-left">{t('results.team')}</th>
                <th className="px-4 py-3 text-right">{t('rewards.points')}</th>
              </tr>
            </thead>
            <tbody>
              {payload.ranking_team_totals.map((row) => (
                <tr key={row.team_id} className={`border-t border-slate-100 ${rowClass(row)}`}>
                  <td className="px-4 py-3 font-semibold">{row.rank}</td>
                  <td className="px-4 py-3 font-semibold text-slate-950"><CurrentClubName clubId={row.team_id} fallbackName={row.team_name}>{row.team_name}</CurrentClubName></td>
                  <td className="px-4 py-3 text-right font-semibold">
                    {row.total_team_points.toLocaleString()}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        ) : (
          <table className="w-full text-sm">
            <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500">
              <tr>
                <th className="px-4 py-3 text-left">#</th>
                <th className="px-4 py-3 text-left">{t('results.rider')}</th>
                <th className="px-4 py-3 text-left">{t('results.team')}</th>
                <th className="px-4 py-3 text-right">{t('rewards.points')}</th>
              </tr>
            </thead>
            <tbody>
              {payload.ranking_rider_totals.map((row) => (
                <tr key={row.rider_id} className={`border-t border-slate-100 ${rowClass(row)}`}>
                  <td className="px-4 py-3 font-semibold">{row.rank}</td>
                  <td className="px-4 py-3 font-semibold text-slate-950">{row.rider_name}</td>
                  <td className="px-4 py-3 text-slate-600"><CurrentClubName clubId={row.team_id} fallbackName={row.team_name}>{row.team_name}</CurrentClubName></td>
                  <td className="px-4 py-3 text-right font-semibold">
                    {row.total_rider_points.toLocaleString()}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}


function getRaceReportEventMetadataText(
  event: RaceStageReportEvent,
  key: string
): string | null {
  const value = event.metadata?.[key]

  return typeof value === 'string' && value.trim() !== ''
    ? value
    : null
}

function isRaceReportTacticalEvent(event: RaceStageReportEvent): boolean {
  return (
    getRaceReportEventMetadataText(event, 'display_event_type') === 'tactical' ||
    getRaceReportEventMetadataText(event, 'source') ===
      'race_engine_tactical_report_events_v1'
  )
}

function getReportBadgeLabel(eventType: string, event?: RaceStageReportEvent) {
  if (event && isRaceReportTacticalEvent(event)) {
    return 'Tactical'
  }

  switch (eventType) {
    case 'start':
      return 'Start'
    case 'neutral_start':
      return 'Neutral'
    case 'attack':
      return 'Attack'
    case 'breakaway':
      return 'Break'
    case 'sprint':
      return 'Sprint'
    case 'kom':
      return 'KOM'
    case 'catch':
      return 'Catch'
    case 'crash':
      return 'Crash'
    case 'mechanical':
      return 'Mechanical'
    case 'weather':
      return 'Weather'
    case 'split':
      return 'Split'
    case 'finish':
      return 'Finish'
    case 'summary':
      return 'Summary'
    default:
      return 'Event'
  }
}

function getRaceReportTacticalMetaLine(event: RaceStageReportEvent): string | null {
  if (!isRaceReportTacticalEvent(event)) return null

  const phaseNumber = getRaceReportEventMetadataText(event, 'phase_number')
  const commandCode = getRaceReportEventMetadataText(event, 'command_code')
  const stageRole = getRaceReportEventMetadataText(event, 'stage_role')
  const stageTactic = getRaceReportEventMetadataText(event, 'stage_tactic')

  const parts = [
    phaseNumber ? `Phase ${phaseNumber}` : null,
    commandCode ? humanizeCode(commandCode) : null,
    stageRole ? formatRiderRole(stageRole) : null,
    stageTactic ? `Team plan: ${humanizeCode(stageTactic)}` : null,
  ].filter(Boolean)

  return parts.length > 0 ? parts.join(' · ') : null
}

type RaceReportGroupSummary = {
  code: string
  label: string
  size: number | null
  gapSeconds: number | null
}

function getReportEventDotClass(
  eventType: string,
  event?: RaceStageReportEvent
): string {
  if (event && isRaceReportTacticalEvent(event)) {
    return 'bg-violet-500'
  }

  switch (eventType) {
    case 'start':
    case 'neutral_start':
      return 'bg-sky-500'
    case 'attack':
    case 'breakaway':
      return 'bg-orange-500'
    case 'sprint':
      return 'bg-emerald-500'
    case 'kom':
      return 'bg-rose-500'
    case 'crash':
    case 'mechanical':
      return 'bg-amber-500'
    case 'finish':
      return 'bg-indigo-500'
    case 'split':
      return 'bg-yellow-500'
    case 'summary':
      return 'bg-slate-400'
    default:
      return 'bg-slate-400'
  }
}

function getRaceReportEventRowClass(event: RaceStageReportEvent): string {
  return isRaceReportTacticalEvent(event)
    ? 'bg-violet-50/70 hover:bg-violet-50'
    : 'hover:bg-slate-50'
}

function getRaceReportEventTitleClass(event: RaceStageReportEvent): string {
  return isRaceReportTacticalEvent(event)
    ? 'text-violet-950'
    : 'text-slate-950'
}

function getRaceReportEventBadgeClass(event: RaceStageReportEvent): string {
  return isRaceReportTacticalEvent(event)
    ? 'rounded-full border border-violet-200 bg-violet-100 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide text-violet-700'
    : 'text-xs font-medium text-slate-400'
}

function getRaceReportKmLabel(event: RaceStageReportEvent): string {
  if (event.km_marker === null || event.km_marker === undefined) return '—'
  return `${Number(event.km_marker).toFixed(Number(event.km_marker) % 1 === 0 ? 0 : 1)} km`
}

function getRaceReportParticipantLine(event: RaceStageReportEvent): string | null {
  if (event.rider_name_snapshot && event.team_name_snapshot) {
    return `${event.rider_name_snapshot} · ${event.team_name_snapshot}`
  }

  if (event.rider_name_snapshot) return event.rider_name_snapshot
  if (event.team_name_snapshot) return event.team_name_snapshot

  return null
}

function getRaceReportGroupColor(code: string): string {
  switch (code) {
    case 'front_group':
      return 'border-emerald-200 bg-emerald-50 text-emerald-800'
    case 'chase_group':
      return 'border-sky-200 bg-sky-50 text-sky-800'
    case 'main_peloton':
      return 'border-blue-200 bg-blue-50 text-blue-800'
    case 'dropped_group':
      return 'border-orange-200 bg-orange-50 text-orange-800'
    case 'outside_group':
      return 'border-slate-200 bg-slate-50 text-slate-700'
    default:
      return 'border-slate-200 bg-slate-50 text-slate-700'
  }
}

function extractRaceReportGroups(events: RaceStageReportEvent[]): RaceReportGroupSummary[] {
  return events
    .map((event) => {
      const metadata = event.metadata ?? {}
      const code = typeof metadata.group_code === 'string' ? metadata.group_code : null

      if (!code) return null

      return {
        code,
        label: event.title,
        size:
          typeof metadata.group_size === 'number'
            ? metadata.group_size
            : Number.isFinite(Number(metadata.group_size))
              ? Number(metadata.group_size)
              : null,
        gapSeconds:
          typeof metadata.gap_seconds === 'number'
            ? metadata.gap_seconds
            : Number.isFinite(Number(metadata.gap_seconds))
              ? Number(metadata.gap_seconds)
              : null,
      }
    })
    .filter((group): group is RaceReportGroupSummary => group !== null)
    .sort((a, b) => {
      const order = ['front_group', 'chase_group', 'main_peloton', 'dropped_group', 'outside_group']
      return order.indexOf(a.code) - order.indexOf(b.code)
    })
}

function RaceStageReportCard({
  selectedStageId,
  selectedStageName,
}: {
  selectedStageId: string | null
  selectedStageName: string | null
}) {
  const { t } = useTranslation('raceDetail')
  const [events, setEvents] = useState<RaceStageReportEvent[]>([])
  const [loading, setLoading] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)

  useEffect(() => {
    if (!selectedStageId) {
      setEvents([])
      setLoading(false)
      setErrorMessage(null)
      return
    }

    let cancelled = false

    async function loadReport() {
      setLoading(true)
      setErrorMessage(null)

      const { data, error } = await raceDetailReadRpc('get_race_stage_report_v1', {
        p_stage_id: selectedStageId,
      })

      if (cancelled) return

      if (error) {
        setEvents([])
        setErrorMessage(error.message)
        setLoading(false)
        return
      }

      setEvents(Array.isArray(data) ? (data as RaceStageReportEvent[]) : [])
      setLoading(false)
    }

    loadReport()

    return () => {
      cancelled = true
    }
  }, [selectedStageId])

  const groups = extractRaceReportGroups(events)

  return (
    <div className="rounded-3xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="mb-5 flex flex-wrap items-start justify-between gap-4">
        <div>
          <div className="text-xs font-semibold uppercase tracking-[0.18em] text-slate-500">
            {t('report.title')}
          </div>

          <h3 className="mt-1 text-lg font-semibold text-slate-950">
            {selectedStageName ?? t('report.stageReport')}
          </h3>

          <p className="mt-1 text-sm text-slate-500">
            {t('report.description')}
          </p>
        </div>

        <button
          type="button"
          className="rounded-full border border-slate-200 bg-slate-50 px-4 py-2 text-xs font-semibold text-slate-700 hover:bg-slate-100"
        >
          {t('report.watchReplay')}
        </button>
      </div>

      {loading ? (
        <div className="rounded-2xl bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t('report.loading')}
        </div>
      ) : errorMessage ? (
        <div className="rounded-2xl bg-rose-50 px-4 py-6 text-sm text-rose-700">
          {errorMessage}
        </div>
      ) : events.length === 0 ? (
        <div className="rounded-2xl bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t('report.none')}
        </div>
      ) : (
        <div className="grid gap-5 xl:grid-cols-[minmax(0,1.7fr)_minmax(280px,0.8fr)]">
          <div className="overflow-hidden rounded-2xl border border-slate-200">
            <div className="grid grid-cols-[72px_28px_minmax(0,1fr)] border-b border-slate-200 bg-slate-50 px-3 py-2 text-xs font-semibold uppercase tracking-wide text-slate-500">
              <div>{t('report.km')}</div>
              <div />
              <div>{t('report.commentary')}</div>
            </div>

            <div className="divide-y divide-slate-100">
              {events.map((event) => {
                const participantLine = getRaceReportParticipantLine(event)
                const tacticalMetaLine = getRaceReportTacticalMetaLine(event)

                return (
                  <div
                    key={event.id}
                    className={`grid grid-cols-[72px_28px_minmax(0,1fr)] items-start gap-0 px-3 py-2.5 text-sm ${getRaceReportEventRowClass(
                      event
                    )}`}
                  >
                    <div className="pt-0.5 text-xs font-semibold text-slate-500">
                      {getRaceReportKmLabel(event)}
                    </div>

                    <div className="pt-1">
                      <span
                        className={`block h-2.5 w-2.5 rounded-full ${getReportEventDotClass(
                          event.event_type,
                          event
                        )}`}
                        title={getReportBadgeLabel(event.event_type, event)}
                      />
                    </div>

                    <div className="min-w-0">
                      <div className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                        <span
                          className={`text-sm font-semibold ${getRaceReportEventTitleClass(
                            event
                          )}`}
                        >
                          {event.title}
                        </span>

                        <span className={getRaceReportEventBadgeClass(event)}>
                          {getReportBadgeLabel(event.event_type, event)}
                        </span>
                      </div>

                      <div className="mt-0.5 text-sm leading-5 text-slate-700">
                        {event.description}
                      </div>

                      {tacticalMetaLine ? (
                        <div className="mt-1 text-xs font-medium text-violet-700">
                          {tacticalMetaLine}
                        </div>
                      ) : null}

                      {participantLine ? (
                        <div className="mt-0.5 text-xs text-slate-500">
                          {participantLine}
                        </div>
                      ) : null}
                    </div>
                  </div>
                )
              })}
            </div>
          </div>

          <aside className="rounded-2xl border border-slate-200 bg-slate-50 p-4">
            <div className="mb-3">
              <div className="text-xs font-semibold uppercase tracking-[0.16em] text-slate-500">
                {t('report.roadGroups')}
              </div>
              <div className="mt-1 text-sm text-slate-500">
                {t('report.roadGroupsDescription')}
              </div>
            </div>

            {groups.length === 0 ? (
              <div className="rounded-2xl border border-slate-200 bg-white px-3 py-4 text-sm text-slate-500">
                {t('report.noGroups')}
              </div>
            ) : (
              <div className="space-y-2">
                {groups.map((group) => (
                  <div
                    key={group.code}
                    className={`rounded-2xl border px-3 py-3 ${getRaceReportGroupColor(
                      group.code
                    )}`}
                  >
                    <div className="flex items-center justify-between gap-3">
                      <div className="text-sm font-bold">
                        {group.label}
                      </div>

                      <div className="text-xs font-semibold">
                        {group.gapSeconds === 0
                          ? 'Leader'
                          : group.gapSeconds !== null
                            ? `+${formatGapValue(group.gapSeconds)}`
                            : '—'}
                      </div>
                    </div>

                    <div className="mt-1 text-xs opacity-80">
                      {group.size !== null ? `${t('report.riders', { count: group.size })}` : t('report.ridersUnknown')}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </aside>
        </div>
      )}
    </div>
  )
}


type RaceParticipantTeamViewRow = {
  id?: string | null
  race_id?: string | null
  club_id?: string | null
  owner_club_id?: string | null
  participating_club_id?: string | null
  team_id?: string | null
  parent_club_id?: string | null
  club_type?: string | null
  race_team_entry_id?: string | null
  status?: string | null
  club_name?: string | null
  country_code?: string | null
  club_tier?: string | null
  world_tier?: string | number | null
  assigned_riders_count?: number | string | null
  team_name_snapshot?: string | null
  logo_url_snapshot?: string | null
  jersey_url_snapshot?: string | null
  jersey_url?: string | null
  kit_preview_url?: string | null
  kit_image_url?: string | null
  team_jersey_url?: string | null
  ai_kit_preview_url?: string | null
  logo_url?: string | null
  club_logo_url?: string | null
  custom_logo_url?: string | null
  image_logo_url?: string | null
  logo_image_url?: string | null
  team_logo_url?: string | null
  avatar_url?: string | null
  image_url?: string | null
  crest_url?: string | null
  country_code_snapshot?: string | null
  ranking_snapshot?: number | string | null
  competition_display?: string | null
  competition_rank?: number | string | null
  competition_points?: number | string | null
  division_key?: string | null
  riders?: unknown[] | null
  participant_riders?: unknown[] | null
  assigned_riders?: unknown[] | null
  riders_json?: unknown[] | null
  clubs?: Record<string, unknown> | Record<string, unknown>[] | null
}

type RaceParticipantRiderViewRow = {
  id?: string | null
  race_id?: string | null
  team_id?: string | null
  club_id?: string | null
  race_team_entry_id?: string | null
  rider_id?: string | null
  rider_name_snapshot?: string | null
  rider_name?: string | null
  full_name?: string | null
  name?: string | null
  first_name?: string | null
  last_name?: string | null
  display_name?: string | null
  team_name_snapshot?: string | null
  country_code_snapshot?: string | null
  country_code?: string | null
  age_snapshot?: number | string | null
  age?: number | string | null
  is_young_rider?: boolean | null
  start_number?: number | string | null
  race_number?: number | string | null
  bib_number?: number | string | null
  role_snapshot?: string | null
  rider_type?: string | null
  rider_role?: string | null
  role?: string | null
  overall_snapshot?: number | string | null
  overall?: number | string | null
  overall_rating?: number | string | null
  can_view_exact_overall?: boolean | string | null
  overall_range_label?: string | null
  overall_label?: string | null
}

function getJoinedClubRecord(row: RaceParticipantTeamViewRow): Record<string, unknown> {
  if (Array.isArray(row.clubs)) {
    return getRecord(row.clubs[0])
  }

  return getRecord(row.clubs)
}

function getStringField(
  record: Record<string, unknown>,
  keys: string[]
): string | null {
  for (const key of keys) {
    const value = record[key]
    if (typeof value === 'string' && value.trim()) return value.trim()
  }

  return null
}

const TEAM_LOGO_FIELD_KEYS = [
  'custom_logo_url',
  'customLogoUrl',
  'image_logo_url',
  'imageLogoUrl',
  'logo_image_url',
  'logoImageUrl',
  'club_logo_url',
  'clubLogoUrl',
  'team_logo_url',
  'teamLogoUrl',
  'logo_url',
  'logoUrl',
  'logo_url_snapshot',
  'avatar_url',
  'avatarUrl',
  'image_url',
  'imageUrl',
  'crest_url',
  'crestUrl',
  'badge_url',
  'badgeUrl',
  'profile_image_url',
  'profileImageUrl',
  'photo_url',
  'photoUrl',
  'logo_path',
  'logoPath',
  'logo_storage_path',
  'logoStoragePath',
  'custom_logo_path',
  'customLogoPath',
  'image_logo_path',
  'imageLogoPath',
  'logo',
  'avatar',
  'image',
  'crest',
]

const TEAM_LOGO_NESTED_FIELD_KEYS = [
  'url',
  'publicUrl',
  'public_url',
  'signedUrl',
  'signed_url',
  'src',
  'path',
  'fullPath',
  'full_path',
]

const TEAM_JERSEY_FIELD_KEYS = [
  'custom_jersey_url',
  'customJerseyUrl',
  'custom_jersey_image_url',
  'customJerseyImageUrl',
  'jersey_image_url',
  'jerseyImageUrl',
  'jersey_url',
  'jerseyUrl',
  'jersey_url_snapshot',
  'kit_preview_url',
  'kitPreviewUrl',
  'kit_image_url',
  'kitImageUrl',
  'team_jersey_url',
  'teamJerseyUrl',
  'ai_kit_preview_url',
  'aiKitPreviewUrl',
]

const KIT_ONLY_IMAGE_FIELD_KEYS = [
  'image_src',
  'imageSrc',
  'image_data_url',
  'imageDataUrl',
  'generated_image_url',
  'generatedImageUrl',
  'render_url',
  'renderUrl',
  'file_url',
  'fileUrl',
  'preview_url',
  'previewUrl',
  'image_url',
  'imageUrl',
  'url',
  'public_url',
  'publicUrl',
  'path',
]

const TEAM_JERSEY_NESTED_RECORD_KEYS = [
  'config',
  'kit_config',
  'kitConfig',
  'jersey_config',
  'jerseyConfig',
  'kit',
  'jersey',
  'metadata',
]

const TEAM_LOGO_STORAGE_BUCKETS = [
  'team-logos',
  'team_logos',
  'club-logos',
  'club_logos',
  'team-kits',
  'team_kits',
  'club-kits',
  'club_kits',
  'team-jerseys',
  'team_jerseys',
  'jerseys',
  'kits',
  // 'logos/' is a folder inside club-logos, not a bucket.
  'images',
  'public',
]

function getLogoStringFromUnknown(value: unknown): string | null {
  if (typeof value === 'string' && value.trim()) return value.trim()

  if (value && typeof value === 'object' && !Array.isArray(value)) {
    const record = value as Record<string, unknown>

    for (const key of TEAM_LOGO_NESTED_FIELD_KEYS) {
      const nestedValue = record[key]
      if (typeof nestedValue === 'string' && nestedValue.trim()) {
        return nestedValue.trim()
      }
    }
  }

  return null
}

function getPublicStorageLogoUrl(bucket: string, path: string): string | null {
  const cleanBucket = bucket.trim().replace(/^\/+|\/+$/g, '')
  const cleanPath = path.trim().replace(/^\/+/, '')

  if (!cleanBucket || !cleanPath) return null

  const { data } = supabase.storage.from(cleanBucket).getPublicUrl(cleanPath)

  return data.publicUrl || null
}

function normalizeTeamLogoUrl(value?: string | null): string | null {
  const rawValue = value?.trim()
  if (!rawValue) return null

  // HTTPS pages cannot display legacy HTTP image URLs reliably.
  // Prefer secure delivery and use the existing onError fallback if unavailable.
  if (/^http:\/\//i.test(rawValue)) {
    return `https://${rawValue.slice('http://'.length)}`
  }
  if (/^(https:\/\/|data:image\/|blob:)/i.test(rawValue)) return rawValue
  if (rawValue.startsWith('//')) return `https:${rawValue}`

  const storageMatch = rawValue.match(
    /\/storage\/v1\/object\/public\/([^/?#]+)\/([^?#]+)/i
  )

  if (storageMatch) {
    return getPublicStorageLogoUrl(
      decodeURIComponent(storageMatch[1]),
      decodeURIComponent(storageMatch[2])
    )
  }

  const cleanValue = rawValue
    .replace(/^public\//i, '')
    .replace(/^\/+/, '')

  const [possibleBucket, ...pathParts] = cleanValue.split('/')

  if (possibleBucket && pathParts.length > 0 && TEAM_LOGO_STORAGE_BUCKETS.includes(possibleBucket)) {
    return getPublicStorageLogoUrl(possibleBucket, pathParts.join('/'))
  }

  return rawValue
}

function getTeamLogoUrlFromRecord(record: Record<string, unknown>): string | null {
  const canonicalLogoPath = getLogoStringFromUnknown(record.logo_path ?? record.logoPath)
  if (canonicalLogoPath) return resolveClubLogoDisplayUrl(canonicalLogoPath)
  for (const key of TEAM_LOGO_FIELD_KEYS) {
    const rawLogoValue = getLogoStringFromUnknown(record[key])
    if (!rawLogoValue) continue

    const logoUrl = normalizeTeamLogoUrl(rawLogoValue)
    if (!logoUrl) continue

    // A normal clubs.logo_path from Create Club / Customize Team is usually
    // a bare storage path (for example generated/base-<clubId>.png or
    // <clubId>/<file>.png). Treat those as objects in club-logos instead of
    // passing the raw path directly to <img src>.
    const isAbsoluteOrEmbedded =
      /^(https?:\/\/|data:image\/|blob:|\/\/)/i.test(rawLogoValue)

    const hasExplicitStorageBucket =
      TEAM_LOGO_STORAGE_BUCKETS.some((bucket) =>
        rawLogoValue.replace(/^public\//i, '').replace(/^\/+/, '').startsWith(`${bucket}/`)
      )

    const isPublicStorageUrl =
      /\/storage\/v1\/object\/public\//i.test(rawLogoValue)

    if (!isAbsoluteOrEmbedded && !hasExplicitStorageBucket && !isPublicStorageUrl) {
      return resolveClubLogoDisplayUrl(rawLogoValue)
    }

    return logoUrl
  }

  return null
}

function getCurrentClubLogoUrlFromRecord(
  record: Record<string, unknown>
): string | null {
  // public.clubs.logo_path is the canonical CURRENT team logo.
  // Do not allow older/default logo_url/image_url fields to win before it.
  const rawLogoPath = getLogoStringFromUnknown(
    record.logo_path ?? record.logoPath
  )

  if (rawLogoPath) return resolveClubLogoDisplayUrl(rawLogoPath)

  // Legacy/default fields are only fallback when no current logo_path exists.
  return getTeamLogoUrlFromRecord(record)
}

function normalizeTeamJerseyColor(
  value: unknown,
  fallback: string
): string {
  return typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value.trim())
    ? value.trim()
    : fallback
}

function getGenericTeamJerseyDataUrl(
  record: Record<string, unknown>,
  nestedRecords: Record<string, unknown>[]
): string | null {
  const configRecord = nestedRecords.find((nestedRecord) => {
    const mode = getStringField(nestedRecord, ['mode', 'type', 'kind'])
    return mode?.trim().toLowerCase() === 'generic'
  })

  if (!configRecord) return null

  const primaryColor = normalizeTeamJerseyColor(
    configRecord.primary_color ??
      configRecord.primaryColor ??
      record.primary_color ??
      record.primaryColor,
    '#2563eb'
  )
  const secondaryColor = normalizeTeamJerseyColor(
    configRecord.secondary_color ??
      configRecord.secondaryColor ??
      record.secondary_color ??
      record.secondaryColor,
    '#f8fafc'
  )
  const accentColor = normalizeTeamJerseyColor(
    configRecord.accent_color ??
      configRecord.accentColor ??
      record.accent_color ??
      record.accentColor,
    secondaryColor
  )

  const svg = `
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
      <defs>
        <linearGradient id="body" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stop-color="${primaryColor}"/>
          <stop offset="1" stop-color="${accentColor}"/>
        </linearGradient>
        <linearGradient id="shine" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stop-color="#ffffff" stop-opacity="0.05"/>
          <stop offset="0.5" stop-color="#ffffff" stop-opacity="0.32"/>
          <stop offset="1" stop-color="#ffffff" stop-opacity="0.03"/>
        </linearGradient>
      </defs>
      <path d="M176 72 224 44h64l48 28 102 53-46 106-58-27v258H178V204l-58 27-46-106 102-53Z" fill="url(#body)"/>
      <path d="M224 44c6 37 58 37 64 0l48 28c-23 52-137 52-160 0l48-28Z" fill="${secondaryColor}"/>
      <path d="M178 228h156v54H178z" fill="${secondaryColor}" opacity="0.94"/>
      <path d="M178 282h156v18H178z" fill="${accentColor}" opacity="0.95"/>
      <path d="M120 125 74 125l46 106 58-27v-76Z" fill="${secondaryColor}" opacity="0.92"/>
      <path d="M392 125h46l-46 106-58-27v-76Z" fill="${secondaryColor}" opacity="0.92"/>
      <path d="M207 78h98v384h-98z" fill="url(#shine)" opacity="0.55"/>
    </svg>
  `.trim()

  return `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`
}

function getTeamJerseyUrlFromRecord(record: Record<string, unknown>, kitSource = false): string | null {
  const candidates = TEAM_JERSEY_NESTED_RECORD_KEYS
    .map((key) => ({ key, value: getRecord(record[key]) }))
    .filter(({value}) => Object.keys(value).length > 0)
  const nestedRecords = candidates.map(({value}) => value)
  // On kit-specific rows image_url can legitimately be the actual kit,
  // so compare only explicitly designated logo fields in that context.
  const explicitLogo = getLogoStringFromUnknown(record.logo_path ?? record.logoPath ??
    record.logo_url_snapshot ?? record.logo_url ?? record.custom_logo_url ?? record.team_logo_url)
  const knownLogo = explicitLogo ? normalizeTeamLogoUrl(explicitLogo) :
    kitSource ? null : getCurrentClubLogoUrlFromRecord(record)

  // Generic image_url/path fields on club and race records may be LOGOS.
  // Only a known kit source or an explicitly identified kit config may use
  // those fields. Actual jersey-specific fields remain valid everywhere.
  for (const {key, value} of [...candidates, {key:'row', value:record}]) {
    const mode = getStringField(value, ['mode', 'type', 'kind'])?.toLowerCase() ?? ''
    const isKit = kitSource || /^(kit|jersey)(?:_?config)?$/i.test(key) ||
      (key !== 'row' && ['generic','generic_pool','image_url','custom','generated','upload','custom_image'].includes(mode))
    const keys = isKit ? [...TEAM_JERSEY_FIELD_KEYS, ...KIT_ONLY_IMAGE_FIELD_KEYS] : TEAM_JERSEY_FIELD_KEYS
    for (const field of keys) {
      const rawJerseyValue = getLogoStringFromUnknown(value[field])
      const jerseyUrl = raceJerseyAssetUrl(normalizeTeamLogoUrl(rawJerseyValue), knownLogo)
      if (jerseyUrl) return jerseyUrl
    }
  }

  /*
   * The customization page can save a generated kit as
   * team_kits.config = { mode: 'generic', imageSrc: null }.
   * In that case there is no stored bitmap URL, so create a lightweight
   * deterministic SVG from the saved club/kit colors.
   */
  return getGenericTeamJerseyDataUrl(record, nestedRecords)
}

function getRaceParticipantTeamLogoUrl(
  row: RaceParticipantTeamViewRow,
  club: Record<string, unknown>
): string | null {
  // Current public.clubs.logo_path wins. Race snapshots are fallback only.
  return (
    getCurrentClubLogoUrlFromRecord(club) ??
    getTeamLogoUrlFromRecord(row as unknown as Record<string, unknown>)
  )
}

function normalizeBoolean(value: boolean | string | null | undefined): boolean | null {
  if (typeof value === 'boolean') return value
  if (typeof value !== 'string') return null

  const normalized = value.trim().toLowerCase()

  if (['true', 't', 'yes', 'y', '1'].includes(normalized)) return true
  if (['false', 'f', 'no', 'n', '0'].includes(normalized)) return false

  return null
}

function normalizeRaceParticipantRiderRow(
  row: RaceParticipantRiderViewRow,
  fallbackTeamId?: string | null,
  fallbackRaceId?: string | null,
  fallbackTeamName?: string | null,
  fallbackCountryCode?: string | null
): RaceParticipantRider | null {
  const riderId = row.rider_id ?? row.id

  if (!riderId) return null

  const startNumber =
    asNumber(row.start_number) ?? asNumber(row.race_number) ?? asNumber(row.bib_number)
  const overall =
    asNumber(row.overall_snapshot) ?? asNumber(row.overall) ?? asNumber(row.overall_rating)

  return {
    id: row.id ?? riderId,
    race_id: row.race_id ?? fallbackRaceId ?? '',
    team_id: row.team_id ?? row.club_id ?? fallbackTeamId ?? '',
    rider_id: riderId,
    rider_name_snapshot:
      row.rider_name_snapshot ?? row.rider_name ?? row.full_name ?? row.name ?? null,
    rider_full_name: row.full_name ?? row.name ?? row.rider_name ?? null,
    first_name: row.first_name ?? null,
    last_name: row.last_name ?? null,
    display_name: row.display_name ?? row.rider_name ?? row.full_name ?? row.name ?? null,
    team_name_snapshot: row.team_name_snapshot ?? fallbackTeamName ?? null,
    country_code: row.country_code ?? null,
    country_code_snapshot:
      row.country_code_snapshot ?? row.country_code ?? fallbackCountryCode ?? null,
    age_snapshot: asNumber(row.age_snapshot) ?? asNumber(row.age),
    is_young_rider: row.is_young_rider ?? null,
    start_number: startNumber === null ? null : Math.round(startNumber),
    role_snapshot: row.role_snapshot ?? row.rider_type ?? row.rider_role ?? row.role ?? null,
    overall_snapshot: overall,
    can_view_exact_overall: normalizeBoolean(row.can_view_exact_overall),
    overall_range_label: row.overall_range_label ?? row.overall_label ?? null,
  }
}

function getEmbeddedRiderRows(row: RaceParticipantTeamViewRow): unknown[] {
  if (Array.isArray(row.riders)) return row.riders
  if (Array.isArray(row.participant_riders)) return row.participant_riders
  if (Array.isArray(row.assigned_riders)) return row.assigned_riders
  if (Array.isArray(row.riders_json)) return row.riders_json

  return []
}

function getParticipantRiderLeaderPriority(rider: RaceParticipantRider): number {
  const role = rider.role_snapshot?.toLowerCase().trim() ?? ''

  if (
    role === 'leader' ||
    role === 'team leader' ||
    role === 'team_leader' ||
    role === 'gc leader' ||
    role === 'gc_leader' ||
    role === 'captain' ||
    role === 'race captain' ||
    role.includes('leader') ||
    role.includes('captain')
  ) {
    return 0
  }

  return 1
}

function sortParticipantRiders(riders: RaceParticipantRider[]): RaceParticipantRider[] {
  return [...riders].sort((a, b) => {
    const leaderPriorityA = getParticipantRiderLeaderPriority(a)
    const leaderPriorityB = getParticipantRiderLeaderPriority(b)

    if (leaderPriorityA !== leaderPriorityB) {
      return leaderPriorityA - leaderPriorityB
    }

    const overallA = asNumber(a.overall_snapshot) ?? 0
    const overallB = asNumber(b.overall_snapshot) ?? 0

    if (overallA !== overallB) {
      return overallB - overallA
    }

    const numberA = a.start_number ?? Number.MAX_SAFE_INTEGER
    const numberB = b.start_number ?? Number.MAX_SAFE_INTEGER

    if (numberA !== numberB) return numberA - numberB

    return String(a.rider_name_snapshot ?? '').localeCompare(
      String(b.rider_name_snapshot ?? '')
    )
  })
}

function getParticipantTeamTierOrder(team: RaceParticipantTeam): number {
  const tier = team.club_tier?.toLowerCase().replace(/[\s_-]+/g, '') ?? ''

  if (tier.includes('world')) return 1
  if (tier.includes('pro')) return 2
  if (tier.includes('continental')) return 3
  if (tier.includes('amateur')) return 4

  return 99
}

function getParticipantTeamRankValue(team: RaceParticipantTeam): number {
  return (
    asNumber(team.competition_rank) ??
    asNumber(team.ranking_snapshot) ??
    Number.MAX_SAFE_INTEGER
  )
}

function getParticipantTeamPointsValue(team: RaceParticipantTeam): number {
  return asNumber(team.competition_points) ?? 0
}

function getParticipantTeamWorldTierValue(team: RaceParticipantTeam): number {
  const parsed = asNumber(team.world_tier)

  if (parsed !== null) return parsed

  const digits = team.world_tier?.match(/\d+/)?.[0]
  const parsedDigits = digits ? Number(digits) : null

  return Number.isFinite(parsedDigits) ? Number(parsedDigits) : Number.MAX_SAFE_INTEGER
}

function compareParticipantTeamsByRaceOrder(
  left: RaceParticipantTeam,
  right: RaceParticipantTeam
): number {
  const tierA = getParticipantTeamTierOrder(left)
  const tierB = getParticipantTeamTierOrder(right)

  if (tierA !== tierB) return tierA - tierB

  const rankA = getParticipantTeamRankValue(left)
  const rankB = getParticipantTeamRankValue(right)

  if (rankA !== rankB) return rankA - rankB

  const pointsA = getParticipantTeamPointsValue(left)
  const pointsB = getParticipantTeamPointsValue(right)

  if (pointsA !== pointsB) return pointsB - pointsA

  const worldTierA = getParticipantTeamWorldTierValue(left)
  const worldTierB = getParticipantTeamWorldTierValue(right)

  if (worldTierA !== worldTierB) return worldTierA - worldTierB

  return getParticipantTeamName(left).localeCompare(getParticipantTeamName(right))
}

function buildParticipantTeamsForRaceDisplay(
  teams: RaceParticipantTeam[]
): RaceParticipantTeam[] {
  return [...teams]
    .sort(compareParticipantTeamsByRaceOrder)
    .map((team, teamIndex) => {
      const baseStartNumber = teamIndex * 10 + 1
      const riders = sortParticipantRiders(team.riders).map((rider, riderIndex) => ({
        ...rider,
        display_start_number: baseStartNumber + riderIndex,
      }))

      return {
        ...team,
        riders,
        assigned_riders_count: riders.length,
      }
    })
}

function normalizeRaceParticipantTeamViewRow(
  row: RaceParticipantTeamViewRow
): RaceParticipantTeam | null {
  const club = getJoinedClubRecord(row)
  const joinedClubId = getStringField(club, ['id', 'club_id', 'team_id'])
  const raceTeamEntryId = row.race_team_entry_id ?? row.id ?? null
  const ownerClubId = row.owner_club_id ?? row.club_id ?? joinedClubId ?? null
  const participatingClubId = row.participating_club_id ?? row.team_id ?? ownerClubId ?? null
  const clubId = participatingClubId ?? ownerClubId ?? null
  const rawTeamId = participatingClubId ?? row.team_id ?? clubId ?? raceTeamEntryId

  if (!rawTeamId) return null

  const teamId = String(rawTeamId)
  const normalizedClubId = clubId ? String(clubId) : null
  const normalizedOwnerClubId = ownerClubId ? String(ownerClubId) : null
  const normalizedParticipatingClubId = participatingClubId ? String(participatingClubId) : null
  const normalizedRaceTeamEntryId = raceTeamEntryId ? String(raceTeamEntryId) : null
  const clubName =
    row.club_name ??
    row.team_name_snapshot ??
    getStringField(club, ['name', 'club_name', 'display_name', 'team_name']) ??
    null
  const countryCode =
    row.country_code ??
    row.country_code_snapshot ??
    getStringField(club, ['country_code', 'country']) ??
    null
  const clubTier = row.club_tier ?? getStringField(club, ['club_tier', 'tier']) ?? null
  const logoUrl = getRaceParticipantTeamLogoUrl(row, club)
  const raceId = row.race_id ?? ''
  const embeddedRiders = getEmbeddedRiderRows(row)
    .map((riderRow) =>
      normalizeRaceParticipantRiderRow(
        riderRow as RaceParticipantRiderViewRow,
        teamId,
        raceId,
        clubName,
        countryCode
      )
    )
    .filter((rider): rider is RaceParticipantRider => rider !== null)

  return {
    id: normalizedRaceTeamEntryId ?? teamId,
    race_id: raceId,
    team_id: teamId,
    club_id: normalizedClubId,
    owner_club_id: normalizedOwnerClubId,
    participating_club_id: normalizedParticipatingClubId,
    parent_club_id:
      row.parent_club_id ?? getStringField(club, ['parent_club_id']) ?? null,
    club_type:
      row.club_type ?? getStringField(club, ['club_type']) ?? null,
    race_team_entry_id: normalizedRaceTeamEntryId,
    status: row.status ?? 'accepted',
    club_name: clubName,
    country_code: countryCode,
    club_tier: clubTier,
    world_tier:
      row.world_tier === null || row.world_tier === undefined
        ? getStringField(club, ['world_tier'])
        : String(row.world_tier),
    assigned_riders_count: asNumber(row.assigned_riders_count),
    team_name_snapshot: clubName,
    logo_url_snapshot: logoUrl,
    jersey_url_snapshot:
      getTeamJerseyUrlFromRecord(row as unknown as Record<string, unknown>) ??
      getTeamJerseyUrlFromRecord(club),
    primary_color: getStringField(club, ['primary_color']),
    secondary_color: getStringField(club, ['secondary_color']),
    country_code_snapshot: countryCode,
    ranking_snapshot:
      asNumber(row.ranking_snapshot) ?? asNumber(club.ranking as number | string | null),
    competition_display:
      row.competition_display ??
      getStringField(club, ['competition_display', 'division_name', 'league_name']) ??
      undefined,
    competition_rank: asNumber(row.competition_rank) ?? null,
    competition_points: asNumber(row.competition_points) ?? null,
    division_key: row.division_key ?? getStringField(club, ['division_key']) ?? undefined,
    riders: sortParticipantRiders(embeddedRiders),
  }
}

function normalizeRaceParticipantTeamViewRows(rows: unknown): RaceParticipantTeam[] {
  if (!Array.isArray(rows)) return []

  return rows
    .map((row) => normalizeRaceParticipantTeamViewRow(row as RaceParticipantTeamViewRow))
    .filter((team): team is RaceParticipantTeam => team !== null)
    .sort((a, b) =>
      String(getParticipantTeamName(a)).localeCompare(String(getParticipantTeamName(b)))
    )
}

function getParticipantTeamLookupIds(team: RaceParticipantTeam): string[] {
  return Array.from(
    new Set(
      [
        team.participating_club_id,
        team.club_id,
        team.owner_club_id,
        team.parent_club_id,
        team.team_id,
        team.id,
        team.race_team_entry_id,
      ]
        .map((value) => value?.trim())
        .filter((value): value is string => Boolean(value))
    )
  )
}

function isDevelopingParticipantTeam(team: RaceParticipantTeam): boolean {
  const clubType = team.club_type?.trim().toLowerCase() ?? ''
  const participatingClubId = team.participating_club_id?.trim() ?? ''
  const ownerClubId = team.owner_club_id?.trim() ?? ''
  const parentClubId = team.parent_club_id?.trim() ?? ''

  return (
    clubType === 'developing' ||
    Boolean(
      participatingClubId &&
        ownerClubId &&
        participatingClubId !== ownerClubId &&
        (!parentClubId || parentClubId === ownerClubId)
    )
  )
}

/*
 * Developing/U23 squads are part of the parent organization and intentionally
 * use the First Team's visual identity. Keep the U23 club id for riders,
 * results, highlighting and profile navigation, but resolve logo/kit assets
 * from the parent/owner club first.
 */
function getParticipantTeamAssetLookupIds(
  team: RaceParticipantTeam
): string[] {
  const ownAssetIds = [
    team.participating_club_id,
    team.club_id,
    team.team_id,
    team.id,
    team.race_team_entry_id,
  ]

  const organizationAssetIds = [
    team.parent_club_id,
    team.owner_club_id,
  ]

  const orderedIds = isDevelopingParticipantTeam(team)
    ? [...organizationAssetIds, ...ownAssetIds]
    : [...ownAssetIds, ...organizationAssetIds]

  return Array.from(
    new Set(
      orderedIds
        .map((value) => value?.trim())
        .filter((value): value is string => Boolean(value))
    )
  )
}

function getUniqueParticipantTeamIds(teams: RaceParticipantTeam[]): string[] {
  return Array.from(
    new Set(
      teams.flatMap((team) => [
        ...getParticipantTeamLookupIds(team),
        ...getParticipantTeamAssetLookupIds(team),
      ])
    )
  )
}

function getLogoRecordLookupIds(record: Record<string, unknown>): string[] {
  return Array.from(
    new Set(
      ['id', 'club_id', 'team_id']
        .map((key) => getStringField(record, [key]))
        .filter((value): value is string => Boolean(value))
    )
  )
}

function getTeamAssetRowPriority(record: Record<string, unknown>): number {
  const activeValue = record.is_active ?? record.active
  const activeScore = activeValue === true ? 200 : activeValue === false ? 0 : 100
  const name = getStringField(record, ['name', 'kit_name', 'jersey_name'])
    ?.trim()
    .toLowerCase()
  const homeScore = name === 'home' || name === 'default' ? 20 : 0
  const updatedAtRaw = getStringField(record, [
    'updated_at',
    'generated_at',
    'created_at',
  ])
  const updatedAt = updatedAtRaw ? Date.parse(updatedAtRaw) : 0
  const recencyScore = Number.isFinite(updatedAt)
    ? Math.max(0, Math.min(19, Math.floor(updatedAt / 100000000000)))
    : 0

  return activeScore + homeScore + recencyScore
}

function mergeParticipantTeamLogoUrls(
  teams: RaceParticipantTeam[],
  logoRows: unknown,
  kitSource = false
): RaceParticipantTeam[] {
  if (!Array.isArray(logoRows) || logoRows.length === 0) return teams

  const recordsById = new Map<string, Record<string, unknown>>()
  const sortedRows = [...logoRows].sort((left, right) => {
    const leftRecord = getRecord(left)
    const rightRecord = getRecord(right)
    const priorityDiff =
      getTeamAssetRowPriority(leftRecord) - getTeamAssetRowPriority(rightRecord)

    if (priorityDiff !== 0) return priorityDiff

    const leftUpdatedAt = Date.parse(
      getStringField(leftRecord, ['updated_at', 'generated_at', 'created_at']) ?? ''
    )
    const rightUpdatedAt = Date.parse(
      getStringField(rightRecord, ['updated_at', 'generated_at', 'created_at']) ?? ''
    )

    return (Number.isFinite(leftUpdatedAt) ? leftUpdatedAt : 0) -
      (Number.isFinite(rightUpdatedAt) ? rightUpdatedAt : 0)
  })

  sortedRows.forEach((logoRow) => {
    const record = getRecord(logoRow)

    getLogoRecordLookupIds(record).forEach((lookupId) => {
      recordsById.set(lookupId, record)
    })
  })

  return teams.map((team) => {
    const assetRecords = getParticipantTeamAssetLookupIds(team)
      .map((lookupId) => recordsById.get(lookupId))
      .filter(
        (record): record is Record<string, unknown> =>
          Boolean(record)
      )

    /*
     * Resolve logo and jersey independently. A clubs row can contain a logo
     * while the actual jersey lives in team_kits.config or an AI preview row.
     * Stopping at the first existing record caused U23 teams to miss the
     * parent jersey even though that jersey had been loaded.
     */
    const liveLogoUrl =
      assetRecords
        .map((record) => getTeamLogoUrlFromRecord(record))
        .find((value): value is string => Boolean(value)) ?? null

    const liveJerseyUrl =
      assetRecords
        .map((record) => getTeamJerseyUrlFromRecord(record, kitSource))
        .find((value): value is string => Boolean(value)) ?? null

    if (
      (!liveLogoUrl || liveLogoUrl === team.logo_url_snapshot) &&
      (!liveJerseyUrl || liveJerseyUrl === team.jersey_url_snapshot)
    ) {
      return team
    }

    return {
      ...team,
      logo_url_snapshot: liveLogoUrl || team.logo_url_snapshot,
      jersey_url_snapshot: liveJerseyUrl || raceJerseyAssetUrl(team.jersey_url_snapshot, liveLogoUrl || team.logo_url_snapshot),
    }
  })
}

function applyCurrentClubLogosAsSourceOfTruth(
  teams: RaceParticipantTeam[],
  clubRows: Record<string, unknown>[]
): RaceParticipantTeam[] {
  if (clubRows.length === 0) return teams

  const clubRecordById = new Map<string, Record<string, unknown>>()

  clubRows.forEach((clubRecord) => {
    getLogoRecordLookupIds(clubRecord).forEach((lookupId) => {
      clubRecordById.set(lookupId, clubRecord)
    })
  })

  return teams.map((team) => {
    const preferredClubIds = getParticipantTeamAssetLookupIds(team)
      .map((value) => value?.trim())
      .filter((value): value is string => Boolean(value))

    const records = Array.from(new Set(preferredClubIds))
        .map((lookupId) => clubRecordById.get(lookupId))
        .filter((record): record is Record<string, unknown> => Boolean(record))
    const currentClubLogoUrl = records.map(getCurrentClubLogoUrlFromRecord)
      .find((value): value is string => Boolean(value)) ?? null
    const primaryColor = records.map(record => getStringField(record, ['primary_color']))
      .find((value): value is string => Boolean(value)) ?? team.primary_color
    const secondaryColor = records.map(record => getStringField(record, ['secondary_color']))
      .find((value): value is string => Boolean(value)) ?? team.secondary_color
    const backupJersey = records.map(record => getTeamJerseyUrlFromRecord(record))
      .find((value): value is string => Boolean(value)) ?? null
    return {
      ...team,
      logo_url_snapshot: currentClubLogoUrl || team.logo_url_snapshot,
      jersey_url_snapshot: team.jersey_url_snapshot || backupJersey,
      primary_color: primaryColor,
      secondary_color: secondaryColor,
    }
  })
}

async function loadParticipantTeamLogos(
  teams: RaceParticipantTeam[],
  raceId?: string | null,
  onAssetError: () => void = () => {}
): Promise<RaceParticipantTeam[]> {
  let teamsWithLogos = teams

  /*
   * race_participant_teams_v1 can expose a race-team-entry id in fields that
   * look like a team id. public.clubs, however, must be queried with the real
   * club id. Resolve that relationship first from race_team_entries.
   */
  let raceEntryRows: Record<string, unknown>[] = []

  if (raceId) {
    const { data: raceEntryIdentityData, error: raceEntryIdentityError } = await supabase
      .from('race_team_entries')
      .select('*')
      .eq('race_id', raceId)

    if (raceEntryIdentityError) {
      onAssetError()
      console.warn(
        'Could not resolve race participant club ids from race entries:',
        raceEntryIdentityError.message
      )
    } else {
      raceEntryRows = (raceEntryIdentityData ?? []).map((row) => getRecord(row))

      const raceEntryById = new Map<string, Record<string, unknown>>()

      raceEntryRows.forEach((entryRecord) => {
        const entryId = getStringField(entryRecord, ['id', 'race_team_entry_id'])
        if (entryId) raceEntryById.set(entryId, entryRecord)
      })

      teamsWithLogos = teamsWithLogos.map((team) => {
        const candidateEntryIds = [
          team.race_team_entry_id,
          team.id,
          team.team_id,
        ]
          .map((value) => value?.trim())
          .filter((value): value is string => Boolean(value))

        const entryRecord =
          candidateEntryIds
            .map((entryId) => raceEntryById.get(entryId))
            .find(
              (record): record is Record<string, unknown> =>
                Boolean(record)
            ) ?? null

        if (!entryRecord) return team

        const actualParticipatingClubId =
          getStringField(entryRecord, [
            'participating_club_id',
            'club_id',
            'team_id',
          ]) ?? null

        const actualOwnerClubId =
          getStringField(entryRecord, [
            'owner_club_id',
            'parent_club_id',
            'club_id',
          ]) ??
          actualParticipatingClubId

        if (!actualParticipatingClubId && !actualOwnerClubId) {
          return team
        }

        return {
          ...team,
          club_id:
            actualParticipatingClubId ??
            team.club_id,
          participating_club_id:
            actualParticipatingClubId ??
            team.participating_club_id,
          owner_club_id:
            actualOwnerClubId ??
            team.owner_club_id,
          parent_club_id:
            team.parent_club_id ??
            (
              actualOwnerClubId &&
              actualParticipatingClubId &&
              actualOwnerClubId !== actualParticipatingClubId
                ? actualOwnerClubId
                : null
            ),
        }
      })
    }
  }

  const teamIds = getUniqueParticipantTeamIds(teamsWithLogos)

  if (teamIds.length === 0) return teamsWithLogos

  let clubRows: Record<string, unknown>[] = []

  const { data: clubData, error: clubError } = await supabase
    .from('clubs')
    .select('*')
    .in('id', teamIds)

  if (clubError) {
      onAssetError()
    console.warn('Could not load participant club logos:', clubError.message)
  } else {
    clubRows = (clubData ?? []).map((row) => getRecord(row))

    const canonicalClubLogoRows = clubRows.map((clubRecord) => ({
      ...clubRecord,
      custom_logo_url:
        getCurrentClubLogoUrlFromRecord(clubRecord) ??
        getStringField(clubRecord, ['custom_logo_url']) ??
        null,
    }))

    teamsWithLogos = mergeParticipantTeamLogoUrls(
      teamsWithLogos,
      canonicalClubLogoRows
    )
  }

  /*
   * Race-entry snapshots remain a useful historical fallback, but current
   * live kit sources below are allowed to override them.
   */
  if (raceEntryRows.length > 0) {
    teamsWithLogos = mergeParticipantTeamLogoUrls(
      teamsWithLogos,
      raceEntryRows
    )
  }

  /*
   * Do not use maybeSingle/single here. Some AI clubs have several preview
   * generations. The merger deterministically prefers an active/latest row,
   * and still uses the newest available preview when no row is flagged active.
   */
  const { data: aiKitData, error: aiKitError } = await supabase
    .from('ai_team_kit_previews')
    .select('*')
    .in('club_id', teamIds)

  if (aiKitError) {
      onAssetError()
    console.warn('Could not load participant AI jersey previews:', aiKitError.message)
  } else {
    teamsWithLogos = mergeParticipantTeamLogoUrls(teamsWithLogos, aiKitData, true)
  }

  /*
   * User-created and later customized jerseys are stored in team_kits.config,
   * not necessarily as a direct clubs.jersey_url column. Load every matching
   * kit row and let the preferred home/active/latest row win.
   *
   * teamIds includes the parent/owner club of every Developing Team. The asset
   * merger then prefers that parent record for U23 squads, so both squads use
   * the same organization logo and home kit without changing U23 identity.
   */
  const { data: teamKitData, error: teamKitError } = await supabase
    .from('team_kits')
    .select('*')
    .in('team_id', teamIds)

  if (teamKitError) {
      onAssetError()
    console.warn('Could not load participant custom team kits:', teamKitError.message)
  } else {
    const clubRecordById = new Map<string, Record<string, unknown>>()

    clubRows.forEach((clubRecord) => {
      getLogoRecordLookupIds(clubRecord).forEach((lookupId) => {
        clubRecordById.set(lookupId, clubRecord)
      })
    })

    const enrichedTeamKitRows = (teamKitData ?? []).map((teamKitRow) => {
      const kitRecord = getRecord(teamKitRow)
      const teamId = getStringField(kitRecord, ['team_id', 'club_id'])
      const clubRecord = teamId ? clubRecordById.get(teamId) : null

      return {
        ...(clubRecord ?? {}),
        ...kitRecord,
      }
    })

    teamsWithLogos = mergeParticipantTeamLogoUrls(
      teamsWithLogos,
      enrichedTeamKitRows,
      true
    )
  }

  // Other players' clubs are intentionally protected by RLS. Use the same
  // public branding projection as TeamProfilePage for rows not visible here.
  // Fetch only public branding, not private club information.
  const visibleClubIds = new Set(clubRows.map((record) => getStringField(record, ['id'])))
  const missingClubIds = teamIds.filter((id) => !visibleClubIds.has(id))
  if (missingClubIds.length > 0) {
    const { data: publicBranding, error: publicBrandingError } = await supabase
      .from('club_profile_popup_view')
      .select('club_id, logo_path, primary_color, secondary_color, kit_config')
      .in('club_id', missingClubIds)
    if (publicBrandingError) {
      onAssetError()
      console.warn('Could not load public participant branding:', publicBrandingError.message)
    } else {
      clubRows = [...clubRows, ...(publicBranding ?? []).map((row) => getRecord(row))]
    }
  }

  // Some later asset sources contain historical/default logo snapshots.
  // Re-apply public.clubs branding last so a current custom logo can never be
  // replaced by the generic race snapshot/default image.
  teamsWithLogos = applyCurrentClubLogosAsSourceOfTruth(
    teamsWithLogos,
    clubRows
  )

  return teamsWithLogos
}

type ClubNameLookupRow = {
  id: string
  country_code?: string | null
}

type ClubDisplayNameLookupRow = {
  club_id: string
  display_name: string | null
  original_name?: string | null
  full_display_name?: string | null
}

function getParticipantTeamIdentityLookupIds(team: RaceParticipantTeam): string[] {
  return Array.from(
    new Set(
      [team.participating_club_id, team.club_id, team.owner_club_id, team.team_id, team.id]
        .map((value) => value?.trim())
        .filter((value): value is string => Boolean(value))
    )
  )
}

function getFirstMappedValue<T>(ids: string[], map: Map<string, T>): T | null {
  for (const id of ids) {
    const value = map.get(id)
    if (value !== undefined) return value
  }

  return null
}

async function loadParticipantTeamDisplayNames(
  clubIds: string[]
): Promise<Map<string, string>> {
  if (clubIds.length === 0) return new Map()

  const { data, error } = await raceDetailReadRpc('get_club_display_names_v1', {
    p_club_ids: clubIds,
  })

  if (error) {
    console.warn('Could not load participant team display names:', error.message)
    return new Map()
  }

  const displayNameByClubId = new Map<string, string>()

  for (const row of (data ?? []) as ClubDisplayNameLookupRow[]) {
    const clubId = row.club_id?.trim()
    const displayName = row.display_name?.trim()

    if (clubId && displayName) {
      displayNameByClubId.set(clubId, displayName)
    }
  }

  return displayNameByClubId
}

function addTeamIdToSet(teamIds: Set<string>, teamId?: string | null) {
  const normalized = teamId?.trim()
  if (normalized) teamIds.add(normalized)
}

function getDisplayNameForTeamId(
  teamId: string | null | undefined,
  displayNameByClubId: Map<string, string>
): string | null {
  const normalized = teamId?.trim()
  if (!normalized) return null

  return displayNameByClubId.get(normalized) ?? null
}

async function hydrateRaceResultsPayloadDisplayNames(
  payload: RaceResultsViewPayload
): Promise<RaceResultsViewPayload> {
  const teamIds = new Set<string>()

  payload.stage_results.forEach((row) => addTeamIdToSet(teamIds, row.team_id))
  payload.point_results.forEach((row) => addTeamIdToSet(teamIds, row.team_id))
  payload.classifications.forEach((row) => addTeamIdToSet(teamIds, row.team_id))

  if (teamIds.size === 0) return payload

  const displayNameByClubId = await loadParticipantTeamDisplayNames(Array.from(teamIds))
  if (displayNameByClubId.size === 0) return payload

  return {
    ...payload,
    stage_results: payload.stage_results.map((row) => {
      const displayName = getDisplayNameForTeamId(row.team_id, displayNameByClubId)
      return displayName ? { ...row, team_name_snapshot: displayName } : row
    }),
    point_results: payload.point_results.map((row) => {
      const displayName = getDisplayNameForTeamId(row.team_id, displayNameByClubId)
      return displayName ? { ...row, team_name_snapshot: displayName } : row
    }),
    classifications: payload.classifications.map((row) => {
      const displayName = getDisplayNameForTeamId(row.team_id, displayNameByClubId)

      if (!displayName) return row

      return {
        ...row,
        team_name_snapshot: displayName,
        display_name_snapshot:
          row.entity_type === 'team' ? displayName : row.display_name_snapshot,
      }
    }),
  }
}

async function hydrateRacePointResultRowsDisplayNames(
  rows: RacePointResultRow[]
): Promise<RacePointResultRow[]> {
  const teamIds = new Set<string>()
  rows.forEach((row) => addTeamIdToSet(teamIds, row.team_id))

  if (teamIds.size === 0) return rows

  const displayNameByClubId = await loadParticipantTeamDisplayNames(Array.from(teamIds))
  if (displayNameByClubId.size === 0) return rows

  return rows.map((row) => {
    const displayName = getDisplayNameForTeamId(row.team_id, displayNameByClubId)
    return displayName ? { ...row, team_name_snapshot: displayName } : row
  })
}


async function hydrateParticipantTeamCurrentNames(
  teams: RaceParticipantTeam[]
): Promise<RaceParticipantTeam[]> {
  const clubIds = Array.from(
    new Set(teams.flatMap((team) => getParticipantTeamIdentityLookupIds(team)))
  )

  if (clubIds.length === 0) return teams

  const [{ data: clubData, error: clubError }, displayNameByClubId] = await Promise.all([
    supabase
      .from('clubs')
      .select('id, country_code')
      .in('id', clubIds),
    loadParticipantTeamDisplayNames(clubIds),
  ])

  if (clubError) {
    console.warn('Could not load current club countries for race participants:', clubError.message)
  }

  const clubsById = new Map<string, ClubNameLookupRow>()

  for (const row of (clubData ?? []) as ClubNameLookupRow[]) {
    if (row.id) clubsById.set(row.id, row)
  }

  return teams.map((team) => {
    const lookupIds = getParticipantTeamIdentityLookupIds(team)
    const club = getFirstMappedValue(lookupIds, clubsById)

    const currentName = getFirstMappedValue(lookupIds, displayNameByClubId) || getParticipantTeamName(team)
    const currentCountryCode = club?.country_code?.trim() || team.country_code || team.country_code_snapshot

    return {
      ...team,
      club_name: currentName,
      team_name_snapshot: currentName,
      country_code: currentCountryCode,
      country_code_snapshot: currentCountryCode,
      riders: team.riders.map((rider) => ({
        ...rider,
        team_name_snapshot: currentName,
      })),
    }
  })
}

function normalizeRaceParticipantRiderRows(rows: unknown): RaceParticipantRider[] {
  if (!Array.isArray(rows)) return []

  return sortParticipantRiders(
    rows
      .map((row) => normalizeRaceParticipantRiderRow(row as RaceParticipantRiderViewRow))
      .filter((rider): rider is RaceParticipantRider => rider !== null)
  )
}

type RiderNameLookupRow = {
  id: string
  first_name?: string | null
  last_name?: string | null
  display_name?: string | null
  country_code?: string | null
}

function getFullRiderNameFromLookup(row?: RiderNameLookupRow | null): string | null {
  if (!row) return null

  const firstName = row.first_name?.trim() ?? ''
  const lastName = row.last_name?.trim() ?? ''
  const combinedName = `${firstName} ${lastName}`.trim()

  if (combinedName) return combinedName

  return row.display_name?.trim() || null
}

function getRaceParticipantRiderDisplayName(rider: RaceParticipantRider): string {
  const firstName = rider.first_name?.trim() ?? ''
  const lastName = rider.last_name?.trim() ?? ''
  const fullNameFromParts = `${firstName} ${lastName}`.trim()

  return (
    fullNameFromParts ||
    rider.rider_full_name?.trim() ||
    rider.rider_name_snapshot?.trim() ||
    rider.display_name?.trim() ||
    'Unnamed rider'
  )
}

async function hydrateParticipantRiderFullNames(
  riderRows: RaceParticipantRider[]
): Promise<RaceParticipantRider[]> {
  const riderIds = Array.from(
    new Set(
      riderRows
        .map((rider) => rider.rider_id?.trim())
        .filter((value): value is string => Boolean(value))
    )
  )

  if (riderIds.length === 0) return riderRows

  const { data, error } = await supabase
    .from('riders')
    .select('id, first_name, last_name, display_name, country_code')
    .in('id', riderIds)

  if (error) {
    console.warn('Could not load full rider names for race participants:', error.message)
    return riderRows
  }

  const namesByRiderId = new Map<string, string>()

  for (const row of (data ?? []) as RiderNameLookupRow[]) {
    const fullName = getFullRiderNameFromLookup(row)
    if (row.id && fullName) namesByRiderId.set(row.id, fullName)
  }

  const lookupByRiderId = new Map<string, RiderNameLookupRow>()

  for (const row of (data ?? []) as RiderNameLookupRow[]) {
    if (row.id) lookupByRiderId.set(row.id, row)
  }

  return riderRows.map((rider) => {
    const lookup = lookupByRiderId.get(rider.rider_id) ?? null
    const fullName = lookup ? getFullRiderNameFromLookup(lookup) : null

    if (!fullName && !lookup) return rider

    return {
      ...rider,
      first_name: lookup?.first_name ?? rider.first_name ?? null,
      last_name: lookup?.last_name ?? rider.last_name ?? null,
      display_name: fullName ?? rider.display_name ?? null,
      rider_name_snapshot: fullName ?? rider.rider_name_snapshot,
      rider_full_name: fullName ?? rider.rider_full_name ?? null,
      country_code: lookup?.country_code?.trim() || rider.country_code || null,
    }
  })
}


async function hydrateStageResultFullNames(
  stageRows: RaceStageResultRow[]
): Promise<RaceStageResultRow[]> {
  const riderIds = Array.from(
    new Set(
      stageRows
        .map((row) => row.rider_id?.trim())
        .filter((value): value is string => Boolean(value))
    )
  )

  if (riderIds.length === 0) return stageRows

  const { data, error } = await supabase
    .from('riders')
    .select('id, first_name, last_name, display_name')
    .in('id', riderIds)

  if (error) {
    console.warn('Could not load full rider names for stage results:', error.message)
    return stageRows
  }

  const namesByRiderId = new Map<string, string>()

  for (const row of (data ?? []) as RiderNameLookupRow[]) {
    const fullName = getFullRiderNameFromLookup(row)
    if (row.id && fullName) namesByRiderId.set(row.id, fullName)
  }

  return stageRows.map((row) => {
    const fullName = row.rider_id ? namesByRiderId.get(row.rider_id) ?? null : null

    if (!fullName) return row

    return {
      ...row,
      full_name: fullName,
      rider_full_name: fullName,
      display_name: fullName,
    }
  })
}

function attachRidersToParticipantTeams(
  teams: RaceParticipantTeam[],
  riderRows: RaceParticipantRider[]
): RaceParticipantTeam[] {
  const ridersByTeamId = new Map<string, RaceParticipantRider[]>()

  for (const rider of riderRows ?? []) {
    const lookupIds = Array.from(
      new Set(
        [rider.team_id]
          .map((value) => value?.trim())
          .filter((value): value is string => Boolean(value))
      )
    )

    for (const lookupId of lookupIds) {
      const teamRiders = ridersByTeamId.get(lookupId) ?? []
      teamRiders.push(rider)
      ridersByTeamId.set(lookupId, teamRiders)
    }
  }

  const matchedRiderIds = new Set<string>()

  const teamsWithRiders = teams.map((team) => {
    const lookupIds = Array.from(
      new Set(
        [
          team.participating_club_id,
          team.club_id,
          team.owner_club_id,
          team.team_id,
          team.id,
          team.race_team_entry_id,
        ]
          .map((value) => value?.trim())
          .filter((value): value is string => Boolean(value))
      )
    )

    const matchedRidersById = new Map<string, RaceParticipantRider>()

    for (const lookupId of lookupIds) {
      const matchedRiders = ridersByTeamId.get(lookupId) ?? []

      for (const rider of matchedRiders) {
        matchedRidersById.set(rider.id ?? rider.rider_id, rider)
        matchedRiderIds.add(rider.id ?? rider.rider_id)
      }
    }

    const currentTeamName = getParticipantTeamName(team)
    const riders = sortParticipantRiders(
      Array.from(matchedRidersById.values()).map((rider) => ({
        ...rider,
        team_name_snapshot: currentTeamName,
      }))
    )

    return {
      ...team,
      club_name: currentTeamName,
      team_name_snapshot: currentTeamName,
      riders,
      assigned_riders_count: riders.length,
    }
  })

  const missingRiders = (riderRows ?? []).filter(
    (rider) => !matchedRiderIds.has(rider.id ?? rider.rider_id)
  )

  const sortTeamsByRaceOrder = (
    participantTeams: RaceParticipantTeam[]
  ): RaceParticipantTeam[] =>
    [...participantTeams].sort(compareParticipantTeamsByRaceOrder)

  if (missingRiders.length === 0) return sortTeamsByRaceOrder(teamsWithRiders)

  const missingRidersByTeamId = new Map<string, RaceParticipantRider[]>()

  for (const rider of missingRiders) {
    const teamKey =
      rider.team_id?.trim() ||
      rider.team_name_snapshot?.trim() ||
      `unknown-team-${rider.race_id || 'race'}`

    const teamRiders = missingRidersByTeamId.get(teamKey) ?? []
    teamRiders.push(rider)
    missingRidersByTeamId.set(teamKey, teamRiders)
  }

  const syntheticTeams: RaceParticipantTeam[] = Array.from(
    missingRidersByTeamId.entries()
  ).map(([teamKey, teamRiders]) => {
    const firstRider = teamRiders[0]
    const teamName =
      firstRider?.team_name_snapshot?.trim() ||
      'Race team'
    const teamId = firstRider?.team_id?.trim() || teamKey
    const raceId = firstRider?.race_id ?? teams[0]?.race_id ?? ''

    return {
      id: teamId,
      race_id: raceId,
      team_id: teamId,
      club_id: isUuid(teamId) ? teamId : null,
      owner_club_id: isUuid(teamId) ? teamId : null,
      participating_club_id: isUuid(teamId) ? teamId : null,
      parent_club_id: null,
      club_type: null,
      race_team_entry_id: null,
      status: 'accepted',
      club_name: teamName,
      country_code: null,
      club_tier: null,
      world_tier: null,
      assigned_riders_count: teamRiders.length,
      team_name_snapshot: teamName,
      logo_url_snapshot: null,
      jersey_url_snapshot: null,
      country_code_snapshot: null,
      ranking_snapshot: null,
      competition_display: 'Race participant',
      competition_rank: null,
      competition_points: null,
      division_key: null,
      riders: sortParticipantRiders(
        teamRiders.map((rider) => ({
          ...rider,
          team_name_snapshot: teamName,
        }))
      ),
    }
  })

  return sortTeamsByRaceOrder([...teamsWithRiders, ...syntheticTeams])
}

function formatCompetitionName(value?: string | number | null): string | null {
  if (value === null || value === undefined) return null

  const raw = String(value).trim()
  if (!raw) return null

  const normalized = raw.toLowerCase().replace(/[-_\s]+/g, '')

  switch (normalized) {
    case 'worldteam':
    case 'worldtour':
      return 'World Team'
    case 'proteam':
      return 'Pro Team'
    case 'proteama':
      return 'Pro Team A'
    case 'proteamb':
      return 'Pro Team B'
    case 'proteams':
      return 'Pro Team S'
    case 'continental':
    case 'continentalteam':
      return 'Continental Team'
    case 'development':
    case 'developmentteam':
      return 'Development Team'
    case 'amateur':
    case 'amateurteam':
      return 'Amateur Team'
    default:
      return raw
        .replace(/_/g, ' ')
        .replace(/-/g, ' ')
        .replace(/\b\w/g, (char) => char.toUpperCase())
  }
}

function getParticipantCompetitionLabel(team: RaceParticipantTeam): string {
  return (
    team.competition_display?.trim() ||
    formatCompetitionName(team.club_tier) ||
    formatCompetitionName(team.world_tier) ||
    'Competition —'
  )
}

function getRiderOverallDisplay(rider: RaceParticipantRider): string {
  const overall = asNumber(rider.overall_snapshot)

  if (rider.can_view_exact_overall && overall !== null) {
    return `OVR ${Math.round(overall)}`
  }

  return rider.overall_range_label ?? 'OVR —'
}

function RaceFavoritesBox({
  favorites,
  loading,
  error,
  displayStartNumberByRiderId,
  onOpenRiderProfile,
  onRetry,
}: {
  favorites: RaceFavoriteRow[]
  loading: boolean
  error: string | null
  displayStartNumberByRiderId: Map<string, number>
  onOpenRiderProfile: (riderId: string) => void
  onRetry: () => void
}) {
  const { t } = useTranslation('raceDetail')
  if (loading) {
    return (
      <section className="mb-4 rounded-2xl border border-sky-100 bg-sky-50/70 p-4 shadow-sm">
        <div className="text-sm font-semibold text-sky-950">
          Calculating race favorites...
        </div>
        <div className="mt-1 text-xs text-sky-700">
          Based on rider skills, selected race role and this season results.
        </div>
      </section>
    )
  }

  if (error) {
    return (
      <section className="mb-4 rounded-2xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-800 shadow-sm">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <span>Race favorites are temporarily unavailable.</span>
          <button
            type="button"
            onClick={onRetry}
            className="rounded-lg border border-amber-300 bg-white px-3 py-1.5 font-semibold text-amber-900 hover:bg-amber-100"
          >
            Try again
          </button>
        </div>
      </section>
    )
  }

  if (favorites.length === 0) {
    return null
  }

  return (
    <section className="mb-4 overflow-hidden rounded-2xl border border-sky-100 bg-gradient-to-r from-sky-50 via-white to-white shadow-sm">
      <div className="border-b border-sky-100 px-4 py-3">
        <div className="flex flex-col gap-1 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <div className="text-sm font-semibold text-sky-950">
              {t('participants.topFavorites')}
            </div>
            <div className="text-xs text-sky-700">
              {t('participants.favoritesDescription')}
            </div>
          </div>

        </div>
      </div>

      <div className="grid gap-2 p-3 lg:grid-cols-5">
        {favorites.map((favorite) => {
          const rank = asNumber(favorite.favorite_rank)
          const startNumber =
            (favorite.rider_id
              ? displayStartNumberByRiderId.get(favorite.rider_id) ?? null
              : null) ?? asNumber(favorite.start_number)
          const riderName = favorite.rider_name?.trim() || t('participants.unknownRider')
          const teamName = favorite.team_name?.trim() || t('participants.teamFallback')
          const roleLabel = formatRiderRole(favorite.role_snapshot)

          return (
            <button
              key={`${favorite.rider_id ?? riderName}-${rank ?? 0}`}
              type="button"
              onClick={() => {
                if (favorite.rider_id) onOpenRiderProfile(favorite.rider_id)
              }}
              className="group rounded-xl border border-slate-200 bg-white p-3 text-left shadow-sm transition hover:-translate-y-0.5 hover:border-sky-200 hover:shadow"
            >
              <div className="mb-2 flex items-center justify-between gap-2">
                <span className="inline-flex h-7 w-7 items-center justify-center rounded-full bg-sky-100 text-xs font-bold text-sky-800">
                  {rank ? rank : '—'}
                </span>

                <span className="rounded-full bg-slate-100 px-2 py-1 text-[10px] font-semibold text-slate-600">
                  {startNumber ? `#${startNumber}` : t('participants.noNumber')}
                </span>
              </div>

              <div className="truncate text-sm font-semibold text-slate-950 transition group-hover:text-sky-800">
                {riderName}
              </div>

              <div className="mt-1 flex min-w-0 items-center gap-1.5 text-xs text-slate-500">
                <SmallCountryFlag code={favorite.country_code} />
                <span className="truncate"><CurrentClubName fallbackName={teamName}>{teamName}</CurrentClubName></span>
              </div>

              <div className="mt-2 flex flex-wrap items-center gap-1.5 text-[10px] font-semibold">
                <span className="rounded-full bg-slate-100 px-2 py-1 text-slate-600">
                  {roleLabel}
                </span>
              </div>
            </button>
          )
        })}
      </div>
    </section>
  )
}


type NationalRiderClubKit = {
  clubId: string
  teamName: string
  jerseyUrl: string | null
}

function isWorldRoadChampionshipRace(race: Race): boolean {
  // Some archived race records omit the metadata flag even though the dedicated
  // championship edition still exists. Name is an intentional fallback.
  return race.metadata?.world_road_championship === true ||
    race.metadata?.world_road_championship === 'true' ||
    Boolean(race.metadata?.world_road_championship_edition_id) ||
    /^World Road Championship Grand Finale$/i.test(race.name ?? '')
}

function isNationalChampionshipRace(race: Race): boolean {
  const metadata = getRecord(race.metadata)
  return (
    ['NC', 'NCQ'].includes(race.category?.trim().toUpperCase() ?? '') ||
    metadata.national_championship === true ||
    metadata.national_championship === 'true' ||
    metadata.individual_only === true ||
    /\bNational (?:Road Championship|Qualification)\b/i.test(race.name ?? '')
  )
}

export function NationalRiderJerseyStrip({
  url,
  name,
}: {
  url: string | null | undefined
  name: string
}): JSX.Element {
  const preferredUrl = raceJerseyAssetUrl(url) || NATIONAL_FREE_AGENT_JERSEY_URL
  const { imageUrl, handleError, imageFailed } = useResilientRaceAsset(preferredUrl, NATIONAL_FREE_AGENT_JERSEY_URL, true)
  const [loadedUrl, setLoadedUrl] = useState<string | null>(null)
  const ready = Boolean(imageUrl && !imageFailed && loadedUrl === imageUrl)

  return (
    <div
      data-race-jersey-strip="true"
      className="group relative h-9 w-full min-w-[150px] max-w-[240px] overflow-hidden rounded-lg border border-slate-200 bg-white shadow-sm"
      title={name}
    >
      {imageUrl && !imageFailed && <img
        key={imageUrl}
        src={imageUrl}
        alt=""
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 h-full w-full scale-[5] object-contain opacity-95 transition-transform duration-500 ease-out group-hover:scale-[5.2] group-focus-visible:scale-[5.2]"
        style={{ objectPosition: '50% 37%', transformOrigin: '50% 37%' }}
        loading="lazy"
        referrerPolicy="no-referrer"
        onLoad={() => setLoadedUrl(imageUrl)}
        onError={() => { setLoadedUrl(null); handleError() }}
      />}
      <RaceJerseyArtworkOverlay name={name} />
      {!ready && <span className="pointer-events-none absolute inset-0 z-10 flex items-center bg-white px-3 text-xs font-semibold text-slate-700"><span className="truncate">{name}</span></span>}
    </div>
  )
}

/**
 * National Championships are individual races. The standard participant-team
 * records may be one temporary race entry per rider, not the rider's real club.
 * Resolve each rider's latest club_riders membership, then use the existing
 * current-club branding/kit resolution (AI previews and custom team_kits).
 * Never show temporary race-entry club names or jerseys as a rider's club.
 */
/**
 * Resolve registered National Championship riders to their CURRENT club kits.
 * Race-entry/team snapshots aren't authoritative for individual championships.
 * Share one lookup across participant list and all results panels.
 */
function useNationalChampionshipClubKits(
  raceId: string,
  enabled: boolean
): Record<string, NationalRiderClubKit> | null {
  const [clubKits, setClubKits] = useState<Record<string, NationalRiderClubKit> | null>(null)

  useEffect(() => {
    if (!enabled || !raceId) {
      setClubKits({})
      return
    }

    let cancelled = false
    setClubKits(null)

    async function loadCurrentRiderClubs() {
      // Resolve jersey assets alongside actual club membership on the server.
      // NC race team_id is an INDIVIDUAL rider entry, never the real club id.
      // Browser lookups of other clubs can be denied by RLS, and a previous
      // client-side asset merge silently replaced every kit with a generic one.
      const { data: clubRows, error: clubError } = await supabase.rpc(
        'get_nc_participant_current_clubs_v2',
        { p_race_id: raceId }
      )

      if (cancelled) return
      if (clubError) {
        console.warn('Could not load National Championship rider jerseys:', clubError.message)
        // Don't misrepresent a failed club lookup as every rider being a
        // free agent. Preserve a neutral loading state until the next attempt.
        setClubKits(null)
        return
      }

      type CurrentRiderKitRow = {
        rider_id: string
        club_id: string | null
        club_name: string | null
        jersey_url: string | null
      }
      const next: Record<string, NationalRiderClubKit> = {}
      for (const row of (clubRows ?? []) as CurrentRiderKitRow[]) {
        if (!row.rider_id || !row.club_id || !row.club_name) continue
        next[row.rider_id] = {
          clubId: row.club_id,
          teamName: row.club_name,
          jerseyUrl: row.jersey_url?.trim() || null,
        }
      }
      setClubKits(next)
    }

    void loadCurrentRiderClubs()
    return () => {
      cancelled = true
    }
  }, [raceId, enabled])

  return clubKits
}

function NationalChampionshipRidersList({
  teams,
  countryCode,
  clubKits,
  loading,
  error,
  onOpenRiderProfile,
}: {
  teams: RaceParticipantTeam[]
  countryCode?: string | null
  clubKits: Record<string, NationalRiderClubKit> | null
  loading: boolean
  error: string | null
  onOpenRiderProfile: (riderId: string) => void
}): JSX.Element {
  const { t } = useTranslation('raceDetail')
  const riders = useMemo(() => {
    const unique = new Map<string, RaceParticipantRider>()
    for (const team of teams) {
      for (const rider of team.riders) {
        if (rider.rider_id && !unique.has(rider.rider_id)) {
          unique.set(rider.rider_id, rider)
        }
      }
    }
    return Array.from(unique.values()).sort((a, b) =>
      (a.start_number ?? Number.MAX_SAFE_INTEGER) -
        (b.start_number ?? Number.MAX_SAFE_INTEGER) ||
      getRaceParticipantRiderDisplayName(a).localeCompare(
        getRaceParticipantRiderDisplayName(b)
      )
    )
  }, [teams])


  if (loading) {
    return <div className="rounded-2xl bg-slate-50 p-5 text-sm text-slate-600">{t('participants.loading')}</div>
  }
  if (error) {
    return <div className="rounded-2xl border border-red-200 bg-red-50 p-5 text-sm text-red-700">{t('participants.loadError', { error })}</div>
  }
  if (riders.length === 0) {
    return <div className="rounded-2xl bg-slate-50 p-5 text-sm text-slate-600">{t('participants.noNationalRiders')}</div>
  }

  return (
    <div>
      <div className="mb-4 text-sm font-semibold text-slate-700">
        {t('participants.nationalRiderCount', { count: riders.length })}
      </div>
      <div className="overflow-x-auto rounded-2xl border border-slate-200">
        <table className="w-full min-w-[720px] table-fixed text-sm">
          <colgroup>
            <col className="w-[7%]" />
            <col className="w-[12%]" />
            <col className="w-[28%]" />
            <col className="w-[24%]" />
            <col className="w-[29%]" />
          </colgroup>
          <thead className="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
            <tr>
              <th className="px-4 py-3">#</th>
              <th className="px-4 py-3">{t('results.country')}</th>
              <th className="px-4 py-3">{t('results.rider')}</th>
              <th className="px-4 py-3">{t('results.team')}</th>
              <th className="px-4 py-3">{t('participants.riderKit')}</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100 bg-white">
            {riders.map((rider, index) => {
              const kit = clubKits?.[rider.rider_id]
              const teamName = clubKits === null
                ? '—'
                : kit?.teamName ?? t('participants.freeAgent')
              return (
                <tr key={rider.rider_id} className="hover:bg-slate-50">
                  <td className="px-4 py-3 font-semibold text-slate-700">{index + 1}</td>
                  <td className="px-4 py-3">
                    <SmallCountryFlag code={rider.country_code_snapshot ?? rider.country_code ?? countryCode} />
                  </td>
                  <td className="px-4 py-3">
                    <button
                      type="button"
                      onClick={() => onOpenRiderProfile(rider.rider_id)}
                      className="text-left font-semibold text-slate-950 hover:underline"
                    >
                      {getRaceParticipantRiderDisplayName(rider)}
                    </button>
                  </td>
                  <td className="px-4 py-3 text-slate-600"><CurrentClubName fallbackName={teamName}>{teamName}</CurrentClubName></td>
                  <td className="px-4 py-2">
                    {clubKits === null ? (
                      <div
                        className="h-9 w-full max-w-[240px] animate-pulse rounded-lg bg-slate-100"
                        aria-label={t('participants.loading')}
                      />
                    ) : (
                      <NationalRiderJerseyStrip url={kit?.jerseyUrl} name={teamName} />
                    )}
                  </td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </div>
    </div>
  )
}


/** Results jerseys for NC are keyed by RIDER, never by temporary race team. */
function RaceResultRiderKit({
  riderId,
  teamId,
  teamName,
  participantTeams,
  ncClubKits,
  onOpenTeamProfile,
}: {
  riderId: string | null
  teamId: string | null
  teamName: string | null
  participantTeams: RaceParticipantTeam[]
  ncClubKits?: Record<string, NationalRiderClubKit> | null
  onOpenTeamProfile: (teamId: string) => void
}): JSX.Element {
  const { t } = useTranslation('raceDetail')
  if (ncClubKits === undefined) {
    return (
      <ResultTeamJerseyCell
        teamId={teamId}
        teamName={teamName}
        participantTeams={participantTeams}
        onOpenTeamProfile={onOpenTeamProfile}
      />
    )
  }
  if (ncClubKits === null) {
    return <div className="h-9 w-full animate-pulse rounded-lg bg-slate-100" aria-label={t('participants.loading')} />
  }
  const kit = riderId ? ncClubKits[riderId] : undefined
  const name = kit?.teamName ?? t('participants.freeAgent')
  return <NationalRiderJerseyStrip url={kit?.jerseyUrl} name={name} />
}

function RaceParticipantsGrid({
  teams,
  loading,
  error,
  onRetryParticipants,
  favorites,
  favoritesLoading,
  favoritesError,
  onRetryFavorites,
  onOpenTeamProfile,
  onOpenRiderProfile,
}: {
  teams: RaceParticipantTeam[]
  loading: boolean
  error: string | null
  onRetryParticipants: () => void
  favorites: RaceFavoriteRow[]
  favoritesLoading: boolean
  favoritesError: string | null
  onRetryFavorites: () => void
  onOpenTeamProfile: (teamId: string) => void
  onOpenRiderProfile: (riderId: string) => void
}) {
  const { t } = useTranslation('raceDetail')
  if (loading) {
    return (
      <div className="rounded-2xl bg-slate-50 p-5 text-sm text-slate-600">
        {t('participants.loading')}
      </div>
    )
  }

  if (error) {
    return (
      <div className="rounded-2xl border border-red-200 bg-red-50 p-5 text-sm text-red-700">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <span>Teams and riders are temporarily unavailable.</span>
          <button
            type="button"
            onClick={onRetryParticipants}
            className="rounded-lg border border-red-300 bg-white px-3 py-1.5 font-semibold text-red-900 hover:bg-red-100"
          >
            Try again
          </button>
        </div>
      </div>
    )
  }

  if (teams.length === 0) {
    return (
      <div className="rounded-2xl bg-slate-50 p-5 text-sm text-slate-600">
        {t('participants.noneConfirmed')}
      </div>
    )
  }

  const displayTeams = buildParticipantTeamsForRaceDisplay(teams)
  const displayStartNumberByRiderId = new Map<string, number>()

  for (const team of displayTeams) {
    for (const rider of team.riders) {
      if (rider.rider_id && rider.display_start_number) {
        displayStartNumberByRiderId.set(rider.rider_id, rider.display_start_number)
      }
    }
  }

  const assignedRiderTotal = displayTeams.reduce(
    (total, team) => total + team.riders.length,
    0
  )

  return (
    <div>
      <RaceFavoritesBox
        favorites={favorites}
        loading={favoritesLoading}
        error={favoritesError}
        onRetry={onRetryFavorites}
        displayStartNumberByRiderId={displayStartNumberByRiderId}
        onOpenRiderProfile={onOpenRiderProfile}
      />

      <div className="mb-4 text-sm font-semibold text-slate-700">
        {t('participants.teamRiderCount', { teams: displayTeams.length, riders: assignedRiderTotal })}
      </div>

      <div className="grid gap-5 xl:grid-cols-2">
        {displayTeams.map((team) => {
          const teamName = getParticipantTeamName(team)
          const countryCode = team.country_code ?? team.country_code_snapshot
          const competitionLabel = getParticipantCompetitionLabel(team)
          const assignedRidersCount = team.riders.length

          return (
            <article
              key={team.race_team_entry_id ?? team.id ?? team.team_id}
              className="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-sm"
            >
              <button
                type="button"
                onClick={() => onOpenTeamProfile(team.club_id ?? team.team_id)}
                className="group block w-full border-b border-slate-100 px-5 py-4 text-left transition hover:bg-slate-50"
              >
                <div className="truncate text-base font-semibold text-slate-950 transition group-hover:text-slate-700" translate="no">
                  <CurrentClubName fallbackName={teamName}>{teamName}</CurrentClubName>
                </div>

                <div className="mt-1 flex flex-wrap items-center gap-1.5 text-xs text-slate-500">
                  <SmallCountryFlag code={countryCode} />
                  {countryCode ? <span>{countryCode}</span> : null}
                  <span className="font-semibold text-slate-700">{competitionLabel}</span>
                </div>
              </button>

              <div className="grid min-h-[430px] md:grid-cols-[190px_minmax(0,1fr)]">
                <div className="grid border-b border-slate-100 bg-slate-50/60 md:grid-rows-[180px_1fr] md:border-b-0 md:border-r">
                  <div className="flex min-h-[180px] flex-col items-center justify-center border-b border-slate-100 p-4">
                    <div className="mb-3 text-center text-xs font-semibold uppercase tracking-[0.14em] text-slate-400">
                      {t('participants.teamLogo')}
                    </div>
                    <TeamLogo team={team} className="h-32 w-32" />
                  </div>

                  <div className="flex min-h-[250px] flex-col items-center justify-center p-4">
                    <div className="mb-3 text-center text-xs font-semibold uppercase tracking-[0.14em] text-slate-400">
                      {t('participants.teamJersey')}
                    </div>
                    <TeamJerseyImage team={team} className="h-48 w-40" />
                  </div>
                </div>

                <div className="p-4">
                  <div className="mb-3 flex items-center justify-between gap-3">
                    <div>
                      <div className="text-sm font-semibold text-slate-900">
                        {t('participants.participatingRiders')}
                      </div>
                      <div className="mt-0.5 text-xs text-slate-500">
                        {t('participants.assignedRiders', { count: assignedRidersCount })}
                      </div>
                    </div>
                  </div>

                  <div className="grid gap-2">
                    {team.riders.length > 0 ? (
                      team.riders.map((rider) => (
                        <button
                          key={rider.rider_id}
                          type="button"
                          onClick={() => onOpenRiderProfile(rider.rider_id)}
                          className="group flex w-full items-center justify-between gap-3 rounded-xl bg-slate-50 px-3 py-2 text-left text-sm hover:bg-slate-100"
                        >
                          <div className="min-w-0">
                            <div className="truncate font-medium text-slate-900 transition group-hover:text-slate-950">
                              {rider.display_start_number ?? rider.start_number ? (
                                <span className="mr-2 text-xs font-semibold text-slate-500">
                                  #{rider.display_start_number ?? rider.start_number}
                                </span>
                              ) : null}
                              {getRaceParticipantRiderDisplayName(rider)}
                            </div>

                            <div className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-slate-500">
                              <SmallCountryFlag
                                code={rider.country_code_snapshot ?? countryCode}
                              />

                              {rider.age_snapshot ? <span>{t('participants.age', { age: rider.age_snapshot })}</span> : null}

                              <span>{formatRiderRole(rider.role_snapshot)}</span>
                            </div>
                          </div>

                          {rider.is_young_rider ? (
                            <span className="shrink-0 rounded-full bg-yellow-50 px-2 py-1 text-[10px] font-semibold text-yellow-700 ring-1 ring-yellow-100">
                              U21
                            </span>
                          ) : null}
                        </button>
                      ))
                    ) : (
                      <div className="rounded-xl bg-slate-50 px-3 py-2 text-sm text-slate-500">
                        {assignedRidersCount > 0
                          ? t('participants.riderDetailsUnavailable', { count: assignedRidersCount })
                          : t('participants.noRiders')}
                      </div>
                    )}
                  </div>
                </div>
              </div>
            </article>
          )
        })}
      </div>
    </div>
  )
}


function formatPendingApplicationNumber(value?: number | null): string {
  const parsed = asNumber(value)
  return parsed === null ? '—' : parsed.toLocaleString()
}

function formatPendingApplicationChance(value?: number | null): string {
  const parsed = asNumber(value)
  return parsed === null ? '—' : `${Math.round(Math.max(0, Math.min(100, parsed)))}%`
}

function getPendingApplicationChanceBarWidth(value?: number | null): string {
  const parsed = asNumber(value)
  if (parsed === null) return '0%'
  return `${Math.max(0, Math.min(100, parsed))}%`
}

function ApplicationPendingInfoCard({
  quote,
  loading,
  error,
}: {
  quote: RaceApplicationQuote | null
  loading: boolean
  error: string | null
}) {
  const { t } = useTranslation('raceDetail')
  if (loading) {
    return (
      <div className="rounded-2xl border border-sky-100 bg-sky-50 p-5 text-sm text-sky-800">
        {t('application.pendingLoading')}
      </div>
    )
  }

  if (error) {
    return (
      <div className="rounded-2xl border border-amber-200 bg-amber-50 p-5 text-sm text-amber-800">
        {t('application.pendingEstimateError', { error })}
      </div>
    )
  }

  if (!quote) {
    return (
      <div className="rounded-2xl border border-sky-100 bg-sky-50 p-5 text-sm text-sky-800">
        {t('application.pendingNoQuote')}
      </div>
    )
  }

  return (
    <div className="rounded-2xl border border-sky-100 bg-sky-50 p-5 text-sm text-slate-700">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <div className="text-xs font-semibold uppercase tracking-wide text-sky-700">
            {t('status.applicationSubmitted')}
          </div>
          <div className="mt-1 text-sm font-semibold text-slate-950">
            {t('application.waitingSelection')}
          </div>
          <p className="mt-2 max-w-2xl leading-6 text-slate-600">
            {t('application.waitingDescription')}
          </p>
        </div>

        <div className="rounded-2xl bg-white px-4 py-3 text-right shadow-sm ring-1 ring-sky-100">
          <div className="text-xs font-semibold text-slate-500">{t('application.estimatedChance')}</div>
          <div className="mt-1 text-2xl font-bold text-slate-950">
            {formatPendingApplicationChance(quote.estimated_acceptance_chance_pct)}
          </div>
          <div className="mt-1 text-xs font-semibold text-sky-700">
            {getLocalizedApplicationChanceLabel(quote.chance_label, 'application.applicationEstimate')}
          </div>
        </div>
      </div>

      <div className="mt-4 h-2 overflow-hidden rounded-full bg-white">
        <div
          className="h-full rounded-full bg-sky-600"
          style={{ width: getPendingApplicationChanceBarWidth(quote.estimated_acceptance_chance_pct) }}
        />
      </div>

      <div className="mt-4 grid gap-3 md:grid-cols-4">
        <div className="rounded-2xl bg-white px-4 py-3 shadow-sm ring-1 ring-sky-100">
          <div className="text-xs text-slate-500">{t('application.appliedTeams')}</div>
          <div className="mt-1 font-bold text-slate-950">
            {formatPendingApplicationNumber(quote.applied_teams ?? quote.submitted_application_teams)}
          </div>
        </div>

        <div className="rounded-2xl bg-white px-4 py-3 shadow-sm ring-1 ring-sky-100">
          <div className="text-xs text-slate-500">{t('application.alreadyAcceptedCount')}</div>
          <div className="mt-1 font-bold text-slate-950">
            {formatPendingApplicationNumber(quote.accepted_teams)}
          </div>
        </div>

        <div className="rounded-2xl bg-white px-4 py-3 shadow-sm ring-1 ring-sky-100">
          <div className="text-xs text-slate-500">{t('application.targetMaxTeams')}</div>
          <div className="mt-1 font-bold text-slate-950">
            {formatPendingApplicationNumber(quote.target_teams)} / {formatPendingApplicationNumber(quote.max_teams)}
          </div>
        </div>

        <div className="rounded-2xl bg-white px-4 py-3 shadow-sm ring-1 ring-sky-100">
          <div className="text-xs text-slate-500">{t('application.applicationStrength')}</div>
          <div className="mt-1 font-bold text-slate-950">
            {formatPendingApplicationNumber(quote.commitment_score)}
          </div>
        </div>
      </div>

      {quote.chance_summary ? (
        <p className="mt-4 text-xs leading-5 text-slate-500">{getLocalizedApplicationChanceSummary(quote.chance_summary)}</p>
      ) : null}
    </div>
  )
}

function usePublishedRaceStageIds(
  stages: RaceStage[]
): string[] {
  const stageIds = useMemo(
    () => stages.map((stage) => stage.id),
    [stages]
  )

  const stageIdsKey = stageIds.join('|')

  const [
    publishedStageIds,
    setPublishedStageIds,
  ] = useState<string[]>([])

  useEffect(() => {
    if (stageIds.length === 0) {
      setPublishedStageIds((current) =>
        current.length === 0 ? current : []
      )
      return
    }

    let cancelled = false
    let requestInFlight = false
    let allPublished = false
    const confirmedStageIds = new Set<string>()
    setPublishedStageIds([])

    async function loadPublishedStages() {
      // Stage tours previously triggered overlapping multi-stage RPC batches
      // every five seconds, even when all results were already published.
      if (cancelled || requestInFlight || allPublished) return
      requestInFlight = true
      try {
      const results = await Promise.all(
        stageIds.map(async (stageId) => {
          const { data, error } =
            await raceDetailReadRpc(
              'get_race_stage_live_state_v1',
              {
                p_stage_id: stageId,
              }
            )

          if (error) {
            console.error(
              `Could not load live state for stage ${stageId}:`,
              error
            )
            return null
          }

          const value = Array.isArray(data)
            ? data[0]
            : data

          const liveState =
            value &&
            typeof value === 'object'
              ? (value as RaceStageLiveState)
              : null

          if (liveState?.results_visible === true) confirmedStageIds.add(stageId)
          else if (liveState?.results_visible === false) confirmedStageIds.delete(stageId)
          return liveState?.results_visible === true ? stageId : null
        })
      )

      if (cancelled) return

      results.forEach((stageId) => { if (stageId) confirmedStageIds.add(stageId) })
      const nextPublishedStageIds = stageIds.filter((stageId) => confirmedStageIds.has(stageId))

      allPublished = nextPublishedStageIds.length === stageIds.length

      /*
       * Keep the existing array reference when the publication
       * state has not changed. Avoid rerendering when polling returns
       * exactly the same publication set.
       */
      setPublishedStageIds(
        (currentPublishedStageIds) => {
          const unchanged =
            currentPublishedStageIds.length ===
              nextPublishedStageIds.length &&
            currentPublishedStageIds.every(
              (stageId, index) =>
                stageId ===
                nextPublishedStageIds[index]
            )

          return unchanged
            ? currentPublishedStageIds
            : nextPublishedStageIds
        }
      )
      } finally {
        requestInFlight = false
      }
    }

    void loadPublishedStages()

    const interval = window.setInterval(
      () => {
        if (!allPublished) void loadPublishedStages()
      },
      15000
    )

    return () => {
      cancelled = true
      window.clearInterval(interval)
    }
  }, [stageIdsKey])

  return publishedStageIds
}

function RaceResultsHub({
  race,
  stages,
  participantTeams,
  participantsLoading,
  participantsError,
  onRetryParticipants,
  currentClubId,
  viewerClubFamilyIds,
  teamEntryStatus,
  onOpenTeamProfile,
  onOpenRiderProfile,
  restoreRaceInformationOpen = false,
  restoreRaceInformationTab,
  preferredStageId,
  stageResultsOverride = null,
}: {
  race: Race
  stages: RaceStage[]
  preferredStageId?: string | null
  participantTeams: RaceParticipantTeam[]
  participantsLoading: boolean
  participantsError: string | null
  onRetryParticipants: () => void
  currentClubId?: string | null
  viewerClubFamilyIds?: string[]
  teamEntryStatus?: string | null
  onOpenTeamProfile: (teamId: string, context?: { raceInfoExpanded?: boolean; raceInfoTab?: RaceInfoTab }) => void
  onOpenRiderProfile: (riderId: string, context?: { raceInfoExpanded?: boolean; raceInfoTab?: RaceInfoTab }) => void
  restoreRaceInformationOpen?: boolean
  restoreRaceInformationTab?: RaceInfoTab
  stageResultsOverride?: RaceStageResultsOverride | null
}) {
  const { t } = useTranslation('raceDetail')
  const ncClubKits = useNationalChampionshipClubKits(race.id, isNationalChampionshipRace(race))
  const [activeTab, setActiveTab] = useState<RaceInfoTab>(restoreRaceInformationTab ?? 'participants')
  const raceInformationSectionRef = useRef<HTMLElement | null>(null)
  const [classificationView, setClassificationView] =
    useState<ClassificationView>('general')
  const [classificationStageChoice, setClassificationStageChoice] = useState('latest')
  useEffect(() => { setClassificationStageChoice('latest') }, [race.id])
  const [stageId, setStageId] = useState<string>(preferredStageId ?? stages[0]?.id ?? '')
  const [stageResultView, setStageResultView] =
    useState<StageResultView>('stage_general')
  const [isExpanded, setIsExpanded] = useState(Boolean(restoreRaceInformationOpen))
  const [fullStandingModal, setFullStandingModal] =
    useState<'race' | 'stage' | null>(null)

  const [classificationPayload, setClassificationPayload] =
    useState<RaceResultsViewPayload | null>(null)
  const [classificationLoading, setClassificationLoading] = useState(false)
  const [classificationError, setClassificationError] = useState<string | null>(null)
  const [
    availableClassificationStageIds,
    setAvailableClassificationStageIds,
  ] = useState<string[]>([])

  const [stageResultsPayload, setStageResultsPayload] =
    useState<RaceResultsViewPayload | null>(null)
  const [stagePointResults, setStagePointResults] =
    useState<RacePointResultRow[]>([])
  const [stageResultsLoading, setStageResultsLoading] = useState(false)
  const [stageResultsError, setStageResultsError] = useState<string | null>(null)
  const [inlineApplicationQuote, setInlineApplicationQuote] = useState<RaceApplicationQuote | null>(null)
  const [inlineApplicationQuoteLoading, setInlineApplicationQuoteLoading] = useState(false)
  const [inlineApplicationQuoteError, setInlineApplicationQuoteError] = useState<string | null>(null)
  const [raceFavorites, setRaceFavorites] = useState<RaceFavoriteRow[]>([])
  const [raceFavoritesLoading, setRaceFavoritesLoading] = useState(false)
  const [raceFavoritesError, setRaceFavoritesError] = useState<string | null>(null)
  const [raceFavoritesRetryKey, setRaceFavoritesRetryKey] = useState(0)

  const publishedStageIds =
    usePublishedRaceStageIds(stages)

  const publishedStageIdSet = useMemo(
    () => new Set(publishedStageIds),
    [publishedStageIds]
  )

  const publishedStages = useMemo(
    () =>
      [...stages]
        .filter(
          (stage) =>
            publishedStageIdSet.has(stage.id) ||
            isStageWeatherCanceled(stage) ||
            stageResultsOverride?.stageId === stage.id
        )
        .sort(
          (left, right) =>
            Number(left.stage_number) -
            Number(right.stage_number)
        ),
    [stages, publishedStageIdSet, stageResultsOverride]
  )

  const normalizedRaceStatus =
    race.status?.trim().toLowerCase() ?? ''

  const raceHasStarted =
    publishedStages.length > 0 ||
    [
      'active',
      'completed',
      'finished',
      'archived',
    ].includes(normalizedRaceStatus)

  useEffect(() => {
    if (!restoreRaceInformationOpen) return

    setIsExpanded(true)
    setActiveTab(restoreRaceInformationTab ?? 'participants')
  }, [restoreRaceInformationOpen, restoreRaceInformationTab])

  const openProfileContext = useMemo(
    () => ({
      raceInfoExpanded: true,
      raceInfoTab: activeTab,
    }),
    [activeTab]
  )

  function openTeamProfileFromRaceInfo(teamId: string) {
    onOpenTeamProfile(teamId, openProfileContext)
  }

  function openRiderProfileFromRaceInfo(riderId: string) {
    onOpenRiderProfile(riderId, openProfileContext)
  }

  function toggleRaceInformation() {
    setIsExpanded((currentValue) => {
      const nextValue = !currentValue

      /*
       * Before the race starts:
       *   Teams & riders opens first.
       *
       * Once the race starts:
       *   Results opens first whenever the card is expanded.
       */
      if (nextValue) {
        setActiveTab(
          raceHasStarted
            ? 'results'
            : 'participants'
        )
      }

      return nextValue
    })
  }

  function handleRaceInformationTabChange(nextTab: RaceInfoTab) {
    setActiveTab(nextTab)

    window.requestAnimationFrame(() => {
      raceInformationSectionRef.current?.scrollIntoView({
        behavior: 'smooth',
        block: 'start',
      })
    })
  }

  useEffect(() => {
    if (publishedStages.length === 0) {
      setStageId('')
      return
    }

    const selectedStageIsPublished =
      publishedStages.some(
        (stage) => stage.id === stageId
      )

    if (!selectedStageIsPublished) {
      /*
       * Default to the latest published stage.
       */
      setStageId(
        publishedStages[
          publishedStages.length - 1
        ].id
      )
    }
  }, [publishedStages, stageId])

  // Sync a newly selected stage once its official results are available.
  // Keep the result dropdown independently usable after that selection.
  const preferredStageIsPublished = publishedStages.some(stage => stage.id === preferredStageId)
  useEffect(() => {
    if (preferredStageId && preferredStageIsPublished) setStageId(preferredStageId)
  }, [preferredStageId, preferredStageIsPublished])

  const selectedStage =
    publishedStages.find(
      (stage) => stage.id === stageId
    ) ??
    publishedStages[
      publishedStages.length - 1
    ] ??
    null
  const selectedStageIsTimeTrialLike =
    isTimeTrialLikeStage(selectedStage)
  const selectedStageIsTeamTimeTrialLike =
    isTeamTimeTrialLikeStage(selectedStage)
  const selectedStageAllowsSprintPointView =
    !selectedStageIsTeamTimeTrialLike
  const selectedStageWeatherCanceled = isStageWeatherCanceled(selectedStage)
  const raceAllStagesWeatherCanceled = isRaceAllWeatherCanceled(race)
  const raceHasWeatherCancellation =
    raceAllStagesWeatherCanceled || isRacePartlyWeatherCanceled(race)

  const viewerTeamId = getViewerTeamId(currentClubId)
  const viewerTeamIds = getViewerTeamIds(viewerTeamId, viewerClubFamilyIds)
  const effectiveEntryStatus = teamEntryStatus ?? race.existing_application_status ?? null
  const showPendingApplicationInfo =
    activeTab === 'participants' &&
    isPendingRaceApplicationStatus(effectiveEntryStatus) &&
    !participantsLoading &&
    !participantsError &&
    participantTeams.length === 0 &&
    !isRaceStartlistLocked(race.status)

  useEffect(() => {
    if (!race.id || !isUuid(race.id)) {
      setRaceFavorites([])
      setRaceFavoritesError(null)
      setRaceFavoritesLoading(false)
      return
    }

    let cancelled = false

    async function loadRaceFavorites() {
      setRaceFavoritesLoading(true)
      setRaceFavoritesError(null)

      const { data, error } = await raceDetailReadRpc('get_race_favorites_v1', {
        p_race_id: race.id,
        p_limit: 5,
      })

      if (cancelled) return

      if (error) {
        console.warn('Could not load race favorites:', error.message)
        setRaceFavorites([])
        setRaceFavoritesError(error.message)
      } else {
        setRaceFavorites(((data ?? []) as RaceFavoriteRow[]).slice(0, 5))
        setRaceFavoritesError(null)
      }

      setRaceFavoritesLoading(false)
    }

    void loadRaceFavorites()

    return () => {
      cancelled = true
    }
  }, [race.id, raceFavoritesRetryKey])

  useEffect(() => {
    if (
      !isExpanded ||
      !race.id ||
      activeTab !== 'results'
    ) {
      setAvailableClassificationStageIds([])
      return
    }

    let cancelled = false

    async function loadAvailableClassificationStages() {
      const { data, error } = await supabase
        .from('race_classification_standings')
        .select('after_stage_id')
        .eq('race_id', race.id)
        .eq('classification_type', 'general')
        .eq('entity_type', 'rider')
        // One GC leader per stage avoids PostgREST's 1,000-row cap for long tours.
        .eq('rank', 1)

      if (cancelled) return

      if (error) {
        console.error(
          'Could not load available classification stages:',
          error
        )
        setAvailableClassificationStageIds([])
        return
      }

      setAvailableClassificationStageIds(
        Array.from(
          new Set(
            (data ?? [])
              .map((row) => row.after_stage_id)
              .filter(
                (stageId): stageId is string =>
                  typeof stageId === 'string' &&
                  stageId.length > 0
              )
          )
        )
      )
    }

    loadAvailableClassificationStages()

    return () => {
      cancelled = true
    }
  }, [race.id, activeTab, isExpanded, publishedStageIds])

  const availableClassificationStageIdSet =
    useMemo(
      () =>
        new Set(
          availableClassificationStageIds
        ),
      [availableClassificationStageIds]
    )

  const classificationStages = publishedStages.filter(
    (stage) => !isStageWeatherCanceled(stage) &&
      publishedStageIdSet.has(stage.id) &&
      availableClassificationStageIdSet.has(stage.id)
  )
  const latestClassificationStageId =
    classificationStages[classificationStages.length - 1]?.id ?? null
  const classificationResultsStageId =
    classificationStageChoice === 'latest'
      ? latestClassificationStageId
      : classificationStages.find((stage) => stage.id === classificationStageChoice)?.id
        ?? latestClassificationStageId
  const effectiveClassificationStageId =
    stages.length <= 1 && stageResultsOverride?.stageId === stageId
      ? stageId
      : classificationResultsStageId

  useEffect(() => {
    if (
      selectedStageIsTeamTimeTrialLike &&
      stageResultView !== 'stage_general'
    ) {
      setStageResultView('stage_general')
    }
  }, [selectedStageIsTeamTimeTrialLike, stageResultView])

  useEffect(() => {
    let mounted = true

    async function loadInlineApplicationQuote() {
      if (!showPendingApplicationInfo || !race.id || !viewerTeamId) {
        setInlineApplicationQuote(null)
        setInlineApplicationQuoteError(null)
        setInlineApplicationQuoteLoading(false)
        return
      }

      setInlineApplicationQuoteLoading(true)
      setInlineApplicationQuoteError(null)

      const { data, error } = await supabase.functions.invoke('quote-race-application', {
        body: {
          race_id: race.id,
          club_id: viewerTeamId,
        },
      })

      if (!mounted) return

      if (error) {
        setInlineApplicationQuote(null)
        setInlineApplicationQuoteError(error.message)
      } else {
        const result = (data ?? {}) as RaceApplicationQuote
        if (result.success === false) {
          setInlineApplicationQuote(null)
          setInlineApplicationQuoteError(result.message ?? result.error ?? 'Could not load application estimate.')
        } else {
          setInlineApplicationQuote(result)
        }
      }

      setInlineApplicationQuoteLoading(false)
    }

    loadInlineApplicationQuote()

    return () => {
      mounted = false
    }
  }, [showPendingApplicationInfo, race.id, viewerTeamId])

  useEffect(() => {
    let mounted = true

    async function loadCurrentClassifications() {
      if (
        !isExpanded ||
        !race.id ||
        activeTab !== 'results'
      ) {
        return
      }

      if (
        stageResultsOverride &&
        stageResultsOverride.stageId === effectiveClassificationStageId
      ) {
        setClassificationPayload({
          race_id: race.id,
          stage_id: effectiveClassificationStageId,
          stage_results: stageResultsOverride.rows.map((row) => ({ ...row })),
          point_results: (stageResultsOverride.pointRows ?? []).map(
            (row) => ({ ...row })
          ),
          classifications: (stageResultsOverride.classifications ?? []).map(
            (row) => ({ ...row })
          ),
          leader_snapshot: {
            ...(stageResultsOverride.leaderSnapshot ?? {}),
          },
        })
        setClassificationError(null)
        setClassificationLoading(false)
        return
      }

      if (!classificationResultsStageId) {
        setClassificationPayload(null)
        setClassificationLoading(false)
        setClassificationError(null)
        return
      }

      setClassificationLoading(true)
      setClassificationError(null)

      const [classificationResponse, fullStandingResponse] = await Promise.all([
        raceDetailReadRpc('get_race_results_view_v1', {
          p_race_id: race.id,
          p_after_stage_id: classificationResultsStageId,
        }),
        raceDetailReadRpc('get_full_race_standings_v1', {
          p_race_id: race.id,
          p_after_stage_id: classificationResultsStageId,
        }),
      ])

      if (!mounted) return

      if (classificationResponse.error) {
        setClassificationPayload(null)
        setClassificationError(classificationResponse.error.message)
      } else {
        const normalizedClassificationPayload =
          await hydrateRaceResultsPayloadDisplayNames(
            normalizeRaceResultsPayload(classificationResponse.data)
          )
        const normalizedFullStandings = fullStandingResponse.error
          ? null
          : normalizeFullRaceStandingsPayload(fullStandingResponse.data)

        if (!mounted) return

        if (fullStandingResponse.error) {
          console.error(
            'Could not load roster-based full race standings:',
            fullStandingResponse.error
          )
        }

        setClassificationPayload({
          ...normalizedClassificationPayload,
          full_race_standings: normalizedFullStandings?.rows ?? [],
          field_summary: normalizedFullStandings?.summary ?? null,
        })
      }

      setClassificationLoading(false)
    }

    loadCurrentClassifications()

    return () => {
      mounted = false
    }
  }, [
    race.id,
    classificationResultsStageId,
    activeTab,
    isExpanded,
    effectiveClassificationStageId,
    stageResultsOverride,
  ])

  useEffect(() => {
    let mounted = true

    async function loadStageResults() {
      const stageForResults =
        stages.find((stage) => stage.id === stageId) ?? null

      if (
        !isExpanded ||
        !race.id ||
        !stageId ||
        activeTab !== 'results'
      ) {
        setStageResultsPayload(null)
        setStagePointResults([])
        return
      }

      if (
        stageResultsOverride &&
        stageResultsOverride.stageId === stageId
      ) {
        setStageResultsPayload({
          race_id: race.id,
          stage_id: stageId,
          stage_results: stageResultsOverride.rows.map((row) => ({ ...row })),
          point_results: (stageResultsOverride.pointRows ?? []).map(
            (row) => ({ ...row })
          ),
          classifications: (stageResultsOverride.classifications ?? []).map(
            (row) => ({ ...row })
          ),
          leader_snapshot: {
            ...(stageResultsOverride.leaderSnapshot ?? {}),
          },
        })
        setStagePointResults(
          (stageResultsOverride.pointRows ?? []).map((row) => ({ ...row }))
        )
        setStageResultsError(null)
        setStageResultsLoading(false)
        return
      }

      if (
        !publishedStageIdSet.has(stageId) &&
        !isStageWeatherCanceled(stageForResults)
      ) {
        setStageResultsPayload(null)
        setStagePointResults([])
        return
      }

      if (isStageWeatherCanceled(stageForResults)) {
        setStageResultsPayload({
          race_id: race.id,
          stage_id: stageId,
          stage_results: [],
          point_results: [],
          classifications: [],
          leader_snapshot: {},
        })
        setStagePointResults([])
        setStageResultsError(null)
        setStageResultsLoading(false)
        return
      }

      setStageResultsLoading(true)
      setStageResultsError(null)

      const [
        { data: resultsData, error: resultsError },
        { data: pointData, error: pointError },
      ] = await Promise.all([
        raceDetailReadRpc('get_race_results_view_v1', {
          p_race_id: race.id,
          p_after_stage_id: stageId,
        }),

        raceDetailReadRpc('get_race_stage_point_results_v1', {
          p_stage_id: stageId,
        }),
      ])

      if (!mounted) return

      if (resultsError) {
        setStageResultsPayload(null)
        setStagePointResults([])
        setStageResultsError(resultsError.message)
      } else {
        const normalizedStageResultsPayload =
          await hydrateRaceResultsPayloadDisplayNames(
            normalizeRaceResultsPayload(resultsData)
          )
        const hydratedStageResults = await hydrateStageResultFullNames(
          normalizedStageResultsPayload.stage_results
        )
        const hydratedPointRows = await hydrateRacePointResultRowsDisplayNames(
          selectedStageIsTimeTrialLike
            ? []
            : !pointError && Array.isArray(pointData)
              ? (pointData as RacePointResultRow[])
              : []
        )

        if (!mounted) return

        setStageResultsPayload({
          ...normalizedStageResultsPayload,
          stage_results: hydratedStageResults,
        })

        setStagePointResults(hydratedPointRows)

        if (pointError) {
          console.error(
            'Could not load stage point results:',
            pointError
          )
        }
      }

      setStageResultsLoading(false)
    }

    loadStageResults()

    return () => {
      mounted = false
    }
  }, [
    race.id,
    stageId,
    activeTab,
    isExpanded,
    publishedStageIdSet,
    selectedStageIsTimeTrialLike,
    stageResultsOverride,
    stages,
  ])

  const classificationRows = useMemo(() => {
    return (classificationPayload?.classifications ?? []).filter(
      (row) => row.classification_type === classificationView
    )
  }, [classificationPayload, classificationView])

  const fullGeneralClassificationRows = useMemo(
    () =>
      sortRankedRows(
        (classificationPayload?.classifications ?? []).filter(
          (row) =>
            row.classification_type === 'general' &&
            row.entity_type === 'rider'
        )
      ),
    [classificationPayload]
  )

  const fullRaceStandingRows = useMemo<RaceFullStandingRow[]>(() => {
    const rosterRows = classificationPayload?.full_race_standings ?? []
    if (rosterRows.length > 0) return rosterRows

    return fullGeneralClassificationRows.map((row) => ({
      rider_id: row.rider_id,
      team_id: row.team_id,
      rider_name_snapshot: row.display_name_snapshot,
      team_name_snapshot: row.team_name_snapshot,
      country_code_snapshot: null,
      start_number: null,
      rank: row.rank,
      previous_rank: row.previous_rank,
      total_time_seconds: row.total_time_seconds,
      gap_seconds: row.gap_seconds,
      status: 'active',
      status_from_stage_number: null,
      status_reason_code: null,
      required_jersey_units: null,
      available_jersey_units: null,
      missing_jersey_units: null,
      last_result_stage_number: null,
      last_result_rank: null,
      last_result_status: null,
      last_result_elapsed_seconds: null,
      last_result_gap_seconds: null,
    }))
  }, [classificationPayload, fullGeneralClassificationRows])

  const fullRaceFieldSummary = useMemo<RaceFieldSummary>(() => {
    if (classificationPayload?.field_summary) {
      return classificationPayload.field_summary
    }

    const started = participantTeams.reduce(
      (total, team) => total + team.riders.length,
      0
    )
    const active = fullGeneralClassificationRows.length

    return {
      ...EMPTY_RACE_FIELD_SUMMARY,
      started,
      active,
      not_classified: Math.max(0, started - active),
    }
  }, [classificationPayload, fullGeneralClassificationRows, participantTeams])

  const fullStageStandingRows = useMemo(
    () =>
      sortRankedRows(stageResultsPayload?.stage_results ?? []).filter(
        (row) => !isDnsLikeStatus(row.status)
      ),
    [stageResultsPayload]
  )

  const fullStandingParticipantRiderById = useMemo(
    () =>
      new Map(
        participantTeams.flatMap((team) =>
          team.riders.map((rider) => [rider.rider_id, rider] as const)
        )
      ),
    [participantTeams]
  )

  const fullStageWinnerElapsedSeconds = useMemo(() => {
    const winner = fullStageStandingRows.find(
      (row) =>
        row.elapsed_seconds !== null &&
        row.elapsed_seconds !== undefined &&
        String(row.status ?? 'finished').toLowerCase() === 'finished'
    )
    const parsed = Number(winner?.elapsed_seconds)
    return Number.isFinite(parsed) ? parsed : null
  }, [fullStageStandingRows])

  const classificationViewOptions = useMemo(
    () => {
      const availableClassificationTypes = new Set(
        (classificationPayload?.classifications ?? [])
          .map((row) => row.classification_type)
      )

      const options: Array<{
        value: ClassificationView
        label: string
      }> = [
        { value: 'general', label: t('results.general') },
      ]

      if (availableClassificationTypes.has('points')) {
        options.push({
          value: 'points',
          label: t('results.points'),
        })
      }

      options.push(
        { value: 'mountain', label: t('results.mountain') },
        { value: 'young', label: t('results.young') },
        { value: 'team', label: t('results.teamClassification') }
      )

      return options
    },
    [classificationPayload]
  )

  useEffect(() => {
    const selectedClassificationStillAvailable =
      classificationViewOptions.some(
        (option) => option.value === classificationView
      )

    if (!selectedClassificationStillAvailable) {
      setClassificationView('general')
    }
  }, [classificationViewOptions, classificationView])

  const stagePointAggregateView: StagePointAggregateView =
    stageResultView === 'stage_mountain' ? 'mountain' : 'sprint'

  const stagePointRows = useMemo(() => {
    if (
      stageResultView === 'stage_general' ||
      selectedStageIsTeamTimeTrialLike
    ) {
      return []
    }

    return buildAggregatedStagePointRows(
      stageResultsPayload?.stage_results ?? [],
      stagePointResults,
      stagePointAggregateView
    )
  }, [
    stageResultsPayload,
    stagePointResults,
    stagePointAggregateView,
    stageResultView,
    selectedStageIsTeamTimeTrialLike,
  ])

  function renderResultsState(
    loading: boolean,
    error: string | null,
    label: string,
    hasExistingData = false
  ) {
    /*
     * Never replace an already rendered table during a background
     * synchronization request.
     */
    if (loading && !hasExistingData) {
      return (
        <div className="mt-4 rounded-xl bg-white p-4 text-sm text-slate-500">
          Loading {label}…
        </div>
      )
    }

    if (error && !hasExistingData) {
      return (
        <div className="mt-4 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-700">
          Could not load {label}: {error}
        </div>
      )
    }

    return null
  }

  return (
    <section
      ref={raceInformationSectionRef}
      className="w-full rounded-3xl border border-slate-200 bg-white shadow-sm"
      aria-label={`Race information for ${race.name}`}
    >
      <button
        type="button"
        onClick={toggleRaceInformation}
        className="flex w-full items-center justify-between gap-4 px-6 py-5 text-left"
      >
        <div>
          <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
            {t('participants.raceInformation')}
          </div>

          <div className="mt-1 text-lg font-semibold text-slate-950">
            {t('participants.participantsResults')}
          </div>
        </div>

        <span className="rounded-full border border-slate-200 bg-slate-50 px-4 py-2 text-sm font-semibold text-slate-700">
          {isExpanded ? t('participants.hide') : t('participants.show')}
        </span>
      </button>

      {isExpanded ? (
        <div className="border-t border-slate-100 p-6">
          <div className="flex rounded-2xl bg-slate-100 p-1">
            <button
              type="button"
              onClick={() => handleRaceInformationTabChange('participants')}
              className={[
                'rounded-xl px-4 py-2 text-sm font-semibold',
                activeTab === 'participants'
                  ? 'bg-white text-slate-950 shadow-sm'
                  : 'text-slate-500',
              ].join(' ')}
            >
              {isNationalChampionshipRace(race) || isWorldRoadChampionshipRace(race)
                ? t('participants.individualRiders')
                : t('participants.teamsRiders')}
            </button>

            <button
              type="button"
              onClick={() => handleRaceInformationTabChange('results')}
              className={[
                'rounded-xl px-4 py-2 text-sm font-semibold',
                activeTab === 'results'
                  ? 'bg-white text-slate-950 shadow-sm'
                  : 'text-slate-500',
              ].join(' ')}
            >
              {t('participants.results')}
            </button>
          </div>

      {raceHasWeatherCancellation ? (
        <div className="mt-5">
          <WeatherCancellationNotice race={race} />
        </div>
      ) : null}

      {activeTab === 'participants' ? (
        <div className="mt-6">
          {isWorldRoadChampionshipRace(race) ? (
            <WorldChampionshipExpectedField
              raceId={race.id}
              onOpenRiderProfile={openRiderProfileFromRaceInfo}
            />
          ) : showPendingApplicationInfo ? (
            <ApplicationPendingInfoCard
              quote={inlineApplicationQuote}
              loading={inlineApplicationQuoteLoading}
              error={inlineApplicationQuoteError}
            />
          ) : (
            isNationalChampionshipRace(race) ? (
              <NationalChampionshipRidersList
                teams={participantTeams}
                countryCode={race.country_code}
                clubKits={ncClubKits}
                loading={participantsLoading}
                error={participantsError}
                onOpenRiderProfile={openRiderProfileFromRaceInfo}
              />
            ) : (
              <RaceParticipantsGrid
                teams={participantTeams}
                loading={participantsLoading}
                error={participantsError}
                onRetryParticipants={onRetryParticipants}
                favorites={raceFavorites}
                favoritesLoading={raceFavoritesLoading}
                favoritesError={raceFavoritesError}
                onRetryFavorites={() => setRaceFavoritesRetryKey((value) => value + 1)}
                onOpenTeamProfile={openTeamProfileFromRaceInfo}
                onOpenRiderProfile={openRiderProfileFromRaceInfo}
              />
            )
          )}
        </div>
      ) : (
        <div className="mt-6 space-y-6">
          <div className="grid gap-6 xl:grid-cols-[minmax(0,11fr)_minmax(0,9fr)]">
            <div className="flex flex-col rounded-2xl bg-slate-50 p-4">
              <div className="flex items-center justify-between gap-3">
                <div>
                  <div className="font-semibold text-slate-950">
                    {t('results.classifications')}
                  </div>
                  <div className="mt-0.5 text-xs text-slate-500">
                    {t('results.currentStandings')}
                  </div>
                </div>

                <div className="flex flex-wrap justify-end gap-2">
                  {stages.length > 1 ? (
                    <select
                      aria-label={t('results.currentStandings')}
                      value={classificationStages.some((stage) => stage.id === classificationStageChoice) ? classificationStageChoice : 'latest'}
                      onChange={(event) => setClassificationStageChoice(event.target.value)}
                      className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm"
                    >
                      <option value="latest">{t('results.currentStandings')}</option>
                      {classificationStages.map((stage) => (
                        <option key={stage.id} value={stage.id}>
                          {t('results.stageResultsNumber', { stage: stage.stage_number })}
                        </option>
                      ))}
                    </select>
                  ) : null}
                <select
                  value={classificationView}
                  onChange={(event) =>
                    setClassificationView(event.target.value as ClassificationView)
                  }
                  className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm"
                >
                  {classificationViewOptions.map((option) => (
                    <option key={option.value} value={option.value}>
                      {option.label}
                    </option>
                  ))}
                </select>
                </div>
              </div>

              {raceAllStagesWeatherCanceled ? (
                <div className="mt-4 rounded-xl border border-sky-200 bg-sky-50 p-4 text-sm text-sky-800">
                  All stages were cancelled due to weather. No race classifications were generated.
                </div>
              ) : renderResultsState(
                classificationLoading,
                classificationError,
                'race classifications',
                classificationPayload !== null
              ) ?? (
                <RaceClassificationTable
                  rows={classificationRows}
                  view={classificationView}
                  participantTeams={participantTeams}
                  ncClubKits={isNationalChampionshipRace(race) ? ncClubKits : undefined}
                  currentClubId={viewerTeamId}
                  viewerClubFamilyIds={viewerTeamIds}
                  onOpenTeamProfile={openTeamProfileFromRaceInfo}
                  onOpenRiderProfile={openRiderProfileFromRaceInfo}
                />
              )}

              <div className="mt-auto flex justify-end pt-4">
                <button
                  type="button"
                  onClick={() => setFullStandingModal('race')}
                  disabled={fullGeneralClassificationRows.length === 0}
                  className="rounded-xl border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-700 shadow-sm transition hover:bg-slate-100 disabled:cursor-not-allowed disabled:opacity-40"
                >{t('results.fullRaceStanding')}</button>
              </div>
            </div>

            <div className="flex flex-col rounded-2xl bg-slate-50 p-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div className="font-semibold text-slate-950">
                  {selectedStage
                    ? t('results.stageResultsNumber', { stage: selectedStage.stage_number })
                    : t('results.stageResults')}
                </div>

                <div className="flex gap-2">
                  <select
                    value={stageId}
                    onChange={(event) => setStageId(event.target.value)}
                    className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm"
                  >
                    {publishedStages.map((stage) => (
                      <option key={stage.id} value={stage.id}>
                        Stage {stage.stage_number}
                      </option>
                    ))}
                  </select>

                  <select
                    value={stageResultView}
                    onChange={(event) =>
                      setStageResultView(event.target.value as StageResultView)
                    }
                    className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm"
                  >
                    <option value="stage_general">{t('results.stageResult')}</option>
                    {selectedStageAllowsSprintPointView ? (
                      <option value="stage_sprint">{t('results.sprintPoints')}</option>
                    ) : null}
                    {!selectedStageIsTimeTrialLike ? (
                      <option value="stage_mountain">{t('results.mountainPoints')}</option>
                    ) : null}
                  </select>
                </div>
              </div>

              {selectedStageWeatherCanceled ? (
                <div className="mt-4">
                  <WeatherCancellationNotice stage={selectedStage} race={race} />
                </div>
              ) : renderResultsState(
                stageResultsLoading,
                stageResultsError,
                'stage results',
                stageResultsPayload !== null
              ) ?? (
                stageResultView === 'stage_general' ? (
                  <StageResultsTable
                    rows={
                      stageResultsPayload?.stage_results ??
                      []
                    }
                    participantTeams={participantTeams}
                    ncClubKits={isNationalChampionshipRace(race) ? ncClubKits : undefined}
                    classificationRows={stageResultsPayload?.classifications ?? []}
                    currentClubId={viewerTeamId}
                    viewerClubFamilyIds={viewerTeamIds}
                    onOpenTeamProfile={openTeamProfileFromRaceInfo}
                    onOpenRiderProfile={openRiderProfileFromRaceInfo}
                  />
                ) : (
                  <StagePointResultsTable
                    rows={stagePointRows}
                    view={stagePointAggregateView}
                    participantTeams={participantTeams}
                    ncClubKits={isNationalChampionshipRace(race) ? ncClubKits : undefined}
                    currentClubId={viewerTeamId}
                    viewerClubFamilyIds={viewerTeamIds}
                    onOpenTeamProfile={openTeamProfileFromRaceInfo}
                    onOpenRiderProfile={openRiderProfileFromRaceInfo}
                  />
                )
              )}

              <div className="mt-auto flex justify-end pt-4">
                <button
                  type="button"
                  onClick={() => setFullStandingModal('stage')}
                  disabled={fullStageStandingRows.length === 0}
                  className="rounded-xl border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-700 shadow-sm transition hover:bg-slate-100 disabled:cursor-not-allowed disabled:opacity-40"
                >
                  {t('results.fullStageStanding')}
                </button>
              </div>
            </div>
          </div>

          <CollapsibleRaceSection
            eyebrow={t('rewards.eyebrow')}
            title={t('rewards.title')}
            description={t('rewards.description')}
            defaultOpen={false}
          >
            {/* This panel always loads OFFICIAL persisted race awards, even when
                an internal race replay comparison is active. Do not label it preview. */}
            <RaceRewardsTotalsPanel
              raceId={race.id}
              viewerTeamId={viewerTeamId}
            />
          </CollapsibleRaceSection>
        </div>
          )}
        </div>
      ) : null}

      {fullStandingModal ? (
        <div
          className="fixed inset-0 z-[70] flex items-center justify-center bg-slate-950/35 backdrop-blur-sm p-4"
          role="dialog"
          aria-modal="true"
          aria-label={fullStandingModal === 'race' ? t('results.fullRaceStanding') : t('results.fullStageStanding')}
          onMouseDown={(event) => {
            if (event.currentTarget === event.target) setFullStandingModal(null)
          }}
        >
          <div className="flex max-h-[88vh] w-full max-w-6xl flex-col overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-2xl">
            <div className="flex items-center justify-between gap-4 border-b border-slate-200 px-5 py-4">
              <div>
                <div className="text-xs font-semibold uppercase tracking-[0.14em] text-slate-500">
                  {fullStandingModal === 'race'
                    ? 'General classification'
                    : selectedStage
                      ? `Stage ${selectedStage.stage_number}`
                      : 'Stage'}
                </div>
                <h3 className="mt-1 text-xl font-bold text-slate-950">
                  {fullStandingModal === 'race' ? t('results.fullRaceStanding') : t('results.fullStageStanding')}
                </h3>
                {fullStandingModal === 'race' ? (
                  <div className="mt-2 flex flex-wrap gap-1.5 text-xs font-semibold text-slate-600">
                    <span className="rounded-full bg-slate-100 px-2.5 py-1">Started {fullRaceFieldSummary.started}</span>
                    <span className="rounded-full bg-emerald-50 px-2.5 py-1 text-emerald-700">Active {fullRaceFieldSummary.active}</span>
                    {fullRaceFieldSummary.dsq > 0 ? <span className="rounded-full bg-rose-50 px-2.5 py-1 text-rose-700">DSQ {fullRaceFieldSummary.dsq}</span> : null}
                    {fullRaceFieldSummary.dnf > 0 ? <span className="rounded-full bg-amber-50 px-2.5 py-1 text-amber-700">DNF {fullRaceFieldSummary.dnf}</span> : null}
                    {fullRaceFieldSummary.dns > 0 ? <span className="rounded-full bg-amber-50 px-2.5 py-1 text-amber-700">DNS {fullRaceFieldSummary.dns}</span> : null}
                    {fullRaceFieldSummary.otl > 0 ? <span className="rounded-full bg-amber-50 px-2.5 py-1 text-amber-700">OTL {fullRaceFieldSummary.otl}</span> : null}
                  </div>
                ) : null}
              </div>
              <button
                type="button"
                onClick={() => setFullStandingModal(null)}
                className="rounded-full border border-slate-200 bg-white px-4 py-2 text-sm font-semibold text-slate-600 hover:bg-slate-50"
              >
                {t('application.close')}
              </button>
            </div>

            <div className="overflow-auto">
              {fullStandingModal === 'race' ? (
                <table className="min-w-[1120px] w-full text-sm">
                  <thead className="sticky top-0 bg-slate-100 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
                    <tr>
                      <th className="px-3 py-3">#</th>
                      <th className="px-3 py-3">{t('results.country')}</th>
                      <th className="px-3 py-3">{t('results.rider')}</th>
                      <th className="px-3 py-3">{t('results.team')}</th>
                      <th className="px-3 py-3 text-right">{t('results.time')}</th>
                      <th className="px-3 py-3 text-right">{t('results.gap')}</th>
                      <th className="px-3 py-3">{t('results.status')}</th>
                      <th className="px-3 py-3">History</th>
                    </tr>
                  </thead>
                  <tbody>
                    {fullRaceStandingRows.map((row) => {
                      const participantRider = row.rider_id
                        ? fullStandingParticipantRiderById.get(row.rider_id)
                        : null
                      const riderName =
                        participantRider?.rider_full_name?.trim() ||
                        row.rider_name_snapshot?.trim() ||
                        participantRider?.rider_name_snapshot?.trim() ||
                        '—'
                      const countryCode =
                        row.country_code_snapshot ||
                        participantRider?.country_code_snapshot ||
                        participantRider?.country_code ||
                        null
                      const normalizedStatus = String(row.status || 'not_classified').trim().toLowerCase()
                      const isActive = normalizedStatus === 'active'
                      const statusLabel = isActive
                        ? 'Active'
                        : normalizedStatus === 'not_classified'
                          ? 'Not classified'
                          : normalizedStatus.toUpperCase()
                      const reasonLabel = row.status_reason_code
                        ? row.status_reason_code
                            .replace(/_/g, ' ')
                            .replace(/^./, (value) => value.toUpperCase())
                        : null
                      const jerseyDetail =
                        row.required_jersey_units !== null &&
                        row.available_jersey_units !== null
                          ? `${row.required_jersey_units} required, ${row.available_jersey_units} available`
                          : null
                      const lastResultLabel = row.last_result_stage_number
                        ? [
                            `Stage ${row.last_result_stage_number}`,
                            row.last_result_rank ? `#${row.last_result_rank}` : null,
                            row.last_result_elapsed_seconds !== null
                              ? formatRaceClock(row.last_result_elapsed_seconds)
                              : null,
                          ]
                            .filter(Boolean)
                            .join(' · ')
                        : null

                      return (
                        <tr
                          key={`full-race-${row.rider_id ?? row.start_number ?? riderName}`}
                          className={`border-b border-slate-100 ${isActive ? '' : 'bg-slate-50/60'}`}
                        >
                          <td className="px-3 py-3 font-semibold">{isActive ? row.rank ?? '—' : '—'}</td>
                          <td className="px-3 py-3">
                            <div className="flex items-center gap-2">
                              <SmallCountryFlag code={countryCode} />
                              <span>{normalizeCountryCode(countryCode) ?? '—'}</span>
                            </div>
                          </td>
                          <td className="px-3 py-3 font-semibold text-slate-950">{riderName}</td>
                          <td className="px-3 py-3 text-slate-600">
                            {isNationalChampionshipRace(race) ? (
                              <RaceResultRiderKit
                                riderId={row.rider_id}
                                teamId={row.team_id}
                                teamName={row.team_name_snapshot}
                                participantTeams={participantTeams}
                                ncClubKits={ncClubKits}
                                onOpenTeamProfile={openTeamProfileFromRaceInfo}
                              />
                            ) : row.team_name_snapshot ?? '—'}
                          </td>
                          <td className="px-3 py-3 text-right font-semibold">
                            {isActive ? formatRaceClock(row.total_time_seconds) : '—'}
                          </td>
                          <td className="px-3 py-3 text-right text-slate-600">
                            {isActive
                              ? row.rank === 1 ? '—' : formatClassificationGap(row.gap_seconds)
                              : '—'}
                          </td>
                          <td className="px-3 py-3 font-semibold text-slate-700">
                            <div>{statusLabel}</div>
                            {!isActive && row.status_from_stage_number ? (
                              <div className="mt-0.5 text-xs font-medium text-slate-500">
                                From Stage {row.status_from_stage_number}
                              </div>
                            ) : null}
                          </td>
                          <td className="px-3 py-3 text-xs leading-5 text-slate-600">
                            {!isActive && reasonLabel ? (
                              <div className="font-semibold text-slate-700">
                                {reasonLabel}{jerseyDetail ? ` (${jerseyDetail})` : ''}
                              </div>
                            ) : null}
                            {!isActive && lastResultLabel ? (
                              <div>Last result: {lastResultLabel}</div>
                            ) : null}
                            {isActive ? '—' : null}
                          </td>
                        </tr>
                      )
                    })}
                  </tbody>
                </table>
              ) : (
                <table className="min-w-[940px] w-full text-sm">
                  <thead className="sticky top-0 bg-slate-100 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
                    <tr>
                      <th className="px-3 py-3">#</th>
                      <th className="px-3 py-3">{t('results.country')}</th>
                      <th className="px-3 py-3">{t('results.rider')}</th>
                      <th className="px-3 py-3">{t('results.team')}</th>
                      <th className="px-3 py-3 text-right">{t('results.time')}</th>
                      <th className="px-3 py-3 text-right">{t('results.gap')}</th>
                      <th className="px-3 py-3">{t('results.status')}</th>
                    </tr>
                  </thead>
                  <tbody>
                    {fullStageStandingRows.map((row) => {
                      const participantRider = row.rider_id
                        ? fullStandingParticipantRiderById.get(row.rider_id)
                        : null
                      const countryCode =
                        row.rider_country_code ||
                        row.nationality_code ||
                        row.country_code ||
                        participantRider?.country_code_snapshot ||
                        participantRider?.country_code ||
                        null
                      const riderName =
                        row.full_name?.trim() ||
                        row.rider_full_name?.trim() ||
                        participantRider?.rider_full_name?.trim() ||
                        row.display_name?.trim() ||
                        row.rider_name?.trim() ||
                        participantRider?.rider_name_snapshot?.trim() ||
                        row.rider_name_snapshot?.trim() ||
                        '—'
                      const normalizedStatus = String(row.status ?? 'finished').trim().toLowerCase()
                      const isFinished = normalizedStatus === 'finished'
                      const gapSeconds = getStageResultGapSeconds(row, fullStageWinnerElapsedSeconds)

                      return (
                        <tr key={`full-stage-${row.rider_id ?? row.rank}`} className="border-b border-slate-100">
                          <td className="px-3 py-3 font-semibold">{row.rank ?? '—'}</td>
                          <td className="px-3 py-3">
                            <div className="flex items-center gap-2">
                              <SmallCountryFlag code={countryCode} />
                              <span>{normalizeCountryCode(countryCode) ?? '—'}</span>
                            </div>
                          </td>
                          <td className="px-3 py-3 font-semibold text-slate-950">{riderName}</td>
                          <td className="px-3 py-3 text-slate-600">
                            {isNationalChampionshipRace(race) ? (
                              <RaceResultRiderKit
                                riderId={row.rider_id}
                                teamId={row.team_id}
                                teamName={row.team_name_snapshot}
                                participantTeams={participantTeams}
                                ncClubKits={ncClubKits}
                                onOpenTeamProfile={openTeamProfileFromRaceInfo}
                              />
                            ) : row.team_name_snapshot ?? '—'}
                          </td>
                          <td className="px-3 py-3 text-right font-semibold">
                            {isFinished ? formatRaceClock(row.elapsed_seconds) : '—'}
                          </td>
                          <td className="px-3 py-3 text-right text-slate-600">
                            {isFinished
                              ? row.rank === 1
                                ? '—'
                                : gapSeconds === 0
                                  ? 's.t.'
                                  : gapSeconds !== null
                                    ? `+${formatGapValue(gapSeconds)}`
                                    : '—'
                              : '—'}
                          </td>
                          <td className="px-3 py-3 font-semibold text-slate-700">
                            {normalizedStatus ? normalizedStatus.toUpperCase() : '—'}
                          </td>
                        </tr>
                      )
                    })}
                  </tbody>
                </table>
              )}
            </div>
          </div>
        </div>
      ) : null}
    </section>
  )
}

function RaceClassificationTable({
  rows,
  view,
  participantTeams,
  currentClubId,
  viewerClubFamilyIds,
  ncClubKits,
  onOpenTeamProfile,
  onOpenRiderProfile,
}: {
  rows: RaceClassificationRow[]
  view: ClassificationView
  participantTeams: RaceParticipantTeam[]
  currentClubId?: string | null
  viewerClubFamilyIds?: string[]
  ncClubKits?: Record<string, NationalRiderClubKit> | null
  onOpenTeamProfile: (teamId: string) => void
  onOpenRiderProfile: (riderId: string) => void
}) {
  if (rows.length === 0) {
    return (
      <div className="mt-4 rounded-xl bg-white p-4 text-sm text-slate-500">
        No classification data available for this view.
      </div>
    )
  }

  const isPointsView = view === 'points' || view === 'mountain'
  const isGeneralView = view === 'general'
  const columnCount = isPointsView || isGeneralView ? 4 : 5
  const leaderRow = rows.find(row => row.entity_type !== 'team' && row.rank === 1)
  const leaderTotalSeconds = leaderRow?.total_time_seconds == null
    ? null
    : Number(leaderRow.total_time_seconds)
  const viewerTeamId = getViewerTeamId(currentClubId)
  const viewerTeamIds = getViewerTeamIds(viewerTeamId, viewerClubFamilyIds)
  const userRiderIds = getUserRiderIdSet(participantTeams, viewerTeamIds)
  const participantRiderById = new Map(
    participantTeams.flatMap((team) =>
      team.riders.map(
        (rider) => [rider.rider_id, rider] as const
      )
    )
  )
  const { topRows, extraUserRows } = buildTopRowsWithUserExtras(
    rows,
    (row) => {
      if (row.entity_type === 'team') {
        return isViewerTeamRow(row, viewerTeamIds)
      }

      return Boolean(
        (row.rider_id && userRiderIds.has(row.rider_id)) ||
          isViewerTeamRow(row, viewerTeamIds)
      )
    },
    15
  )

  const getFullClassificationRiderName = (row: RaceClassificationRow): string => {
    const participantRider = row.rider_id
      ? participantRiderById.get(row.rider_id)
      : null

    return (
      participantRider?.rider_full_name?.trim() ||
      row.display_name_snapshot?.trim() ||
      participantRider?.rider_name_snapshot?.trim() ||
      '—'
    )
  }

  const renderLinkedRiderName = (row: RaceClassificationRow) => {
    const label = getFullClassificationRiderName(row)

    if (!row.rider_id) {
      return <span className={RESULT_RIDER_NAME_ONE_LINE_CLASS}>{label}</span>
    }

    return (
      <button
        type="button"
        onClick={() => onOpenRiderProfile(row.rider_id as string)}
        className={RESULT_RIDER_NAME_ONE_LINE_CLASS}
        title={label}
      >
        {label}
      </button>
    )
  }

  const renderLinkedTeamName = (teamId?: string | null, label?: string | null, riderId?: string | null) => (
    <RaceResultRiderKit
      riderId={riderId ?? null}
      teamId={teamId ?? null}
      teamName={label ?? null}
      participantTeams={participantTeams}
      ncClubKits={riderId ? ncClubKits : undefined}
      onOpenTeamProfile={onOpenTeamProfile}
    />
  )

  const renderRow = (row: RaceClassificationRow) => (
    <tr
      key={`${row.classification_type}-${row.entity_type}-${row.rank}-${row.rider_id ?? row.team_id ?? row.display_name_snapshot}`}
      className={`${viewerTeamRowClass(row, viewerTeamIds)} border-b border-slate-100`}
    >
      <td className="px-3 py-3 font-semibold text-slate-900">
        {row.rank ?? '—'}
      </td>

      <td className="px-3 py-3 font-medium text-slate-900 whitespace-nowrap">
        {row.entity_type === 'team'
          ? renderLinkedTeamName(row.team_id, row.display_name_snapshot)
          : renderLinkedRiderName(row)}
      </td>

      <td className="max-w-0 px-2 py-1.5 text-slate-500">
        {row.entity_type === 'team'
          ? '—'
          : renderLinkedTeamName(row.team_id, row.team_name_snapshot, row.rider_id)}
      </td>

      <td className="px-3 py-3 text-right font-semibold text-slate-900">
        {isPointsView
          ? formatResultPoints(row.points)
          : isGeneralView
            ? formatGeneralClassificationTime(row, Number.isFinite(leaderTotalSeconds) ? leaderTotalSeconds : null)
            : formatRaceClock(row.total_time_seconds)}
      </td>

      {!isPointsView && !isGeneralView ? (
        <td className="px-3 py-3 text-right text-slate-500">
          {formatClassificationGap(row.gap_seconds)}
        </td>
      ) : null}
    </tr>
  )

  return (
    <div className="mt-4 overflow-x-auto rounded-xl bg-white">
      <table className="min-w-full table-fixed text-sm">
        <colgroup>
          <col className="w-[8%]" />
          <col className={isPointsView ? 'w-[40%]' : isGeneralView ? 'w-[43%]' : 'w-[37%]'} />
          <col className={isPointsView ? 'w-[35%]' : isGeneralView ? 'w-[35%]' : 'w-[32%]'} />
          <col className={isPointsView ? 'w-[17%]' : isGeneralView ? 'w-[14%]' : 'w-[16%]'} />
          {!isPointsView && !isGeneralView ? <col className="w-[7%]" /> : null}
        </colgroup>
        <thead>
          <tr className="border-b border-slate-200 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
            <th className="px-3 py-3">#</th>
            <th className="px-3 py-3">{view === 'team' ? t('results.team') : t('results.rider')}</th>
            <th className="px-3 py-3">{t('results.team')}</th>
            <th className="px-3 py-3 text-right">
              {isPointsView ? t('results.pointsColumn') : t('results.time')}
            </th>
            {!isPointsView && !isGeneralView ? (
              <th className="px-3 py-3 text-right">{t('results.gap')}</th>
            ) : null}
          </tr>
        </thead>

        <tbody>
          {topRows.map(renderRow)}

          {rows.length > topRows.length ? (
            <EllipsisTableRow colSpan={columnCount} />
          ) : null}

          {extraUserRows.map(renderRow)}
        </tbody>
      </table>
    </div>
  )
}

function StageResultsTable({
  rows,
  participantTeams,
  classificationRows,
  currentClubId,
  viewerClubFamilyIds,
  ncClubKits,
  fullReport = false,
  onOpenTeamProfile,
  onOpenRiderProfile,
}: {
  rows: RaceStageResultRow[]
  participantTeams: RaceParticipantTeam[]
  classificationRows?: RaceClassificationRow[]
  currentClubId?: string | null
  viewerClubFamilyIds?: string[]
  ncClubKits?: Record<string, NationalRiderClubKit> | null
  fullReport?: boolean
  onOpenTeamProfile: (teamId: string) => void
  onOpenRiderProfile: (riderId: string) => void
}) {
  if (rows.length === 0) {
    return (
      <div className="mt-4 rounded-xl bg-white p-4 text-sm text-slate-500">
        No stage result data available.
      </div>
    )
  }

  const participantRiderById = new Map(
    participantTeams.flatMap((team) =>
      team.riders.map(
        (rider) => [rider.rider_id, rider] as const
      )
    )
  )

  const classificationRiderNameById = new Map<string, string>()

  for (const classificationRow of classificationRows ?? []) {
    const riderId = classificationRow.rider_id?.trim()
    const displayName = classificationRow.display_name_snapshot?.trim()

    if (!riderId || !displayName) continue

    const existingName = classificationRiderNameById.get(riderId)

    /*
     * Stage-result rows often only contain short snapshots such as
     * "G. Peeters". The classification payload, however, already has
     * the full display name for the same rider on the same race/stage.
     * Prefer that full-name source so non-user riders are not stuck with
     * initial-only names in the Stage Results table.
     */
    if (!existingName || displayName.length > existingName.length) {
      classificationRiderNameById.set(riderId, displayName)
    }
  }

  function getFullStageResultRiderName(
    row: RaceStageResultRow
  ): string {
    const participantRider = row.rider_id
      ? participantRiderById.get(row.rider_id)
      : null

    const classificationFullName = row.rider_id
      ? classificationRiderNameById.get(row.rider_id)
      : null

    return (
      classificationFullName?.trim() ||
      row.full_name?.trim() ||
      row.rider_full_name?.trim() ||
      participantRider?.rider_full_name?.trim() ||
      row.display_name?.trim() ||
      row.rider_name?.trim() ||
      participantRider?.rider_name_snapshot?.trim() ||
      row.rider_name_snapshot?.trim() ||
      '—'
    )
  }

  const sortedRows = sortRankedRows(rows)
  const winnerElapsedSeconds = (() => {
    const winner = sortedRows.find(
      (row) => row.rank === 1 && row.elapsed_seconds !== null && row.elapsed_seconds !== undefined
    )
    const parsed = Number(winner?.elapsed_seconds)

    return Number.isFinite(parsed) ? parsed : null
  })()
  const viewerTeamId = getViewerTeamId(currentClubId)
  const viewerTeamIds = getViewerTeamIds(viewerTeamId, viewerClubFamilyIds)
  const userRiderIds = getUserRiderIdSet(participantTeams, viewerTeamIds)
  const { topRows, extraUserRows } = buildTopRowsWithUserExtras(
    rows,
    (row) =>
      Boolean(
        (row.rider_id && userRiderIds.has(row.rider_id)) ||
          isViewerTeamRow(row, viewerTeamIds)
      ),
    15
  )

  const renderLinkedStageResultRiderName = (row: RaceStageResultRow) => {
    const label = getFullStageResultRiderName(row)

    if (!row.rider_id) {
      return <span className={RESULT_RIDER_NAME_ONE_LINE_CLASS}>{label}</span>
    }

    return (
      <button
        type="button"
        onClick={() => onOpenRiderProfile(row.rider_id as string)}
        className={RESULT_RIDER_NAME_ONE_LINE_CLASS}
        title={label}
      >
        {label}
      </button>
    )
  }

  const renderReportTeamName = (row: RaceStageResultRow) => {
    const team = getResultParticipantTeam(participantTeams, row.team_id, row.team_name_snapshot)
    const label = team ? getParticipantTeamName(team) : row.team_name_snapshot || '—'
    const teamId = team?.participating_club_id || team?.club_id || team?.owner_club_id || team?.team_id || team?.id
    const content = <><span className="flex h-7 w-7 shrink-0 items-center justify-center rounded bg-white border border-slate-100">{team?.logo_url_snapshot && <img src={team.logo_url_snapshot} alt="" className="h-full w-full object-contain" loading="lazy" onError={e=>{e.currentTarget.style.display='none'}}/>}</span><span className="min-w-0 break-words">{label}</span></>
    return teamId ? <button type="button" className="flex gap-1.5 items-center text-left hover:underline" onClick={()=>onOpenTeamProfile(teamId)}>{content}</button> : <span className="flex gap-1.5 items-center">{content}</span>
  }
  const formatReportTime = (row: RaceStageResultRow) => {
    if (row.rank===1) return formatRaceClock(row.elapsed_seconds)
    if (row.rank == null) return row.status ? row.status.toUpperCase() : '—'
    const gap=getStageResultGapSeconds(row,winnerElapsedSeconds)
    return gap==null?'—':`+${Math.round(gap)} s`
  }
  const renderLinkedStageResultTeamName = (row: RaceStageResultRow) => (
    <RaceResultRiderKit
      riderId={row.rider_id}
      teamId={row.team_id}
      teamName={row.team_name_snapshot}
      participantTeams={participantTeams}
      ncClubKits={ncClubKits}
      onOpenTeamProfile={onOpenTeamProfile}
    />
  )

  const renderRow = (row: RaceStageResultRow) => (
    <tr
      key={`${row.rank}-${row.rider_id}`}
      className={`${fullReport && row.rider_id && userRiderIds.has(row.rider_id) ? VIEWER_TEAM_ROW_HIGHLIGHT_CLASS : viewerTeamRowClass(row, viewerTeamIds)} border-b border-slate-100`}
    >
      <td className={fullReport?'px-2 py-2 font-semibold text-slate-900':'px-3 py-3 font-semibold text-slate-900'}>
        {row.rank ?? '—'}
      </td>

      <td className={fullReport?'px-2 py-2 font-medium text-slate-900':'px-3 py-3 font-medium text-slate-900 whitespace-nowrap'}>
        {fullReport && row.rider_id ? <button type="button" className="text-left break-words hover:underline" onClick={()=>onOpenRiderProfile(row.rider_id!)}>{getFullStageResultRiderName(row)}</button> : renderLinkedStageResultRiderName(row)}
      </td>

      <td className="max-w-0 px-2 py-1.5 text-slate-500">
        {fullReport?renderReportTeamName(row):renderLinkedStageResultTeamName(row)}
      </td>

      <td className="px-3 py-3 text-right">
        <div className="font-semibold text-slate-900">
          {fullReport?formatReportTime(row):formatStageResultTime(row, winnerElapsedSeconds)}
        </div>
      </td>
    </tr>
  )

  return (
    <div className={fullReport?'max-h-[390px] overflow-auto rounded-xl bg-white':'mt-4 overflow-x-auto rounded-xl bg-white'}>
      <table className={fullReport?'w-full table-fixed text-xs sm:text-sm':'min-w-full table-fixed text-sm'}>
        <colgroup>
          <col className="w-[8%]" />
          <col className={fullReport?"w-[37%]":"w-[44%]"} />
          <col className={fullReport?"w-[37%]":"w-[36%]"} />
          <col className={fullReport?"w-[18%]":"w-[12%]"} />
        </colgroup>
        <thead className={fullReport?'sticky top-0 z-10 bg-slate-50':undefined}>
          <tr className="border-b border-slate-200 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
            <th className="px-3 py-3">#</th>
            <th className="px-3 py-3">{t('results.rider')}</th>
            <th className="px-3 py-3">{t('results.team')}</th>
            <th className="px-3 py-3 text-right">{t('results.time')}</th>
          </tr>
        </thead>

        <tbody>
          {(fullReport?sortedRows:topRows).map(renderRow)}

          {!fullReport && rows.length > topRows.length ? <EllipsisTableRow colSpan={4} /> : null}

          {!fullReport&&extraUserRows.map(renderRow)}
        </tbody>
      </table>
    </div>
  )
}

function StageReportResultsPanel({raceId,stageId,participantTeams,currentClubId,viewerClubFamilyIds,onOpenTeamProfile,onOpenRiderProfile}:{
  raceId:string;stageId:string;participantTeams:RaceParticipantTeam[];currentClubId?:string|null;viewerClubFamilyIds?:string[];onOpenTeamProfile:(id:string)=>void;onOpenRiderProfile:(id:string)=>void
}) {
  const {t}=useTranslation('raceDetail')
  const [rows,setRows]=useState<RaceStageResultRow[]|null>(null)
  const [error,setError]=useState(false)
  useEffect(()=>{
    let active=true
    setRows(null);setError(false)
    void (async()=>{
      try{
        const {data,error}=await raceDetailReadRpc('get_race_results_view_v1',{p_race_id:raceId,p_after_stage_id:stageId})
        if(error)throw error
        const payload=normalizeRaceResultsPayload(data)
        if(payload.stage_id!==stageId||payload.race_id!==raceId)throw new Error('stage mismatch')
        // Reuse already-loaded official participant names; make at most one batched
        // lookup only for riders whose full names are absent from both sources.
        const knownNames=new Map(participantTeams.flatMap(team=>team.riders.map(r=>[r.rider_id,r.rider_full_name] as const)))
        const missing=payload.stage_results.filter(r=>!r.full_name&&!r.rider_full_name&&!(r.rider_id&&knownNames.get(r.rider_id)))
        const hydrated=missing.length?await hydrateStageResultFullNames(missing):[]
        const updated=new Map(hydrated.map(r=>[r.rider_id,r]))
        if(active)setRows(payload.stage_results.map(r=>updated.get(r.rider_id)??r))
      }catch{if(active)setError(true)}
    })()
    return()=>{active=false}
  },[raceId,stageId])
  return <section className="min-w-0 rounded-xl border border-slate-200 bg-white p-3">
    <h3 className="mb-2 text-sm font-bold text-slate-900">{t('results.stageResults')}</h3>
    {error?<p role="status" className="text-sm text-slate-600">{t('stagePerformanceReport.reportError')}</p>:rows===null?<p role="status" className="text-sm text-slate-600">{t('stagePerformanceReport.loading')}</p>:<StageResultsTable fullReport rows={rows} participantTeams={participantTeams} currentClubId={currentClubId} viewerClubFamilyIds={viewerClubFamilyIds} onOpenTeamProfile={onOpenTeamProfile} onOpenRiderProfile={onOpenRiderProfile}/>}
  </section>
}

function StagePointResultsTable({
  rows,
  view,
  participantTeams,
  currentClubId,
  viewerClubFamilyIds,
  ncClubKits,
  onOpenTeamProfile,
  onOpenRiderProfile,
}: {
  rows: AggregatedStagePointResultRow[]
  view: StagePointAggregateView
  participantTeams: RaceParticipantTeam[]
  currentClubId?: string | null
  viewerClubFamilyIds?: string[]
  ncClubKits?: Record<string, NationalRiderClubKit> | null
  onOpenTeamProfile: (teamId: string) => void
  onOpenRiderProfile: (riderId: string) => void
}) {
  const label = view === 'mountain' ? 'mountain point' : 'sprint point'

  if (rows.length === 0) {
    return (
      <div className="mt-4 rounded-xl bg-white p-4 text-sm text-slate-500">
        No {label} data available for this stage.
      </div>
    )
  }

  const showBonus = view === 'sprint'
  const columnCount = showBonus ? 5 : 4
  const viewerTeamId = getViewerTeamId(currentClubId)
  const viewerTeamIds = getViewerTeamIds(viewerTeamId, viewerClubFamilyIds)
  const userRiderIds = getUserRiderIdSet(participantTeams, viewerTeamIds)
  const participantRiderById = new Map(
    participantTeams.flatMap((team) =>
      team.riders.map(
        (rider) => [rider.rider_id, rider] as const
      )
    )
  )
  const { topRows, extraUserRows } = buildTopRowsWithUserExtras(
    rows,
    (row) =>
      Boolean(
        (row.rider_id && userRiderIds.has(row.rider_id)) ||
          isViewerTeamRow(row, viewerTeamIds)
      ),
    15
  )

  const getFullPointRiderName = (row: AggregatedStagePointResultRow): string => {
    const participantRider = row.rider_id
      ? participantRiderById.get(row.rider_id)
      : null

    return (
      participantRider?.rider_full_name?.trim() ||
      row.rider_name_snapshot?.trim() ||
      participantRider?.rider_name_snapshot?.trim() ||
      '—'
    )
  }

  const renderLinkedPointRiderName = (row: AggregatedStagePointResultRow) => {
    const label = getFullPointRiderName(row)

    if (!row.rider_id) {
      return <span className={RESULT_RIDER_NAME_ONE_LINE_CLASS}>{label}</span>
    }

    return (
      <button
        type="button"
        onClick={() => onOpenRiderProfile(row.rider_id as string)}
        className={RESULT_RIDER_NAME_ONE_LINE_CLASS}
        title={label}
      >
        {label}
      </button>
    )
  }

  const renderLinkedPointTeamName = (row: AggregatedStagePointResultRow) => (
    <RaceResultRiderKit
      riderId={row.rider_id}
      teamId={row.team_id}
      teamName={row.team_name_snapshot}
      participantTeams={participantTeams}
      ncClubKits={ncClubKits}
      onOpenTeamProfile={onOpenTeamProfile}
    />
  )

  const renderRow = (row: AggregatedStagePointResultRow) => (
    <tr
      key={`${view}-${row.rank}-${row.rider_id ?? row.rider_name_snapshot}`}
      className={`${viewerTeamRowClass(row, viewerTeamIds)} border-b border-slate-100`}
    >
      <td className="px-3 py-3 font-semibold text-slate-900">
        {row.rank ?? '—'}
      </td>

      <td className="px-3 py-3 font-medium text-slate-900 whitespace-nowrap">
        {renderLinkedPointRiderName(row)}
      </td>

      <td className="max-w-0 px-2 py-1.5 text-slate-500">
        {renderLinkedPointTeamName(row)}
      </td>

      <td className="px-3 py-3 text-right font-semibold text-slate-900">
        {row.points_awarded}
      </td>

      {showBonus ? (
        <td className="px-3 py-3 text-right text-slate-500">
          {row.bonus_seconds_awarded > 0 ? `${row.bonus_seconds_awarded}s` : '—'}
        </td>
      ) : null}
    </tr>
  )

  return (
    <div className="mt-4 overflow-x-auto rounded-xl bg-white">
      <table className="min-w-full table-fixed text-sm">
        <colgroup>
          <col className="w-[8%]" />
          <col className={showBonus ? 'w-[38%]' : 'w-[44%]'} />
          <col className={showBonus ? 'w-[34%]' : 'w-[32%]'} />
          <col className={showBonus ? 'w-[10%]' : 'w-[16%]'} />
          {showBonus ? <col className="w-[10%]" /> : null}
        </colgroup>
        <thead>
          <tr className="border-b border-slate-200 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
            <th className="px-3 py-3">#</th>
            <th className="px-3 py-3">{t('results.rider')}</th>
            <th className="px-3 py-3">{t('results.team')}</th>
            <th className="px-3 py-3 text-right">{t('results.pts')}</th>
            {showBonus ? (
              <th className="px-3 py-3 text-right">{t('results.bonus')}</th>
            ) : null}
          </tr>
        </thead>

        <tbody>
          {topRows.map(renderRow)}

          {rows.length > topRows.length ? (
            <EllipsisTableRow colSpan={columnCount} />
          ) : null}

          {extraUserRows.map(renderRow)}
        </tbody>
      </table>
    </div>
  )
}

export type BackendStageProfilePoint = {
  km: number
  elevation: number
}

/**
 * Global display-only micro-terrain mode.
 *
 * Set this one switch to false to restore the previous stage-profile design
 * everywhere without touching Supabase or any race-engine data.
 *
 * IMPORTANT:
 * - Never used by the race engine.
 * - Never written back to Supabase.
 * - Never used by replay terrain timing / gradients.
 * - Every authoritative profile point remains an exact anchor.
 */
const ENABLE_DISPLAY_ONLY_STAGE_MICRO_TERRAIN = true

/**
 * Second reversible display-only layer for long triangle-looking relief.
 *
 * Toggle this to false to return to the current micro-terrain design while
 * keeping the earlier flat/rolling visual improvement enabled.
 */
const ENABLE_DISPLAY_ONLY_MAJOR_RELIEF_SHAPING = true

/**
 * Display-only simplification for genuinely large sustained relief.
 *
 * Only monotonic climbs/descents with more than 400 m cumulative vertical
 * change are simplified. Smaller climbs, rollers and all other profile
 * sections keep their existing behaviour unchanged.
 */
const ENABLE_DISPLAY_ONLY_LARGE_RELIEF_SIMPLIFICATION = true
const DISPLAY_ONLY_LARGE_RELIEF_THRESHOLD_METERS = 400

function getStageVisualSeed(stageId: string | null | undefined): number {
  if (!stageId) return 0

  let seed = 0

  for (let index = 0; index < stageId.length; index += 1) {
    seed = (seed * 31 + stageId.charCodeAt(index)) % 1000003
  }

  return seed
}

function simplifyDisplayOnlyLargeReliefRuns(
  anchors: BackendStageProfilePoint[],
  stageSeed: number
): BackendStageProfilePoint[] {
  if (
    !ENABLE_DISPLAY_ONLY_LARGE_RELIEF_SIMPLIFICATION ||
    anchors.length < 3
  ) {
    return anchors
  }

  const simplified: BackendStageProfilePoint[] = []

  const pushUnique = (point: BackendStageProfilePoint) => {
    const last = simplified[simplified.length - 1]

    if (
      last &&
      Math.abs(last.km - point.km) < 0.000001
    ) {
      simplified[simplified.length - 1] = point
      return
    }

    simplified.push(point)
  }

  let index = 0

  while (index < anchors.length - 1) {
    const runStartIndex = index
    const firstDelta =
      anchors[index + 1].elevation - anchors[index].elevation
    const direction = Math.sign(firstDelta)

    if (direction === 0) {
      pushUnique(anchors[index])
      index += 1
      continue
    }

    let runEndIndex = index + 1

    while (runEndIndex < anchors.length - 1) {
      const nextDelta =
        anchors[runEndIndex + 1].elevation -
        anchors[runEndIndex].elevation
      const nextDirection = Math.sign(nextDelta)

      if (nextDirection !== direction) break

      runEndIndex += 1
    }

    const start = anchors[runStartIndex]
    const end = anchors[runEndIndex]
    const totalVerticalMeters =
      end.elevation - start.elevation
    const spanKm = end.km - start.km

    if (
      Math.abs(totalVerticalMeters) >
        DISPLAY_ONLY_LARGE_RELIEF_THRESHOLD_METERS &&
      spanKm > 0
    ) {
      pushUnique(start)

      /*
       * Replace the many small source steps inside a large sustained climb or
       * descent with only three broad slope sections. The progression remains
       * strictly monotonic: no artificial mini-climbs or mini-descents.
       *
       * Small deterministic variation stops every large climb from sharing
       * exactly the same geometry, while keeping the requested simple shape.
       */
      const pattern =
        (stageSeed + runStartIndex * 17 + runEndIndex * 11) % 3

      const firstFraction =
        pattern === 0 ? 0.31 : pattern === 1 ? 0.36 : 0.28
      const secondFraction =
        pattern === 0 ? 0.68 : pattern === 1 ? 0.72 : 0.64

      const firstProgress =
        direction > 0
          ? pattern === 0
            ? 0.25
            : pattern === 1
              ? 0.34
              : 0.22
          : pattern === 0
            ? 0.29
            : pattern === 1
              ? 0.36
              : 0.26

      const secondProgress =
        direction > 0
          ? pattern === 0
            ? 0.7
            : pattern === 1
              ? 0.76
              : 0.62
          : pattern === 0
            ? 0.68
            : pattern === 1
              ? 0.74
              : 0.64

      pushUnique({
        km: start.km + spanKm * firstFraction,
        elevation:
          start.elevation +
          totalVerticalMeters * firstProgress,
      })

      pushUnique({
        km: start.km + spanKm * secondFraction,
        elevation:
          start.elevation +
          totalVerticalMeters * secondProgress,
      })

      pushUnique(end)
      index = runEndIndex
      continue
    }

    pushUnique(anchors[index])
    index += 1
  }

  pushUnique(anchors[anchors.length - 1])

  return simplified
}

function getDisplayOnlyMicroTerrainAmplitudeMeters(
  terrainType: string | null | undefined,
  absoluteGradientPercent: number,
  anchorIndex: number,
  stageSeed: number
): number {
  if (!ENABLE_DISPLAY_ONLY_STAGE_MICRO_TERRAIN) return 0

  const normalizedTerrain = String(terrainType ?? '').toLowerCase()

  const baseAmplitude =
    normalizedTerrain === 'hilly'
      ? 24
      : normalizedTerrain === 'mountain'
        ? 18
        : normalizedTerrain === 'cobbled'
          ? 14
          : normalizedTerrain === 'individual_time_trial' ||
              normalizedTerrain === 'team_time_trial' ||
              normalizedTerrain === 'prologue' ||
              normalizedTerrain === 'time_trial'
            ? 10
            : 10

  // Do not visually distort real sustained climbs/descents.
  const slopeFactor =
    absoluteGradientPercent >= 5
      ? 0.2
      : absoluteGradientPercent >= 3
        ? 0.4
        : absoluteGradientPercent >= 1.5
          ? 0.7
          : 1

  const deterministicVariation =
    0.85 + (((stageSeed + anchorIndex * 17) % 31) / 30) * 0.3

  return baseAmplitude * slopeFactor * deterministicVariation
}

function shouldApplyDisplayOnlyMajorReliefShaping(
  spanKm: number,
  elevationDeltaMeters: number,
  terrainType: string | null | undefined
): boolean {
  if (!ENABLE_DISPLAY_ONLY_MAJOR_RELIEF_SHAPING) return false

  const normalizedTerrain = String(terrainType ?? '').toLowerCase()
  const absoluteGain = Math.abs(elevationDeltaMeters)

  // Deliberately leave short punchy ramps alone. The purpose of this helper
  // is to break up long artificial triangles, not rewrite every small climb.
  const minimumSpanKm =
    normalizedTerrain === 'mountain'
      ? 8
      : normalizedTerrain === 'hilly'
        ? 9
        : 11

  const minimumGainMeters =
    normalizedTerrain === 'mountain'
      ? 120
      : normalizedTerrain === 'hilly'
        ? 130
        : 150

  return spanKm >= minimumSpanKm && absoluteGain >= minimumGainMeters
}

function getDisplayOnlyMajorReliefAdjustmentMeters(
  fraction: number,
  spanKm: number,
  elevationDeltaMeters: number,
  terrainType: string | null | undefined,
  anchorIndex: number,
  stageSeed: number
): number {
  if (
    !shouldApplyDisplayOnlyMajorReliefShaping(
      spanKm,
      elevationDeltaMeters,
      terrainType
    )
  ) {
    return 0
  }

  const absoluteGain = Math.abs(elevationDeltaMeters)
  const envelope = Math.sin(Math.PI * fraction)

  // Long transitions get several broad sub-ramps/shelves. The stage seed
  // chooses a stable pattern per stage so profiles do not all look alike.
  const pattern = (stageSeed + anchorIndex * 13) % 4
  const phase = ((stageSeed + anchorIndex * 29) % 180) * (Math.PI / 180)

  const wave =
    pattern === 0
      ? Math.sin(fraction * Math.PI * 4 + phase) * 0.72 +
        Math.sin(fraction * Math.PI * 8 + phase * 0.35) * 0.28
      : pattern === 1
        ? Math.sin(fraction * Math.PI * 3 + phase) * 0.68 +
          Math.sin(fraction * Math.PI * 7 + phase * 0.5) * 0.32
        : pattern === 2
          ? Math.sin(fraction * Math.PI * 5 + phase) * 0.62 +
            Math.sin(fraction * Math.PI * 2 + phase * 0.4) * 0.38
          : Math.sin(fraction * Math.PI * 4.5 + phase) * 0.7 +
            Math.sin(fraction * Math.PI * 6.5 + phase * 0.55) * 0.3

  // Cap the visual deviation so the real summit/base remains dominant.
  // Scale with both total gain and transition length.
  const amplitudeMeters = Math.min(
    85,
    absoluteGain * 0.16,
    18 + spanKm * 1.6
  )

  return envelope * wave * amplitudeMeters
}

function clampDisplayOnlyReliefElevation(
  value: number,
  startElevation: number,
  endElevation: number,
  fraction: number
): number {
  const low = Math.min(startElevation, endElevation)
  const high = Math.max(startElevation, endElevation)
  const totalGain = high - low

  if (totalGain <= 0) return value

  // Internal sub-peaks may approach the real summit/base, but should not
  // visually create a higher summit or deeper valley than the authoritative
  // anchors at either end of the interval.
  const endpointGuard = Math.max(2, totalGain * 0.015)
  const guardedLow = low + endpointGuard * Math.sin(Math.PI * fraction)
  const guardedHigh = high - endpointGuard * Math.sin(Math.PI * fraction)

  return Math.min(guardedHigh, Math.max(guardedLow, value))
}

function softenDisplayOnlyLowReliefPeakShoulders(
  displayPoints: BackendStageProfilePoint[],
  anchors: BackendStageProfilePoint[],
  terrainType: string | null | undefined
): BackendStageProfilePoint[] {
  if (
    !ENABLE_DISPLAY_ONLY_ABSOLUTE_ELEVATION_SCALING ||
    displayPoints.length < 3 ||
    anchors.length < 3
  ) {
    return displayPoints
  }

  const normalizedTerrain = String(terrainType ?? '').toLowerCase()
  const stageMin = Math.min(...anchors.map((point) => point.elevation))
  const stageMax = Math.max(...anchors.map((point) => point.elevation))
  const stageRange = stageMax - stageMin

  // This correction is mainly for low/moderate-relief classics and punchy
  // stages. Genuine large mountain relief should keep its authoritative shape.
  if (
    stageRange > 750 &&
    normalizedTerrain !== 'cobbled' &&
    normalizedTerrain !== 'hilly'
  ) {
    return displayPoints
  }

  const anchorKmKeys = new Set(
    anchors.map((point) => point.km.toFixed(4))
  )
  const softened = displayPoints.map((point) => ({ ...point }))

  for (let index = 1; index < anchors.length - 1; index += 1) {
    const previous = anchors[index - 1]
    const peak = anchors[index]
    const next = anchors[index + 1]

    const leftRise = peak.elevation - previous.elevation
    const rightDrop = peak.elevation - next.elevation
    const leftSpan = peak.km - previous.km
    const rightSpan = next.km - peak.km

    if (
      leftRise < 45 ||
      rightDrop < 45 ||
      leftSpan <= 0 ||
      rightSpan <= 0
    ) {
      continue
    }

    // Do not try to reshape genuinely tiny few-kilometre climbs.
    if (leftSpan + rightSpan < 9 || Math.max(leftSpan, rightSpan) < 4) {
      continue
    }

    const prominence = Math.min(leftRise, rightDrop)
    const shoulderRadiusKm = Math.min(
      7,
      Math.max(2.5, Math.min(leftSpan, rightSpan) * 0.55)
    )
    const shoulderDepthMeters = Math.min(
      70,
      Math.max(18, prominence * 0.42)
    )

    for (const point of softened) {
      if (anchorKmKeys.has(point.km.toFixed(4))) continue

      const distanceKm = Math.abs(point.km - peak.km)
      if (distanceKm >= shoulderRadiusKm) continue

      const proximity = 1 - distanceKm / shoulderRadiusKm
      const desiredShoulder =
        peak.elevation -
        shoulderDepthMeters *
          Math.pow(distanceKm / shoulderRadiusKm, 0.75)

      if (point.elevation < desiredShoulder) {
        // Blend rather than force a plateau. This broadens needle-like peaks
        // while keeping the actual KOM/summit anchor exactly untouched.
        const blend = 0.38 * proximity * proximity
        point.elevation +=
          (desiredShoulder - point.elevation) * blend
      }
    }
  }

  return softened
}

export function getDisplayOnlyStageProfilePoints(
  stageId: string | null | undefined,
  points: BackendStageProfilePoint[],
  terrainType?: string | null
): BackendStageProfilePoint[] {
  if (
    (!ENABLE_DISPLAY_ONLY_STAGE_MICRO_TERRAIN &&
      !ENABLE_DISPLAY_ONLY_MAJOR_RELIEF_SHAPING) ||
    points.length < 2
  ) {
    return points
  }

  const sourceAnchors = [...points]
    .map((point) => ({
      km: Number(point.km),
      elevation: Number(point.elevation),
    }))
    .filter(
      (point) =>
        Number.isFinite(point.km) &&
        Number.isFinite(point.elevation)
    )
    .sort((left, right) => left.km - right.km)

  if (sourceAnchors.length < 2) return points

  const stageSeed = getStageVisualSeed(stageId)
  const anchors = simplifyDisplayOnlyLargeReliefRuns(
    sourceAnchors,
    stageSeed
  )

  if (anchors.length < 2) return points

  const displayPoints: BackendStageProfilePoint[] = []

  for (let anchorIndex = 0; anchorIndex < anchors.length - 1; anchorIndex += 1) {
    const start = anchors[anchorIndex]
    const end = anchors[anchorIndex + 1]
    const spanKm = end.km - start.km

    if (spanKm <= 0) continue

    const elevationDeltaMeters = end.elevation - start.elevation
    const segmentGradientPercent =
      (elevationDeltaMeters / (spanKm * 1000)) * 100
    const majorReliefActive = shouldApplyDisplayOnlyMajorReliefShaping(
      spanKm,
      elevationDeltaMeters,
      terrainType
    )

    const microAmplitudeMeters =
      getDisplayOnlyMicroTerrainAmplitudeMeters(
        terrainType,
        Math.abs(segmentGradientPercent),
        anchorIndex,
        stageSeed
      ) * (majorReliefActive ? 0.35 : 1)

    // About one visual point per km. These points are render-only.
    const stepCount = Math.max(2, Math.ceil(spanKm))

    for (let step = 0; step < stepCount; step += 1) {
      const fraction = step / stepCount
      const km = start.km + spanKm * fraction
      const baseline =
        start.elevation + elevationDeltaMeters * fraction

      const envelope = Math.sin(Math.PI * fraction)
      const microPhase =
        ((stageSeed % 360) * Math.PI) / 180 +
        anchorIndex * 0.67
      const microWave =
        Math.sin(fraction * Math.PI * 2 + microPhase) * 0.72 +
        Math.sin(fraction * Math.PI * 4 + microPhase * 0.43) * 0.28

      const microAdjustment =
        envelope * microWave * microAmplitudeMeters

      const majorReliefAdjustment =
        getDisplayOnlyMajorReliefAdjustmentMeters(
          fraction,
          spanKm,
          elevationDeltaMeters,
          terrainType,
          anchorIndex,
          stageSeed
        )

      const shapedElevation = majorReliefActive
        ? clampDisplayOnlyReliefElevation(
            baseline + majorReliefAdjustment + microAdjustment,
            start.elevation,
            end.elevation,
            fraction
          )
        : baseline + microAdjustment

      displayPoints.push({
        km,
        elevation: shapedElevation,
      })
    }
  }

  // Preserve the final authoritative anchor exactly.
  displayPoints.push(anchors[anchors.length - 1])

  return softenDisplayOnlyLowReliefPeakShoulders(
    displayPoints,
    anchors,
    terrainType
  )
}

export function getDisplayOnlyProfileMinimumVerticalSpan(
  terrainType: string | null | undefined
): number | null {
  if (!ENABLE_DISPLAY_ONLY_STAGE_MICRO_TERRAIN) return null

  switch (String(terrainType ?? '').toLowerCase()) {
    case 'flat':
      return 140

    case 'hilly':
      return 500

    case 'cobbled':
      return 320

    case 'individual_time_trial':
    case 'team_time_trial':
    case 'time_trial':
    case 'prologue':
      return 220

    // Real mountain profiles keep the existing large vertical scale.
    case 'mountain':
    default:
      return null
  }
}

type TerrainReplaySegment = {
  startKm: number
  endKm: number
  distanceKm: number
  climbMultiplier: number
  weightedDistance: number
}

type TerrainReplayTimingModel = {
  distanceKm: number
  totalWeightedDistance: number
  durationFactor: number
  segments: TerrainReplaySegment[]
}

function getTerrainReplayClimbMultiplier(gradientPercent: number): number {
  if (!Number.isFinite(gradientPercent) || gradientPercent <= 0.5) return 1

  /*
   * Flat and downhill sections keep the normal replay movement speed.
   * Positive gradients consume more replay time, so the leader marker visibly
   * slows on climbs without changing any authoritative race-engine result.
   */
  return Math.min(3, 1 + (gradientPercent - 0.5) * 0.15)
}

function buildTerrainReplayTimingModel(
  points: BackendStageProfilePoint[],
  distanceKm: number
): TerrainReplayTimingModel {
  const safeDistanceKm = Math.max(1, Number(distanceKm) || 1)
  const normalized = points
    .map((point) => ({
      km: Math.max(0, Math.min(safeDistanceKm, Number(point.km) || 0)),
      elevation: Number(point.elevation) || 0,
    }))
    .sort((left, right) => left.km - right.km)
    .filter(
      (point, index, rows) =>
        index === 0 || Math.abs(point.km - rows[index - 1].km) > 0.000001
    )

  if (normalized.length === 0) {
    normalized.push(
      { km: 0, elevation: 0 },
      { km: safeDistanceKm, elevation: 0 }
    )
  } else {
    if (normalized[0].km > 0) {
      normalized.unshift({ km: 0, elevation: normalized[0].elevation })
    }

    const last = normalized[normalized.length - 1]
    if (last.km < safeDistanceKm) {
      normalized.push({ km: safeDistanceKm, elevation: last.elevation })
    }
  }

  const segments: TerrainReplaySegment[] = []

  for (let index = 1; index < normalized.length; index += 1) {
    const previous = normalized[index - 1]
    const next = normalized[index]
    const segmentDistanceKm = Math.max(0, next.km - previous.km)

    if (segmentDistanceKm <= 0) continue

    const gradientPercent =
      ((next.elevation - previous.elevation) / (segmentDistanceKm * 1000)) *
      100
    const climbMultiplier = getTerrainReplayClimbMultiplier(gradientPercent)

    segments.push({
      startKm: previous.km,
      endKm: next.km,
      distanceKm: segmentDistanceKm,
      climbMultiplier,
      weightedDistance: segmentDistanceKm * climbMultiplier,
    })
  }

  if (segments.length === 0) {
    segments.push({
      startKm: 0,
      endKm: safeDistanceKm,
      distanceKm: safeDistanceKm,
      climbMultiplier: 1,
      weightedDistance: safeDistanceKm,
    })
  }

  const totalWeightedDistance = segments.reduce(
    (sum, segment) => sum + segment.weightedDistance,
    0
  )

  return {
    distanceKm: safeDistanceKm,
    totalWeightedDistance: Math.max(safeDistanceKm, totalWeightedDistance),
    durationFactor: Math.max(1, totalWeightedDistance / safeDistanceKm),
    segments,
  }
}

function getTerrainAwareDistanceProgressFraction(
  elapsedFraction: number,
  model: TerrainReplayTimingModel
): number {
  const normalizedElapsed = Math.max(0, Math.min(1, elapsedFraction))
  const targetWeightedDistance =
    normalizedElapsed * model.totalWeightedDistance
  let completedWeightedDistance = 0

  for (const segment of model.segments) {
    const segmentEnd =
      completedWeightedDistance + segment.weightedDistance

    if (targetWeightedDistance <= segmentEnd) {
      const segmentFraction = Math.max(
        0,
        Math.min(
          1,
          (targetWeightedDistance - completedWeightedDistance) /
            Math.max(segment.weightedDistance, 0.000001)
        )
      )
      const currentKm =
        segment.startKm + segment.distanceKm * segmentFraction

      return Math.max(
        0,
        Math.min(1, currentKm / Math.max(model.distanceKm, 1))
      )
    }

    completedWeightedDistance = segmentEnd
  }

  return 1
}


function getTerrainAwareElapsedProgressFractionForDistance(
  distanceFraction: number,
  model: TerrainReplayTimingModel
): number {
  const normalizedDistance = Math.max(0, Math.min(1, distanceFraction))
  const targetKm = normalizedDistance * model.distanceKm
  let completedWeightedDistance = 0

  for (const segment of model.segments) {
    if (targetKm >= segment.endKm) {
      completedWeightedDistance += segment.weightedDistance
      continue
    }

    if (targetKm <= segment.startKm) break

    const segmentDistanceCompleted = targetKm - segment.startKm
    completedWeightedDistance +=
      segmentDistanceCompleted * segment.climbMultiplier
    break
  }

  return Math.max(
    0,
    Math.min(
      1,
      completedWeightedDistance /
        Math.max(model.totalWeightedDistance, 0.000001)
    )
  )
}

type StageRouteMarker = {
  type: string
  km: number
  label: string
  category?: string | null
}

type StageProfileDetailItem = Record<string, JsonValue>

type StageProfileDetailPayload = {
  stage_id: string
  race_id: string
  stage_number: number
  stage_title: string | null
  route_label: string | null
  stage_summary: string | null
  weather_summary: string | null
  weather_snapshot: JsonObject | null
  stage_weather?: JsonObject | null
  phase9_preparation?: JsonObject | null
  distance_km: number | null
  elevation_gain_m: number | null
  terrain_type: string | null
  profile_type: string | null
  terrain_split: {
    flat?: number
    hilly?: number
    mountain?: number
    cobbled?: number
  } | null
  profile_points: BackendStageProfilePoint[]
  route_markers: StageRouteMarker[]
  intermediate_sprints: StageProfileDetailItem[]
  mountain_climbs: StageProfileDetailItem[]
  has_profile: boolean
}

function normalizeStageProfilePoint(value: unknown): BackendStageProfilePoint | null {
  const point = getRecord(value)
  const km = Number(point.km)
  const elevation = Number(point.elevation ?? point.elevation_m)

  if (!Number.isFinite(km) || !Number.isFinite(elevation)) return null

  return { km, elevation }
}

function normalizeStageRouteMarker(value: unknown): StageRouteMarker | null {
  const marker = getRecord(value)
  const km = Number(marker.km)

  if (!Number.isFinite(km)) return null

  const categoryValue =
    typeof marker.category === 'string' && marker.category.trim()
      ? marker.category.trim()
      : typeof marker.kom_category === 'string' && marker.kom_category.trim()
        ? marker.kom_category.trim()
        : typeof marker.climb_category === 'string' && marker.climb_category.trim()
          ? marker.climb_category.trim()
          : null

  return {
    type: typeof marker.type === 'string' ? marker.type.toLowerCase() : 'marker',
    km,
    label:
      typeof marker.label === 'string' && marker.label.trim()
        ? getLocalizedRouteMarkerLabel(marker.label, typeof marker.type === 'string' ? marker.type : null)
        : typeof marker.type === 'string'
          ? getLocalizedRouteMarkerLabel(null, marker.type)
          : 'Marker',
    category: categoryValue,
  }
}

function normalizeStageProfileDetailPayload(value: unknown): StageProfileDetailPayload {
  const record = getRecord(value)
  const terrainSplit = getRecord(record.terrain_split)
  const stageWeather = getRecord(record.stage_weather)

  return {
    stage_id: typeof record.stage_id === 'string' ? record.stage_id : '',
    race_id: typeof record.race_id === 'string' ? record.race_id : '',
    stage_number: Number.isFinite(Number(record.stage_number)) ? Number(record.stage_number) : 0,
    stage_title: typeof record.stage_title === 'string' ? record.stage_title : null,
    route_label: typeof record.route_label === 'string' ? record.route_label : null,
    stage_summary: typeof record.stage_summary === 'string' ? record.stage_summary : null,
    weather_summary: typeof record.weather_summary === 'string' ? record.weather_summary : null,
    weather_snapshot: getRecord(record.weather_snapshot) as JsonObject,
    stage_weather: Object.keys(stageWeather).length
      ? (stageWeather as JsonObject)
      : null,
    phase9_preparation: (() => {
      const phase9Preparation = getRecord(
        record.phase9_preparation ?? record.phase9Preparation
      )
      return Object.keys(phase9Preparation).length
        ? (phase9Preparation as JsonObject)
        : null
    })(),
    distance_km: Number.isFinite(Number(record.distance_km)) ? Number(record.distance_km) : null,
    elevation_gain_m: Number.isFinite(Number(record.elevation_gain_m))
      ? Number(record.elevation_gain_m)
      : null,
    terrain_type: typeof record.terrain_type === 'string' ? record.terrain_type : null,
    profile_type: typeof record.profile_type === 'string' ? record.profile_type : null,
    terrain_split: Object.keys(terrainSplit).length
      ? {
          flat: Number.isFinite(Number(terrainSplit.flat)) ? Number(terrainSplit.flat) : 0,
          hilly: Number.isFinite(Number(terrainSplit.hilly)) ? Number(terrainSplit.hilly) : 0,
          mountain: Number.isFinite(Number(terrainSplit.mountain)) ? Number(terrainSplit.mountain) : 0,
          cobbled: Number.isFinite(Number(terrainSplit.cobbled)) ? Number(terrainSplit.cobbled) : 0,
        }
      : null,
    profile_points: arrayOrEmpty<unknown>(record.profile_points)
      .map(normalizeStageProfilePoint)
      .filter((point): point is BackendStageProfilePoint => point !== null)
      .sort((a, b) => a.km - b.km),
    route_markers: arrayOrEmpty<unknown>(record.route_markers)
      .map(normalizeStageRouteMarker)
      .filter((marker): marker is StageRouteMarker => marker !== null)
      .sort((a, b) => a.km - b.km),
    intermediate_sprints: arrayOrEmpty<StageProfileDetailItem>(record.intermediate_sprints),
    mountain_climbs: arrayOrEmpty<StageProfileDetailItem>(record.mountain_climbs),
    has_profile: Boolean(record.has_profile),
  }
}


function formatProfileDetailValue(value: JsonValue | number | string | null | undefined): string {
  if (value === null || value === undefined) return '—'

  if (Array.isArray(value)) {
    return value.length ? value.map((entry) => formatProfileDetailValue(entry)).join(' / ') : '—'
  }

  if (typeof value === 'object') {
    const entries = Object.entries(value as Record<string, JsonValue>)
    return entries.length
      ? entries.map(([key, entryValue]) => `${humanizeCode(key)}: ${formatProfileDetailValue(entryValue)}`).join(' · ')
      : '—'
  }

  return String(value)
}

function formatPointsSchemeLabel(value: JsonValue | undefined): string {
  if (!Array.isArray(value) || value.length === 0) return '—'

  return value.map((entry) => formatProfileDetailValue(entry)).join(' / ')
}

function hasConfiguredPointValues(value: JsonValue | undefined): boolean {
  return Array.isArray(value) && value.length > 0
}

const DEFAULT_FINISH_POINTS_SCHEME: JsonValue[] = [25, 20, 16, 14, 12, 10, 8, 6, 4, 2]
const DEFAULT_TIME_TRIAL_FINISH_POINTS_SCHEME: JsonValue[] = [15, 12, 10, 8, 6, 5, 4, 3, 2, 1]
const DEFAULT_FINISH_TIME_BONUSES: JsonValue[] = [10, 6, 4]

function StagePointCard({
  title,
  subtitle,
  points,
  bonuses,
  variant,
}: {
  title: string
  subtitle: string
  points: JsonValue | undefined
  bonuses: JsonValue | undefined
  variant: 'sprint' | 'mountain'
}) {
  const { t } = useTranslation('raceDetail')
  const isSprint = variant === 'sprint'

  return (
    <div
      className={`flex w-full items-start justify-between gap-4 rounded-2xl border px-4 py-3 text-sm ${
        isSprint
          ? 'border-green-200 bg-green-50/60'
          : 'border-red-200 bg-red-50/60'
      }`}
    >
      <div className="min-w-0">
        <div className="font-semibold text-slate-950">{title}</div>
        <div className="mt-1 text-slate-600">{subtitle}</div>
      </div>

      <div className="min-w-[220px] text-right text-slate-600">
        <div>
          <span className="font-medium text-slate-500">{i18n.t('stage.pointsLabel', { ns: 'raceDetail' })} </span>
          {formatPointsSchemeLabel(points)}
        </div>

        {hasConfiguredPointValues(bonuses) ? (
          <div className="mt-1">
            <span className="font-medium text-slate-500">{i18n.t('stage.timeBonuses', { ns: 'raceDetail' })} </span>
            {formatPointsSchemeLabel(bonuses)}
          </div>
        ) : null}
      </div>
    </div>
  )
}

type SprintStagePoint = StageProfileDetailItem & {
  pointType: 'sprint'
  sortKm: number
  sortIndex: number
}

type KOMStagePoint = StageProfileDetailItem & {
  pointType: 'kom'
  sortKm: number
  sortIndex: number
}

function SprintCard({ sprint }: { sprint: SprintStagePoint }) {
  const { t } = useTranslation('raceDetail')
  return (
    <StagePointCard
      variant="sprint"
      title={t('stage.sprintNumber', { number: formatProfileDetailValue(sprint['number']) })}
      subtitle={`km ${formatProfileDetailValue(sprint['km'])}`}
      points={sprint['points_scheme']}
      bonuses={sprint['time_bonus_seconds']}
    />
  )
}

function KOMCard({ climb }: { climb: KOMStagePoint }) {
  const name = formatProfileDetailValue(climb['name'])
  const category = formatProfileDetailValue(climb['category'])
  const km = formatProfileDetailValue(climb['km'])
  const lengthKm = formatProfileDetailValue(climb['length_km'])
  const avgGradient = formatProfileDetailValue(climb['avg_gradient'])

  return (
    <StagePointCard
      variant="mountain"
      title={`${name} · ${category}`}
      subtitle={`km ${km}${lengthKm !== '—' ? ` · ${lengthKm} km` : ''}${
        avgGradient !== '—' ? ` at ${avgGradient}%` : ''
      }`}
      points={climb['points_scheme']}
      bonuses={climb['time_bonus_seconds']}
    />
  )
}

function getProfileDetailNumber(
  item: StageProfileDetailItem | null | undefined,
  key: string
): number | null {
  const value = item?.[key]

  if (typeof value !== 'number' && typeof value !== 'string') return null

  return asNumber(value)
}

function getProfileDetailBoolean(
  item: StageProfileDetailItem | null | undefined,
  key: string
): boolean {
  const value = item?.[key]

  if (typeof value === 'boolean') return value
  if (typeof value === 'number') return value === 1

  if (typeof value === 'string') {
    const normalized = value.trim().toLowerCase()
    return normalized === 'true' || normalized === '1' || normalized === 'yes'
  }

  return false
}

const isSameKm = (a: unknown, b: unknown) =>
  Math.abs(Number(a) - Number(b)) < 0.11

function getFinishClimb(
  mountainClimbs: StageProfileDetailItem[],
  finishKm: number | null
): StageProfileDetailItem | null {
  const markedFinishClimb = mountainClimbs.find((climb) =>
    getProfileDetailBoolean(climb, 'is_finish_climb')
  )

  if (markedFinishClimb) return markedFinishClimb

  if (finishKm === null) return null

  return (
    mountainClimbs.find((climb) => {
      const climbKm = getProfileDetailNumber(climb, 'km')
      return climbKm !== null && Math.abs(climbKm - finishKm) <= 0.2
    }) ?? null
  )
}

function StageFinishPointCard({
  isMountainFinish,
  finishKm,
  finishPoint,
  finishClimb,
  suppressTimeBonuses = false,
  allowDefaultFinishPoints = true,
  defaultFinishPointsScheme = DEFAULT_FINISH_POINTS_SCHEME,
}: {
  isMountainFinish: boolean
  finishKm: number | string | null | undefined
  finishPoint?: RaceStagePoint | null
  finishClimb?: StageProfileDetailItem | null
  suppressTimeBonuses?: boolean
  allowDefaultFinishPoints?: boolean
  defaultFinishPointsScheme?: JsonValue[]
}) {
  const { t } = useTranslation('raceDetail')
  const configuredFinishBonuses = finishPoint?.time_bonus_seconds
  const finishPointBonuses = suppressTimeBonuses
    ? []
    : hasConfiguredPointValues(configuredFinishBonuses)
      ? configuredFinishBonuses
      : DEFAULT_FINISH_TIME_BONUSES
  const configuredFinishPoints = finishPoint?.points_scheme
  const finishPoints = allowDefaultFinishPoints
    ? hasConfiguredPointValues(configuredFinishPoints)
      ? configuredFinishPoints
      : defaultFinishPointsScheme
    : configuredFinishPoints ?? []

  if (isMountainFinish) {
    const climbName = formatProfileDetailValue(finishClimb?.['name'])
    const category = formatProfileDetailValue(finishClimb?.['category'])
    const lengthKm = formatProfileDetailValue(finishClimb?.['length_km'])
    const avgGradient = formatProfileDetailValue(finishClimb?.['avg_gradient'])
    const titleDetails = [climbName, category]
      .filter((value) => value && value !== '—')
      .join(' · ')

    return (
      <div className="flex w-full items-start justify-between gap-4 rounded-2xl border border-red-200 bg-red-50/60 px-4 py-3 text-sm">
        <div className="min-w-0">
          <div className="font-semibold text-slate-950">
            {titleDetails ? `🏁 Mountain finish · ${titleDetails}` : '🏁 Mountain finish'}
          </div>

          <div className="mt-1 text-slate-600">
            km {formatProfileDetailValue(finishKm)}
            {lengthKm !== '—' ? ` · ${lengthKm} km` : ''}
            {avgGradient !== '—' ? ` at ${avgGradient}%` : ''}
          </div>
        </div>

        <div className="min-w-[260px] text-right text-slate-600">
          <div>
            <span className="font-medium text-slate-500">{t('stage.mountainClassification')} </span>
            {formatPointsSchemeLabel(finishClimb?.['points_scheme'])}
          </div>

          {hasConfiguredPointValues(finishPointBonuses) ? (
            <div className="mt-1">
              <span className="font-medium text-slate-500">{i18n.t('stage.gcTimeBonuses', { ns: 'raceDetail' })} </span>
              {formatPointsSchemeLabel(finishPointBonuses)}
            </div>
          ) : null}
        </div>
      </div>
    )
  }

  return (
    <div className="flex w-full items-start justify-between gap-4 rounded-2xl border border-green-200 bg-green-50/60 px-4 py-3 text-sm">
      <div className="min-w-0">
        <div className="font-semibold text-slate-950">{trRaceDetail('stage.finishSprint')}</div>
        <div className="mt-1 text-slate-600">km {formatProfileDetailValue(finishKm)}</div>
      </div>

      <div className="min-w-[260px] text-right text-slate-600">
        {hasConfiguredPointValues(finishPoints) ? (
          <div>
            <span className="font-medium text-slate-500">{t('stage.pointsClassificationFinish')} </span>
            {formatPointsSchemeLabel(finishPoints)}
          </div>
        ) : null}

        {hasConfiguredPointValues(finishPointBonuses) ? (
          <div className="mt-1">
            <span className="font-medium text-slate-500">{i18n.t('stage.gcTimeBonuses', { ns: 'raceDetail' })} </span>
            {formatPointsSchemeLabel(finishPointBonuses)}
          </div>
        ) : null}
      </div>
    </div>
  )
}


const STAGE_PROFILE_CHART_MARKER_TYPES = new Set([
  'start',
  'finish',
  'sprint',
  'kom',
  'climb',
  'mountain_climb',
])

type StageProfileChartMarker = StageRouteMarker & {
  chartType: string
  chartLabel: string
}

function getNormalizedChartMarkerType(marker: StageRouteMarker): string {
  return marker.type?.toLowerCase() ?? ''
}

function getClimbCategoryLabel(
  marker: StageRouteMarker,
  mountainClimbs: StageProfileDetailItem[]
): string {
  const matchingClimb = mountainClimbs.find((climb) => {
    const climbKm = getProfileDetailNumber(climb, 'km')
    return climbKm !== null && isSameKm(climbKm, marker.km)
  })
  const climbCategory = formatProfileDetailValue(matchingClimb?.['category'])
  const category =
    climbCategory && climbCategory !== '—'
      ? climbCategory
      : marker.category?.trim()

  if (category) {
    const normalizedCategory = category.toUpperCase()

    if (normalizedCategory === 'HC') return 'HC'

    const categoryMatch = category.match(/^cat(?:egory)?\s*(HC|\d+)$/i)
    if (categoryMatch) {
      const rawCategory = categoryMatch[1].toUpperCase()
      return rawCategory === 'HC' ? 'HC' : `Cat ${rawCategory}`
    }

    if (/^\d+$/.test(category)) return `Cat ${category}`

    return category
  }

  const label = marker.label?.trim() ?? ''
  const catMatch = label.match(/(?:cat(?:egory)?\s*)?(HC|[1-4])\b/i)

  if (!catMatch) return 'KOM'

  const rawCategory = catMatch[1].toUpperCase()
  return rawCategory === 'HC' ? 'HC' : `Cat ${rawCategory}`
}

function buildStageProfileChartMarkers(
  markers: StageRouteMarker[],
  mountainClimbs: StageProfileDetailItem[] = []
): StageProfileChartMarker[] {
  let sprintCount = 0

  return markers
    .filter((marker) => {
      const type = marker.type?.toLowerCase()
      return STAGE_PROFILE_CHART_MARKER_TYPES.has(type ?? '')
    })
    .map((marker) => {
      const chartType = getNormalizedChartMarkerType(marker)

      if (chartType === 'start') {
        return { ...marker, chartType, chartLabel: 'Start' }
      }

      if (chartType === 'finish') {
        return { ...marker, chartType, chartLabel: 'Finish' }
      }

      if (chartType === 'sprint') {
        sprintCount += 1
        return { ...marker, chartType, chartLabel: `Sprint ${sprintCount}` }
      }

      return { ...marker, chartType, chartLabel: getClimbCategoryLabel(marker, mountainClimbs) }
    })
}

type StageProfileReplayEntityMarker = {
  id: string
  label: string
  progressPercent: number
  startOrder: number
  highlighted?: boolean
  topLabel?: string | null
  topLabelColor?: string
  tooltipTitle?: string
  tooltipLines?: string[]
  tooltipCountryCode?: string | null
}

type StageProfileAuxiliaryMarker = {
  id: string
  km: number
  label: string
  color?: string
}

export function StageProfileChart({
  points,
  markers,
  distanceKm,
  terrainType,
  mountainClimbs = [],
  replayProgressPercent = null,
  replayEntityMarkers = [],
  replayEntityMarkerStyle = 'badge',
  auxiliaryMarkers = [],
  compact = false,
  roadReplayCompactUi = false,
  minimumVerticalSpanOverride = null,
}: {
  points: BackendStageProfilePoint[]
  markers: StageRouteMarker[]
  distanceKm: number
  terrainType?: string | null
  mountainClimbs?: StageProfileDetailItem[]
  replayProgressPercent?: number | null
  replayEntityMarkers?: StageProfileReplayEntityMarker[]
  replayEntityMarkerStyle?: 'badge' | 'line'
  auxiliaryMarkers?: StageProfileAuxiliaryMarker[]
  compact?: boolean
  roadReplayCompactUi?: boolean
  minimumVerticalSpanOverride?: number | null
}) {
  const { t } = useTranslation('raceDetail')
  const chartInstanceId = useId().replace(/:/g, '')
  const [hoveredReplayEntityId, setHoveredReplayEntityId] = useState<string | null>(null)

  if (!points.length || !distanceKm) {
    return (
      <div className="rounded-2xl bg-slate-50 px-4 py-8 text-sm text-slate-500">
        {t('stage.profileChartUnavailable')}
      </div>
    )
  }

  const normalizedPoints: StageProfilePoint[] = points.map((point) => ({
    km: Number(point.km),
    elevation_m: Number(point.elevation),
  }))

  const width = 1000
  const height = compact ? 242 : 280
  const padding = compact
    ? { top: 34, right: 18, bottom: 42, left: 64 }
    : { top: 52, right: 46, bottom: 46, left: 66 }
  const safeDistanceKm = Math.max(1, Number(distanceKm))
  const innerHeight = height - padding.top - padding.bottom
  const innerWidth = width - padding.left - padding.right
  const pathPayload = buildStageProfilePath(
    normalizedPoints,
    width,
    height,
    padding,
    terrainType,
    minimumVerticalSpanOverride
  )

  if (!pathPayload) {
    return (
      <div className="rounded-2xl bg-slate-50 px-4 py-8 text-sm text-slate-500">
        {t('stage.profileChartUnavailable')}
      </div>
    )
  }

  const parsed = JSON.parse(pathPayload) as {
    linePath: string
    areaPath: string
    coordinates: Array<{ x: number; y: number; km: number; elevation_m: number }>
    minElevation: number
    maxElevation: number
  }

  const rawTickValues = getElevationTickValues(parsed.minElevation, parsed.maxElevation)
  const targetLineCount = 5
  const stepIndex = Math.max(1, Math.ceil(rawTickValues.length / targetLineCount))
  const tickValues = rawTickValues.filter((_, index) => index % stepIndex === 0)
  const minKm = 0
  const maxKm = safeDistanceKm

  const xForKm = (km: number) => {
    const clampedKm = Math.max(minKm, Math.min(maxKm, Number(km)))
    return padding.left + ((clampedKm - minKm) / Math.max(maxKm - minKm, 1)) * innerWidth
  }

  const yForElevation = (elevation: number) =>
    padding.top +
    innerHeight -
    ((Number(elevation) - parsed.minElevation) / Math.max(parsed.maxElevation - parsed.minElevation, 1)) *
      innerHeight

  const filteredChartMarkers = buildStageProfileChartMarkers(markers, mountainClimbs)
  const chartMarkers = filteredChartMarkers.length
    ? filteredChartMarkers
    : buildStageProfileChartMarkers([
        { type: 'start', km: 0, label: trRaceDetail('stage.start') },
        { type: 'finish', km: safeDistanceKm, label: trRaceDetail('stage.finish') },
      ])

  const replayProgressFraction =
    replayProgressPercent === null
      ? null
      : Math.max(0, Math.min(1, replayProgressPercent / 100))
  const replayProgressKm =
    replayProgressFraction === null
      ? null
      : safeDistanceKm * replayProgressFraction
  const progressTrailGradientId = `stage-progress-trail-gradient-${chartInstanceId}`
  const progressAreaGradientId = `stage-progress-area-gradient-${chartInstanceId}`
  const progressTrailClipId = `stage-progress-trail-clip-${chartInstanceId}`
  const profileAboveMaskId = `stage-profile-above-mask-${chartInstanceId}`

  /*
   * IMPORTANT:
   * The stage profile itself is a cubic Bezier path. The replay progress must
   * therefore use that exact same geometry. A linear elevation interpolation
   * can sit above or below the visible road between stored profile points.
   *
   * This helper solves the Bezier segment at the exact chart X for the requested
   * kilometre, so current-position markers always terminate on the black road.
   */
  const profileCoordinates = [...parsed.coordinates].sort(
    (left, right) => left.km - right.km
  )

  const cubicValue = (
    start: number,
    control1: number,
    control2: number,
    end: number,
    t: number
  ): number => {
    const inverse = 1 - t
    return (
      inverse * inverse * inverse * start +
      3 * inverse * inverse * t * control1 +
      3 * inverse * t * t * control2 +
      t * t * t * end
    )
  }

  const getProfilePointAtKm = (
    km: number
  ): { x: number; y: number; km: number; elevation_m: number } => {
    const targetKm = Math.max(minKm, Math.min(maxKm, Number(km)))
    const targetX = xForKm(targetKm)

    if (profileCoordinates.length === 0) {
      return {
        x: targetX,
        y: yForElevation(parsed.minElevation),
        km: targetKm,
        elevation_m: parsed.minElevation,
      }
    }

    if (targetKm <= profileCoordinates[0].km) {
      return { ...profileCoordinates[0], x: targetX, km: targetKm }
    }

    const lastCoordinate = profileCoordinates[profileCoordinates.length - 1]
    if (targetKm >= lastCoordinate.km) {
      return { ...lastCoordinate, x: targetX, km: targetKm }
    }

    for (let index = 1; index < profileCoordinates.length; index += 1) {
      const previous = profileCoordinates[index - 1]
      const next = profileCoordinates[index]

      if (targetKm > next.km) continue

      const controlX = (previous.x + next.x) / 2

      /*
       * x(t) is monotonic for this profile curve, so a small binary search gives
       * the exact point on the same Bezier segment that the black line uses.
       */
      let low = 0
      let high = 1

      for (let iteration = 0; iteration < 28; iteration += 1) {
        const middle = (low + high) / 2
        const middleX = cubicValue(
          previous.x,
          controlX,
          controlX,
          next.x,
          middle
        )

        if (middleX < targetX) {
          low = middle
        } else {
          high = middle
        }
      }

      const t = (low + high) / 2
      const y = cubicValue(
        previous.y,
        previous.y,
        next.y,
        next.y,
        t
      )
      const elevationSpan = Math.max(parsed.maxElevation - parsed.minElevation, 1)
      const elevation_m =
        parsed.minElevation +
        ((padding.top + innerHeight - y) / Math.max(innerHeight, 1)) *
          elevationSpan

      return {
        x: targetX,
        y,
        km: targetKm,
        elevation_m,
      }
    }

    return { ...lastCoordinate, x: targetX, km: targetKm }
  }

  const replayProgressPoint =
    replayProgressKm === null ? null : getProfilePointAtKm(replayProgressKm)
  const replayProgressX = replayProgressPoint?.x ?? null
  const replayProgressY = replayProgressPoint?.y ?? null

  const activeReplayEntityMarkers = replayEntityMarkers
    .map((marker) => {
      const progressFraction = Math.max(
        0,
        Math.min(1, Number(marker.progressPercent) / 100)
      )
      const km = safeDistanceKm * progressFraction
      const profilePoint = getProfilePointAtKm(km)

      return {
        ...marker,
        km,
        x: profilePoint.x,
        y: profilePoint.y,
      }
    })
    .filter((marker) => marker.progressPercent > 0 && marker.progressPercent < 100)

  const activeAuxiliaryMarkers = auxiliaryMarkers
    .map((marker) => ({
      ...marker,
      x: xForKm(Number(marker.km)),
      color: marker.color ?? '#16a34a',
    }))
    .filter((marker) => marker.km > 0 && marker.km < safeDistanceKm)

  return (
    <div className="overflow-hidden rounded-2xl border border-slate-200 bg-white">
      <svg viewBox={`0 0 ${width} ${height}`} className="h-auto w-full">
        <defs>
          <mask id={profileAboveMaskId} maskUnits="userSpaceOnUse">
            <rect x="0" y="0" width={width} height={height} fill="white" />
            <path d={parsed.areaPath} fill="black" />
          </mask>
        </defs>
        {replayProgressX !== null ? (
          <defs>
            <clipPath
              id={progressTrailClipId}
              clipPathUnits="userSpaceOnUse"
            >
              <rect
                x={padding.left}
                y="0"
                width={Math.max(0, replayProgressX - padding.left)}
                height={height}
              />
            </clipPath>
            <linearGradient
              id={progressTrailGradientId}
              gradientUnits="userSpaceOnUse"
              x1={padding.left}
              y1="0"
              x2={Math.max(padding.left + 1, replayProgressX)}
              y2="0"
            >
              <stop offset="0%" stopColor="#2563eb" stopOpacity="0.14" />
              <stop offset="40%" stopColor="#2563eb" stopOpacity="0.34" />
              <stop offset="78%" stopColor="#2563eb" stopOpacity="0.72" />
              <stop offset="100%" stopColor="#2563eb" stopOpacity="1" />
            </linearGradient>
            <linearGradient
              id={progressAreaGradientId}
              gradientUnits="userSpaceOnUse"
              x1={padding.left}
              y1="0"
              x2={Math.max(padding.left + 1, replayProgressX)}
              y2="0"
            >
              <stop offset="0%" stopColor="#2563eb" stopOpacity="0.035" />
              <stop offset="34%" stopColor="#2563eb" stopOpacity="0.075" />
              <stop offset="70%" stopColor="#2563eb" stopOpacity="0.15" />
              <stop offset="100%" stopColor="#2563eb" stopOpacity="0.27" />
            </linearGradient>
          </defs>
        ) : null}

        {tickValues.map((tick) => {
          const y = yForElevation(tick)
          return (
            <g key={`tick-${tick}`}>
              <line
                x1={padding.left}
                y1={y}
                x2={width - padding.right}
                y2={y}
                stroke="#e2e8f0"
                strokeWidth="1"
              />
              <text
                x={padding.left - 12}
                y={y + 4}
                textAnchor="end"
                fontSize={roadReplayCompactUi ? '9' : '10'}
                fill="#64748b"
              >
                {tick} m
              </text>
            </g>
          )
        })}

        {replayProgressX !== null && replayProgressX > padding.left ? (
          <rect
            x={padding.left}
            y={padding.top}
            width={Math.max(0, replayProgressX - padding.left)}
            height={innerHeight}
            fill={`url(#${progressAreaGradientId})`}
            mask={`url(#${profileAboveMaskId})`}
            pointerEvents="none"
          />
        ) : null}

        <path d={parsed.areaPath} fill="rgba(250, 204, 21, 0.55)" />
        <path d={parsed.linePath} fill="none" stroke="#334155" strokeWidth="3" />

        {replayProgressX !== null && replayProgressY !== null ? (
          <g aria-label={`Replay progress ${Math.round(replayProgressPercent ?? 0)} percent`}>
            {replayProgressKm !== null && replayProgressKm > 0 ? (
              <path
                d={parsed.linePath}
                fill="none"
                stroke={`url(#${progressTrailGradientId})`}
                strokeWidth={compact ? 3.25 : 4}
                strokeLinecap="round"
                strokeLinejoin="round"
                clipPath={`url(#${progressTrailClipId})`}
              />
            ) : null}
            <line
              x1={replayProgressX}
              y1={padding.top}
              x2={replayProgressX}
              y2={replayProgressY}
              stroke="#2563eb"
              strokeWidth={compact ? 2.25 : 3}
              strokeLinecap="butt"
            />
          </g>
        ) : null}

        {activeReplayEntityMarkers.map((marker) => {
          const highlighted = marker.highlighted === true

          if (replayEntityMarkerStyle === 'line') {
            const tooltipLines = marker.tooltipLines ?? []
            const tooltipWidth = compact ? 176 : 196
            const tooltipHeight = 34 + Math.max(1, tooltipLines.length) * 17
            const tooltipX = Math.max(
              4,
              Math.min(width - tooltipWidth - 4, marker.x + 10)
            )
            const tooltipY = Math.max(
              4,
              Math.min(height - tooltipHeight - 4, padding.top + 8)
            )
            const tooltipVisible =
              hoveredReplayEntityId === marker.id &&
              Boolean(marker.tooltipTitle || tooltipLines.length > 0)

            return (
              <g
                key={`replay-entity-${marker.id}`}
                aria-label={`${marker.label}, start order ${marker.startOrder}, ${marker.km.toFixed(1)} kilometres`}
                tabIndex={0}
                role="button"
                style={{ cursor: 'help' }}
                onMouseEnter={() => setHoveredReplayEntityId(marker.id)}
                onMouseLeave={() => setHoveredReplayEntityId((current) => current === marker.id ? null : current)}
                onFocus={() => setHoveredReplayEntityId(marker.id)}
                onBlur={() => setHoveredReplayEntityId((current) => current === marker.id ? null : current)}
              >
                <g mask={`url(#${profileAboveMaskId})`}>
                  {highlighted ? (
                    <rect
                      x={marker.x - (compact ? 7 : 8)}
                      y={padding.top}
                      width={compact ? 14 : 16}
                      height={innerHeight}
                      fill="#2563eb"
                      opacity="0.08"
                    />
                  ) : null}
                  <line
                    x1={marker.x}
                    y1={padding.top}
                    x2={marker.x}
                    y2={height - padding.bottom}
                    stroke="transparent"
                    strokeWidth={compact ? 12 : 14}
                    pointerEvents="stroke"
                  />
                  <line
                    x1={marker.x}
                    y1={padding.top}
                    x2={marker.x}
                    y2={height - padding.bottom}
                    stroke={highlighted ? '#2563eb' : '#60a5fa'}
                    strokeWidth={highlighted ? (compact ? 2.8 : 3.2) : (compact ? 1.4 : 1.8)}
                    strokeLinecap="round"
                    pointerEvents="none"
                  />
                </g>

                {marker.topLabel ? (
                  <text
                    x={marker.x}
                    y={padding.top + (compact ? 11 : 13)}
                    textAnchor="middle"
                    fontSize={compact ? '8' : '9'}
                    fontWeight="800"
                    fill={marker.topLabelColor ?? '#0f172a'}
                    pointerEvents="none"
                    style={{
                      paintOrder: 'stroke',
                      stroke: 'white',
                      strokeWidth: compact ? 2.5 : 3,
                      strokeLinejoin: 'round',
                    }}
                  >
                    {marker.topLabel}
                  </text>
                ) : null}

                {tooltipVisible ? (
                  <foreignObject
                    x={tooltipX}
                    y={tooltipY}
                    width={tooltipWidth}
                    height={tooltipHeight}
                    pointerEvents="none"
                  >
                    <div className="rounded-xl border border-slate-200 bg-white/95 px-3 py-2 text-[10px] leading-4 text-slate-600 shadow-xl">
                      <div className="flex min-w-0 items-center gap-2">
                        {marker.tooltipCountryCode ? (
                          <CountryFlag code={marker.tooltipCountryCode} />
                        ) : null}
                        <div className="truncate font-bold text-slate-950">
                          {marker.tooltipTitle ?? marker.label}
                        </div>
                      </div>
                      <div className="mt-1">
                        {tooltipLines.map((line, index) => (
                          <div key={`${marker.id}-tooltip-${index}`} className="truncate">
                            {line}
                          </div>
                        ))}
                      </div>
                    </div>
                  </foreignObject>
                ) : null}
              </g>
            )
          }

          return (
            <g
              key={`replay-entity-${marker.id}`}
              aria-label={`${marker.label}, start order ${marker.startOrder}, ${marker.km.toFixed(1)} kilometres`}
            >
              <circle
                cx={marker.x}
                cy={marker.y}
                r={compact ? 9 : 10}
                fill="#0f172a"
                stroke="white"
                strokeWidth="2"
              />
              <text
                x={marker.x}
                y={marker.y + 3}
                textAnchor="middle"
                fontSize={marker.startOrder >= 100 ? '6.5' : marker.startOrder >= 10 ? '7.5' : '8.5'}
                fontWeight="800"
                fill="white"
              >
                {marker.startOrder}
              </text>
            </g>
          )
        })}

        {replayEntityMarkerStyle === 'line' ? (
          <path
            d={parsed.linePath}
            fill="none"
            stroke="#334155"
            strokeWidth="3"
            pointerEvents="none"
          />
        ) : null}

        {activeAuxiliaryMarkers.map((marker) => (
          <g key={`aux-marker-${marker.id}`} aria-label={`${marker.label} at ${marker.km.toFixed(1)} kilometres`}>
            <line
              x1={marker.x}
              y1={padding.top}
              x2={marker.x}
              y2={height - padding.bottom}
              stroke={marker.color}
              strokeDasharray="5 4"
              strokeWidth="2"
            />
            <rect
              x={marker.x - 34}
              y={padding.top - 24}
              width="68"
              height="20"
              rx="10"
              fill={marker.color}
            />
            <text
              x={marker.x}
              y={padding.top - 10}
              textAnchor="middle"
              fontSize="10"
              fontWeight="700"
              fill="white"
            >
              {marker.label}
            </text>
          </g>
        ))}

        {chartMarkers.map((marker, index) => {
          const x = xForKm(Number(marker.km))
          // Stagger neighboring labels while retaining the exact route marker x-coordinate.
          const closeBefore = index > 0 && x - xForKm(Number(chartMarkers[index - 1].km)) < 54
          const labelOffset = !compact && !roadReplayCompactUi && closeBefore ? 19 : 0
          const markerType = marker.chartType
          const isFinish = markerType === 'finish'
          const isSprint = markerType === 'sprint'
          const isKom =
            markerType === 'kom' ||
            markerType === 'climb' ||
            markerType === 'mountain_climb'
          const fill = isFinish ? '#2563eb' : isSprint ? '#22c55e' : isKom ? '#ef4444' : '#64748b'

          return (
            <g key={`${marker.type}-${marker.km}-${index}`}>
              <line
                x1={x}
                y1={padding.top}
                x2={x}
                y2={height - padding.bottom}
                stroke={fill}
                strokeDasharray="4 4"
                strokeWidth={roadReplayCompactUi ? '1.1' : '1.5'}
              />
              <rect
                x={x - (roadReplayCompactUi ? 22 : 25)}
                y={padding.top - (roadReplayCompactUi ? 20 : 22) - labelOffset}
                width={roadReplayCompactUi ? 44 : 50}
                height={roadReplayCompactUi ? 16 : 17}
                rx={roadReplayCompactUi ? 8 : 10}
                fill={fill}
              />
              <text
                x={x}
                y={padding.top - (roadReplayCompactUi ? 9 : 10) - labelOffset}
                textAnchor="middle"
                fontSize={roadReplayCompactUi ? '8' : '9'}
                fontWeight="700"
                fill="white"
              >
                {marker.chartLabel}
              </text>

              <text
                x={x}
                y={height - 17 + labelOffset / 1.5}
                textAnchor="middle"
                fontSize={roadReplayCompactUi ? '9' : '10'}
                fontWeight="700"
                fill="#334155"
              >
                {Number(marker.km).toFixed(Number(marker.km) % 1 === 0 ? 0 : 1)} km
              </text>
            </g>
          )
        })}
      </svg>
    </div>
  )
}


function userTeamParticipatedInRace(
  participantTeams: RaceParticipantTeam[],
  viewerTeamIds?: ViewerTeamIdSource
): boolean {
  const viewerIds = normalizeViewerTeamIds(viewerTeamIds)
  if (viewerIds.size === 0) return false

  return participantTeams.some((team) => isViewerTeamRow(team, viewerIds))
}

type StageReplayAvailability = {
  status: 'loading' | 'not_available' | 'not_open' | 'available' | 'error'
  calculated: boolean
  reason: string | null
  replayOpensGameAt: string | null
}

type RaceReplayCoinAccess = {
  race_id: string
  coin_cost: number
  coin_balance: number
  has_coin_unlock: boolean
  has_premium_access: boolean
  has_replay_access: boolean
}

function normalizeRaceReplayCoinAccess(data: unknown): RaceReplayCoinAccess | null {
  const value = Array.isArray(data) ? data[0] : data

  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return null
  }

  const row = value as Record<string, unknown>

  return {
    race_id: String(row.race_id ?? ''),
    coin_cost: Number(row.coin_cost ?? 2),
    coin_balance: Number(row.coin_balance ?? 0),
    has_coin_unlock:
      row.has_coin_unlock === true ||
      row.has_coin_unlock === 'true' ||
      row.has_coin_unlock === 1,
    has_premium_access:
      row.has_premium_access === true ||
      row.has_premium_access === 'true' ||
      row.has_premium_access === 1,
    has_replay_access:
      row.has_replay_access === true ||
      row.has_replay_access === 'true' ||
      row.has_replay_access === 1,
  }
}

function normalizeStageReplayAvailability(
  data: unknown,
  errorMessage?: string | null
): StageReplayAvailability {
  if (errorMessage) {
    return {
      status: 'error',
      calculated: false,
      reason: errorMessage,
      replayOpensGameAt: null,
    }
  }

  const value = Array.isArray(data) ? data[0] : data
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return {
      status: 'error',
      calculated: false,
      reason: 'Replay lifecycle returned no readable payload.',
      replayOpensGameAt: null,
    }
  }

  const row = value as Record<string, unknown>
  const rawStatus = String(row.status ?? 'not_available')
  const status: StageReplayAvailability['status'] =
    rawStatus === 'available' || rawStatus === 'not_open' || rawStatus === 'not_available'
      ? rawStatus
      : 'error'

  return {
    status,
    calculated: row.calculated === true || row.calculated === 'true',
    reason: typeof row.reason === 'string' ? row.reason : null,
    replayOpensGameAt:
      typeof row.replay_opens_game_at === 'string'
        ? row.replay_opens_game_at
        : null,
  }
}

function StageReplayAccessCard({
  race,
  stage,
  currentClubId,
  viewerClubFamilyIds,
  participantTeams,
  currentGameDate,
  canViewRaceReplay,
  replayAccessLoading = false,
  onOpenReplay,
  reportAction,
}: {
  race: Race | null
  stage: RaceStage | null
  currentClubId?: string | null
  viewerClubFamilyIds?: string[]
  participantTeams: RaceParticipantTeam[]
  currentGameDate?: string | null
  canViewRaceReplay?: boolean | null
  replayAccessLoading?: boolean
  onOpenReplay: (stage: RaceStage) => void
  reportAction?: React.ReactNode
}) {
  const { t } = useTranslation('raceDetail')
  // Kept in the public component contract because the page already passes it;
  // replay timing itself is authoritative backend state, never a browser date guess.
  void currentGameDate

  const [replayAvailability, setReplayAvailability] =
    useState<StageReplayAvailability>({
      status: 'loading',
      calculated: false,
      reason: null,
      replayOpensGameAt: null,
    })
  const [coinAccess, setCoinAccess] = useState<RaceReplayCoinAccess | null>(null)
  const [coinAccessLoading, setCoinAccessLoading] = useState(false)
  const [coinPurchaseLoading, setCoinPurchaseLoading] = useState(false)
  const [coinPurchaseError, setCoinPurchaseError] = useState<string | null>(null)
  const [coinPurchaseMessage, setCoinPurchaseMessage] = useState<string | null>(null)

  const viewerTeamIds = getViewerTeamIds(currentClubId, viewerClubFamilyIds)
  const localParticipationAccess = userTeamParticipatedInRace(
    participantTeams,
    viewerTeamIds
  )
  const userParticipated = canViewRaceReplay === true || localParticipationAccess
  const hasCoinReplayUnlock = coinAccess?.has_coin_unlock === true
  const hasPremiumReplayAccess = coinAccess?.has_premium_access === true
  const hasReplayAccess =
    userParticipated ||
    hasCoinReplayUnlock ||
    hasPremiumReplayAccess ||
    coinAccess?.has_replay_access === true
  const replayAvailable = replayAvailability.status === 'available'
  const stageWeatherCanceled = isStageWeatherCanceled(stage)

  useEffect(() => {
    if (!stage?.id || stageWeatherCanceled) {
      setReplayAvailability({
        status: 'not_available',
        calculated: false,
        reason: stageWeatherCanceled ? 'weather_cancelled' : 'stage_missing',
        replayOpensGameAt: null,
      })
      return
    }

    let cancelled = false
    let intervalId: number | null = null
    let inFlight = false
    let nextAttemptAt = 0
    let failures = 0

    async function loadReplayAvailability(showLoading = false): Promise<void> {
      if (cancelled || inFlight || Date.now() < nextAttemptAt) return
      inFlight = true
      try {
      if (showLoading) {
        setReplayAvailability((current) => ({ ...current, status: 'loading' }))
      }

      const { data, error } = await readRaceReplayStatus(raceDetailReadRpc, stage.id)

      if (cancelled) return

      const nextAvailability = normalizeStageReplayAvailability(
        data,
        error?.message ?? null
      )
      if (nextAvailability.status === 'error') {
        nextAttemptAt = Date.now() + Math.min(30000, 5000 * 2 ** Math.min(failures++, 3))
        setReplayAvailability(current => current.status === 'loading' ? nextAvailability : current)
        return
      }
      failures = 0
      nextAttemptAt = 0
      setReplayAvailability(nextAvailability)

      if (nextAvailability.status === 'available' && intervalId !== null) {
        window.clearInterval(intervalId)
        intervalId = null
      }
      } catch {
        nextAttemptAt = Date.now() + Math.min(30000, 5000 * 2 ** Math.min(failures++, 3))
      } finally {
        inFlight = false
      }
    }

    intervalId = window.setInterval(
      () => void loadReplayAvailability(false),
      5000
    )
    void loadReplayAvailability(true)

    return () => {
      cancelled = true
      if (intervalId !== null) window.clearInterval(intervalId)
    }
  }, [stage?.id, stageWeatherCanceled])

  useEffect(() => {
    if (!race?.id || userParticipated) {
      setCoinAccess(null)
      setCoinAccessLoading(false)
      setCoinPurchaseError(null)
      setCoinPurchaseMessage(null)
      return
    }

    let cancelled = false

    async function loadCoinAccess(): Promise<void> {
      setCoinAccessLoading(true)
      setCoinPurchaseError(null)

      const { data, error } = await supabase.rpc(
        'get_race_replay_coin_access_v1',
        {
          p_race_id: race.id,
        }
      )

      if (cancelled) return

      if (error) {
        console.warn('Could not load coin replay access:', error.message)
        setCoinAccess(null)
      } else {
        setCoinAccess(normalizeRaceReplayCoinAccess(data))
      }

      setCoinAccessLoading(false)
    }

    void loadCoinAccess()

    return () => {
      cancelled = true
    }
  }, [race?.id, userParticipated])

  async function purchaseReplayAccess(): Promise<void> {
    if (!race?.id || !replayAvailable || coinPurchaseLoading) return

    setCoinPurchaseLoading(true)
    setCoinPurchaseError(null)
    setCoinPurchaseMessage(null)

    try {
      const { data, error } = await supabase.rpc(
        'purchase_race_replay_access_v1',
        {
          p_race_id: race.id,
        }
      )

      if (error) throw error

      const nextAccess = normalizeRaceReplayCoinAccess(data)
      setCoinAccess(nextAccess)
      setCoinPurchaseMessage(
        t('replay.unlocked', { coins: nextAccess?.coin_cost ?? 2 })
      )

      window.dispatchEvent(new CustomEvent('coin-balance-changed'))
    } catch (caught) {
      setCoinPurchaseError(
        caught instanceof Error
          ? caught.message
          : t('replay.unlockFailed')
      )
    } finally {
      setCoinPurchaseLoading(false)
    }
  }

  const canWatch = Boolean(
    stage && !stageWeatherCanceled && replayAvailable && hasReplayAccess
  )
  const checkingReplayAccess =
    replayAvailability.status === 'loading' ||
    replayAccessLoading ||
    coinAccessLoading

  const replayStatusText = stageWeatherCanceled
    ? t('replay.stageCanceledDescription')
    : replayAvailability.status === 'not_open'
      ? t('replay.notOpen')
      : replayAvailability.status === 'not_available'
        ? replayAvailability.reason === 'replay_archived'
          ? 'Replay archived: detailed playback is no longer stored. Official race results remain available.'
          : t('replay.notAvailable')
        : replayAvailability.status === 'error'
          ? t('replay.temporaryUnavailable')
          : userParticipated
            ? t('replay.availableForRace', { race: race?.name ?? '—' })
            : hasPremiumReplayAccess
              ? t('replay.premiumIncluded', {
                  defaultValue: 'Premium includes access to this world-race replay.',
                })
              : hasCoinReplayUnlock
                ? t('replay.availableForRace', { race: race?.name ?? '—' })
                : t('replay.unlockDescription', { coins: coinAccess?.coin_cost ?? 2 })

  const replayOpensGameAtLabel = formatReplayGameDateTimeLabel(
    replayAvailability.replayOpensGameAt
  )

  return (
    <div className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
      <div className="text-xs font-semibold uppercase tracking-[0.18em] text-slate-500">
        {t('replay.liveRace')}
      </div>

      <h3 className="mt-2 text-lg font-semibold text-slate-950">
        {stageWeatherCanceled
          ? t('replay.stageCanceled')
          : replayAvailable
            ? t('replay.available')
            : t('replay.unavailable')}
      </h3>

      <p className="mt-2 text-sm leading-5 text-slate-500">
        {replayStatusText}
      </p>

      {replayAvailability.replayOpensGameAt &&
      replayAvailability.status === 'not_open' ? (
        <div className="mt-3 text-xs font-medium text-slate-500">
          {t('replay.availableAt', { date: replayOpensGameAtLabel ?? '—' })}
        </div>
      ) : null}

      {stageWeatherCanceled ? (
        <div className="mt-4">
          <WeatherCancellationNotice stage={stage} race={race} compact />
        </div>
      ) : null}

      {!stageWeatherCanceled &&
      replayAvailable &&
      !userParticipated &&
      !hasReplayAccess ? (
        <div className="mt-5 space-y-3">
          <button
            type="button"
            onClick={() => void purchaseReplayAccess()}
            disabled={
              coinPurchaseLoading ||
              coinAccessLoading ||
              Number(coinAccess?.coin_balance ?? 0) <
                Number(coinAccess?.coin_cost ?? 2)
            }
            className="w-full rounded-2xl border border-yellow-300 bg-yellow-50 px-4 py-3 text-sm font-semibold text-yellow-950 transition hover:bg-yellow-100 disabled:cursor-not-allowed disabled:opacity-50"
          >
            {coinPurchaseLoading
              ? t('replay.unlocking')
              : t('replay.unlockReplay', { coins: coinAccess?.coin_cost ?? 2 })}
          </button>

          <div className="text-center text-xs text-slate-500">
            {t('replay.coinBalance', { balance: Number(coinAccess?.coin_balance ?? 0).toLocaleString() })}
          </div>

          {coinPurchaseError ? (
            <div className="rounded-xl border border-red-200 bg-red-50 px-3 py-2 text-xs text-red-700">
              {coinPurchaseError}
            </div>
          ) : null}
        </div>
      ) : null}

      {coinPurchaseMessage ? (
        <div className="mt-4 rounded-xl border border-emerald-200 bg-emerald-50 px-3 py-2 text-xs text-emerald-700">
          {coinPurchaseMessage}
        </div>
      ) : null}

      <button
        type="button"
        disabled={!canWatch || checkingReplayAccess}
        onClick={() => {
          if (stage && canWatch) onOpenReplay(stage)
        }}
        className={`mt-5 w-full rounded-2xl px-4 py-3 text-sm font-semibold transition ${
          canWatch
            ? 'bg-slate-950 text-white hover:bg-slate-800'
            : 'cursor-not-allowed bg-slate-100 text-slate-400'
        }`}
      >
        {stageWeatherCanceled
          ? t('replay.unavailable')
          : checkingReplayAccess
            ? t('replay.checking')
            : replayAvailability.status === 'not_open' ||
                replayAvailability.status === 'not_available' ||
                replayAvailability.status === 'error'
              ? t('replay.unavailable')
              : canWatch
                ? t('replay.watch')
                : !hasReplayAccess
                  ? t('replay.unlockFor', { coins: coinAccess?.coin_cost ?? 2 })
                  : t('replay.watch')}
      </button>
      {reportAction && <div className="mt-3">{reportAction}</div>}
    </div>
  )
}

type SimpleReplayStandingSource = {
  riderId: string
  riderName: string
  teamName: string
  countryCode: string | null
  finalRank: number
  finalGapSeconds: number
  finalElapsedSeconds: number | null
}

type SimpleReplayStandingRow = SimpleReplayStandingSource & {
  liveRank: number
  groupLabel: string
  liveGapSeconds: number
  freshness: number
  energy: number
  movementEnergyCost: number
  attackEnergyCost: number
  chaseEnergyCost: number
  shelterEnergySaving: number
  energyCostSincePreviousCheckpoint: number
}

type SimpleReplayComment = {
  progress: number
  title: string
  description: string
}

type IntegratedRoadStageReplayStep = {
  fromCheckpointIndex: number
  toCheckpointIndex: number
  movement: ReturnType<typeof calculateTerrainMovement>
}

type IntegratedRoadStageReplay = {
  checkpoints: Checkpoint[]
  steps: IntegratedRoadStageReplayStep[]
  comments: SimpleReplayComment[]
  phaseBoundaryCrossingCount: number
}

const INTEGRATION_BASE_GROUP_SPEED_KMH = 40
const INTEGRATION_CHECKPOINT_SECONDS = 600
const INTEGRATION_GROUP_ID = 'peloton-1'
const INTEGRATION_COOPERATION_LEVEL = 0.9
const INTEGRATION_ROUNDING_FACTOR = 1_000_000

function roundIntegrationValue(value: number): number {
  return (
    Math.round(value * INTEGRATION_ROUNDING_FACTOR) /
    INTEGRATION_ROUNDING_FACTOR
  )
}

function normalizeRioIntegrationStageType(value: string): RoadStageType {
  const normalized = value.trim().toLowerCase()

  if (normalized === 'mountain') return 'mountain'
  if (normalized === 'hilly') return 'hilly'

  return 'flat'
}

function inferRioIntegrationFinishType(
  stage: RaceStage,
  stageType: RoadStageType
): RoadStageFinishType {
  const finishHint = `${stage.finish_type ?? ''} ${stage.profile_type ?? ''}`
    .trim()
    .toLowerCase()

  return stageType === 'flat' &&
    (stage.stage_number === 1 || /sprint|sprinter/.test(finishHint))
    ? 'sprint'
    : 'standard'
}

function getRioIntegrationReferenceKey(
  stageNumber: number
): CanonicalRoadStageProfileKey {
  if (stageNumber === 3) return 'rio-stage-3-mountain'
  if (stageNumber === 6) return 'rio-stage-6-hilly'

  return 'rio-stage-1-flat'
}

function createRioIntegrationStageReference(
  race: Race,
  stage: RaceStage
): CanonicalRoadStageReference {
  const stageType = normalizeRioIntegrationStageType(stage.terrain_type)

  return {
    key: getRioIntegrationReferenceKey(stage.stage_number),
    raceId: race.id,
    stageId: stage.id,
    stageNumber: stage.stage_number,
    stageType,
    finishType: inferRioIntegrationFinishType(stage, stageType),
    buttonLabel: `Rio Stage ${stage.stage_number} · ${formatTerrainModelLabel(stageType)}`,
    fallbackStageTitle:
      stage.name?.trim() ||
      `Rio Tour Stage ${stage.stage_number}: ${formatStageRoute(stage)}`,
  }
}

function createIntegratedRoadStageReplay(
  profile: RoadStageProfile
): IntegratedRoadStageReplay {
  const firstPhase = profile.terrainPhases[0]

  if (!firstPhase) {
    throw new Error('The integrated replay requires at least one terrain phase')
  }

  const initialSpeedKmh = roundIntegrationValue(
    INTEGRATION_BASE_GROUP_SPEED_KMH *
      calculateTerrainSpeedMultiplier(
        firstPhase.terrainType,
        firstPhase.averageGradientPercent
      )
  )
  const riderIds = flatStageFixture.riders.map((rider) => rider.riderId)
  const initialCheckpoint: Checkpoint = {
    checkpointIndex: 0,
    raceSecond: 0,
    currentKm: 0,
    groups: [
      {
        groupId: INTEGRATION_GROUP_ID,
        riderIds: [...riderIds],
        distanceKm: 0,
        speedKmh: initialSpeedKmh,
        gapSecondsToLeader: 0,
        active: true,
        baseSpeedBeforeGroupAdvantageKmh: INTEGRATION_BASE_GROUP_SPEED_KMH,
        cooperationLevel: INTEGRATION_COOPERATION_LEVEL,
      },
    ],
    riderSnapshots: flatStageFixture.riders.map((rider) => ({
      riderId: rider.riderId,
      distanceKm: 0,
      speedKmh: initialSpeedKmh,
      currentGroupId: INTEGRATION_GROUP_ID,
      freshness: rider.startingFreshness,
      energy: rider.startingFreshness,
      movementEnergyCost: 0,
      attackEnergyCost: 0,
      chaseEnergyCost: 0,
      shelterEnergySaving: 0,
      energyCostSincePreviousCheckpoint: 0,
    })),
  }
  const checkpoints: Checkpoint[] = [initialCheckpoint]
  const steps: IntegratedRoadStageReplayStep[] = []
  const comments: SimpleReplayComment[] = [
    {
      progress: 0,
      title: 'Stage simulation starts',
      description: `All ${riderIds.length} controlled riders start together. The shared runner begins on ${formatTerrainModelLabel(firstPhase.terrainType).toLowerCase()} terrain at ${initialSpeedKmh.toFixed(3)} km/h.`,
    },
  ]
  let phaseBoundaryCrossingCount = 0

  while (
    checkpoints[checkpoints.length - 1].currentKm <
    profile.distanceKm - 0.000001
  ) {
    if (checkpoints.length > 500) {
      throw new Error('The integrated replay exceeded its checkpoint safety limit')
    }

    const previousCheckpoint = checkpoints[checkpoints.length - 1]
    const movement = calculateTerrainMovement({
      profile,
      startKm: previousCheckpoint.currentKm,
      durationSeconds: INTEGRATION_CHECKPOINT_SECONDS,
      baseSpeedKmh: INTEGRATION_BASE_GROUP_SPEED_KMH,
    })

    if (movement.elapsedDurationSeconds <= 0 || movement.distanceKm <= 0) {
      throw new Error('The integrated replay could not advance the stage')
    }

    const lastSegment = movement.segments[movement.segments.length - 1]

    if (!lastSegment) {
      throw new Error('The integrated replay movement returned no terrain segment')
    }

    const averageSpeedKmh = roundIntegrationValue(
      (movement.distanceKm / movement.elapsedDurationSeconds) * 3600
    )
    const previousRiderById = new Map(
      previousCheckpoint.riderSnapshots.map((snapshot) => [
        snapshot.riderId,
        snapshot,
      ] as const)
    )
    const riderSnapshots = flatStageFixture.riders.map((rider) => {
      const previousSnapshot = previousRiderById.get(rider.riderId)

      if (!previousSnapshot) {
        throw new Error(`Missing integrated rider snapshot: ${rider.riderId}`)
      }

      const energyStep = calculateRiderEnergyStep({
        currentEnergy: previousSnapshot.energy,
        freshness: rider.startingFreshness,
        endurance: rider.endurance,
        speedKmh: averageSpeedKmh,
        elapsedSeconds: movement.elapsedDurationSeconds,
        riderCount: riderIds.length,
        cooperationLevel: INTEGRATION_COOPERATION_LEVEL,
      })

      return {
        riderId: rider.riderId,
        distanceKm: movement.endKm,
        speedKmh: lastSegment.effectiveSpeedKmh,
        currentGroupId: INTEGRATION_GROUP_ID,
        freshness: energyStep.freshness,
        energy: energyStep.energyAfter,
        movementEnergyCost: energyStep.movementEnergyCost,
        attackEnergyCost: 0,
        chaseEnergyCost: 0,
        shelterEnergySaving: energyStep.shelterEnergySaving,
        energyCostSincePreviousCheckpoint:
          energyStep.energyCostSincePreviousCheckpoint,
      }
    })
    const checkpointIndex = checkpoints.length
    const checkpoint: Checkpoint = {
      checkpointIndex,
      raceSecond: roundIntegrationValue(
        previousCheckpoint.raceSecond + movement.elapsedDurationSeconds
      ),
      currentKm: movement.endKm,
      groups: [
        {
          groupId: INTEGRATION_GROUP_ID,
          riderIds: [...riderIds],
          distanceKm: movement.endKm,
          speedKmh: lastSegment.effectiveSpeedKmh,
          gapSecondsToLeader: 0,
          active: true,
          baseSpeedBeforeGroupAdvantageKmh: INTEGRATION_BASE_GROUP_SPEED_KMH,
          cooperationLevel: INTEGRATION_COOPERATION_LEVEL,
        },
      ],
      riderSnapshots,
    }

    checkpoints.push(checkpoint)
    steps.push({
      fromCheckpointIndex: previousCheckpoint.checkpointIndex,
      toCheckpointIndex: checkpointIndex,
      movement,
    })
    phaseBoundaryCrossingCount += movement.phaseBoundaryCrossingCount

    const terrainSequence = movement.segments
      .map((segment) => formatTerrainModelLabel(segment.terrainType))
      .filter((value, index, values) => index === 0 || value !== values[index - 1])
      .join(' → ')
    const progress = Math.max(
      0,
      Math.min(100, (movement.endKm / profile.distanceKm) * 100)
    )
    const finished = movement.stageFinished

    comments.push({
      progress,
      title: finished
        ? 'Stage finish reached'
        : movement.crossedPhaseBoundary
          ? `Terrain transition: ${terrainSequence}`
          : `${terrainSequence} phase`,
      description: finished
        ? `The shared runner reaches ${profile.distanceKm.toFixed(1)} km after ${formatPreciseRaceClock(checkpoint.raceSecond)}. All riders remain in one group because terrain-driven separation is scheduled for a later B2 milestone.`
        : `From ${movement.startKm.toFixed(1)} to ${movement.endKm.toFixed(1)} km, terrain changes the base ${INTEGRATION_BASE_GROUP_SPEED_KMH.toFixed(1)} km/h group speed to an average ${averageSpeedKmh.toFixed(3)} km/h across ${movement.segments.length} segment${movement.segments.length === 1 ? '' : 's'}.`,
    })
  }

  return {
    checkpoints,
    steps,
    comments,
    phaseBoundaryCrossingCount,
  }
}

function calculateIntegratedReplayKm(
  step: IntegratedRoadStageReplayStep | undefined,
  elapsedSeconds: number,
  fallbackKm: number
): number {
  if (!step || elapsedSeconds <= 0) return fallbackKm

  let remainingSeconds = elapsedSeconds

  for (const segment of step.movement.segments) {
    if (remainingSeconds >= segment.durationSeconds) {
      remainingSeconds -= segment.durationSeconds
      fallbackKm = segment.endKm
      continue
    }

    return roundIntegrationValue(
      segment.startKm +
        (segment.effectiveSpeedKmh * remainingSeconds) / 3600
    )
  }

  return step.movement.endKm
}

function createIntegratedReplayHash(value: unknown): string {
  const source = JSON.stringify(value)
  let hash = 2166136261

  for (let index = 0; index < source.length; index += 1) {
    hash ^= source.charCodeAt(index)
    hash = Math.imul(hash, 16777619)
  }

  return `fnv1a-${(hash >>> 0).toString(16).padStart(8, '0')}`
}

function getSimpleReplayFallbackRows(
  participantTeams: RaceParticipantTeam[]
): SimpleReplayStandingSource[] {
  return participantTeams
    .flatMap((team) =>
      team.riders.map((rider) => ({
        riderId: rider.rider_id,
        riderName: getRaceParticipantRiderDisplayName(rider),
        teamName: getParticipantTeamName(team),
        countryCode: rider.country_code ?? rider.country_code_snapshot ?? team.country_code,
      }))
    )
    .slice(0, 40)
    .map((row, index) => ({
      ...row,
      finalRank: index + 1,
      finalGapSeconds: index === 0 ? 0 : Math.floor(index / 4) * 8,
      finalElapsedSeconds: null,
    }))
}

function getSimpleReplayResultRows(
  resultRows: RaceStageResultRow[],
  participantTeams: RaceParticipantTeam[]
): SimpleReplayStandingSource[] {
  const participantRiderLookup = new Map<
    string,
    {
      riderName: string
      teamName: string
      countryCode: string | null
    }
  >()

  participantTeams.forEach((team) => {
    team.riders.forEach((rider) => {
      participantRiderLookup.set(rider.rider_id, {
        riderName: getRaceParticipantRiderDisplayName(rider),
        teamName: getParticipantTeamName(team),
        countryCode:
          rider.country_code ??
          rider.country_code_snapshot ??
          team.country_code ??
          team.country_code_snapshot,
      })
    })
  })

  const normalizedRows = [...resultRows]
    .filter((row) => row.rider_id)
    .sort(
      (left, right) =>
        Number(left.rank ?? Number.MAX_SAFE_INTEGER) -
        Number(right.rank ?? Number.MAX_SAFE_INTEGER)
    )
    .map((row, index) => {
      const riderId = row.rider_id ?? `result-rider-${index}`
      const participant = participantRiderLookup.get(riderId)

      return {
        riderId,
        riderName:
          row.full_name?.trim() ||
          row.rider_full_name?.trim() ||
          row.display_name?.trim() ||
          row.rider_name?.trim() ||
          row.rider_name_snapshot?.trim() ||
          participant?.riderName ||
          'Unknown rider',
        teamName:
          row.team_name_snapshot?.trim() ||
          participant?.teamName ||
          'Unknown team',
        countryCode:
          row.rider_country_code ??
          row.nationality_code ??
          row.country_code ??
          participant?.countryCode ??
          null,
        finalRank: Number(row.rank ?? index + 1),
        finalGapSeconds: Math.max(0, Number(row.gap_seconds ?? 0)),
        finalElapsedSeconds:
          row.elapsed_seconds === null || row.elapsed_seconds === undefined
            ? null
            : Number(row.elapsed_seconds),
      }
    })

  return normalizedRows.length > 0
    ? normalizedRows
    : getSimpleReplayFallbackRows(participantTeams)
}

function getRoadStageReplayTeamId(team: RaceParticipantTeam): string {
  return (
    team.participating_club_id?.trim() ||
    team.club_id?.trim() ||
    team.owner_club_id?.trim() ||
    team.team_id?.trim() ||
    team.id.trim()
  )
}

function buildRealStageRiderSources(
  participantTeams: RaceParticipantTeam[]
): StagePlanSimulationRiderSource[] {
  const seenRiderIds = new Set<string>()

  return participantTeams.flatMap((team) => {
    const teamId = getRoadStageReplayTeamId(team)
    const teamName = getParticipantTeamName(team)

    return team.riders.flatMap((rider) => {
      const riderId = rider.rider_id?.trim()
      if (!riderId || seenRiderIds.has(riderId)) return []
      seenRiderIds.add(riderId)

      return [{
        riderId,
        displayName: getRaceParticipantRiderDisplayName(rider),
        teamId,
        teamName,
        overall: rider.overall_snapshot,
      }]
    })
  })
}

function buildRealStageStandingSource(
  participantTeams: RaceParticipantTeam[]
): SimpleReplayStandingSource[] {
  const seenRiderIds = new Set<string>()

  return participantTeams
    .flatMap((team) =>
      team.riders.flatMap((rider) => {
        const riderId = rider.rider_id?.trim()
        if (!riderId || seenRiderIds.has(riderId)) return []
        seenRiderIds.add(riderId)

        return [{
          riderId,
          riderName: getRaceParticipantRiderDisplayName(rider),
          teamName: getParticipantTeamName(team),
          countryCode:
            rider.country_code ??
            rider.country_code_snapshot ??
            team.country_code ??
            team.country_code_snapshot,
          startNumber:
            rider.display_start_number ?? rider.start_number ?? null,
        }]
      })
    )
    .sort(
      (left, right) =>
        Number(left.startNumber ?? Number.MAX_SAFE_INTEGER) -
          Number(right.startNumber ?? Number.MAX_SAFE_INTEGER) ||
        left.riderName.localeCompare(right.riderName)
    )
    .map((row, index) => ({
      riderId: row.riderId,
      riderName: row.riderName,
      teamName: row.teamName,
      countryCode: row.countryCode,
      finalRank: index + 1,
      finalGapSeconds: 0,
      finalElapsedSeconds: null,
    }))
}

function buildVisibleStagePlanSources(
  preparationRows: RacePreparationSimulationRow[],
  stagePlanRows: RaceStagePlanSimulationRow[]
): StagePlanSimulationPlanSource[] {
  const preparationById = new Map(
    preparationRows.map((row) => [row.id, row] as const)
  )

  return stagePlanRows.map((row) => {
    const preparation = preparationById.get(row.race_preparation_id)

    return {
      planId: row.id,
      teamId:
        preparation?.participating_club_id?.trim() ||
        preparation?.club_id?.trim() ||
        row.race_preparation_id,
      status: row.status,
      teamTacticJson: row.team_tactic_json,
      riderRolesJson: row.rider_roles_json,
      riderIndividualTacticsJson: row.rider_individual_tactics_json,
    }
  })
}

function buildOptionBControlledStandingSource(
  availableRows: SimpleReplayStandingSource[]
): SimpleReplayStandingSource[] {
  return flatStageFixture.riders.map((fixtureRider, index) => {
    const availableRow = availableRows[index]

    if (availableRow) {
      return {
        ...availableRow,
        riderId: fixtureRider.riderId,
        finalRank: index + 1,
        finalGapSeconds: 0,
        finalElapsedSeconds: null,
      }
    }

    return {
      riderId: fixtureRider.riderId,
      riderName: fixtureRider.displayName,
      teamName: 'Controlled fixture',
      countryCode: null,
      finalRank: index + 1,
      finalGapSeconds: 0,
      finalElapsedSeconds: null,
    }
  })
}

function buildSimpleReplayStandingRows(
  rows: SimpleReplayStandingSource[],
  checkpoint: Checkpoint
): SimpleReplayStandingRow[] {
  const rowByRiderId = new Map(
    rows.map((row) => [row.riderId, row] as const)
  )
  const groupById = new Map(
    checkpoint.groups.map((group) => [group.groupId, group] as const)
  )
  const orderedRiderIds = checkpoint.groups.flatMap((group) => group.riderIds)
  const checkpointRiderIds = new Set(orderedRiderIds)
  const completeOrder = [
    ...orderedRiderIds,
    ...rows
      .map((row) => row.riderId)
      .filter((riderId) => !checkpointRiderIds.has(riderId)),
  ]

  return completeOrder.flatMap((riderId, index) => {
    const row = rowByRiderId.get(riderId)
    const riderSnapshot = checkpoint.riderSnapshots.find(
      (snapshot) => snapshot.riderId === riderId
    )
    const riderGroup = riderSnapshot
      ? groupById.get(riderSnapshot.currentGroupId)
      : null

    if (!row) return []

    return [{
      ...row,
      liveRank: index + 1,
      groupLabel:
        riderSnapshot?.currentGroupId === 'peloton-1'
          ? 'Peloton'
          : 'Breakaway',
      liveGapSeconds: Math.max(0, riderGroup?.gapSecondsToLeader ?? 0),
      freshness: riderSnapshot?.freshness ?? 0,
      energy: riderSnapshot?.energy ?? 0,
      movementEnergyCost: riderSnapshot?.movementEnergyCost ?? 0,
      attackEnergyCost: riderSnapshot?.attackEnergyCost ?? 0,
      chaseEnergyCost: riderSnapshot?.chaseEnergyCost ?? 0,
      shelterEnergySaving: riderSnapshot?.shelterEnergySaving ?? 0,
      energyCostSincePreviousCheckpoint:
        riderSnapshot?.energyCostSincePreviousCheckpoint ?? 0,
    }]
  })
}

function buildSimpleReplayComments(
  distanceKm: number,
  checkpoints: Checkpoint[],
  definition: B1RoadStageSimulationDefinition,
  inputLabel: string,
  attackEnabled: boolean
): SimpleReplayComment[] {
  const riderCount = checkpoints[0]?.riderSnapshots.length ?? 0

  return checkpoints.map((checkpoint, index) => {
    const previousCheckpoint = checkpoints[index - 1]
    const attackCreated =
      checkpoint.groups.length === 2 &&
      previousCheckpoint?.groups.length === 1
    const catchCreated =
      checkpoint.groups.length === 1 &&
      previousCheckpoint?.groups.length === 2 &&
      checkpoint.currentKm < distanceKm - 0.000001
    const controlledFinishReached =
      checkpoint.currentKm >= distanceKm - 0.000001
    const breakawayGroup = checkpoint.groups.find(
      (group) => group.groupId === definition.separateGroupMovement.breakawayGroupId
    )
    const pelotonGroup = checkpoint.groups.find(
      (group) => group.groupId === definition.separateGroupMovement.pelotonGroupId
    )
    const previousPelotonGroup = previousCheckpoint?.groups.find(
      (group) => group.groupId === definition.separateGroupMovement.pelotonGroupId
    )
    const pelotonGapSeconds = Math.max(
      0,
      pelotonGroup?.gapSecondsToLeader ?? 0
    )
    const previousPelotonGapSeconds = Math.max(
      0,
      previousPelotonGroup?.gapSecondsToLeader ?? 0
    )
    const breakawaySurvived =
      controlledFinishReached &&
      Boolean(breakawayGroup) &&
      pelotonGapSeconds > 0
    const caughtPelotonFinished =
      controlledFinishReached &&
      checkpoint.groups.length === 1 &&
      previousCheckpoint?.groups.length === 1 &&
      checkpoint.checkpointIndex > 0
    const cooperationActive =
      Boolean(breakawayGroup && pelotonGroup) &&
      checkpoint.checkpointIndex >=
        definition.groupCooperation.splitCheckpointIndex
    const chaseActive = pelotonGroup?.chaseActive === true
    const chaseStarted =
      chaseActive && previousPelotonGroup?.chaseActive !== true
    const chaseClosedGap =
      chaseActive &&
      previousPelotonGapSeconds > 0 &&
      pelotonGapSeconds < previousPelotonGapSeconds
    const breakawayAdvantage = Math.max(
      0,
      breakawayGroup?.totalGroupAdvantageKmh ?? 0
    )
    const pelotonAdvantage = Math.max(
      0,
      pelotonGroup?.totalGroupAdvantageKmh ?? 0
    )
    const averageEnergy =
      checkpoint.riderSnapshots.reduce(
        (sum, riderSnapshot) => sum + riderSnapshot.energy,
        0
      ) / Math.max(checkpoint.riderSnapshots.length, 1)
    const lowestEnergy = Math.min(
      ...checkpoint.riderSnapshots.map((riderSnapshot) => riderSnapshot.energy)
    )
    const totalAttackCost = checkpoint.riderSnapshots.reduce(
      (sum, riderSnapshot) => sum + riderSnapshot.attackEnergyCost,
      0
    )
    const totalChaseCost = checkpoint.riderSnapshots.reduce(
      (sum, riderSnapshot) => sum + (riderSnapshot.chaseEnergyCost ?? 0),
      0
    )
    const breakawayRiderIds = new Set(breakawayGroup?.riderIds ?? [])
    const pelotonRiderIds = new Set(pelotonGroup?.riderIds ?? [])
    const breakawayEnergyValues = checkpoint.riderSnapshots
      .filter((riderSnapshot) => breakawayRiderIds.has(riderSnapshot.riderId))
      .map((riderSnapshot) => riderSnapshot.energy)
    const pelotonEnergyValues = checkpoint.riderSnapshots
      .filter((riderSnapshot) => pelotonRiderIds.has(riderSnapshot.riderId))
      .map((riderSnapshot) => riderSnapshot.energy)
    const breakawayAverageEnergy =
      breakawayEnergyValues.reduce((sum, energy) => sum + energy, 0) /
      Math.max(breakawayEnergyValues.length, 1)
    const pelotonAverageEnergy =
      pelotonEnergyValues.reduce((sum, energy) => sum + energy, 0) /
      Math.max(pelotonEnergyValues.length, 1)
    const stageProgress = Math.max(
      0,
      Math.min(1, checkpoint.currentKm / Math.max(distanceKm, 1))
    )

    return {
      progress: stageProgress * 100,
      title:
        checkpoint.checkpointIndex === 0
          ? 'Initial freshness and live energy'
          : attackCreated
            ? 'Controlled attack adds an extra energy cost'
            : catchCreated
              ? 'Peloton catches the breakaway'
              : breakawaySurvived
                ? 'Breakaway survives to the finish'
                : caughtPelotonFinished
                  ? attackEnabled
                  ? 'Caught peloton reaches the finish'
                  : 'Peloton reaches the finish'
                  : chaseStarted
                    ? 'Late-stage peloton chase begins'
                    : chaseClosedGap
                      ? 'Peloton chase closes the breakaway gap'
                      : cooperationActive && pelotonGapSeconds > 0
                        ? `Energy and cooperation shape checkpoint ${checkpoint.checkpointIndex + 1}`
                        : cooperationActive
                          ? 'Drafting, cooperation and energy state applied'
                          : `Peloton energy checkpoint ${checkpoint.checkpointIndex + 1}`,
      description:
        checkpoint.checkpointIndex === 0
          ? `All ${riderCount} ${inputLabel} riders start together with live energy equal to their starting freshness. Average energy is ${averageEnergy.toFixed(1)} and the lowest rider starts at ${lowestEnergy.toFixed(1)}.`
          : attackCreated
            ? `At ${formatRaceClock(checkpoint.raceSecond)}, ${definition.controlledAttack.attackerRiderIds.length} saved-order riders attack and pay ${(definition.energyModel.attackEnergyCost ?? 0).toFixed(1)} energy each (${totalAttackCost.toFixed(1)} total). Drafting and cooperation lift the breakaway by ${breakawayAdvantage.toFixed(3)} km/h and the peloton by ${pelotonAdvantage.toFixed(3)} km/h. Breakaway average energy is ${breakawayAverageEnergy.toFixed(1)} versus ${pelotonAverageEnergy.toFixed(1)} in the peloton.`
            : catchCreated
              ? `At ${formatRaceClock(checkpoint.raceSecond)}, the peloton closes the final gap at ${checkpoint.currentKm.toFixed(3)} km. All ${riderCount} riders merge into one peloton, and the former peloton riders pay ${totalChaseCost.toFixed(1)} total chase energy during the catch interval.`
              : breakawaySurvived
                ? `At ${formatRaceClock(checkpoint.raceSecond)}, the breakaway reaches the real ${distanceKm.toFixed(0)} km finish first. Two groups remain and the peloton finishes the live checkpoint ${formatGapValue(pelotonGapSeconds)} behind.`
                : caughtPelotonFinished
                  ? attackEnabled
                    ? `At ${formatRaceClock(checkpoint.raceSecond)}, the merged ${riderCount}-rider peloton reaches the real ${distanceKm.toFixed(1)} km finish together. Deterministic final ranks, one shared finish time and zero winner gaps are now available.`
                    : `At ${formatRaceClock(checkpoint.raceSecond)}, the ${riderCount}-rider peloton reaches the real ${distanceKm.toFixed(1)} km finish without an artificial breakaway. Deterministic final ranks and one shared physical time are now available.`
                  : chaseStarted
                    ? `At ${formatRaceClock(checkpoint.raceSecond)}, the leader reaches ${(stageProgress * 100).toFixed(1)}% of the real stage. The peloton's B1 chase speed is ${((pelotonGroup?.baseSpeedBeforeChaseKmh ?? 0) + (pelotonGroup?.chaseSpeedBonusKmh ?? 0)).toFixed(3)} km/h before B2 terrain, and ${(pelotonGroup?.speedKmh ?? 0).toFixed(3)} km/h on the active terrain and pays ${totalChaseCost.toFixed(1)} extra energy in total. The gap remains ${formatGapValue(pelotonGapSeconds)} at activation.`
                    : chaseClosedGap
                      ? `At ${formatRaceClock(checkpoint.raceSecond)}, the late chase reduces the peloton deficit from ${formatGapValue(previousPelotonGapSeconds)} to ${formatGapValue(pelotonGapSeconds)}. The breakaway remains narrowly ahead, while the peloton pays another ${totalChaseCost.toFixed(1)} energy in chase effort.`
                      : cooperationActive && pelotonGapSeconds > 0
                        ? `At ${formatRaceClock(checkpoint.raceSecond)}, the breakaway reaches ${formatKm(breakawayGroup?.distanceKm)} and leads by ${formatGapValue(pelotonGapSeconds)}. Average live energy is ${breakawayAverageEnergy.toFixed(1)} in the breakaway and ${pelotonAverageEnergy.toFixed(1)} in the sheltered peloton.`
                        : cooperationActive
                          ? `At ${formatRaceClock(checkpoint.raceSecond)}, both groups remain together at the split while drafting and shelter reduce movement costs. Average energy is ${averageEnergy.toFixed(1)}.`
                          : `At ${formatRaceClock(checkpoint.raceSecond)}, all ${riderCount} riders remain together at ${formatKm(checkpoint.currentKm)}. Average live energy falls to ${averageEnergy.toFixed(1)}, with the lowest rider at ${lowestEnergy.toFixed(1)}.`,
    }
  })
}

function getSimpleReplayStagePointLabel(point: RaceStagePoint): string {
  const pointType = String(point.point_type ?? '').toUpperCase()

  if (point.name?.trim()) return point.name.trim()
  if (pointType === 'INTERMEDIATE_SPRINT') return trRaceDetail('stage.intermediateSprint')
  if (pointType === 'BONUS_SPRINT') return trRaceDetail('stage.bonusSprint')
  if (pointType === 'KOM') {
    return point.kom_category ? `KOM · Cat ${point.kom_category}` : 'KOM'
  }
  if (pointType === 'FINISH') return trRaceDetail('stage.finishSprint').replace(/^🏁\s*/, '')

  return humanizeCode(pointType)
}

function SimpleReplayStagePointsPanel({
  pointResults,
  stagePoints,
  currentKm,
}: {
  pointResults: RacePointResultRow[]
  stagePoints: RaceStagePoint[]
  currentKm: number
}) {
  const { t } = useTranslation('raceDetail')
  const pointOptions = useMemo(() => {
    const options = stagePoints
      .filter((point) => String(point.point_type ?? '').toUpperCase() !== 'START')
      .map((point) => {
        const pointType = String(point.point_type ?? '').toUpperCase()
        const km = Math.max(0, Number(point.km_from_start ?? 0))
        const categoryLabel =
          pointType === 'KOM' && point.kom_category
            ? ` · Cat ${point.kom_category}`
            : ''

        return {
          id: point.id,
          pointType,
          label: `${getSimpleReplayStagePointLabel(point)}${categoryLabel} · ${formatKm(km)}`,
          reached: currentKm >= km - 0.000001,
          sortOrder: Number(point.sort_order ?? 999),
          km,
        }
      })
      .sort(
        (left, right) =>
          left.sortOrder - right.sortOrder || left.km - right.km
      )

    return options
  }, [currentKm, stagePoints])

  const [selectedPointId, setSelectedPointId] = useState('')
  const lastAutomaticallySelectedPointIdRef = useRef('')

  useEffect(() => {
    const selectedStillExists = pointOptions.some(
      (point) => point.id === selectedPointId
    )
    const reachedPoints = pointOptions.filter((point) => point.reached)
    const latestReached = reachedPoints[reachedPoints.length - 1] ?? null

    if (
      latestReached &&
      latestReached.id !== lastAutomaticallySelectedPointIdRef.current
    ) {
      lastAutomaticallySelectedPointIdRef.current = latestReached.id
      setSelectedPointId(latestReached.id)
      return
    }

    if (!latestReached) {
      lastAutomaticallySelectedPointIdRef.current = ''
    }

    if (!selectedStillExists || (!latestReached && currentKm <= 0.000001)) {
      setSelectedPointId(pointOptions[0]?.id ?? '')
    }
  }, [currentKm, pointOptions, selectedPointId])

  const selectedPoint = pointOptions.find(
    (point) => point.id === selectedPointId
  )

  const selectedStagePoint =
    stagePoints.find((point) => point.id === selectedPointId) ?? null
  const pointsScheme = Array.isArray(selectedStagePoint?.points_scheme)
    ? selectedStagePoint.points_scheme
    : []
  const bonusScheme = Array.isArray(selectedStagePoint?.time_bonus_seconds)
    ? selectedStagePoint.time_bonus_seconds
    : []
  const expectedAwardRanks = new Set<number>()
  const expectedAwardPositionCount = Math.max(
    pointsScheme.length,
    bonusScheme.length
  )

  for (let index = 0; index < expectedAwardPositionCount; index += 1) {
    const points = Number(pointsScheme[index] ?? 0)
    const bonusSeconds = Number(bonusScheme[index] ?? 0)

    if (
      (Number.isFinite(points) && points > 0) ||
      (Number.isFinite(bonusSeconds) && bonusSeconds > 0)
    ) {
      expectedAwardRanks.add(index + 1)
    }
  }

  const selectedAwardRows = selectedPoint?.reached
    ? pointResults
        .filter((row) => {
          const rank = Number(row.rank ?? 0)
          const hasAward =
            Number(row.points_awarded ?? 0) > 0 ||
            Number(row.bonus_seconds_awarded ?? 0) > 0

          return (
            row.point_id === selectedPointId &&
            Number.isInteger(rank) &&
            rank > 0 &&
            hasAward &&
            (expectedAwardRanks.size === 0 || expectedAwardRanks.has(rank))
          )
        })
        .sort((left, right) => Number(left.rank ?? 999) - Number(right.rank ?? 999))
    : []

  const receivedAwardRanks = new Set(
    selectedAwardRows
      .map((row) => Number(row.rank ?? 0))
      .filter((rank) => Number.isInteger(rank) && rank > 0)
  )
  const pointAwardPending =
    Boolean(selectedPoint?.reached) &&
    expectedAwardRanks.size > 0 &&
    [...expectedAwardRanks].some((rank) => !receivedAwardRanks.has(rank))
  const rows = pointAwardPending ? [] : selectedAwardRows

  return (
    <div className="rounded-3xl border border-slate-200 bg-white p-4">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="text-xs font-semibold uppercase tracking-[0.16em] text-slate-500">
            {t('replay.stagePoints')}
          </div>
          <div className="mt-1 text-sm text-slate-500">
            {t('replay.stagePointAwardDescription', { defaultValue: 'Awards for the selected point appear once all scoring positions are finalized.' })}
          </div>
        </div>

        <select
          value={selectedPointId}
          onChange={(event) => setSelectedPointId(event.target.value)}
          className="min-w-[260px] rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm"
          disabled={pointOptions.length === 0}
        >
          {pointOptions.length === 0 ? (
            <option>{t('replay.noStagePoints')}</option>
          ) : (
            pointOptions.map((point) => (
              <option
                key={point.id}
                value={point.id}
                disabled={!point.reached}
              >
                {point.label}
              </option>
            ))
          )}
        </select>
      </div>

      {pointOptions.length === 0 ? (
        <div className="rounded-2xl bg-slate-50 p-4 text-sm text-slate-500">
          {t('replay.noStageDefinitions')}
        </div>
      ) : !selectedPoint?.reached ? (
        <div className="rounded-2xl bg-slate-50 p-4 text-sm text-slate-500">
          {t('replay.pointNotReached')}
        </div>
      ) : rows.length === 0 ? (
        <div className="rounded-2xl bg-amber-50 px-4 py-4 text-sm text-amber-800">
          {pointAwardPending
            ? t('replay.pointAwardsPending', {
                defaultValue:
                  'Waiting for all scoring positions to reach this point. Awards will be published together once the full scoring set is known.',
              })
            : t('replay.pointNoAward')}
        </div>
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200">
          <table className="w-full text-sm">
            <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500">
              <tr>
                <th className="px-3 py-2 text-left">#</th>
                <th className="px-3 py-2 text-left">{t('results.rider')}</th>
                <th className="px-3 py-2 text-left">{t('results.team')}</th>
                <th className="px-3 py-2 text-right">{t('rewards.points')}</th>
                <th className="px-3 py-2 text-right">{t('results.bonus')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row) => (
                <tr
                  key={`${row.point_id}-${row.rank}-${row.rider_id ?? row.rider_name_snapshot ?? 'row'}`}
                  className="border-t border-slate-100"
                >
                  <td className="px-3 py-2 font-semibold">{row.rank}</td>
                  <td className="px-3 py-2">{row.rider_name_snapshot ?? '—'}</td>
                  <td className="px-3 py-2 text-slate-600">{row.team_name_snapshot ?? '—'}</td>
                  <td className="px-3 py-2 text-right font-semibold">{row.points_awarded ?? 0}</td>
                  <td className="px-3 py-2 text-right">{row.bonus_seconds_awarded ? `${row.bonus_seconds_awarded}s` : '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

    </div>
  )
}

type UniversalShadowMode = 'real_stage_orders' | 'neutral_comparison'

type UniversalStageRiderInputRow = {
  race_id?: string | null
  stage_id?: string | null
  rider_id: string
  team_id: string
  rider_name?: string | null
  team_name?: string | null
  role_code?: string | null
  stage_role?: string | null
  stage_tactic?: string | null
  sprint?: number | string | null
  climbing?: number | string | null
  time_trial?: number | string | null
  flat?: number | string | null
  endurance?: number | string | null
  recovery?: number | string | null
  resistance?: number | string | null
  race_iq?: number | string | null
  teamwork?: number | string | null
  overall?: number | string | null
  morale?: number | string | null
  fatigue?: number | string | null
  availability_status?: string | null
  unavailable_until?: string | null
  unavailable_reason?: string | null
  start_stamina?: number | string | null
  fatigue_before_stage?: number | string | null
  rider_snapshot_json?: JsonObject | null
  availability_snapshot_json?: JsonObject | null
  bonus_snapshot_json?: JsonObject | null
  rider_stage_snapshot_json?: JsonObject | null
}

type UniversalStagePhaseCommandRow = {
  race_id?: string | null
  stage_id?: string | null
  rider_id: string
  team_id: string
  rider_name?: string | null
  team_name?: string | null
  role_code?: string | null
  team_plan?: string | null
  phase_1_command?: string | null
  phase_2_command?: string | null
  phase_3_command?: string | null
  phase_4_command?: string | null
}

type UniversalStagePhase9ModifierRow = {
  race_id?: string | null
  stage_id?: string | null
  rider_id: string
  team_id: string
  preparation_id?: string | null
  preparation_status?: string | null
  preparation_applied?: boolean | null
  race_support?: number | string | null
  fatigue_control?: number | string | null
  recovery_support?: number | string | null
  health_protection?: number | string | null
  mechanical_reliability?: number | string | null
  in_stage_energy_cost_multiplier?: number | string | null
  non_neutral_command_capability_bonus?: number | string | null
  health_incident_risk_multiplier?: number | string | null
  mechanical_incident_risk_multiplier?: number | string | null
  mechanical_time_loss_multiplier?: number | string | null
  post_stage_fatigue_multiplier?: number | string | null
  post_stage_recovery_bonus_points?: number | string | null
  preparation_model_version?: string | null
  equipment_performance_bonus_points?: number | string | null
  equipment_suitability_bonus_points?: number | string | null
  equipment_ui_stage_bonus_pct?: number | string | null
  equipment_engine_stage_bonus_pct?: number | string | null
  equipment_condition_factor?: number | string | null
  equipment_fatigue_reduction_pct?: number | string | null
  equipment_stage_bonus_key?: string | null
  equipment_bonus_source?: string | null
  equipment_setup_id?: string | null
  equipment_selection?: JsonObject | null
  supply_selection?: JsonObject | null
}

type UniversalPhase9ProductionPayload = {
  source?: string | null
  modelVersion?: string | null
  riderModifiers: UniversalStagePhase9ModifierRow[]
  preparation: UniversalPreparationInput
  diagnostics: JsonObject
}

type UniversalReplayInputSource =
  | 'production_authoritative_run'
  | 'production_authoritative_pending'
  | 'production_stage_input_rpc'
  | 'participant_snapshot_fallback'

type UniversalAuthoritativeReplayPayload = {
  status?: string | null
  reason?: string | null
  stage_id?: string | null
  race_id?: string | null
  simulation_run_id?: string | null
  engine_version?: string | null
  engine_key?: string | null
  input_snapshot?: UniversalRaceEngineInput | null
  output_snapshot?: {
    contractVersion?: string | null
    universalResult?: UniversalRaceEngineResult | null
    applicationManifest?: Record<string, unknown> | null
  } | null
  lifecycle?: {
    replay_opened_game_at?: string | null
    results_visible?: boolean | null
    results_published_at?: string | null
    speed_locked?: boolean | null
    verification_only?: boolean | null
    official_outputs_persisted?: boolean | null
    phase11_persistence_applied?: boolean | null
  } | null
}

type UniversalShadowBuild = {
  input: UniversalRaceEngineInput | null
  result: UniversalRaceEngineResult | null
  error: string | null
  warnings: readonly string[]
  source: UniversalReplayInputSource
}

function normalizeUniversalRpcRows<T>(data: unknown): T[] {
  if (Array.isArray(data)) return data as T[]

  if (typeof data === 'string') {
    try {
      const parsed = JSON.parse(data) as unknown
      if (Array.isArray(parsed)) return parsed as T[]
    } catch {
      return []
    }
  }

  if (data && typeof data === 'object') {
    const record = data as Record<string, unknown>
    for (const key of ['data', 'rows', 'result', 'results']) {
      if (Array.isArray(record[key])) return record[key] as T[]
    }
  }

  return []
}

function normalizeUniversalPhase9ProductionPayload(
  data: unknown
): UniversalPhase9ProductionPayload | null {
  let value = data

  if (Array.isArray(value) && value.length === 1) {
    value = value[0]
  }

  if (typeof value === 'string') {
    try {
      value = JSON.parse(value) as unknown
    } catch {
      return null
    }
  }

  if (!value || typeof value !== 'object' || Array.isArray(value)) return null

  const record = value as Record<string, unknown>
  const nested =
    record.payload && typeof record.payload === 'object'
      ? (record.payload as Record<string, unknown>)
      : record
  const preparationRecord = getRecord(nested.preparation)
  const riderModifiers = Array.isArray(nested.riderModifiers)
    ? (nested.riderModifiers as UniversalStagePhase9ModifierRow[])
    : Array.isArray(nested.rider_modifiers)
      ? (nested.rider_modifiers as UniversalStagePhase9ModifierRow[])
      : []

  return {
    source: universalNullableString(nested.source),
    modelVersion: universalNullableString(
      nested.modelVersion ?? nested.model_version
    ),
    riderModifiers,
    preparation: {
      equipment: getRecord(preparationRecord.equipment) as JsonObject,
      staff: getRecord(preparationRecord.staff) as JsonObject,
      assets: getRecord(preparationRecord.assets) as JsonObject,
      raceSupplies: getRecord(
        preparationRecord.raceSupplies ?? preparationRecord.race_supplies
      ) as JsonObject,
      standardizedBonuses: getRecord(
        preparationRecord.standardizedBonuses ??
          preparationRecord.standardized_bonuses
      ) as JsonObject,
    },
    diagnostics: getRecord(nested.diagnostics) as JsonObject,
  }
}

const UNIVERSAL_ROAD_COMMAND_SET = new Set<string>(ROAD_COMMAND_INPUTS)
const UNIVERSAL_ROAD_TEAM_TACTIC_SET = new Set<string>(ROAD_TEAM_TACTICS)
const UNIVERSAL_STAGE_ROLE_SET = new Set<string>(RIDER_STAGE_ROLES)

function universalClamp(value: number, minimum: number, maximum: number): number {
  return Math.max(minimum, Math.min(maximum, value))
}

function universalNumber(value: unknown, fallback: number): number {
  const parsed = Number(value)
  return Number.isFinite(parsed) ? parsed : fallback
}

function universalOptionalNumber(value: unknown): number | null {
  if (value === null || value === undefined || value === '') return null
  const parsed = Number(value)
  return Number.isFinite(parsed) ? parsed : null
}

function universalPercent(value: unknown, fallback = 50): number {
  return universalClamp(universalNumber(value, fallback), 0, 100)
}

function universalNullableString(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null
}

function universalJsonNumber(
  records: readonly (JsonObject | null | undefined)[],
  keys: readonly string[],
  fallback: number
): number {
  for (const record of records) {
    if (!record) continue

    for (const key of keys) {
      const parsed = Number(record[key])
      if (Number.isFinite(parsed)) return parsed
    }
  }

  return fallback
}

function normalizeUniversalAvailability(value: unknown): AvailabilityStatus {
  const normalized = String(value ?? 'fit').trim().toLowerCase()

  if (normalized === 'not_fully_fit') return 'not_fully_fit'
  if (normalized === 'injured') return 'injured'
  if (normalized === 'sick') return 'sick'

  return 'fit'
}

function normalizeUniversalRoadCommand(value: unknown): RoadCommandInput {
  const normalized = String(value ?? 'follow_team_plan').trim().toLowerCase()
  return UNIVERSAL_ROAD_COMMAND_SET.has(normalized)
    ? (normalized as RoadCommandInput)
    : 'follow_team_plan'
}

function normalizeUniversalTeamTactic(value: unknown): string {
  const normalized = String(value ?? 'balanced').trim().toLowerCase()
  return UNIVERSAL_ROAD_TEAM_TACTIC_SET.has(normalized)
    ? normalized
    : 'balanced'
}

function normalizeUniversalStageRole(value: unknown): RiderStageRole {
  const normalized = String(value ?? 'free_role').trim().toLowerCase()

  const aliases: Record<string, RiderStageRole> = {
    leader: 'team_leader_gc',
    team_leader: 'team_leader_gc',
    gc_leader: 'team_leader_gc',
    protected: 'protected_rider',
    domestique: 'helper_domestique',
    helper: 'helper_domestique',
    leadout: 'lead_out_rider',
    lead_out: 'lead_out_rider',
    breakaway: 'breakaway_rider',
    mountain_helper: 'mountain_domestique',
  }

  const resolved = aliases[normalized] ?? normalized

  return UNIVERSAL_STAGE_ROLE_SET.has(resolved)
    ? (resolved as RiderStageRole)
    : 'free_role'
}

function normalizeUniversalStageFormat(stage: RaceStage): StageFormat {
  const raw = `${stage.stage_format ?? ''} ${stage.terrain_type ?? ''}`
    .trim()
    .toLowerCase()

  if (raw.includes('team_time_trial')) return 'team_time_trial'
  if (raw.includes('pair_time_trial')) return 'pair_time_trial'
  if (raw.includes('individual_time_trial') || raw === 'time_trial') {
    return 'individual_time_trial'
  }
  if (raw.includes('prologue')) return 'prologue'

  return 'road_race'
}

function normalizeUniversalTerrainType(
  stage: RaceStage,
  stageFormat: StageFormat
): TerrainType {
  if (stageFormat === 'individual_time_trial') return 'individual_time_trial'
  if (stageFormat === 'team_time_trial' || stageFormat === 'pair_time_trial') {
    return 'team_time_trial'
  }
  if (stageFormat === 'prologue') return 'prologue'

  const normalized = String(stage.terrain_type ?? 'flat').trim().toLowerCase()

  if (normalized === 'hilly') return 'hilly'
  if (normalized === 'mountain') return 'mountain'
  if (normalized === 'cobbled') return 'cobbled'

  return 'flat'
}

function normalizeUniversalFinishType(
  stage: RaceStage,
  stageFormat: StageFormat,
  terrainType: TerrainType
): FinishType {
  if (stageFormat === 'individual_time_trial') return 'time_trial_finish'
  if (stageFormat === 'team_time_trial' || stageFormat === 'pair_time_trial') {
    return 'team_time_trial_finish'
  }
  if (stageFormat === 'prologue') return 'prologue_finish'

  const hint = `${stage.finish_type ?? ''} ${stage.profile_type ?? ''}`
    .trim()
    .toLowerCase()

  if (stage.is_summit_finish || hint.includes('summit') || hint.includes('mountain')) {
    return 'summit_finish'
  }
  if (hint.includes('uphill')) return 'uphill_finish'
  if (terrainType === 'cobbled' || hint.includes('cobbl')) return 'cobbled_finish'

  return 'flat_finish'
}

function normalizeUniversalSprintZoneKm(
  stage: RaceStage,
  stageFormat: StageFormat,
  finishType: FinishType
): number {
  if (
    stageFormat !== 'road_race' ||
    finishType !== 'flat_finish' ||
    stage.is_summit_finish
  ) {
    return 0
  }

  const rules = getRecord(stage.rules_snapshot)
  const metadata = getRecord(stage.metadata)
  const candidates = [
    rules.sprint_zone_km,
    rules.sprintZoneKm,
    rules.three_km_rule_km,
    rules.final_incident_time_protection_km,
    metadata.sprint_zone_km,
    metadata.sprintZoneKm,
  ]
  for (const candidate of candidates) {
    const numeric = Number(candidate)
    if (Number.isFinite(numeric) && numeric >= 0 && numeric <= 5) {
      return numeric
    }
  }

  // Current UCI-style default for an eligible bunch-sprint stage. Organiser
  // extensions can be stored in the already-existing rules_snapshot/metadata.
  return 3
}

function buildUniversalTerrainPercentages(
  stage: RaceStage,
  profile: StageProfileDetailPayload | null,
  terrainType: TerrainType
) {
  const raw = {
    flat: universalNumber(profile?.terrain_split?.flat ?? stage.flat_pct, 0),
    hilly: universalNumber(profile?.terrain_split?.hilly ?? stage.hilly_pct, 0),
    mountain: universalNumber(
      profile?.terrain_split?.mountain ?? stage.mountain_pct,
      0
    ),
    cobbled: universalNumber(profile?.terrain_split?.cobbled ?? stage.cobbled_pct, 0),
  }

  let total = raw.flat + raw.hilly + raw.mountain + raw.cobbled

  if (!Number.isFinite(total) || total <= 0) {
    raw.flat = terrainType === 'flat' ? 100 : 0
    raw.hilly = terrainType === 'hilly' ? 100 : 0
    raw.mountain = terrainType === 'mountain' ? 100 : 0
    raw.cobbled = terrainType === 'cobbled' ? 100 : 0
    total = 100
  }

  const normalized = {
    flat: Number(((raw.flat / total) * 100).toFixed(6)),
    hilly: Number(((raw.hilly / total) * 100).toFixed(6)),
    mountain: Number(((raw.mountain / total) * 100).toFixed(6)),
    cobbled: Number(((raw.cobbled / total) * 100).toFixed(6)),
  }

  const normalizedTotal =
    normalized.flat + normalized.hilly + normalized.mountain + normalized.cobbled

  normalized.flat = Number((normalized.flat + (100 - normalizedTotal)).toFixed(6))

  return normalized
}

function buildUniversalProfilePoints(
  profile: StageProfileDetailPayload | null,
  distanceKm: number
) {
  const rawPoints = (profile?.profile_points ?? [])
    .map((point) => ({
      km: universalClamp(universalNumber(point.km, 0), 0, distanceKm),
      elevationM: universalNumber(point.elevation, 0),
    }))
    .sort((left, right) => left.km - right.km)

  const byKm = new Map<number, { km: number; elevationM: number }>()
  rawPoints.forEach((point) => byKm.set(point.km, point))

  const points = [...byKm.values()].sort((left, right) => left.km - right.km)
  const firstElevation = points[0]?.elevationM ?? 0
  const lastElevation = points[points.length - 1]?.elevationM ?? firstElevation

  if (points[0]?.km !== 0) points.unshift({ km: 0, elevationM: firstElevation })

  if (points[points.length - 1]?.km !== distanceKm) {
    points.push({ km: distanceKm, elevationM: lastElevation })
  }

  if (points.length < 2) {
    return [
      { km: 0, elevationM: 0 },
      { km: distanceKm, elevationM: 0 },
    ]
  }

  return points
}

function universalNumberArray(value: unknown): number[] {
  if (Array.isArray(value)) {
    return value
      .map((entry) => Number(entry))
      .filter((entry) => Number.isFinite(entry) && entry >= 0)
  }

  if (typeof value === 'string' && value.trim()) {
    try {
      return universalNumberArray(JSON.parse(value))
    } catch {
      const parsed = Number(value)
      return Number.isFinite(parsed) && parsed >= 0 ? [parsed] : []
    }
  }

  const parsed = Number(value)
  return Number.isFinite(parsed) && parsed >= 0 ? [parsed] : []
}

function getUniversalProfileItemValue(
  item: StageProfileDetailItem,
  keys: readonly string[]
): JsonValue | undefined {
  for (const key of keys) {
    const value = item[key]
    if (value !== undefined && value !== null && value !== '') return value
  }

  return undefined
}

function getUniversalProfileItemString(
  item: StageProfileDetailItem,
  keys: readonly string[]
): string | null {
  const value = getUniversalProfileItemValue(item, keys)
  return typeof value === 'string' && value.trim() ? value.trim() : null
}

function getUniversalProfileItemNumber(
  item: StageProfileDetailItem,
  keys: readonly string[]
): number | null {
  const value = getUniversalProfileItemValue(item, keys)
  const parsed = Number(value)
  return Number.isFinite(parsed) ? parsed : null
}

function getUniversalProfileItemBoolean(
  item: StageProfileDetailItem,
  keys: readonly string[]
): boolean {
  const value = getUniversalProfileItemValue(item, keys)

  if (typeof value === 'boolean') return value
  if (typeof value === 'number') return value === 1
  if (typeof value === 'string') {
    return ['true', '1', 'yes'].includes(value.trim().toLowerCase())
  }

  return false
}

function getUniversalProfileItemNumberArray(
  item: StageProfileDetailItem,
  keys: readonly string[]
): JsonValue[] {
  const value = getUniversalProfileItemValue(item, keys)
  return universalNumberArray(value)
}

function buildUniversalStagePointDefinitions(
  stage: RaceStage,
  profile: StageProfileDetailPayload | null,
  distanceKm: number
): RaceStagePoint[] {
  const safeDistanceKm = Math.max(1, Number(distanceKm) || 1)
  const validTypes = new Set([
    'START',
    'INTERMEDIATE_SPRINT',
    'KOM',
    'BONUS_SPRINT',
    'FINISH',
  ])
  const validKomCategories = new Set(['HC', '1', '2', '3', '4'])
  const definitions: RaceStagePoint[] = []

  const normalizePointType = (value: unknown): RaceStagePoint['point_type'] | null => {
    const normalized = String(value ?? '').trim().toUpperCase()

    if (validTypes.has(normalized)) return normalized
    if (['SPRINT', 'INTERMEDIATE', 'INTERMEDIATE SPRINT'].includes(normalized)) {
      return 'INTERMEDIATE_SPRINT'
    }
    if (['BONUS', 'BONUS SPRINT'].includes(normalized)) return 'BONUS_SPRINT'
    if (['CLIMB', 'MOUNTAIN_CLIMB', 'MOUNTAIN CLIMB'].includes(normalized)) {
      return 'KOM'
    }

    return null
  }

  const normalizeKomCategory = (value: unknown): RaceStagePoint['kom_category'] => {
    const normalized = String(value ?? '').trim().toUpperCase().replace(/^CAT(?:EGORY)?\s*/i, '')
    return validKomCategories.has(normalized)
      ? (normalized as 'HC' | '1' | '2' | '3' | '4')
      : null
  }

  const addDefinition = (candidate: RaceStagePoint) => {
    const pointType = normalizePointType(candidate.point_type)
    if (!pointType) return

    const km = universalClamp(
      universalNumber(
        candidate.km_from_start,
        candidate.is_finish_point || pointType === 'FINISH' ? safeDistanceKm : 0
      ),
      0,
      safeDistanceKm
    )
    const normalizedCandidate: RaceStagePoint = {
      ...candidate,
      id:
        candidate.id?.trim() ||
        `${stage.id}:${pointType.toLowerCase()}:${km.toFixed(3)}`,
      stage_id: stage.id,
      point_type: pointType,
      km_from_start: km,
      kom_category:
        pointType === 'KOM'
          ? normalizeKomCategory(candidate.kom_category)
          : null,
      points_scheme: universalNumberArray(candidate.points_scheme),
      time_bonus_seconds: universalNumberArray(candidate.time_bonus_seconds),
      is_finish_point: Boolean(
        candidate.is_finish_point || pointType === 'FINISH'
      ),
      sort_order: universalNumber(candidate.sort_order, definitions.length),
      metadata: candidate.metadata ?? {},
    }

    const existingIndex = definitions.findIndex((existing) => {
      const sameId =
        Boolean(existing.id) &&
        Boolean(normalizedCandidate.id) &&
        existing.id === normalizedCandidate.id
      const sameLocation =
        String(existing.point_type).toUpperCase() === pointType &&
        Math.abs(Number(existing.km_from_start) - km) < 0.11

      return sameId || sameLocation
    })

    if (existingIndex < 0) {
      definitions.push(normalizedCandidate)
      return
    }

    const existing = definitions[existingIndex]
    definitions[existingIndex] = {
      ...normalizedCandidate,
      ...existing,
      id: existing.id || normalizedCandidate.id,
      name: existing.name?.trim() ? existing.name : normalizedCandidate.name,
      kom_category:
        existing.kom_category ?? normalizedCandidate.kom_category,
      points_scheme:
        existing.points_scheme && existing.points_scheme.length > 0
          ? existing.points_scheme
          : normalizedCandidate.points_scheme,
      time_bonus_seconds:
        existing.time_bonus_seconds && existing.time_bonus_seconds.length > 0
          ? existing.time_bonus_seconds
          : normalizedCandidate.time_bonus_seconds,
      metadata: {
        ...(normalizedCandidate.metadata ?? {}),
        ...(existing.metadata ?? {}),
      },
    }
  }

  ;(stage.points ?? []).forEach((point) => addDefinition(point))

  const sprintItems: StageProfileDetailItem[] =
    profile?.intermediate_sprints?.length
      ? profile.intermediate_sprints
      : (stage.intermediate_sprints_json ?? []).map(
          (item) => item as unknown as StageProfileDetailItem
        )

  sprintItems.forEach((item, index) => {
    const km = getUniversalProfileItemNumber(item, ['km_from_start', 'km'])
    if (km === null) return

    const explicitType = getUniversalProfileItemString(item, [
      'point_type',
      'type',
    ])
    const pointType =
      normalizePointType(explicitType) ??
      (getUniversalProfileItemBoolean(item, ['is_bonus_sprint', 'bonus'])
        ? 'BONUS_SPRINT'
        : 'INTERMEDIATE_SPRINT')
    const number = getUniversalProfileItemNumber(item, ['number', 'sort_order'])
    const configuredName = getUniversalProfileItemString(item, ['name', 'label'])
    const pointId = getUniversalProfileItemString(item, [
      'point_id',
      'stage_point_id',
      'id',
    ])

    addDefinition({
      id:
        pointId ??
        `${stage.id}:profile-sprint:${index + 1}:${km.toFixed(3)}`,
      stage_id: stage.id,
      point_type: pointType,
      km_from_start: km,
      name:
        configuredName ??
        `${pointType === 'BONUS_SPRINT' ? 'Bonus sprint' : 'Sprint'} ${number ?? index + 1}`,
      kom_category: null,
      points_scheme: getUniversalProfileItemNumberArray(item, [
        'points_scheme',
        'point_scheme',
        'points',
      ]),
      time_bonus_seconds: getUniversalProfileItemNumberArray(item, [
        'time_bonus_seconds',
        'bonus_seconds',
        'bonuses',
      ]),
      is_finish_point: false,
      sort_order:
        getUniversalProfileItemNumber(item, ['sort_order', 'number']) ??
        index + 1,
      metadata: {
        source: 'stage_profile_intermediate_sprints',
      },
    })
  })

  const climbItems: StageProfileDetailItem[] =
    profile?.mountain_climbs?.length
      ? profile.mountain_climbs
      : (stage.mountain_climbs_json ?? []).map(
          (item) => item as unknown as StageProfileDetailItem
        )

  climbItems.forEach((item, index) => {
    const km = getUniversalProfileItemNumber(item, ['km_from_start', 'km'])
    if (km === null) return

    const pointId = getUniversalProfileItemString(item, [
      'point_id',
      'stage_point_id',
      'id',
    ])
    const category = getUniversalProfileItemString(item, [
      'kom_category',
      'category',
      'climb_category',
    ])
    const configuredName = getUniversalProfileItemString(item, ['name', 'label'])

    addDefinition({
      id:
        pointId ??
        `${stage.id}:profile-kom:${index + 1}:${km.toFixed(3)}`,
      stage_id: stage.id,
      point_type: 'KOM',
      km_from_start: km,
      name: configuredName ?? `KOM ${index + 1}`,
      kom_category: normalizeKomCategory(category),
      points_scheme: getUniversalProfileItemNumberArray(item, [
        'points_scheme',
        'point_scheme',
        'points',
      ]),
      time_bonus_seconds: getUniversalProfileItemNumberArray(item, [
        'time_bonus_seconds',
        'bonus_seconds',
        'bonuses',
      ]),
      is_finish_point: false,
      sort_order:
        getUniversalProfileItemNumber(item, ['sort_order', 'number']) ??
        sprintItems.length + index + 1,
      metadata: {
        source: 'stage_profile_mountain_climbs',
        isFinishClimb: getUniversalProfileItemBoolean(item, [
          'is_finish_climb',
        ]),
      },
    })
  })

  ;(profile?.route_markers ?? []).forEach((marker, index) => {
    const pointType = normalizePointType(marker.type)
    if (!pointType) return

    addDefinition({
      id: `${stage.id}:profile-marker:${pointType.toLowerCase()}:${marker.km.toFixed(3)}`,
      stage_id: stage.id,
      point_type: pointType,
      km_from_start: marker.km,
      name: marker.label,
      kom_category: normalizeKomCategory(marker.category),
      points_scheme: [],
      time_bonus_seconds: [],
      is_finish_point: pointType === 'FINISH',
      sort_order: sprintItems.length + climbItems.length + index + 1,
      metadata: {
        source: 'stage_profile_route_markers',
      },
    })
  })

  addDefinition({
    id: `${stage.id}:start`,
    stage_id: stage.id,
    point_type: 'START',
    km_from_start: 0,
    name: 'Start',
    kom_category: null,
    points_scheme: [],
    time_bonus_seconds: [],
    is_finish_point: false,
    sort_order: -1,
    metadata: { source: 'shadow_adapter_required_boundary' },
  })

  const stageFormat = normalizeUniversalStageFormat(stage)
  const fallbackFinishPoints =
    stageFormat === 'team_time_trial' || stageFormat === 'pair_time_trial'
      ? []
      : stageFormat === 'individual_time_trial' || stageFormat === 'prologue'
        ? universalNumberArray(DEFAULT_TIME_TRIAL_FINISH_POINTS_SCHEME)
        : universalNumberArray(DEFAULT_FINISH_POINTS_SCHEME)
  const fallbackFinishBonuses =
    stageFormat === 'road_race'
      ? universalNumberArray(DEFAULT_FINISH_TIME_BONUSES)
      : []

  addDefinition({
    id: `${stage.id}:finish`,
    stage_id: stage.id,
    point_type: 'FINISH',
    km_from_start: safeDistanceKm,
    name: 'Finish',
    kom_category: null,
    points_scheme: fallbackFinishPoints,
    time_bonus_seconds: fallbackFinishBonuses,
    is_finish_point: true,
    sort_order: Number.MAX_SAFE_INTEGER,
    metadata: {
      source: 'shadow_adapter_required_boundary',
      fallbackFinishAwardsApplied: true,
    },
  })

  const orderedDefinitions = definitions.sort(
    (left, right) =>
      Number(left.km_from_start) - Number(right.km_from_start) ||
      Number(left.sort_order) - Number(right.sort_order) ||
      left.id.localeCompare(right.id)
  )

  return orderedDefinitions.map((point, index) => ({
    ...point,
    sort_order: index,
    metadata: {
      ...(point.metadata ?? {}),
      sourceSortOrder: point.sort_order,
      normalizedStageWideSortOrder: index,
    },
  }))
}

function buildUniversalStagePoints(
  stage: RaceStage,
  profile: StageProfileDetailPayload | null,
  distanceKm: number
) {
  const validKomCategories = new Set(['HC', '1', '2', '3', '4'])

  return buildUniversalStagePointDefinitions(stage, profile, distanceKm).map(
    (point, index) => {
      const pointType = String(point.point_type).toUpperCase() as
        | 'START'
        | 'INTERMEDIATE_SPRINT'
        | 'KOM'
        | 'BONUS_SPRINT'
        | 'FINISH'
      const rawCategory = String(point.kom_category ?? '').trim().toUpperCase()
      const komCategory =
        pointType === 'KOM'
          ? validKomCategories.has(rawCategory)
            ? (rawCategory as 'HC' | '1' | '2' | '3' | '4')
            : '4'
          : null

      return {
        pointId: point.id || `${stage.id}:point:${index}`,
        stageId: stage.id,
        pointType,
        kmFromStart: universalClamp(
          universalNumber(
            point.km_from_start,
            point.is_finish_point ? distanceKm : 0
          ),
          0,
          distanceKm
        ),
        name: universalNullableString(point.name),
        komCategory,
        pointsScheme: universalNumberArray(point.points_scheme),
        timeBonusSeconds: universalNumberArray(point.time_bonus_seconds),
        isFinishPoint: Boolean(
          point.is_finish_point || pointType === 'FINISH'
        ),
        sortOrder: universalNumber(point.sort_order, index),
        metadata: {
          ...(point.metadata ?? {}),
          shadowAdapterFallbackKomCategory:
            pointType === 'KOM' && !validKomCategories.has(rawCategory),
        } as Record<string, unknown>,
      }
    }
  )
}

function getUniversalParticipantRiderLookup(participantTeams: RaceParticipantTeam[]) {
  const lookup = new Map<
    string,
    { rider: RaceParticipantRider; team: RaceParticipantTeam }
  >()

  participantTeams.forEach((team) => {
    team.riders.forEach((rider) => {
      if (rider.rider_id) lookup.set(rider.rider_id, { rider, team })
    })
  })

  return lookup
}

function buildUniversalFallbackRiderRows(
  race: Race,
  stage: RaceStage,
  participantTeams: RaceParticipantTeam[]
): UniversalStageRiderInputRow[] {
  return participantTeams.flatMap((team) => {
    const teamId = getRoadStageReplayTeamId(team)
    const teamName = getParticipantTeamName(team)

    return team.riders.map((rider) => {
      const overall = universalPercent(rider.overall_snapshot, 50)

      return {
        race_id: race.id,
        stage_id: stage.id,
        rider_id: rider.rider_id,
        team_id: teamId,
        rider_name: getRaceParticipantRiderDisplayName(rider),
        team_name: teamName,
        role_code: rider.role_snapshot ?? 'free_role',
        stage_role: rider.role_snapshot ?? 'free_role',
        stage_tactic: 'balanced',
        sprint: overall,
        climbing: overall,
        time_trial: overall,
        flat: overall,
        endurance: overall,
        recovery: overall,
        resistance: overall,
        race_iq: overall,
        teamwork: overall,
        overall,
        morale: 50,
        fatigue: 0,
        availability_status: 'fit',
        start_stamina: 100,
        fatigue_before_stage: 0,
        rider_snapshot_json: {
          source: 'participant_snapshot_fallback',
        },
        bonus_snapshot_json: {
          race_sharpness: 50,
          recent_form_score: 0,
        },
      }
    })
  })
}

function phase9PreparationRecord(value: unknown): Record<string, unknown> {
  const record = getRecord(value)
  const nested = getRecord(
    record.phase9_preparation ??
      record.phase9Preparation ??
      record.preparation_snapshot ??
      record.preparationSnapshot
  )
  return Object.keys(nested).length > 0 ? nested : record
}

function phase9PreparationSection(
  source: Record<string, unknown>,
  camelKey: string,
  snakeKey: string
): JsonObject {
  return getRecord(source[camelKey] ?? source[snakeKey]) as JsonObject
}

function mergePhase9JsonObjects(
  target: JsonObject,
  source: JsonObject
): JsonObject {
  return {
    ...target,
    ...source,
  }
}

function buildUniversalPhase9PreparationInput(
  stage: RaceStage,
  profile: StageProfileDetailPayload | null,
  riderRows: readonly UniversalStageRiderInputRow[],
  productionPayload: UniversalPhase9ProductionPayload | null
): UniversalPreparationInput {
  const stageRules = phase9PreparationRecord(stage.rules_snapshot)
  const stageMetadata = phase9PreparationRecord(stage.metadata)
  const profilePreparation = phase9PreparationRecord(
    profile?.phase9_preparation
  )
  const sources = [stageRules, stageMetadata, profilePreparation].filter(
    (source) => Object.keys(source).length > 0
  )
  let equipment: JsonObject = {}
  let staff: JsonObject = {}
  let assets: JsonObject = {}
  let raceSupplies: JsonObject = {}
  let standardizedBonuses: JsonObject = {}

  sources.forEach((source) => {
    equipment = mergePhase9JsonObjects(
      equipment,
      phase9PreparationSection(source, 'equipment', 'equipment')
    )
    staff = mergePhase9JsonObjects(
      staff,
      phase9PreparationSection(source, 'staff', 'staff')
    )
    assets = mergePhase9JsonObjects(
      assets,
      phase9PreparationSection(source, 'assets', 'assets')
    )
    raceSupplies = mergePhase9JsonObjects(
      raceSupplies,
      phase9PreparationSection(source, 'raceSupplies', 'race_supplies')
    )
    standardizedBonuses = mergePhase9JsonObjects(
      standardizedBonuses,
      phase9PreparationSection(
        source,
        'standardizedBonuses',
        'standardized_bonuses'
      )
    )
  })

  const existingTeams = getRecord(standardizedBonuses.teams)
  const normalizedTeams: JsonObject = { ...(existingTeams as JsonObject) }

  riderRows.forEach((row) => {
    const snapshots = [
      row.bonus_snapshot_json,
      row.rider_stage_snapshot_json,
      row.rider_snapshot_json,
    ]
    for (const snapshotValue of snapshots) {
      const snapshot = getRecord(snapshotValue)
      const teamModifiers = getRecord(
        snapshot.phase9_team_modifiers ??
          snapshot.phase9TeamModifiers ??
          snapshot.universal_phase9_team_modifiers
      )
      if (Object.keys(teamModifiers).length === 0) continue
      normalizedTeams[row.team_id] = {
        ...getRecord(normalizedTeams[row.team_id]),
        ...teamModifiers,
      } as JsonObject
    }
  })

  if (Object.keys(normalizedTeams).length > 0) {
    standardizedBonuses = {
      ...standardizedBonuses,
      teams: normalizedTeams,
    }
  }

  if (productionPayload) {
    equipment = mergePhase9JsonObjects(
      equipment,
      productionPayload.preparation.equipment as JsonObject
    )
    staff = mergePhase9JsonObjects(
      staff,
      productionPayload.preparation.staff as JsonObject
    )
    assets = mergePhase9JsonObjects(
      assets,
      productionPayload.preparation.assets as JsonObject
    )
    raceSupplies = mergePhase9JsonObjects(
      raceSupplies,
      productionPayload.preparation.raceSupplies as JsonObject
    )
    standardizedBonuses = {
      ...standardizedBonuses,
      ...productionPayload.preparation.standardizedBonuses,
      teams: {
        ...getRecord(standardizedBonuses.teams),
        ...getRecord(
          productionPayload.preparation.standardizedBonuses.teams
        ),
      },
      productionDiagnostics: productionPayload.diagnostics,
      productionSource:
        productionPayload.source ?? 'race_engine_get_stage_phase9_inputs_v1',
      productionModelVersion: productionPayload.modelVersion,
    } as JsonObject
  }

  return {
    equipment,
    staff,
    assets,
    raceSupplies,
    standardizedBonuses,
  }
}

function buildUniversalRaceEngineInput({
  race,
  stage,
  profile,
  participantTeams,
  riderInputRows,
  phaseCommandRows,
  phase9ProductionPayload,
  shadowMode,
}: {
  race: Race
  stage: RaceStage
  profile: StageProfileDetailPayload | null
  participantTeams: RaceParticipantTeam[]
  riderInputRows: UniversalStageRiderInputRow[]
  phaseCommandRows: UniversalStagePhaseCommandRow[]
  phase9ProductionPayload: UniversalPhase9ProductionPayload | null
  shadowMode: UniversalShadowMode
}): UniversalRaceEngineInput {
  const distanceKm = Math.max(
    1,
    universalNumber(profile?.distance_km ?? stage.distance_km, 1)
  )
  const stageFormat = normalizeUniversalStageFormat(stage)
  const terrainType = normalizeUniversalTerrainType(stage, stageFormat)
  const finishType = normalizeUniversalFinishType(stage, stageFormat, terrainType)
  const sprintZoneKm = normalizeUniversalSprintZoneKm(
    stage,
    stageFormat,
    finishType
  )
  const participantLookup = getUniversalParticipantRiderLookup(participantTeams)
  const commandByRiderId = new Map(
    phaseCommandRows.map((row) => [row.rider_id, row] as const)
  )
  const phase9ModifierByRiderId = new Map(
    (phase9ProductionPayload?.riderModifiers ?? []).map(
      (row) => [row.rider_id, row] as const
    )
  )
  const riderRows = riderInputRows.filter(
    (row) => row.rider_id?.trim() && row.team_id?.trim()
  )
  const rowsByTeamId = new Map<string, UniversalStageRiderInputRow[]>()

  riderRows.forEach((row) => {
    const existing = rowsByTeamId.get(row.team_id) ?? []
    existing.push(row)
    rowsByTeamId.set(row.team_id, existing)
  })

  const teams = [...rowsByTeamId.entries()].map(([teamId, rows]) => {
    const firstRow = rows[0]
    const participantTeam = getResultParticipantTeam(
      participantTeams,
      teamId,
      firstRow?.team_name
    )

    return {
      participantTeamId: participantTeam?.id ?? teamId,
      teamId,
      clubId: participantTeam?.club_id ?? teamId,
      participatingClubId:
        participantTeam?.participating_club_id ?? participantTeam?.club_id ?? teamId,
      ownerClubId: participantTeam?.owner_club_id ?? null,
      parentClubId: participantTeam?.parent_club_id ?? null,
      raceTeamEntryId: participantTeam?.race_team_entry_id ?? null,
      clubType: participantTeam?.club_type ?? null,
      acceptedRiderIds: rows.map((row) => row.rider_id),
      snapshot: {
        teamName: firstRow?.team_name ?? (participantTeam ? getParticipantTeamName(participantTeam) : null),
        countryCode:
          participantTeam?.country_code ?? participantTeam?.country_code_snapshot ?? null,
        clubTier: participantTeam?.club_tier ?? null,
        worldTier: participantTeam?.world_tier ?? null,
        logoUrl: participantTeam?.logo_url_snapshot ?? null,
        jerseyUrl: participantTeam?.jersey_url_snapshot ?? null,
        metadata: {
          shadowInputSource: 'race_engine_get_stage_rider_inputs_v1',
          phase9PreparationSource:
            phase9ProductionPayload?.modelVersion ?? null,
        },
      },
    }
  })

  const riders = riderRows.map((row) => {
    const participant = participantLookup.get(row.rider_id)
    const phase9Modifier = phase9ModifierByRiderId.get(row.rider_id)
    const availabilityStatus = normalizeUniversalAvailability(
      row.availability_status
    )
    const snapshots = [
      row.bonus_snapshot_json,
      row.rider_stage_snapshot_json,
      row.rider_snapshot_json,
      row.availability_snapshot_json,
    ]
    const fatigueBeforeStage = universalPercent(
      row.fatigue_before_stage ?? row.fatigue,
      0
    )
    const fallbackStartStamina = universalClamp(
      100 - fatigueBeforeStage * 0.45,
      1,
      100
    )

    return {
      participantRiderId:
        participant?.rider.id ?? `${race.id}:${row.rider_id}`,
      riderId: row.rider_id,
      teamId: row.team_id,
      participatingClubId:
        participant?.team.participating_club_id ??
        participant?.team.club_id ??
        row.team_id,
      sprint: universalPercent(row.sprint),
      climbing: universalPercent(row.climbing),
      timeTrial: universalPercent(row.time_trial),
      flat: universalPercent(row.flat),
      endurance: universalPercent(row.endurance),
      recovery: universalPercent(row.recovery),
      resistance: universalPercent(row.resistance),
      raceIQ: universalPercent(row.race_iq),
      teamwork: universalPercent(row.teamwork),
      overall: universalPercent(row.overall),
      morale: universalPercent(row.morale),
      fatigueBeforeStage,
      raceSharpness: universalPercent(
        universalJsonNumber(snapshots, ['race_sharpness', 'raceSharpness'], 50)
      ),
      startStamina: universalPercent(row.start_stamina, fallbackStartStamina),
      recentFormScore: universalClamp(
        universalJsonNumber(
          snapshots,
          ['recent_form_score', 'recentFormScore', 'form_score'],
          0
        ),
        -15,
        30
      ),
      seasonResultPoints: Math.max(
        0,
        universalJsonNumber(
          snapshots,
          ['season_result_points', 'seasonResultPoints', 'ranking_points'],
          0
        )
      ),
      roleSnapshot: participant?.rider.role_snapshot ?? row.role_code ?? null,
      availabilityStatus,
      unavailableUntil: universalNullableString(row.unavailable_until),
      unavailableReason: universalNullableString(row.unavailable_reason),
      startStatus: (
        availabilityStatus === 'injured' || availabilityStatus === 'sick'
          ? 'dns'
          : 'starter'
      ) as 'dns' | 'starter',
      healthSnapshot:
        row.availability_snapshot_json ?? row.rider_snapshot_json ?? null,
      preparationModifiers:
        phase9Modifier &&
        (phase9Modifier.preparation_applied !== false ||
          Math.abs(
            universalNumber(
              phase9Modifier.equipment_engine_stage_bonus_pct ??
                phase9Modifier.equipment_performance_bonus_points,
              0
            )
          ) > 0 ||
          Math.abs(
            universalNumber(
              phase9Modifier.equipment_suitability_bonus_points,
              0
            )
          ) > 0 ||
          universalNumber(
            phase9Modifier.equipment_fatigue_reduction_pct,
            0
          ) > 0 ||
          Object.keys(getRecord(phase9Modifier.equipment_selection)).length > 0)
          ? {
              inStageEnergyCostMultiplier: universalClamp(
                phase9Modifier.preparation_applied !== false
                  ? universalNumber(
                      phase9Modifier.in_stage_energy_cost_multiplier,
                      1
                    )
                  : 1,
                0.75,
                1.35
              ),
              postStageFatigueMultiplier: universalClamp(
                (phase9Modifier.preparation_applied !== false
                  ? universalNumber(
                      phase9Modifier.post_stage_fatigue_multiplier,
                      1
                    )
                  : 1) *
                  (1 -
                    universalClamp(
                      universalNumber(
                        phase9Modifier.equipment_fatigue_reduction_pct,
                        0
                      ),
                      0,
                      10
                    ) /
                      100),
                0.7,
                1.4
              ),
              postStageRecoveryBonusPoints: universalClamp(
                phase9Modifier.preparation_applied !== false
                  ? universalNumber(
                      phase9Modifier.post_stage_recovery_bonus_points,
                      0
                    )
                  : 0,
                0,
                4
              ),
              // Equipment retains its canonical percentage semantics. Do not
              // collapse x5 percentage output into the generic +/-5 points cap.
              performanceBonusPoints: 0,
              equipmentStagePerformancePct: universalClamp(
                universalNumber(
                  phase9Modifier.equipment_engine_stage_bonus_pct ??
                    phase9Modifier.equipment_performance_bonus_points,
                  0
                ),
                -20,
                20
              ),
              incidentRiskMultiplier: universalClamp(
                phase9Modifier.preparation_applied !== false
                  ? universalNumber(
                      phase9Modifier.health_incident_risk_multiplier,
                      1
                    )
                  : 1,
                0.7,
                1.4
              ),
              healthIncidentRiskMultiplier: universalClamp(
                phase9Modifier.preparation_applied !== false
                  ? universalNumber(
                      phase9Modifier.health_incident_risk_multiplier,
                      1
                    )
                  : 1,
                0.25,
                1.5
              ),
              mechanicalIncidentRiskMultiplier: universalClamp(
                universalNumber(
                  phase9Modifier.mechanical_incident_risk_multiplier,
                  1
                ),
                0.78,
                1.5
              ),
              mechanicalTimeLossMultiplier: universalClamp(
                universalNumber(
                  phase9Modifier.mechanical_time_loss_multiplier,
                  1
                ),
                0.82,
                1
              ),
              equipmentConditionPercent: universalClamp(
                universalNumber(
                  phase9Modifier.equipment_condition_factor,
                  1
                ) * 100,
                0,
                100
              ),
            }
          : null,
      snapshot: {
        displayName:
          row.rider_name ??
          (participant
            ? getRaceParticipantRiderDisplayName(participant.rider)
            : row.rider_id),
        firstName: participant?.rider.first_name ?? null,
        lastName: participant?.rider.last_name ?? null,
        countryCode:
          participant?.rider.country_code ??
          participant?.rider.country_code_snapshot ??
          participant?.team.country_code ??
          null,
        startNumber:
          participant?.rider.display_start_number ??
          participant?.rider.start_number ??
          null,
        metadata: {
          shadowInputSource: 'race_engine_get_stage_rider_inputs_v1',
          phase9PreparationSource:
            phase9Modifier?.preparation_model_version ??
            phase9ProductionPayload?.modelVersion ??
            null,
          phase9PreparationApplied:
            phase9Modifier?.preparation_applied ?? false,
          phase9RawChannels: phase9Modifier
            ? {
                raceSupport: universalNumber(phase9Modifier.race_support, 0),
                fatigueControl: universalNumber(
                  phase9Modifier.fatigue_control,
                  0
                ),
                recoverySupport: universalNumber(
                  phase9Modifier.recovery_support,
                  0
                ),
                healthProtection: universalNumber(
                  phase9Modifier.health_protection,
                  0
                ),
                mechanicalReliability: universalNumber(
                  phase9Modifier.mechanical_reliability,
                  0
                ),
                mechanicalIncidentRiskMultiplier: universalNumber(
                  phase9Modifier.mechanical_incident_risk_multiplier,
                  1
                ),
                mechanicalTimeLossMultiplier: universalNumber(
                  phase9Modifier.mechanical_time_loss_multiplier,
                  1
                ),
                commandCapabilityBonus: universalNumber(
                  phase9Modifier.non_neutral_command_capability_bonus,
                  0
                ),
              }
            : null,
        },
      },
    }
  })

  const stagePlans = [...rowsByTeamId.entries()].map(([teamId, rows]) => {
    const commandRows = rows
      .map((row) => commandByRiderId.get(row.rider_id))
      .filter((row): row is UniversalStagePhaseCommandRow => Boolean(row))
    const firstCommandRow = commandRows[0]

    return {
      teamId,
      teamTactic:
        shadowMode === 'neutral_comparison'
          ? 'balanced'
          : normalizeUniversalTeamTactic(firstCommandRow?.team_plan),
      status: 'locked' as const,
      locked: true,
      defaulted: false,
      riders: rows.map((row) => {
        const commandRow = commandByRiderId.get(row.rider_id)
        const neutral = shadowMode === 'neutral_comparison'

        return {
          riderId: row.rider_id,
          stageRole: normalizeUniversalStageRole(
            commandRow?.role_code ?? row.stage_role ?? row.role_code
          ),
          commands: {
            phase1: neutral
              ? 'follow_team_plan'
              : normalizeUniversalRoadCommand(commandRow?.phase_1_command),
            phase2: neutral
              ? 'follow_team_plan'
              : normalizeUniversalRoadCommand(commandRow?.phase_2_command),
            phase3: neutral
              ? 'follow_team_plan'
              : normalizeUniversalRoadCommand(commandRow?.phase_3_command),
            phase4: neutral
              ? 'follow_team_plan'
              : normalizeUniversalRoadCommand(commandRow?.phase_4_command),
          },
          equipmentSelection:
            phase9ModifierByRiderId.get(row.rider_id)?.equipment_selection ??
            null,
          supplySelection:
            phase9ModifierByRiderId.get(row.rider_id)?.supply_selection ?? null,
        }
      }),
      metadata: {
        shadowMode,
        readOnly: true,
        source: 'race_engine_get_stage_phase_commands_v1',
      },
    }
  })

  const weatherRecord =
    profile?.stage_weather ?? profile?.weather_snapshot ?? stage.weather_snapshot ?? {}

  return {
    engine: {
      engineKey: PPM_UNIVERSAL_RACE_ENGINE_KEY,
      engineVersion: PPM_UNIVERSAL_RACE_ENGINE_VERSION,
      deterministicSeed: `universal-shadow:${race.id}:${stage.id}:${shadowMode}`,
    },
    race: {
      raceId: race.id,
      raceType: race.is_stage_race || race.race_type === 'stage_race'
        ? 'stage_race'
        : 'one_day',
      stageCount: Math.max(1, Number(race.stage_count ?? 1)),
    },
    stage: {
      raceId: race.id,
      stageId: stage.id,
      stageNumber: Math.max(1, Number(stage.stage_number)),
      stageFormat,
      terrainType,
      profileType: profile?.profile_type ?? stage.profile_type ?? null,
      finishType,
      sprintZoneKm,
      distanceKm,
      elevationGainM: Math.max(
        0,
        universalNumber(profile?.elevation_gain_m ?? stage.elevation_gain_m, 0)
      ),
      summitFinish: Boolean(stage.is_summit_finish),
      terrainPercentages: buildUniversalTerrainPercentages(
        stage,
        profile,
        terrainType
      ),
      profilePoints: buildUniversalProfilePoints(profile, distanceKm),
      timeTrialRules: null,
    },
    points: buildUniversalStagePoints(stage, profile, distanceKm),
    teams,
    riders,
    stagePlans,
    weather: {
      condition: universalNullableString(
        weatherRecord.condition ?? weatherRecord.condition_label
      ),
      temperatureC: universalOptionalNumber(
        weatherRecord.avg_temp_c ??
          weatherRecord.average_temp_c ??
          weatherRecord.temperature_c ??
          weatherRecord.temp_c
      ),
      windKmh: universalOptionalNumber(
        weatherRecord.avg_wind_kmh ?? weatherRecord.wind_kmh
      ),
      precipitationMm: universalOptionalNumber(
        weatherRecord.precipitation_mm ?? weatherRecord.rain_mm
      ),
      rainProbabilityPct: universalOptionalNumber(
        weatherRecord.rain_probability_pct ??
        weatherRecord.rain_probability_percent ??
        weatherRecord.rain_probability
      ),
      crosswindRisk: universalNullableString(weatherRecord.crosswind_risk),
      descentRisk: universalNullableString(weatherRecord.descent_risk),
      surfaceRisk: universalNullableString(weatherRecord.surface_risk),
      cancelled: Boolean(stage.weather_cancelled),
      cancellationReason: stage.weather_cancellation_reason ?? null,
      source: universalNullableString(weatherRecord.source),
      snapshot: weatherRecord as Record<string, unknown>,
    },
    preparation: buildUniversalPhase9PreparationInput(
      stage,
      profile,
      riderRows,
      phase9ProductionPayload
    ),
    incidentModel: {
      enabled: true,
    },
  }
}

function universalGroupLabel(groupCode: string): string {
  switch (groupCode) {
    case 'breakaway':
      return 'Breakaway'
    case 'main_peloton':
      return 'Main peloton'
    case 'front_group':
      return 'Front group'
    case 'main_group':
      return 'Main group'
    case 'chasing_group':
      return 'Chasing group'
    case 'dropped_group':
      return 'Dropped group'
    case 'winning_group':
      return 'Winning group'
    case 'front_chase_group':
      return 'Front chase group'
    case 'main_finish_group':
      return 'Main finish group'
    case 'late_group':
      return 'Late group'
    case 'front_favourites':
      return 'Front favourites'
    case 'reduced_peloton':
      return 'Reduced peloton'
    case 'time_limit_group':
      return 'Time-limit group'
    case 'individual_time_unit':
      return 'Individual time'
    case 'team_time_unit':
      return 'Team time'
    default:
      return humanizeCode(groupCode)
  }
}

type UniversalShadowCommentaryItem = {
  id: string
  progress: number
  kilometre: number
  raceSecond: number
  title: string
  description: string
  hoverInfo?: {
    title: string
    lines: string[]
    countryCode?: string | null
  }
}

function ReplayCommentaryDescription({
  event,
}: {
  event: UniversalShadowCommentaryItem
}) {
  const hoverInfo = event.hoverInfo
  const [tooltipPosition, setTooltipPosition] = useState<{
    left: number
    top: number
    placement: 'above' | 'below'
  } | null>(null)

  if (!hoverInfo?.title) return <>{event.description}</>

  const labelIndex = event.description.indexOf(hoverInfo.title)
  if (labelIndex < 0) return <>{event.description}</>

  const before = event.description.slice(0, labelIndex)
  const after = event.description.slice(labelIndex + hoverInfo.title.length)

  const showTooltip = (target: HTMLElement) => {
    const rect = target.getBoundingClientRect()
    const tooltipWidth = 256
    const viewportPadding = 10
    const left = Math.max(
      viewportPadding,
      Math.min(
        window.innerWidth - tooltipWidth - viewportPadding,
        rect.left
      )
    )
    const placement: 'above' | 'below' =
      rect.top >= 150 ? 'above' : 'below'

    setTooltipPosition({
      left,
      top: placement === 'above' ? rect.top - 8 : rect.bottom + 8,
      placement,
    })
  }

  const tooltip =
    tooltipPosition && typeof document !== 'undefined'
      ? createPortal(
          <div
            className="pointer-events-none fixed z-[9999] w-64 rounded-xl border border-slate-200 bg-white px-3 py-2 text-left text-[11px] font-normal leading-4 text-slate-600 shadow-2xl"
            style={{
              left: tooltipPosition.left,
              top: tooltipPosition.top,
              transform:
                tooltipPosition.placement === 'above'
                  ? 'translateY(-100%)'
                  : undefined,
            }}
          >
            <div className="flex min-w-0 items-center gap-2">
              {hoverInfo.countryCode ? (
                <CountryFlag code={hoverInfo.countryCode} />
              ) : null}
              <div className="truncate font-bold text-slate-950">
                {hoverInfo.title}
              </div>
            </div>
            <div className="mt-1">
              {hoverInfo.lines.map((line, index) => (
                <div key={`${event.id}-hover-${index}`} className="truncate">
                  {line}
                </div>
              ))}
            </div>
          </div>,
          document.body
        )
      : null

  return (
    <>
      {before}
      <span
        className="inline-flex cursor-help font-semibold text-slate-800 underline decoration-dotted underline-offset-2"
        tabIndex={0}
        onMouseEnter={(event) => showTooltip(event.currentTarget)}
        onMouseMove={(event) => showTooltip(event.currentTarget)}
        onMouseLeave={() => setTooltipPosition(null)}
        onFocus={(event) => showTooltip(event.currentTarget)}
        onBlur={() => setTooltipPosition(null)}
      >
        {hoverInfo.title}
      </span>
      {tooltip}
      {after}
    </>
  )
}

function getUniversalReplayDurationSeconds(
  result: UniversalRaceEngineResult
): number {
  const finalCheckpoint = result.replayTimeline.checkpoints.find(
    (checkpoint) =>
      checkpoint.checkpointId === result.replayTimeline.finalCheckpointId
  )
  const maximumFinishTime =
    finalCheckpoint?.riderStates.reduce(
      (maximum, row) =>
        Math.max(maximum, Number(row.officialTimeSeconds ?? 0)),
      0
    ) ?? 0

  return maximumFinishTime > 0 ? maximumFinishTime : 4 * 3600
}

function getUniversalReplayFramePair(
  frames: readonly UniversalReplayCheckpoint[],
  progress: number
): {
  previous: UniversalReplayCheckpoint | null
  next: UniversalReplayCheckpoint | null
  fraction: number
} {
  if (frames.length === 0) {
    return {
      previous: null,
      next: null,
      fraction: 0,
    }
  }

  const normalizedProgress = universalClamp(progress, 0, 1)
  let previousIndex = 0

  for (let index = 0; index < frames.length; index += 1) {
    const frame = frames[index]
    if (!frame) continue

    if (frame.raceProgress.fraction <= normalizedProgress + 0.000001) {
      previousIndex = index
    }
  }

  const previous = frames[previousIndex] ?? frames[0] ?? null
  const next = frames[Math.min(frames.length - 1, previousIndex + 1)] ?? previous

  if (!previous || !next || previous === next) {
    return {
      previous,
      next,
      fraction: 0,
    }
  }

  const previousProgress = previous.raceProgress.fraction
  const nextProgress = next.raceProgress.fraction
  const fraction =
    nextProgress > previousProgress
      ? universalClamp(
          (normalizedProgress - previousProgress) /
            (nextProgress - previousProgress),
          0,
          1
        )
      : 0

  return {
    previous,
    next,
    fraction,
  }
}


function haveSameUniversalReplayGroupLineage(
  currentGroup: UniversalReplayCheckpoint['groups'][number] | null,
  nextGroup: UniversalReplayCheckpoint['groups'][number] | null
): boolean {
  if (!currentGroup || !nextGroup) return false

  // Group identity is stable when the authoritative physical group code and
  // display code are stable. Rider membership may legitimately change at an
  // exact incident/rejoin checkpoint without creating a different peloton or
  // breakaway lineage. Requiring identical rider arrays freezes the displayed
  // gap across precisely those incident intervals.
  return (
    currentGroup.groupCode === nextGroup.groupCode &&
    currentGroup.displayCode === nextGroup.displayCode
  )
}

function interpolateStableUniversalReplayGapSeconds(
  currentGapSeconds: number,
  nextGapSeconds: number,
  fraction: number
): number {
  return Math.max(
    0,
    currentGapSeconds +
      (nextGapSeconds - currentGapSeconds) * universalClamp(fraction, 0, 1)
  )
}

function getUniversalReplayGroupBadge(displayCode: string): string {
  return displayCode || 'P'
}

function getUniversalReplayGroupBadgeClass(
  displayCode: string,
  colorKey: string
): string {
  if (displayCode === 'DNF') return 'bg-rose-700'

  if (colorKey === 'peloton_blue' || displayCode === 'P') {
    return 'bg-blue-600'
  }

  if (colorKey.includes('breakaway') || displayCode.startsWith('B')) {
    return 'bg-emerald-500'
  }

  if (colorKey.includes('front') || displayCode.startsWith('F')) {
    return 'bg-yellow-500'
  }

  if (
    colorKey.includes('chasing') ||
    colorKey.includes('dropped') ||
    colorKey.includes('time_limit') ||
    displayCode.startsWith('C')
  ) {
    return 'bg-orange-600'
  }

  return 'bg-red-500'
}

function buildUniversalReplayPointResults(
  stagePoints: RaceStagePoint[],
  input: UniversalRaceEngineInput,
  checkpoint: UniversalReplayCheckpoint | null,
  result: UniversalRaceEngineResult
): RacePointResultRow[] {
  if (!checkpoint) return []

  const riderById = new Map(
    input.riders.map((rider) => [rider.riderId, rider] as const)
  )
  const teamById = new Map(
    input.teams.map((team) => [team.teamId, team] as const)
  )
  const stagePointById = new Map(
    stagePoints.map((point) => [point.id, point] as const)
  )
  const rows: RacePointResultRow[] = []

  checkpoint.intermediateResults.forEach((event) => {
    const stagePoint = stagePointById.get(event.pointId)

    event.rankings.forEach((ranking) => {
      const rider = riderById.get(ranking.riderId)
      const team = teamById.get(ranking.teamId)

      rows.push({
        point_id: event.pointId,
        point_type: event.pointType,
        point_name:
          event.pointName ??
          stagePoint?.name ??
          humanizeCode(event.pointType),
        km_from_start: event.kmFromStart,
        kom_category: stagePoint?.kom_category ?? null,
        sort_order: stagePoint?.sort_order ?? event.eventOrder,
        rank: ranking.rank,
        rider_id: ranking.riderId,
        team_id: ranking.teamId,
        rider_name_snapshot:
          rider?.snapshot.displayName ?? ranking.riderId,
        team_name_snapshot:
          team?.snapshot.teamName ?? ranking.teamId,
        points_awarded: ranking.pointsAwarded,
        bonus_seconds_awarded: ranking.bonusSecondsAwarded,
      })
    })
  })

  const phase4 = result.roadRaceResolution.phase4Finish
  const finishPoint =
    stagePoints.find(
      (point) =>
        String(point.point_type ?? '').toUpperCase() === 'FINISH'
    ) ?? null

  if (
    checkpoint.finalResultsVisible &&
    phase4 &&
    finishPoint &&
    result.finishResolution.complete
  ) {
    const phase4AwardsByRank = new Map(
      phase4.finish.rankings.map(
        (ranking) =>
          [
            ranking.rank,
            {
              pointsAwarded: ranking.pointsAwarded,
              bonusSecondsAwarded: ranking.bonusSecondsAwarded,
            },
          ] as const
      )
    )

    checkpoint.riderStates
      .filter(
        (official) =>
          official.status === 'finished' &&
          official.finishRank !== null
      )
      .forEach((official) => {
        const awards = phase4AwardsByRank.get(official.finishRank as number)
        if (
          !awards ||
          (awards.pointsAwarded <= 0 &&
            awards.bonusSecondsAwarded <= 0)
        ) {
          return
        }

        const rider = riderById.get(official.riderId)
        const team = teamById.get(official.teamId)

        rows.push({
          point_id: finishPoint.id,
          point_type: 'FINISH',
          point_name: finishPoint.name ?? 'Finish',
          km_from_start: finishPoint.km_from_start,
          kom_category: null,
          sort_order: finishPoint.sort_order,
          rank: official.finishRank,
          rider_id: official.riderId,
          team_id: official.teamId,
          rider_name_snapshot:
            rider?.snapshot.displayName ?? official.riderId,
          team_name_snapshot:
            team?.snapshot.teamName ?? official.teamId,
          points_awarded: awards.pointsAwarded,
          bonus_seconds_awarded: awards.bonusSecondsAwarded,
        })
      })
  }

  return rows.sort(
    (left, right) =>
      Number(left.sort_order ?? 999) -
        Number(right.sort_order ?? 999) ||
      Number(left.km_from_start ?? 0) -
        Number(right.km_from_start ?? 0) ||
      Number(left.rank ?? 999) -
        Number(right.rank ?? 999)
  )
}


function buildUniversalShadowStageResults(
  input: UniversalRaceEngineInput,
  result: UniversalRaceEngineResult,
  pointResults: readonly RacePointResultRow[]
): RaceStageResultRow[] {
  if (!result.finishResolution.complete) {
    throw new Error(
      'The universal finish resolution is incomplete and cannot be displayed.'
    )
  }

  const officialResults = result.finishResolution.classification
  if (officialResults.length === 0) return []

  const riderById = new Map(
    input.riders.map((rider) => [rider.riderId, rider] as const)
  )
  const teamById = new Map(
    input.teams.map((team) => [team.teamId, team] as const)
  )
  const phase4FinishByRank = new Map(
    result.roadRaceResolution.phase4Finish?.finish.rankings.map(
      (ranking) => [ranking.rank, ranking] as const
    ) ?? []
  )
  const pointTotalsByRiderId = new Map<
    string,
    {
      finishPoints: number
      sprintPoints: number
      mountainPoints: number
      bonusSeconds: number
    }
  >()

  pointResults.forEach((row) => {
    if (!row.rider_id) return

    const totals = pointTotalsByRiderId.get(row.rider_id) ?? {
      finishPoints: 0,
      sprintPoints: 0,
      mountainPoints: 0,
      bonusSeconds: 0,
    }
    const pointType = String(row.point_type ?? '').toUpperCase()
    const awardedPoints = Number(row.points_awarded ?? 0)

    if (pointType === 'FINISH') totals.finishPoints += awardedPoints
    else if (pointType === 'KOM') totals.mountainPoints += awardedPoints
    else totals.sprintPoints += awardedPoints

    totals.bonusSeconds += Number(row.bonus_seconds_awarded ?? 0)
    pointTotalsByRiderId.set(row.rider_id, totals)
  })

  return officialResults.map((official) => {
    const rider = riderById.get(official.riderId)
    const team = teamById.get(official.teamId)
    const phase4Finish =
      official.rank === null
        ? null
        : phase4FinishByRank.get(official.rank) ?? null
    const totals = pointTotalsByRiderId.get(official.riderId) ?? {
      finishPoints: phase4Finish?.pointsAwarded ?? 0,
      sprintPoints: 0,
      mountainPoints: 0,
      bonusSeconds: phase4Finish?.bonusSecondsAwarded ?? 0,
    }

    return {
      rank: official.rank,
      rider_id: official.riderId,
      team_id: official.teamId,
      rider_name_snapshot:
        rider?.snapshot.displayName ?? official.riderId,
      team_name_snapshot:
        team?.snapshot.teamName ?? official.teamId,
      elapsed_seconds: official.officialTimeSeconds,
      gap_seconds: official.gapSeconds,
      bonus_seconds:
        official.status === 'finished' ? totals.bonusSeconds : 0,
      penalty_seconds: 0,
      finish_points:
        official.status === 'finished' ? totals.finishPoints : 0,
      sprint_points: totals.sprintPoints,
      mountain_points: totals.mountainPoints,
      status: official.status,
      full_name: rider?.snapshot.displayName ?? official.riderId,
      rider_country_code: rider?.snapshot.countryCode ?? null,
    }
  })
}

function buildUniversalShadowClassifications(
  input: UniversalRaceEngineInput,
  stageRows: readonly RaceStageResultRow[],
  participantTeams: readonly RaceParticipantTeam[]
): RaceClassificationRow[] {
  const participantRiderById = new Map(
    participantTeams.flatMap((team) =>
      team.riders.map((rider) => [rider.rider_id, rider] as const)
    )
  )
  const teamById = new Map(
    input.teams.map((team) => [team.teamId, team] as const)
  )
  const adjustedTime = (row: RaceStageResultRow) =>
    Math.max(
      0,
      Number(row.elapsed_seconds ?? 0) -
        Number(row.bonus_seconds ?? 0) +
        Number(row.penalty_seconds ?? 0)
    )
  const baseRiderRow = (
    row: RaceStageResultRow,
    classificationType: ClassificationView,
    rank: number,
    totalTimeSeconds: number | null,
    gapSeconds: number | null,
    points: number | null
  ): RaceClassificationRow => ({
    classification_type: classificationType,
    entity_type: 'rider',
    rank,
    previous_rank: null,
    rider_id: row.rider_id,
    team_id: row.team_id,
    display_name_snapshot:
      row.full_name ?? row.rider_name_snapshot ?? row.rider_id,
    team_name_snapshot: row.team_name_snapshot,
    total_time_seconds: totalTimeSeconds,
    gap_seconds: gapSeconds,
    points,
  })

  const classifications: RaceClassificationRow[] = []
  const classifiedStageRows = stageRows.filter(
    (row) =>
      row.status === 'finished' &&
      row.rank !== null &&
      row.elapsed_seconds !== null
  )
  const generalRows = [...classifiedStageRows].sort(
    (left, right) =>
      adjustedTime(left) - adjustedTime(right) ||
      Number(left.rank ?? Number.MAX_SAFE_INTEGER) -
        Number(right.rank ?? Number.MAX_SAFE_INTEGER)
  )
  const generalLeaderTime = generalRows.length > 0
    ? adjustedTime(generalRows[0])
    : 0

  generalRows.forEach((row, index) => {
    const time = adjustedTime(row)
    classifications.push(
      baseRiderRow(
        row,
        'general',
        index + 1,
        time,
        time - generalLeaderTime,
        null
      )
    )
  })

  const buildPointClassification = (
    type: 'points' | 'mountain',
    getPoints: (row: RaceStageResultRow) => number
  ) => {
    const rows = [...classifiedStageRows]
      .map((row) => ({ row, points: getPoints(row) }))
      .filter((entry) => entry.points > 0)
      .sort(
        (left, right) =>
          right.points - left.points ||
          Number(left.row.rank ?? Number.MAX_SAFE_INTEGER) -
            Number(right.row.rank ?? Number.MAX_SAFE_INTEGER)
      )

    rows.forEach((entry, index) => {
      classifications.push(
        baseRiderRow(
          entry.row,
          type,
          index + 1,
          null,
          null,
          entry.points
        )
      )
    })
  }

  buildPointClassification(
    'points',
    (row) => Number(row.finish_points ?? 0) + Number(row.sprint_points ?? 0)
  )
  buildPointClassification(
    'mountain',
    (row) => Number(row.mountain_points ?? 0)
  )

  const youngRows = generalRows.filter((row) =>
    row.rider_id
      ? participantRiderById.get(row.rider_id)?.is_young_rider === true
      : false
  )
  const youngLeaderTime = youngRows.length > 0 ? adjustedTime(youngRows[0]) : 0
  youngRows.forEach((row, index) => {
    const time = adjustedTime(row)
    classifications.push(
      baseRiderRow(
        row,
        'young',
        index + 1,
        time,
        time - youngLeaderTime,
        null
      )
    )
  })

  const teamTimes = new Map<string, number[]>()
  classifiedStageRows.forEach((row) => {
    if (!row.team_id) return
    const values = teamTimes.get(row.team_id) ?? []
    values.push(adjustedTime(row))
    teamTimes.set(row.team_id, values)
  })
  const rankedTeams = [...teamTimes.entries()]
    .map(([teamId, times]) => ({
      teamId,
      totalTime: [...times]
        .sort((left, right) => left - right)
        .slice(0, 3)
        .reduce((sum, value) => sum + value, 0),
    }))
    .sort(
      (left, right) =>
        left.totalTime - right.totalTime ||
        left.teamId.localeCompare(right.teamId)
    )
  const teamLeaderTime = rankedTeams[0]?.totalTime ?? 0
  rankedTeams.forEach((entry, index) => {
    const team = teamById.get(entry.teamId)
    classifications.push({
      classification_type: 'team',
      entity_type: 'team',
      rank: index + 1,
      previous_rank: null,
      rider_id: null,
      team_id: entry.teamId,
      display_name_snapshot: team?.snapshot.teamName ?? entry.teamId,
      team_name_snapshot: team?.snapshot.teamName ?? entry.teamId,
      total_time_seconds: entry.totalTime,
      gap_seconds: entry.totalTime - teamLeaderTime,
      points: null,
    })
  })

  return classifications
}

// Use only the permission-filtered profile, never private replay engine skills.
type ReplayHoverMetric = { exact?: number | string | null; label?: string | null }
type ReplayHoverSkills = {
  overall?: ReplayHoverMetric
  attributes?: Record<string, ReplayHoverMetric>
}
type ReplayHoverProfile = {
  isOwnRider?: boolean
  profile?: { id?: string; imageUrl?: string | null; ageYears?: number | null; role?: string | null }
  publicView?: ReplayHoverSkills
  scoutReport?: { report?: ReplayHoverSkills | null } | null
}

const REPLAY_HOVER_SKILLS = [
  ['flat', 'skills.flat'], ['climbing', 'skills.climbing'],
  ['sprint', 'skills.sprint'], ['time_trial', 'skills.timeTrial'],
  ['endurance', 'skills.endurance'], ['recovery', 'skills.recovery'],
  ['resistance', 'skills.resistance'], ['race_iq', 'skills.raceIq'],
  ['teamwork', 'skills.teamwork'],
] as const

function replayHoverNumericValue(value: unknown): number | null {
  if (typeof value !== 'number' && (typeof value !== 'string' || !value.trim())) return null
  const numeric = Number(value)
  return Number.isFinite(numeric) && numeric >= 0 && numeric <= 100 ? numeric : null
}

function replayHoverRange(label?: string | null): [number, number] | null {
  const match = label?.trim().match(/^(\d+(?:\.\d+)?)\s*[-–—]\s*(\d+(?:\.\d+)?)$/)
  if (!match) return null
  const lower = replayHoverNumericValue(match[1])
  const upper = replayHoverNumericValue(match[2])
  return lower !== null && upper !== null && lower <= upper ? [lower, upper] : null
}

// Unscouted estimates use only 20-point bands, including for sorting:
// equal bands never disclose which hidden exact value is higher.
// Owned and scouted values retain the precision supplied by their profile/report.
function replayHoverMetricDisplay(metric: ReplayHoverMetric | null | undefined, precise: boolean): { label: string; rank: number } | null {
  const exact = replayHoverNumericValue(metric?.exact)
  const numericLabel = replayHoverNumericValue(metric?.label)
  const range = replayHoverRange(metric?.label)
  if (precise && exact !== null) return { label: String(exact), rank: exact }
  if (precise && range) return { label: range.join('–'), rank: (range[0] + range[1]) / 2 }
  const value = exact ?? numericLabel ?? (range ? (range[0] + range[1]) / 2 : null)
  if (value === null) return null
  if (precise) return { label: String(value), rank: value }
  const lower = Math.min(80, Math.floor((range?.[0] ?? value) / 20) * 20)
  const upper = Math.min(100, Math.max(lower + 20, Math.ceil((range?.[1] ?? value) / 20) * 20))
  return { label: lower + '–' + upper, rank: (lower + upper) / 2 }
}

function ReplayRiderHoverImage({ src, fallback, className }: {
  src: string; fallback: string; className: string
}) {
  const [failed, setFailed] = useState(false)
  const [fallbackFailed, setFallbackFailed] = useState(false)
  return fallbackFailed ? <span aria-hidden="true" className={className} /> : (
    <img alt="" src={failed ? fallback : src} className={className} referrerPolicy="no-referrer"
      onError={() => {
        if (failed || src === fallback) setFallbackFailed(true)
        else setFailed(true)
      }} />
  )
}

function ReplayRiderNameHover({ riderId, name, countryCode, teamName, participant, preStage }: {
  riderId: string
  name: string
  countryCode?: string | null
  teamName?: string | null
  participant?: { rider: RaceParticipantRider; team: RaceParticipantTeam }
  preStage?: ReplayPreStageStanding | null
}) {
  const { t } = useTranslation('riderProfile')
  const { t: prepText } = useTranslation('racePreparation')
  const { t: raceText } = useTranslation('raceDetail')
  const anchorRef = useRef<HTMLSpanElement>(null)
  const popoverRef = useRef<HTMLDivElement>(null)
  const tooltipId = useId()
  const [open, setOpen] = useState(false)
  const [details, setDetails] = useState<ReplayHoverProfile | null>(null)
  const [profileReady, setProfileReady] = useState(false)
  const [position, setPosition] = useState({ left: 0, top: 0, ready: false })

  // Fetch only on deliberate hover/focus. Cancel stale responses on exit.
  useEffect(() => {
    setDetails(null)
    setProfileReady(false)
    if (!open || !riderId) return
    let cancelled = false
    const timer = window.setTimeout(async () => {
      try {
        const { data, error } = await supabase.rpc('get_external_rider_profile', { p_rider_id: riderId })
        if (!cancelled && !error && data?.profile?.id === riderId) {
          setDetails(data as ReplayHoverProfile)
        }
      } catch {
        // Fail closed: never show skills if the secure profile is unavailable.
      } finally {
        if (!cancelled) setProfileReady(true)
      }
    }, 140)
    return () => { cancelled = true; window.clearTimeout(timer) }
  }, [open, riderId])

  useLayoutEffect(() => {
    if (!open || !profileReady) return
    const updatePosition = () => {
      const anchor = anchorRef.current
      const popover = popoverRef.current
      if (!anchor || !popover) return
      const rect = anchor.getBoundingClientRect()
      const box = popover.getBoundingClientRect()
      const padding = 12
      const gap = 8
      const roomAbove = rect.top - padding - gap
      const roomBelow = window.innerHeight - rect.bottom - padding - gap
      const above = roomAbove >= box.height || roomAbove > roomBelow
      const left = Math.max(padding, Math.min(rect.left, window.innerWidth - box.width - padding))
      const top = Math.max(padding, Math.min(above ? rect.top - box.height - gap : rect.bottom + gap, window.innerHeight - box.height - padding))
      setPosition(current => current.ready && current.left === left && current.top === top
        ? current : { left, top, ready: true })
    }
    // During playback the standings reorder without a scroll event. Track
    // the anchor only while its card is open, without re-rendering unchanged positions.
    let frame = 0
    const trackAnchor = () => {
      updatePosition()
      frame = window.requestAnimationFrame(trackAnchor)
    }
    trackAnchor()
    return () => window.cancelAnimationFrame(frame)
  }, [open, profileReady, details])

  // All riders share the same layout. A completed scouting report is the
  // only source of more precise opponent skills; never fall back to exact
  // public attributes when a scouting report is incomplete.
  const currentDetails = details?.profile?.id === riderId ? details : null
  const own = currentDetails?.isOwnRider === true
  const report = currentDetails?.scoutReport?.report
  const precise = own || Boolean(report)
  const allowedSkills = own ? currentDetails?.publicView : report ?? currentDetails?.publicView
  const skills = REPLAY_HOVER_SKILLS.flatMap(([key, label]) => {
    const value = replayHoverMetricDisplay(allowedSkills?.attributes?.[key], precise)
    return value === null ? [] : [{ key, label, value: value.label, rank: value.rank }]
  }).sort((a, b) => b.rank - a.rank).slice(0, 4)
  // Use exactly the pre-stage classification visible in replay standings.
  // Never substitute final results from the stage currently being replayed.
  const raceScores = [
    { label: 'GC #', value: preStage?.generalRank ?? '—' },
    { label: raceText('results.time'), value: preStage ? formatClassificationGap(preStage.generalGapSeconds) : '—' },
    { label: raceText('results.sprintPoints'), value: preStage?.sprintPoints ?? '—' },
    { label: 'KOM', value: preStage?.mountainPoints ?? '—' },
  ]
  const photoFallback = getRiderImageUrl(null)
  const photo = getRiderImageUrl(currentDetails?.profile?.imageUrl)
  const jersey = raceJerseyAssetUrl(
    normalizeTeamLogoUrl(participant?.team.jersey_url_snapshot),
    participant?.team.logo_url_snapshot
  ) || DEFAULT_TEAM_JERSEY_URL
  const age = currentDetails?.profile?.ageYears ?? participant?.rider.age_snapshot
  const role = currentDetails?.profile?.role ?? participant?.rider.role_snapshot
  const show = () => {
    if (!open) {
      setProfileReady(false)
      setPosition(current => ({ ...current, ready: false }))
      setOpen(true)
    }
  }
  const hide = () => { setOpen(false); setProfileReady(false); setDetails(null) }

  return (
    <>
      <span ref={anchorRef} tabIndex={0} aria-describedby={open && profileReady && position.ready ? tooltipId : undefined}
        className="min-w-0 max-w-full cursor-help truncate font-semibold text-slate-950 focus-visible:outline focus-visible:outline-2 focus-visible:outline-blue-500"
        onMouseEnter={show} onMouseLeave={hide} onFocus={show} onBlur={hide}
        onKeyDown={event => { if (event.key === 'Escape') hide() }}>
        {name}
      </span>
      {open && profileReady && typeof document !== 'undefined' ? createPortal(
        <div id={tooltipId} role="tooltip" ref={popoverRef}
          className="pointer-events-none fixed z-[10000] w-[310px] max-w-[calc(100vw-24px)] rounded-xl border border-slate-200 bg-white p-3 text-left text-xs shadow-2xl"
          style={{ left: position.left, top: position.top, visibility: position.ready ? 'visible' : 'hidden' }}>
          <div className="flex items-center gap-2.5">
            <ReplayRiderHoverImage key={photo} src={photo} fallback={photoFallback} className="h-16 w-14 shrink-0 rounded-md border border-slate-200 bg-white object-contain" />
            <div className="min-w-0 flex-1">
              <div className="break-words text-sm font-bold text-slate-900">{name}</div>
              <div className="mt-1 flex flex-wrap items-center gap-1.5 text-slate-600">
                <SmallCountryFlag code={countryCode} />
                {age != null ? <span>{t('common.age')} {age}</span> : null}
              </div>
              {role ? <div className="mt-1 font-medium text-slate-700">{formatRiderRole(role)}</div> : null}
              {teamName ? <div className="mt-1 break-words text-slate-500"><CurrentClubName fallbackName={teamName}>{teamName}</CurrentClubName></div> : null}
            </div>
            <ReplayRiderHoverImage key={jersey} src={jersey} fallback={DEFAULT_TEAM_JERSEY_URL} className="h-16 w-16 shrink-0 rounded-md border border-slate-200 bg-white object-contain" />
          </div>
          <div className="mt-3 rounded-xl border border-yellow-200 bg-yellow-50 p-2.5">
            <div className="mb-2 text-[10px] font-semibold uppercase tracking-wide text-amber-800">{prepText('screen.currentClassifications')}</div>
            <div className="grid grid-cols-2 gap-1.5">
              {raceScores.map(score => (
                <div key={score.label} className="flex items-center justify-between gap-1 rounded-lg border border-yellow-200 bg-yellow-100 px-2 py-1">
                  <span className="font-medium text-amber-800">{score.label}</span>
                  <span className="shrink-0 font-semibold tabular-nums text-slate-900">{score.value}</span>
                </div>
              ))}
            </div>
          </div>
          {skills.length > 0 ? (
            <div className="mt-3 border-t border-slate-100 pt-2">
              <div className="mb-1.5 text-[10px] font-semibold uppercase tracking-wide text-slate-500">{prepText('hover.keySkills')}</div>
              <div className="grid grid-cols-2 gap-1.5">
                {skills.map(skill => (
                  <div key={skill.key} className="flex items-center justify-between gap-1 rounded bg-slate-50 px-2 py-1">
                    <span className="text-slate-600">{t(skill.label)}</span>
                    <span className="shrink-0 font-semibold tabular-nums text-slate-900">{skill.value}</span>
                  </div>
                ))}
              </div>
            </div>
          ) : null}
        </div>, document.body
      ) : null}
    </>
  )
}

function UniversalRaceReplayPage({
  race,
  stage,
  participantTeams,
  onClose,
  onShadowPreview,
}: {
  race: Race
  stage: RaceStage
  participantTeams: RaceParticipantTeam[]
  onClose: () => void
  onShadowPreview?: (preview: RaceStageResultsOverride) => void
}) {
  const { t } = useTranslation('raceDetail')
  const [profile, setProfile] = useState<StageProfileDetailPayload | null>(null)
  const [inputSource, setInputSource] = useState<UniversalReplayInputSource>(
    'production_authoritative_pending'
  )
  const [authoritativePayload, setAuthoritativePayload] =
    useState<UniversalAuthoritativeReplayPayload | null>(null)
  const loadPagedReplay = useMemo(() => createRaceReplayLoader(raceDetailReadRpc), [stage.id])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [replayProgress, setReplayProgress] = useState(0)
  const [playing, setPlaying] = useState(false)
  const [playbackSpeed, setPlaybackSpeed] = useState<1 | 2 | 4 | 8>(1)
  const [liveReplayState, setLiveReplayState] =
    useState<RaceStageLiveState | null>(null)
  const liveReplayWasActiveRef = useRef(false)
  const liveReplayServerStateInitializedRef = useRef(false)
  const visibleResultsPayloadSyncedRef = useRef(false)
  const liveReplayActive = liveReplayState?.is_live === true
  const replayResultsVisible =
    liveReplayState?.results_visible === true ||
    authoritativePayload?.lifecycle?.results_visible === true
  const replayPublicationPending =
    liveReplayState?.publication_pending === true
  const replayPublicationError =
    !replayResultsVisible &&
    typeof liveReplayState?.publication_error === 'string' &&
    liveReplayState.publication_error.trim().length > 0
      ? liveReplayState.publication_error.trim()
      : null
  const replayFinalizing =
    replayPublicationPending && !replayPublicationError
  const replayPublicationRetrying =
    replayPublicationPending && Boolean(replayPublicationError)
  const replaySpeedLocked = liveReplayState
    ? liveReplayState.speed_locked === true
    : authoritativePayload?.lifecycle?.speed_locked === true
  const replayControlsLocked =
    replaySpeedLocked ||
    replayPublicationPending ||
    (Boolean(replayPublicationError) && !replayResultsVisible)
  const officialLifecycleResultsVisible =
    authoritativePayload?.lifecycle?.results_visible === true
  const [preStageStandingByRiderId, setPreStageStandingByRiderId] = useState<
    Record<string, ReplayPreStageStanding>
  >({})
  const [preStageStandingByTeamId, setPreStageStandingByTeamId] = useState<
    Record<string, ReplayPreStageStanding>
  >({})
  const [replayRiderIdentityById, setReplayRiderIdentityById] = useState<
    Map<string, RiderNameLookupRow>
  >(new Map())

  useEffect(() => {
    let cancelled = false

    async function loadUniversalReplayData(): Promise<void> {
      setLoading(true)
      setLoadError(null)
      setAuthoritativePayload(null)
      setInputSource('production_authoritative_pending')

      const [profileResponse, authoritativeResponse] = await Promise.all([
        raceDetailReadRpc('get_race_stage_profile_detail_v1', {
          p_stage_id: stage.id,
        }),
        loadPagedReplay(stage.id, () => cancelled),
      ])

      if (cancelled) return

      if (profileResponse.error) {
        setProfile(null)
      } else {
        try {
          setProfile(normalizeStageProfileDetailPayload(profileResponse.data))
        } catch {
          setProfile(null)
        }
      }

      if (authoritativeResponse.error) {
        setAuthoritativePayload(null)
        setLoadError(
          'Replay could not be loaded. Please try again shortly.'
        )
        setLoading(false)
        return
      }

      const authoritativeValue = Array.isArray(authoritativeResponse.data)
        ? authoritativeResponse.data[0]
        : authoritativeResponse.data
      const nextAuthoritativePayload =
        authoritativeValue &&
        typeof authoritativeValue === 'object' &&
        !Array.isArray(authoritativeValue)
          ? (authoritativeValue as UniversalAuthoritativeReplayPayload)
          : null

      setAuthoritativePayload(nextAuthoritativePayload)

      const authoritativeInput = nextAuthoritativePayload?.input_snapshot
      const authoritativeResult =
        nextAuthoritativePayload?.output_snapshot?.universalResult
      const hasAuthoritativeReplay =
        nextAuthoritativePayload?.status === 'available' &&
        nextAuthoritativePayload?.output_snapshot?.contractVersion ===
          'universal_race_stage_output_v1' &&
        authoritativeInput?.race?.raceId === race.id &&
        authoritativeInput?.stage?.stageId === stage.id &&
        authoritativeResult?.raceId === race.id &&
        authoritativeResult?.stageId === stage.id

      if (hasAuthoritativeReplay) {
        if (nextAuthoritativePayload?.lifecycle?.results_visible === true) visibleResultsPayloadSyncedRef.current = true
        setInputSource('production_authoritative_run')
      } else {
        setInputSource('production_authoritative_pending')
        const status = String(nextAuthoritativePayload?.status ?? 'not_available')
        if (status === 'not_open') {
          setLoadError(null)
        } else if (status === 'not_available') {
          setLoadError(
            nextAuthoritativePayload?.reason === 'replay_archived'
              ? 'Replay archived: detailed playback is no longer stored. Official race results remain available.'
              : 'Replay is not available yet.'
          )
        } else {
          setLoadError(
            'Replay is unavailable for this stage.'
          )
        }
      }

      setLoading(false)
    }

    void loadUniversalReplayData()

    return () => {
      cancelled = true
    }
  }, [race.id, stage.id])

  useEffect(() => {
    liveReplayWasActiveRef.current = false
    liveReplayServerStateInitializedRef.current = false
    visibleResultsPayloadSyncedRef.current = false
    setLiveReplayState(null)
    // Every newly opened stage replay starts as a fresh local playback.
    // A genuinely live replay will immediately resync from the authoritative
    // server state below and remain locked to 1x.
    setReplayProgress(0)
    setPlaying(false)
    setPlaybackSpeed(1)
  }, [stage.id])

  useEffect(() => {
    let cancelled = false

    let requestInFlight = false
    let nextAttemptAt = 0
    let failures = 0
    async function refreshPersistedLiveReplayState(): Promise<void> {
      if (cancelled || requestInFlight || Date.now() < nextAttemptAt) return
      requestInFlight = true
      try {
      const { data, error } = await raceDetailReadRpc(
        'get_race_stage_live_state_v1',
        { p_stage_id: stage.id }
      )

      if (cancelled) return
      if (error) {
        nextAttemptAt = Date.now() + Math.min(30000, 2000 * 2 ** Math.min(failures++, 4))
        return
      }

      const rawValue = Array.isArray(data) ? data[0] : data
      const nextLiveState =
        rawValue && typeof rawValue === 'object' && !Array.isArray(rawValue)
          ? (rawValue as RaceStageLiveState)
          : null

      setLiveReplayState(nextLiveState)

      const serverProgress = Math.max(
        0,
        Math.min(1, Number(nextLiveState?.progress ?? 0))
      )
      const shouldFollowAuthoritativeReplayProgress =
        nextLiveState?.is_live === true ||
        nextLiveState?.publication_pending === true ||
        (
          !liveReplayServerStateInitializedRef.current &&
          nextLiveState?.results_visible !== true
        )

      if (shouldFollowAuthoritativeReplayProgress) {
        setReplayProgress((current) => Math.max(current, serverProgress))
      }
      liveReplayServerStateInitializedRef.current = true

      if (nextLiveState?.is_live === true) {
        failures = 0
        nextAttemptAt = 0
        liveReplayWasActiveRef.current = true
        visibleResultsPayloadSyncedRef.current = false
        setPlaybackSpeed(1)
        setPlaying(true)
        return
      }

      if (
        nextLiveState?.results_visible === true &&
        !visibleResultsPayloadSyncedRef.current
      ) {
        if (liveReplayWasActiveRef.current) {
          setPlaying(false)
          setReplayProgress(1)
        }

        const payloadResponse = await loadPagedReplay(stage.id, () => cancelled)

        if (cancelled) return
        if (payloadResponse.error) {
          nextAttemptAt = Date.now() + Math.min(30000, 2000 * 2 ** Math.min(failures++, 4))
          return
        }

        const payloadValue = Array.isArray(payloadResponse.data)
          ? payloadResponse.data[0]
          : payloadResponse.data
        const nextPayload =
          payloadValue &&
          typeof payloadValue === 'object' &&
          !Array.isArray(payloadValue)
            ? (payloadValue as UniversalAuthoritativeReplayPayload)
            : null

        const result = nextPayload?.output_snapshot?.universalResult
        const input = nextPayload?.input_snapshot
        if (nextPayload?.status === 'available' &&
            nextPayload.output_snapshot?.contractVersion === 'universal_race_stage_output_v1' &&
            input?.race?.raceId === race.id && input?.stage?.stageId === stage.id &&
            result?.raceId === race.id && result?.stageId === stage.id) {
          setAuthoritativePayload(nextPayload)
          visibleResultsPayloadSyncedRef.current = true
          setInputSource('production_authoritative_run')
          setLoadError(null)
        } else if (nextPayload?.reason === 'replay_archived') {
          visibleResultsPayloadSyncedRef.current = true
        } else {
          nextAttemptAt = Date.now() + Math.min(30000, 2000 * 2 ** Math.min(failures++, 4))
          return
        }
      }
      failures = 0
      nextAttemptAt = 0
      } catch {
        nextAttemptAt = Date.now() + Math.min(30000, 2000 * 2 ** Math.min(failures++, 4))
      } finally {
        requestInFlight = false
      }
    }

    void refreshPersistedLiveReplayState()
    const intervalId = window.setInterval(
      refreshPersistedLiveReplayState,
      2000
    )

    return () => {
      cancelled = true
      window.clearInterval(intervalId)
    }
  }, [stage.id])

  const shadowBuild = useMemo<UniversalShadowBuild>(() => {
    if (inputSource === 'production_authoritative_run') {
      const input = authoritativePayload?.input_snapshot ?? null
      const result =
        authoritativePayload?.output_snapshot?.universalResult ?? null
      if (!input || !result) {
        return {
          input: null,
          result: null,
          error: 'Replay data is incomplete.',
          warnings: [],
          source: inputSource,
        }
      }
      if (
        input.race.raceId !== race.id ||
        input.stage.stageId !== stage.id ||
        result.raceId !== race.id ||
        result.stageId !== stage.id
      ) {
        return {
          input: null,
          result: null,
          error: 'Replay data does not match this stage.',
          warnings: [],
          source: inputSource,
        }
      }
      const replayCanProgress =
        result.replaySynchronization.synchronized ||
        result.replayProgressGuarantee?.canProgress === true
      if (!replayCanProgress) {
        return {
          input: null,
          result: null,
          error: 'Replay data could not be synchronized.',
          warnings: [],
          source: inputSource,
        }
      }
      return {
        input,
        result,
        error: null,
        warnings:
          result.replayProgressGuarantee?.mode === 'degraded'
            ? ['Replay is available with simplified playback for this stage.']
            : [],
        source: inputSource,
      }
    }

    if (loading) {
      return {
        input: null,
        result: null,
        error: null,
        warnings: [],
        source: inputSource,
      }
    }

    return {
      input: null,
      result: null,
      error: loadError,
      warnings:
        authoritativePayload?.status === 'not_open'
          ? [
              'Replay will be available at the scheduled stage time.',
            ]
          : [],
      source: inputSource,
    }
  }, [authoritativePayload, inputSource, loadError, loading, race.id, stage.id])

  const replayFrames = useMemo(
    () => shadowBuild.result?.replayTimeline.checkpoints ?? [],
    [shadowBuild.result]
  )

  const terrainReplayTimingModel = useMemo(() => {
    const distanceKm = Math.max(1, Number(stage.distance_km ?? 1))
    const profilePoints = profile?.profile_points?.length
      ? profile.profile_points
      : [
          { km: 0, elevation: 0 },
          { km: distanceKm, elevation: 0 },
        ]

    return buildTerrainReplayTimingModel(profilePoints, distanceKm)
  }, [profile, stage.distance_km])

  const distanceReplayProgress = useMemo(
    () =>
      getTerrainAwareDistanceProgressFraction(
        replayProgress,
        terrainReplayTimingModel
      ),
    [replayProgress, terrainReplayTimingModel]
  )

  useEffect(() => {
    if (
      liveReplayWasActiveRef.current ||
      liveReplayState?.has_simulation === true
    ) {
      return
    }
    setReplayProgress(0)
    setPlaying(false)
  }, [shadowBuild.result, liveReplayState?.has_simulation])

  useEffect(() => {
    if (!replaySpeedLocked) return
    setPlaybackSpeed(1)
  }, [replaySpeedLocked])

  useEffect(() => {
    if (!playing || replayFrames.length < 2) return

    const intervalMilliseconds = 100
    const replayDurationAtOneTimesMilliseconds = 15 * 60 * 1000

    const intervalId = window.setInterval(() => {
      setReplayProgress((current) => {
        const next = Math.min(
          1,
          current +
            (intervalMilliseconds /
              replayDurationAtOneTimesMilliseconds) *
              (replaySpeedLocked ? 1 : playbackSpeed)
        )

        if (next >= 1) {
          window.clearInterval(intervalId)
          setPlaying(false)
        }

        return next
      })
    }, intervalMilliseconds)

    return () => window.clearInterval(intervalId)
  }, [
    playing,
    playbackSpeed,
    replayFrames.length,
    replaySpeedLocked,
  ])

  const input = shadowBuild.input
  const result = shadowBuild.result

  useEffect(() => {
    let cancelled = false

    const riderIds = Array.from(
      new Set(
        (input?.riders ?? [])
          .map((rider) => rider.riderId?.trim())
          .filter((riderId): riderId is string => Boolean(riderId))
      )
    )

    if (riderIds.length === 0) {
      setReplayRiderIdentityById(new Map())
      return () => {
        cancelled = true
      }
    }

    async function loadReplayRiderIdentities(): Promise<void> {
      const { data, error } = await supabase
        .from('riders')
        .select('id, first_name, last_name, display_name, country_code')
        .in('id', riderIds)

      if (cancelled) return

      if (error) {
        console.warn(
          'Could not load current rider identities for race replay:',
          error.message
        )
        setReplayRiderIdentityById(new Map())
        return
      }

      const nextIdentityById = new Map<string, RiderNameLookupRow>()

      for (const row of (data ?? []) as RiderNameLookupRow[]) {
        if (row.id) nextIdentityById.set(row.id, row)
      }

      setReplayRiderIdentityById(nextIdentityById)
    }

    void loadReplayRiderIdentities()

    return () => {
      cancelled = true
    }
  }, [input])
  const durationSeconds = result
    ? getUniversalReplayDurationSeconds(result)
    : 0
  const currentRaceSecond = durationSeconds * replayProgress
  const currentKm =
    (input?.stage.distanceKm ?? Number(stage.distance_km ?? 0)) *
    distanceReplayProgress
  const framePair = useMemo(
    () =>
      getUniversalReplayFramePair(
        replayFrames,
        distanceReplayProgress
      ),
    [distanceReplayProgress, replayFrames]
  )
  const currentFrame =
    framePair.previous ??
    replayFrames[0] ??
    null
  const nextFrame =
    framePair.next ??
    currentFrame
  const resultsVisible =
    officialLifecycleResultsVisible &&
    currentFrame?.finalResultsVisible === true
  const winnerOfficialTimeSeconds =
    result?.finishResolution.classification.find(
      (row) => row.status === 'finished' && row.rank === 1
    )?.officialTimeSeconds ?? null

  const teamInputById = useMemo(
    () =>
      new Map(
        input?.teams.map((team) => [team.teamId, team] as const) ?? []
      ),
    [input]
  )
  // Naming rights are the season's public club identity; the engine's
  // original-name snapshots remain unchanged for deterministic replay data.
  const replayClubIds = useMemo(
    () => input?.teams.map((team) => team.teamId) ?? [],
    [input]
  )
  const { identityByClubId: replayClubIdentities } =
    useClubDisplayIdentities(replayClubIds)
  const participantRiderLookup = useMemo(
    () => getUniversalParticipantRiderLookup(participantTeams),
    [participantTeams]
  )
  const readinessByRiderId = useMemo(
    () =>
      new Map(
        result?.riderReadiness.map(
          (row) => [row.riderId, row] as const
        ) ?? []
      ),
    [result]
  )

  const stageFormat = input?.stage.stageFormat ?? 'road_race'
  const isIndividualTimeTrialReplay =
    stageFormat === 'individual_time_trial' || stageFormat === 'prologue'
  const isTeamTimeTrialReplay =
    stageFormat === 'team_time_trial' || stageFormat === 'pair_time_trial'
  const isTimeTrialReplay =
    isIndividualTimeTrialReplay || isTeamTimeTrialReplay

  useEffect(() => {
    let cancelled = false

    async function loadPreStageStandings(): Promise<void> {
      setPreStageStandingByRiderId({})
      setPreStageStandingByTeamId({})

      const currentStageNumber = Number(stage.stage_number ?? 1)

      if (
        !Number.isFinite(currentStageNumber) ||
        currentStageNumber <= 1
      ) {
        return
      }

      const { data: previousStages, error: previousStagesError } = await supabase
        .from('race_stages')
        .select('id, stage_number')
        .eq('race_id', race.id)
        .lt('stage_number', currentStageNumber)
        .order('stage_number', { ascending: false })

      if (cancelled) return

      if (previousStagesError) {
        console.warn(
          'Could not load previous race stages for replay standings:',
          previousStagesError.message
        )
        return
      }

      const previousStageRows = (previousStages ?? [])
        .map((row) => ({
          id: String(row.id ?? ''),
          stageNumber: Number(row.stage_number ?? 0),
        }))
        .filter(
          (row) =>
            row.id.length > 0 &&
            Number.isFinite(row.stageNumber) &&
            row.stageNumber < currentStageNumber
        )
        .sort((left, right) => right.stageNumber - left.stageNumber)

      const previousStageIds = previousStageRows.map((row) => row.id)

      if (previousStageIds.length === 0) return

      const { data: standings, error: standingsError } = await supabase
        .from('race_classification_standings')
        .select(
          'after_stage_id, classification_type, entity_type, rider_id, team_id, rank, total_time_seconds, gap_seconds, points'
        )
        .eq('race_id', race.id)
        .in('entity_type', ['rider', 'team'])
        .in('after_stage_id', previousStageIds)
        .in('classification_type', ['general', 'points', 'mountain'])

      if (cancelled) return

      if (standingsError) {
        console.warn(
          'Could not load pre-stage replay standings:',
          standingsError.message
        )
        return
      }

      const standingRows = (standings ?? []) as Array<{
        after_stage_id?: string | null
        classification_type?: string | null
        entity_type?: string | null
        rider_id?: string | null
        team_id?: string | null
        rank?: number | null
        total_time_seconds?: number | null
        gap_seconds?: number | null
        points?: number | null
      }>

      const latestClassificationStageId =
        previousStageRows.find((previousStage) =>
          standingRows.some(
            (row) =>
              row.after_stage_id === previousStage.id &&
              row.classification_type === 'general' &&
              Boolean(row.rider_id || row.team_id)
          )
        )?.id ?? null

      if (!latestClassificationStageId) return

      const nextByRiderId: Record<string, ReplayPreStageStanding> = {}
      const nextByTeamId: Record<string, ReplayPreStageStanding> = {}

      for (const row of standingRows) {
        if (row.after_stage_id !== latestClassificationStageId) {
          continue
        }

        const isTeamRow = row.entity_type === 'team'
        const entityId = isTeamRow ? row.team_id : row.rider_id
        if (!entityId) continue

        const target = isTeamRow ? nextByTeamId : nextByRiderId
        const current: ReplayPreStageStanding =
          target[entityId] ?? {
            generalRank: null,
            generalGapSeconds: null,
            generalTotalTimeSeconds: null,
            mountainPoints: 0,
            sprintPoints: 0,
          }

        if (row.classification_type === 'general') {
          current.generalRank =
            row.rank === null || row.rank === undefined
              ? null
              : Number(row.rank)
          current.generalGapSeconds =
            row.gap_seconds === null || row.gap_seconds === undefined
              ? null
              : Number(row.gap_seconds)
          current.generalTotalTimeSeconds =
            row.total_time_seconds === null || row.total_time_seconds === undefined
              ? null
              : Number(row.total_time_seconds)
        } else if (!isTeamRow && row.classification_type === 'mountain') {
          current.mountainPoints = Math.max(0, Number(row.points ?? 0))
        } else if (!isTeamRow && row.classification_type === 'points') {
          current.sprintPoints = Math.max(0, Number(row.points ?? 0))
        }

        target[entityId] = current
      }

      if (!cancelled) {
        setPreStageStandingByRiderId(nextByRiderId)
        setPreStageStandingByTeamId(nextByTeamId)
      }
    }

    void loadPreStageStandings()

    return () => {
      cancelled = true
    }
  }, [
    race.id,
    stage.id,
    stage.stage_number,
  ])

  const currentReplayDisplaySecond = isTimeTrialReplay
    ? replayProgress * 15 * 60
    : currentRaceSecond

  const timeTrialReplayPresentation = useMemo(() => {
    if (!input || !result || !isTimeTrialReplay) {
      return {
        units: [] as Array<{
          id: string
          label: string
          secondaryLabel: string
          riderIds: string[]
          startOrder: number
          startOffsetSeconds: number
          rideWindowSeconds: number
          state: 'waiting' | 'on_course' | 'finished'
          courseProgressFraction: number
          elapsedFraction: number
          countdownSeconds: number
          highlight: boolean
        }>,
        visualStartIntervalSeconds: 0,
        presentationDurationSeconds: 0,
        rideWindowSeconds: 0,
        splitDistanceFraction: 0.5,
        splitElapsedFraction: 0.5,
        onCourseCount: 0,
        waitingCount: 0,
        finishedCount: 0,
      }
    }

    const dnsRiderIds = new Set(
      result.phase10Incidents.preRaceAvailability
        .filter((row) => row.dns)
        .map((row) => row.riderId)
    )
    const riderSuitabilityById = new Map(
      result.riderSuitability.map(
        (row) => [row.riderId, Number(row.suitabilityScore)] as const
      )
    )
    const timeTrialFavouriteRankByRiderId = new Map(
      result.favourites.timeTrialFavourites.map(
        (row) => [row.riderId, row.rank] as const
      )
    )
    const teamStrengthById = new Map(
      result.teamStrength.map(
        (row) => [row.teamId, Number(row.teamStrengthScore)] as const
      )
    )
    const eligibleRiders = input.riders.filter(
      (rider) => !dnsRiderIds.has(rider.riderId)
    )
    const officialTimeByRiderId = new Map(
      result.finishResolution.classification
        .filter(
          (row) =>
            row.officialTimeSeconds !== null &&
            row.officialTimeSeconds !== undefined
        )
        .map(
          (row) =>
            [row.riderId, Number(row.officialTimeSeconds)] as const
        )
    )
    const stageNumber = Math.max(1, Number(stage.stage_number ?? 1))

    const rawUnits = isIndividualTimeTrialReplay
      ? eligibleRiders
          .map((rider) => {
            const participant = participantRiderLookup.get(rider.riderId)?.rider
            const currentIdentity =
              replayRiderIdentityById.get(rider.riderId) ?? null
            const explicitStartOrder =
              participant?.display_start_number ??
              participant?.start_number ??
              Number(rider.snapshot.startNumber ?? Number.MAX_SAFE_INTEGER)
            const overall = participant?.overall_snapshot ?? null

            return {
              id: rider.riderId,
              label:
                getFullRiderNameFromLookup(currentIdentity) ??
                (participant
                  ? getRaceParticipantRiderDisplayName(participant)
                  : rider.snapshot.displayName?.trim() || rider.riderId),
              secondaryLabel:
                teamInputById.get(rider.teamId)?.snapshot.teamName?.trim() ||
                rider.teamId,
              riderIds: [rider.riderId],
              strength: Number(riderSuitabilityById.get(rider.riderId) ?? 0),
              favouriteRank:
                timeTrialFavouriteRankByRiderId.get(rider.riderId) ?? null,
              tieBreak:
                Number(rider.snapshot.startNumber ?? Number.MAX_SAFE_INTEGER),
              explicitStartOrder: Number.isFinite(Number(explicitStartOrder))
                ? Number(explicitStartOrder)
                : Number.MAX_SAFE_INTEGER,
              overall: Number.isFinite(Number(overall))
                ? Number(overall)
                : null,
              generalRank:
                preStageStandingByRiderId[rider.riderId]?.generalRank ?? null,
              officialTimeSeconds:
                officialTimeByRiderId.get(rider.riderId) ?? null,
            }
          })
          .sort((left, right) => {
            if (stageNumber > 1) {
              const leftHasGeneralRank = left.generalRank !== null
              const rightHasGeneralRank = right.generalRank !== null

              if (leftHasGeneralRank !== rightHasGeneralRank) {
                return leftHasGeneralRank ? 1 : -1
              }

              if (
                left.generalRank !== null &&
                right.generalRank !== null &&
                left.generalRank !== right.generalRank
              ) {
                return right.generalRank - left.generalRank
              }
            } else {
              const leftFavourite = left.favouriteRank !== null
              const rightFavourite = right.favouriteRank !== null

              if (leftFavourite !== rightFavourite) {
                return leftFavourite ? 1 : -1
              }

              if (
                left.favouriteRank !== null &&
                right.favouriteRank !== null &&
                left.favouriteRank !== right.favouriteRank
              ) {
                return right.favouriteRank - left.favouriteRank
              }
            }

            if (
              left.overall !== null &&
              right.overall !== null &&
              left.overall !== right.overall
            ) {
              return left.overall - right.overall
            }

            return (
              left.strength - right.strength ||
              left.explicitStartOrder - right.explicitStartOrder ||
              left.tieBreak - right.tieBreak ||
              left.id.localeCompare(right.id)
            )
          })
      : Array.from(
          eligibleRiders.reduce((map, rider) => {
            const riders = map.get(rider.teamId) ?? []
            riders.push(rider)
            map.set(rider.teamId, riders)
            return map
          }, new Map<string, typeof eligibleRiders>())
        )
          .map(([teamId, riders]) => {
            const participantTeam = participantTeams.find(
              (team) => team.team_id === teamId || team.id === teamId
            )
            const officialTimes = riders
              .map((rider) => officialTimeByRiderId.get(rider.riderId))
              .filter(
                (value): value is number =>
                  value !== null &&
                  value !== undefined &&
                  Number.isFinite(value)
              )

            return {
              id: teamId,
              label:
                teamInputById.get(teamId)?.snapshot.teamName?.trim() || teamId,
              secondaryLabel: `${t('report.riders', { count: riders.length })}`,
              riderIds: riders.map((rider) => rider.riderId).sort(),
              strength: Number(teamStrengthById.get(teamId) ?? 0),
              favouriteRank: null,
              tieBreak: Number.MAX_SAFE_INTEGER,
              competitionRank:
                participantTeam?.competition_rank ?? participantTeam?.ranking_snapshot ?? null,
              generalRank:
                preStageStandingByTeamId[teamId]?.generalRank ?? null,
              officialTimeSeconds:
                officialTimes.length > 0 ? Math.max(...officialTimes) : null,
            }
          })
          .sort((left, right) => {
            if (stageNumber > 1) {
              const leftHasGeneralRank = left.generalRank !== null
              const rightHasGeneralRank = right.generalRank !== null

              if (leftHasGeneralRank !== rightHasGeneralRank) {
                return leftHasGeneralRank ? 1 : -1
              }

              if (
                left.generalRank !== null &&
                right.generalRank !== null &&
                left.generalRank !== right.generalRank
              ) {
                return right.generalRank - left.generalRank
              }
            }

            if (
              left.competitionRank !== null &&
              right.competitionRank !== null &&
              left.competitionRank !== right.competitionRank
            ) {
              return Number(right.competitionRank) - Number(left.competitionRank)
            }

            return (
              left.strength - right.strength ||
              left.id.localeCompare(right.id)
            )
          })

    const visualStartIntervalSeconds = rawUnits.length <= 1 ? 0 : 15
    const lastStartOffsetSeconds =
      Math.max(0, rawUnits.length - 1) * visualStartIntervalSeconds
    const rideWindowSeconds = Math.max(
      6 * 60,
      input.stage.distanceKm <= 30 ? 6 * 60 : 8 * 60
    )
    const validOfficialTimes = rawUnits
      .map((unit) => unit.officialTimeSeconds)
      .filter(
        (value): value is number =>
          value !== null &&
          value !== undefined &&
          Number.isFinite(value) &&
          value > 0
      )
    const fastestOfficialTimeSeconds =
      validOfficialTimes.length > 0 ? Math.min(...validOfficialTimes) : null
    const visualRideWindowSecondsByUnitId = new Map(
      rawUnits.map((unit) => {
        const officialTimeSeconds = unit.officialTimeSeconds
        const relativeDuration =
          fastestOfficialTimeSeconds !== null &&
          officialTimeSeconds !== null &&
          officialTimeSeconds !== undefined &&
          Number.isFinite(officialTimeSeconds) &&
          officialTimeSeconds > 0
            ? officialTimeSeconds / fastestOfficialTimeSeconds
            : 1

        return [
          unit.id,
          Math.max(1, rideWindowSeconds * relativeDuration),
        ] as const
      })
    )
    const maxVisualRideWindowSeconds = Math.max(
      rideWindowSeconds,
      ...Array.from(visualRideWindowSecondsByUnitId.values())
    )
    const presentationDurationSeconds = Math.max(
      15 * 60,
      lastStartOffsetSeconds + maxVisualRideWindowSeconds
    )
    const presentationSecond = replayProgress * presentationDurationSeconds
    const splitDistanceFraction = 0.5
    const splitElapsedFraction = getTerrainAwareElapsedProgressFractionForDistance(
      splitDistanceFraction,
      terrainReplayTimingModel
    )

    const units = rawUnits.map((unit, index) => {
      const startOffsetSeconds = index * visualStartIntervalSeconds
      const rideWindowSecondsForUnit =
        visualRideWindowSecondsByUnitId.get(unit.id) ?? rideWindowSeconds
      const localElapsedSeconds = presentationSecond - startOffsetSeconds
      const state: 'waiting' | 'on_course' | 'finished' =
        localElapsedSeconds < 0
          ? 'waiting'
          : localElapsedSeconds >= rideWindowSecondsForUnit
            ? 'finished'
            : 'on_course'
      const elapsedFraction = universalClamp(
        localElapsedSeconds / rideWindowSecondsForUnit,
        0,
        1
      )
      const courseProgressFraction =
        getTerrainAwareDistanceProgressFraction(
          elapsedFraction,
          terrainReplayTimingModel
        )

      return {
        id: unit.id,
        label: unit.label,
        secondaryLabel: unit.secondaryLabel,
        riderIds: unit.riderIds,
        startOrder: index + 1,
        startOffsetSeconds,
        rideWindowSeconds: rideWindowSecondsForUnit,
        state,
        courseProgressFraction,
        elapsedFraction,
        countdownSeconds: Math.max(0, startOffsetSeconds - presentationSecond),
        highlight: false,
      }
    })

    const highlightedUnitId = [...units]
      .filter((unit) => unit.state === 'on_course')
      .sort((left, right) => right.startOrder - left.startOrder)[0]?.id ?? null

    return {
      units: units.map((unit) => ({
        ...unit,
        highlight: highlightedUnitId !== null && unit.id === highlightedUnitId,
      })),
      visualStartIntervalSeconds,
      presentationDurationSeconds,
      rideWindowSeconds,
      splitDistanceFraction,
      splitElapsedFraction,
      onCourseCount: units.filter((unit) => unit.state === 'on_course').length,
      waitingCount: units.filter((unit) => unit.state === 'waiting').length,
      finishedCount: units.filter((unit) => unit.state === 'finished').length,
    }
  }, [
    input,
    isIndividualTimeTrialReplay,
    isTimeTrialReplay,
    participantRiderLookup,
    participantTeams,
    preStageStandingByRiderId,
    preStageStandingByTeamId,
    replayProgress,
    replayRiderIdentityById,
    result,
    stage.stage_number,
    teamInputById,
    terrainReplayTimingModel,
  ])

  const phase78AuditRiderRows = useMemo(() => {
    if (!input || !result) return []

    const riderNameById = new Map(
      input.riders.map(
        (rider) =>
          [
            rider.riderId,
            rider.snapshot.displayName?.trim() || rider.riderId,
          ] as const
      )
    )
    const teamNameById = new Map(
      input.teams.map(
        (team) =>
          [
            team.teamId,
            team.snapshot.teamName?.trim() || team.teamId,
          ] as const
      )
    )

    return result.phase78Acceptance.riderRows
      .map((row) => ({
        ...row,
        riderName: riderNameById.get(row.riderId) ?? row.riderId,
        teamName: teamNameById.get(row.teamId) ?? row.teamId,
      }))
      .sort(
        (left, right) =>
          right.fatigueGained - left.fatigueGained ||
          right.energySpent - left.energySpent ||
          left.riderName.localeCompare(right.riderName)
      )
  }, [input, result])

  const phase9AuditRiderRows = useMemo(() => {
    if (!input || !result) return []

    const riderNameById = new Map(
      input.riders.map(
        (rider) =>
          [
            rider.riderId,
            rider.snapshot.displayName?.trim() || rider.riderId,
          ] as const
      )
    )
    const teamNameById = new Map(
      input.teams.map(
        (team) =>
          [
            team.teamId,
            team.snapshot.teamName?.trim() || team.teamId,
          ] as const
      )
    )

    return result.phase9Acceptance.riderEffects.map((row) => ({
      ...row,
      riderName: riderNameById.get(row.riderId) ?? row.riderId,
      teamName: teamNameById.get(row.teamId) ?? row.teamId,
    }))
  }, [input, result])

  const phase9ResourceRows = useMemo(
    () => result?.phase9Acceptance.resourceUpdates ?? [],
    [result]
  )

  function downloadPhase78AcceptanceReport() {
    if (!input || !result || !resultsVisible) return

    const phase4Chase = result.roadRaceResolution.phase4Finish
    const catchStep = phase4Chase?.chaseSteps.find(
      (step) => step.startGapSeconds > 0 && step.endGapSeconds === 0
    ) ?? null
    const chaseStartStep = phase4Chase?.chaseSteps.find(
      (step) =>
        step.startGapSeconds > 0 &&
        step.endGapSeconds < step.startGapSeconds - 0.000001
    ) ?? null
    const automaticActivityStartKm =
      phase4Chase && input.stage.distanceKm > 0
        ? phase4Chase.automaticActivityStartsAtFraction * input.stage.distanceKm
        : null
    const bridgeGroup = phase4Chase?.bridgeGroups[0] ?? null
    const bridgeExtraEnergySpent = bridgeGroup
      ? bridgeGroup.energyCostByRider.reduce(
          (total, row) => total + row.energyCost,
          0
        )
      : 0
    const maximumClosureSecondsPerKm = phase4Chase
      ? phase4Chase.chaseSteps.reduce((maximum, step) => {
          const distanceKm = Math.max(0.000001, step.kmEnd - step.kmStart)
          const closureSeconds = Math.max(
            0,
            step.startGapSeconds - step.endGapSeconds
          )
          return Math.max(maximum, closureSeconds / distanceKm)
        }, 0)
      : 0

    const report = {
      exportedAt: new Date().toISOString(),
      reportType: 'phase_7_8_ui_engine_acceptance',
      inputSource,
      uiVerification: {
        replayCheckpointCount: replayFrames.length,
        engineCheckpointCount:
          result.phase78Acceptance.phase7.checkpointCount,
        replayUsesEngineTimeline:
          replayFrames === result.replayTimeline.checkpoints,
        finalResultsCurrentlyVisible: resultsVisible,
        runRaceEngineCallsForReplay: 0,
        liveGapDisplayMode: 'autonomous_incident_group_interpolation_with_exact_phase10_events',
        openingBreakawayLineageStable:
          result.phase78Acceptance.phase7.openingBreakawayLineageStable,
        frontGroupTransfersPhysicallyValid:
          result.phase78Acceptance.phase7.frontGroupTransfersPhysicallyValid,
        bridgeSequencesPhysicallyValid:
          result.phase78Acceptance.phase7.bridgeSequencesPhysicallyValid,
        bridgeLifecycle: bridgeGroup
          ? {
              active: true,
              displayCode: bridgeGroup.displayCode,
              riderCount: bridgeGroup.riderIds.length,
              launchKm: bridgeGroup.launchKm,
              launchGapToLeaderSeconds:
                bridgeGroup.launchGapToLeaderSeconds,
              launchGapToPelotonSeconds:
                bridgeGroup.launchGapToPelotonSeconds,
              mergeKm: bridgeGroup.mergeKm,
              mergedIntoOpeningBreakaway:
                bridgeGroup.mergedIntoOpeningBreakaway,
              gapSamples: bridgeGroup.gapSamples,
              extraEnergySpent: bridgeExtraEnergySpent,
              frontStrengthRecalculatedAfterBridge:
                phase4Chase?.frontStrengthRecalculatedAfterBridge ?? false,
            }
          : {
              active: false,
              displayCode: null,
              riderCount: 0,
              launchKm: null,
              launchGapToLeaderSeconds: null,
              launchGapToPelotonSeconds: null,
              mergeKm: null,
              mergedIntoOpeningBreakaway: false,
              gapSamples: [],
              extraEnergySpent: 0,
              frontStrengthRecalculatedAfterBridge: false,
            },
        chasePacing: {
          active: Boolean(phase4Chase?.automaticActivityApplied),
          startKm: chaseStartStep?.kmStart ?? automaticActivityStartKm,
          automaticActivityStartKm,
          startGapSeconds: phase4Chase?.startGapSeconds ?? null,
          catchKm: catchStep?.kmEnd ?? null,
          endGapSeconds: phase4Chase?.endGapSeconds ?? null,
          maximumClosureSecondsPerKm,
        },
      },
      engineAcceptance: result.phase78Acceptance,
    }
    const blob = new Blob(
      [JSON.stringify(report, null, 2)],
      { type: 'application/json' }
    )
    const url = URL.createObjectURL(blob)
    const anchor = document.createElement('a')
    anchor.href = url
    anchor.download = `phase-7-8-acceptance-${stage.id}.json`
    document.body.appendChild(anchor)
    anchor.click()
    anchor.remove()
    URL.revokeObjectURL(url)
  }

  function downloadPhase10IncidentReport() {
    if (!input || !result || !resultsVisible) return

    const report = {
      exportedAt: new Date().toISOString(),
      reportType: 'phase_10_incident_status_acceptance',
      raceId: race.id,
      stageId: stage.id,
      inputSource,
      uiVerification: {
        visibleAfterFinish: resultsVisible,
        runRaceEngineCallsForReplay: 0,
        reportReadsCompletedEngineResult: true,
        replaySynchronized: result.replaySynchronization.synchronized,
        incidentSynchronizationStatus:
          result.replaySynchronization.incidentSynchronizationStatus,
        directDatabaseWritePerformed: false,
        persistentHealthWritePerformed: false,
        exactIncidentCheckpointCount:
          result.phase10Incidents.incidents.filter((incident) =>
            result.replayTimeline.checkpoints.some(
              (checkpoint) =>
                Math.abs(
                  checkpoint.raceProgress.kmFromStart - incident.kmFromStart
                ) <= 0.000001
            )
          ).length,
        autonomousChaseModel: result.phase10Incidents.autonomousChase.modelVersion,
        autonomousRejoinedEpisodes:
          result.phase10Incidents.autonomousChase.rejoinedEpisodeCount,
        autonomousNonRejoinedEpisodes:
          result.phase10Incidents.autonomousChase.nonRejoinedEpisodeCount,
        autonomousGroupMergeCount:
          result.phase10Incidents.autonomousChase.groupMergeCount,
        autonomousChaseEnergyCostPoints:
          result.phase10Incidents.autonomousChase.totalChaseEnergyCostPoints,
        sprintZoneConfiguredKm: result.phase10Incidents.sprintZone.configuredKm,
        sprintZoneProtectedRiderCount:
          result.phase10Incidents.sprintZone.protectedRiderCount,
        sprintZoneProtectedIncidentCount:
          result.phase10Incidents.sprintZone.protectedIncidentCount,
        healthCaseCandidateCount:
          result.phase10Incidents.healthHandoff.persistentCaseCandidateCount,
        continuingInjuredCount:
          result.phase10Incidents.healthHandoff.continuingInjuredCount,
        injuryDnfCount: result.phase10Incidents.healthHandoff.dnfInjuryCount,
        exactRejoinCheckpointCount:
          result.phase10Incidents.incidents.filter((incident) => {
            const rejoinKm = incident.riderConsequences
              .filter(
                (row) =>
                  row.temporarySeparation && row.expectedRejoinKm !== null
              )
              .reduce<number | null>(
                (maximum, row) =>
                  maximum === null
                    ? row.expectedRejoinKm
                    : Math.max(maximum, row.expectedRejoinKm ?? maximum),
                null
              )
            return (
              rejoinKm !== null &&
              result.replayTimeline.checkpoints.some(
                (checkpoint) =>
                  Math.abs(checkpoint.raceProgress.kmFromStart - rejoinKm) <=
                  0.000001
              )
            )
          }).length,
      },
      phase10: result.phase10Incidents,
      replaySynchronization: result.replaySynchronization,
    }
    const blob = new Blob([JSON.stringify(report, null, 2)], {
      type: 'application/json',
    })
    const url = URL.createObjectURL(blob)
    const anchor = document.createElement('a')
    anchor.href = url
    anchor.download = `phase-10-incidents-${stage.id}.json`
    document.body.appendChild(anchor)
    anchor.click()
    anchor.remove()
    URL.revokeObjectURL(url)
  }

  function downloadPhase9AcceptanceReport() {
    if (!input || !result || !resultsVisible) return

    const report = {
      exportedAt: new Date().toISOString(),
      reportType: 'phase_9_ui_engine_acceptance',
      raceId: race.id,
      stageId: stage.id,
      inputSource,
      uiVerification: {
        visibleAfterFinish: resultsVisible,
        runRaceEngineCallsForReplay: 0,
        reportReadsCompletedEngineResult: true,
        directDatabaseWritePerformed: false,
        persistenceAppliedByThisPage: false,
      },
      engineAcceptance: result.phase9Acceptance,
      appliedWeatherInput: input.weather,
      normalizedPreparationInput: input.preparation,
    }
    const blob = new Blob([JSON.stringify(report, null, 2)], {
      type: 'application/json',
    })
    const url = URL.createObjectURL(blob)
    const anchor = document.createElement('a')
    anchor.href = url
    anchor.download = `phase-9-acceptance-${stage.id}.json`
    document.body.appendChild(anchor)
    anchor.click()
    anchor.remove()
    URL.revokeObjectURL(url)
  }

  const visibleRiderRows = useMemo(() => {
    if (!input || !currentFrame || !nextFrame) return []

    const currentStateByRiderId = new Map(
      currentFrame.riderStates.map(
        (state) => [state.riderId, state] as const
      )
    )
    const nextStateByRiderId = new Map(
      nextFrame.riderStates.map(
        (state) => [state.riderId, state] as const
      )
    )
    const commandByRiderId = new Map(
      currentFrame.activeCommands.map(
        (command) => [command.riderId, command] as const
      )
    )
    const groupOrderByDisplayCode = new Map(
      currentFrame.groups.map(
        (group, index) => [group.displayCode, index] as const
      )
    )
    const groupByDisplayCode = new Map(
      currentFrame.groups.map(
        (group) => [group.displayCode, group] as const
      )
    )
    const nextGroupByDisplayCode = new Map(
      nextFrame.groups.map(
        (group) => [group.displayCode, group] as const
      )
    )

    /*
     * Road-race naming mirrors television/race-radio convention without
     * replacing the physical B/F/P/C identity. Only meaningful classification
     * leaders receive descriptive group names. Ordinary chase/dropped groups
     * remain C1/C2/etc.; a solo rider must never create an arbitrary
     * "<rider> group" label.
     */
    const roadGroupRaceLabelByDisplayCode = new Map<string, string>()
    if (!resultsVisible) {
      const eligibleRiderIds = input.riders.map((rider) => rider.riderId)
      const uniqueMountainLeaderId = (() => {
        const scored = eligibleRiderIds
          .map((riderId) => ({
            riderId,
            points: preStageStandingByRiderId[riderId]?.mountainPoints ?? 0,
          }))
          .filter((row) => row.points > 0)
          .sort(
            (left, right) =>
              right.points - left.points ||
              left.riderId.localeCompare(right.riderId)
          )
        return scored.length > 0 &&
          (scored.length === 1 || scored[0].points > scored[1].points)
          ? scored[0].riderId
          : null
      })()
      const uniquePointsLeaderId = (() => {
        const scored = eligibleRiderIds
          .map((riderId) => ({
            riderId,
            points: preStageStandingByRiderId[riderId]?.sprintPoints ?? 0,
          }))
          .filter((row) => row.points > 0)
          .sort(
            (left, right) =>
              right.points - left.points ||
              left.riderId.localeCompare(right.riderId)
          )
        return scored.length > 0 &&
          (scored.length === 1 || scored[0].points > scored[1].points)
          ? scored[0].riderId
          : null
      })()
      const riderShortLabel = (riderId: string): string => {
        const identity = replayRiderIdentityById.get(riderId) ?? null
        const participantRider =
          participantRiderLookup.get(riderId)?.rider ?? null
        const fullName =
          getFullRiderNameFromLookup(identity) ??
          (participantRider
            ? getRaceParticipantRiderDisplayName(participantRider)
            : input.riders.find((rider) => rider.riderId === riderId)
                ?.snapshot.displayName?.trim()) ??
          riderId
        const tokens = fullName.trim().split(/\s+/).filter(Boolean)
        return tokens.at(-1) ?? fullName
      }

      currentFrame.groups.forEach((group) => {
        if (group.displayCode === 'P' || group.riderIds.length === 0) return
        const generalLeader = group.riderIds.find(
          (riderId) =>
            preStageStandingByRiderId[riderId]?.generalRank === 1
        )
        if (generalLeader) {
          roadGroupRaceLabelByDisplayCode.set(
            group.displayCode,
            'Yellow jersey group'
          )
          return
        }
        if (
          uniqueMountainLeaderId &&
          group.riderIds.includes(uniqueMountainLeaderId)
        ) {
          roadGroupRaceLabelByDisplayCode.set(
            group.displayCode,
            'KOM leader group'
          )
          return
        }
        if (
          uniquePointsLeaderId &&
          group.riderIds.includes(uniquePointsLeaderId)
        ) {
          roadGroupRaceLabelByDisplayCode.set(
            group.displayCode,
            'Points leader group'
          )
          return
        }
      })
    }

    const rows = input.riders.map((rider) => {
      const currentState = currentStateByRiderId.get(rider.riderId)
      const nextState = nextStateByRiderId.get(rider.riderId) ?? currentState
      const groupCode = currentState?.groupCode ?? 'main_peloton'
      // A rider who has abandoned is no longer in a physical road group.
      const displayCode = isRoadReplayWithdrawnStatus(currentState?.status)
        ? 'DNF'
        : currentState?.displayCode ??
          (currentState?.status === 'dns' ? 'DNS' : 'P')
      const group = currentState?.displayCode
        ? groupByDisplayCode.get(currentState.displayCode) ?? null
        : null
      const nextGroup = nextState?.displayCode
        ? nextGroupByDisplayCode.get(nextState.displayCode) ?? null
        : null
      const currentGapSeconds = Math.max(
        0,
        Number(currentState?.gapSeconds ?? 0)
      )
      const nextGapSeconds = Math.max(
        0,
        Number(nextState?.gapSeconds ?? currentGapSeconds)
      )
      const stableGroupLineage =
        currentState?.status === nextState?.status &&
        currentState?.groupCode === nextState?.groupCode &&
        currentState?.displayCode === nextState?.displayCode &&
        haveSameUniversalReplayGroupLineage(group, nextGroup)
      const behindPelotonGapLineage =
        currentState?.status === nextState?.status &&
        group?.physicalPosition === 'behind_peloton' &&
        !nextFrame.finalResultsVisible &&
        (nextGroup?.physicalPosition === 'behind_peloton' ||
          nextState?.displayCode === 'P')
      const gapSeconds = stableGroupLineage || behindPelotonGapLineage
        ? interpolateStableUniversalReplayGapSeconds(
            currentGapSeconds,
            nextGapSeconds,
            framePair.fraction
          )
        : currentGapSeconds
      const energy = Math.max(
        0,
        Number(
          currentState?.energy ??
            readinessByRiderId.get(rider.riderId)?.fatigueBalance.startEnergy ??
            0
        )
      )
      const team = teamInputById.get(rider.teamId)
      const participantRider =
        participantRiderLookup.get(rider.riderId)?.rider ?? null
      const currentIdentity =
        replayRiderIdentityById.get(rider.riderId) ?? null
      const activeCommand = commandByRiderId.get(rider.riderId)

      return {
        riderId: rider.riderId,
        riderName:
          getFullRiderNameFromLookup(currentIdentity) ??
          (participantRider
            ? getRaceParticipantRiderDisplayName(participantRider)
            : rider.snapshot.displayName ?? rider.riderId),
        teamName: getClubDisplayName(
          replayClubIdentities[rider.teamId],
          team?.snapshot.teamName ?? rider.teamId
        ),
        countryCode:
          currentIdentity?.country_code?.trim() ||
          participantRider?.country_code ||
          null,
        startNumber: rider.snapshot.startNumber,
        groupCode,
        displayCode,
        colorKey: group?.colorKey ?? 'peloton_blue',
        groupLabel:
          displayCode === 'DNF'
            ? 'Abandoned'
            : displayCode === 'P'
              ? 'Peloton'
              : roadGroupRaceLabelByDisplayCode.get(displayCode) ?? displayCode,
        groupOrder:
          (currentState?.displayCode
            ? groupOrderByDisplayCode.get(currentState.displayCode)
            : undefined) ?? Number.MAX_SAFE_INTEGER,
        gapSeconds,
        startEnergy:
          readinessByRiderId.get(rider.riderId)?.fatigueBalance.startEnergy ??
          0,
        energy,
        command: activeCommand?.resolvedCommand ?? null,
        status: currentState?.status ?? 'dns',
        finishRank: currentState?.finishRank ?? null,
        finishTimeSeconds: currentState?.officialTimeSeconds ?? null,
      }
    })

    rows.sort((left, right) => {
      if (resultsVisible) {
        return (
          (left.finishRank ?? Number.MAX_SAFE_INTEGER) -
            (right.finishRank ?? Number.MAX_SAFE_INTEGER) ||
          left.status.localeCompare(right.status) ||
          left.riderName.localeCompare(right.riderName)
        )
      }

      return (
        left.groupOrder - right.groupOrder ||
        left.gapSeconds - right.gapSeconds ||
        Number(left.startNumber ?? Number.MAX_SAFE_INTEGER) -
          Number(right.startNumber ?? Number.MAX_SAFE_INTEGER) ||
        left.riderName.localeCompare(right.riderName)
      )
    })

    return rows.map((row, index) => ({
      ...row,
      position: resultsVisible ? row.finishRank : index + 1,
    }))
  }, [
    currentFrame,
    framePair.fraction,
    input,
    nextFrame,
    participantRiderLookup,
    preStageStandingByRiderId,
    readinessByRiderId,
    replayRiderIdentityById,
    replayClubIdentities,
    resultsVisible,
    teamInputById,
  ])

  const participatingRoadRiderRows = useMemo(() => {
    const participatingRows = visibleRiderRows.filter((row) =>
      isRoadReplayParticipatingStatus(row.status)
    )
    // DNF riders stay visible for the viewer, but never occupy a racing
    // position or a B/F/P/C physical group after their withdrawal.
    const withdrawnRows = visibleRiderRows
      .filter((row) => isRoadReplayWithdrawnStatus(row.status))
      .map((row) => ({ ...row, position: null }))

    const rankedRiders = resultsVisible
      ? participatingRows
      : participatingRows.map((row, index) => ({
          ...row,
          position: index + 1,
        }))
    return [...rankedRiders, ...withdrawnRows]
  }, [resultsVisible, visibleRiderRows])

  const timeTrialReplayContext = useMemo(() => {
    if (!input || !result || !isTimeTrialReplay) {
      return {
        splitDistanceKm: 0,
        units: [] as Array<{
          id: string
          riderIds: string[]
          label: string
          secondaryLabel: string
          countryCode: string | null
          classificationRank: number | null
          classificationTimeSeconds: number | null
          startOrder: number
          rideWindowSeconds: number
          state: 'waiting' | 'on_course' | 'finished'
          courseProgressFraction: number
          countdownSeconds: number
          startEnergy: number
          currentEnergy: number
          elapsedTimeSeconds: number | null
          finalTimeSeconds: number | null
          gapSeconds: number | null
          splitTimeSeconds: number | null
          splitGapSeconds: number | null
          splitRank: number | null
          splitPassed: boolean
          liveRank: number | null
          liveGapSeconds: number | null
          highlight: boolean
        }>,
        splitStandings: [] as Array<{
          id: string
          label: string
          timeSeconds: number
          gapSeconds: number
        }>,
        commentary: [] as UniversalShadowCommentaryItem[],
      }
    }

    const rowByRiderId = new Map(
      visibleRiderRows.map((row) => [row.riderId, row] as const)
    )
    const officialByRiderId = new Map(
      result.finishResolution.classification.map(
        (row) => [row.riderId, row] as const
      )
    )
    const average = (values: number[]) =>
      values.length === 0
        ? 0
        : values.reduce((sum, value) => sum + value, 0) / values.length
    const splitDistanceKm =
      input.stage.distanceKm * timeTrialReplayPresentation.splitDistanceFraction

    const units = timeTrialReplayPresentation.units.map((unit) => {
      const memberRows = unit.riderIds
        .map((riderId) => rowByRiderId.get(riderId))
        .filter((row): row is (typeof visibleRiderRows)[number] => row !== undefined)
      const firstMemberRow = memberRows[0] ?? null
      const participantRecord =
        unit.riderIds.length > 0
          ? participantRiderLookup.get(unit.riderIds[0])
          : undefined
      const officialRows = unit.riderIds
        .map((riderId) => officialByRiderId.get(riderId))
        .filter((row): row is NonNullable<ReturnType<typeof officialByRiderId.get>> => row !== undefined)
      const finishTimes = officialRows
        .map((row) => row.officialTimeSeconds)
        .filter((value): value is number => value !== null && value !== undefined)
      const gapValues = officialRows
        .map((row) => row.gapSeconds)
        .filter((value): value is number => value !== null && value !== undefined)
      const startEnergyValues = memberRows.map((row) => Number(row.startEnergy ?? 0))
      const currentEnergyValues = memberRows.map((row) => Number(row.energy ?? row.startEnergy ?? 0))
      const finalTimeSeconds =
        finishTimes.length === 0
          ? null
          : isIndividualTimeTrialReplay
            ? finishTimes[0]
            : Math.max(...finishTimes)
      const gapSeconds =
        gapValues.length === 0
          ? null
          : isIndividualTimeTrialReplay
            ? gapValues[0]
            : Math.max(...gapValues)
      const splitPassed =
        unit.state === 'finished' ||
        unit.elapsedFraction >= timeTrialReplayPresentation.splitElapsedFraction
      const splitTimeSeconds =
        splitPassed && finalTimeSeconds !== null
          ? finalTimeSeconds * timeTrialReplayPresentation.splitElapsedFraction
          : null
      const elapsedTimeSeconds =
        unit.state === 'waiting'
          ? null
          : finalTimeSeconds !== null
            ? finalTimeSeconds * unit.elapsedFraction
            : unit.rideWindowSeconds * unit.elapsedFraction

      return {
        id: unit.id,
        riderIds: unit.riderIds,
        label: unit.label,
        secondaryLabel: unit.secondaryLabel,
        countryCode:
          firstMemberRow?.countryCode ??
          participantRecord?.rider.country_code ??
          null,
        classificationRank: isIndividualTimeTrialReplay
          ? preStageStandingByRiderId[unit.riderIds[0] ?? '']?.generalRank ?? null
          : preStageStandingByTeamId[unit.id]?.generalRank ?? null,
        classificationTimeSeconds: isIndividualTimeTrialReplay
          ? preStageStandingByRiderId[unit.riderIds[0] ?? '']?.generalTotalTimeSeconds ?? null
          : preStageStandingByTeamId[unit.id]?.generalTotalTimeSeconds ?? null,
        startOrder: unit.startOrder,
        rideWindowSeconds: unit.rideWindowSeconds,
        state: unit.state,
        courseProgressFraction: unit.courseProgressFraction,
        countdownSeconds: unit.countdownSeconds,
        startEnergy:
          startEnergyValues.length > 0 ? average(startEnergyValues) : 0,
        currentEnergy:
          currentEnergyValues.length > 0 ? average(currentEnergyValues) : 0,
        elapsedTimeSeconds,
        finalTimeSeconds,
        gapSeconds,
        splitTimeSeconds,
        splitGapSeconds: null as number | null,
        splitRank: null as number | null,
        splitPassed,
        liveRank: null as number | null,
        liveGapSeconds: null as number | null,
        highlight: unit.highlight,
      }
    })

    const splitReadyUnits = units
      .filter(
        (unit) => unit.splitPassed && unit.splitTimeSeconds !== null
      )
      .sort(
        (left, right) =>
          Number(left.splitTimeSeconds ?? Number.MAX_SAFE_INTEGER) -
            Number(right.splitTimeSeconds ?? Number.MAX_SAFE_INTEGER) ||
          left.startOrder - right.startOrder
      )
    const splitLeaderTime = splitReadyUnits[0]?.splitTimeSeconds ?? null
    const splitRankById = new Map<string, number>()
    splitReadyUnits.forEach((unit, index) => {
      splitRankById.set(unit.id, index + 1)
    })

    const finishedUnits = units
      .filter((unit) => unit.state === 'finished' && unit.finalTimeSeconds !== null)
      .sort(
        (left, right) =>
          Number(left.finalTimeSeconds ?? Number.MAX_SAFE_INTEGER) -
            Number(right.finalTimeSeconds ?? Number.MAX_SAFE_INTEGER) ||
          left.startOrder - right.startOrder
      )
    const liveRankById = new Map<string, number>()
    finishedUnits.forEach((unit, index) => {
      liveRankById.set(unit.id, index + 1)
    })
    const finishedLeaderTime = finishedUnits[0]?.finalTimeSeconds ?? null

    const enrichedUnits = units.map((unit) => ({
      ...unit,
      splitGapSeconds:
        unit.splitTimeSeconds !== null && splitLeaderTime !== null
          ? Math.max(0, unit.splitTimeSeconds - splitLeaderTime)
          : null,
      splitRank: splitRankById.get(unit.id) ?? null,
      liveRank: liveRankById.get(unit.id) ?? null,
      liveGapSeconds:
        unit.finalTimeSeconds !== null && finishedLeaderTime !== null
          ? Math.max(0, unit.finalTimeSeconds - finishedLeaderTime)
          : null,
    }))

    const splitStandings = splitReadyUnits.slice(0, 10).map((unit) => ({
      id: unit.id,
      label: unit.label,
      timeSeconds: Number(unit.splitTimeSeconds ?? 0),
      gapSeconds:
        splitLeaderTime === null || unit.splitTimeSeconds === null
          ? 0
          : Math.max(0, unit.splitTimeSeconds - splitLeaderTime),
    }))

    const commentary: UniversalShadowCommentaryItem[] = []

    enrichedUnits
      .slice()
      .sort(
        (left, right) =>
          left.startOrder - right.startOrder || left.id.localeCompare(right.id)
      )
      .forEach((unit) => {
        commentary.push({
          id: `${unit.id}:start`,
          progress: 0,
          kilometre: 0,
          raceSecond: timeTrialReplayPresentation.visualStartIntervalSeconds === 0
            ? 0
            : (unit.startOrder - 1) * timeTrialReplayPresentation.visualStartIntervalSeconds,
          title: isTeamTimeTrialReplay ? 'Team start' : 'Rider start',
          description: isTeamTimeTrialReplay
            ? `${unit.label} starts its time trial run as starter #${unit.startOrder}.`
            : `${unit.label} leaves the start ramp as starter #${unit.startOrder}.`,
          hoverInfo: {
            title: unit.label,
            countryCode:
              isTeamTimeTrialReplay ? null : unit.countryCode,
            lines: isTeamTimeTrialReplay
              ? [
                  unit.secondaryLabel,
                  `Current team classification: ${unit.classificationRank === null ? '—' : `#${unit.classificationRank}`}`,
                  `Start order: #${unit.startOrder}`,
                ]
              : [
                  `Team: ${unit.secondaryLabel}`,
                  `Current GC: ${unit.classificationRank === null ? '—' : `#${unit.classificationRank}`}`,
                  `Start order: #${unit.startOrder}`,
                ],
          },
        })
      })

    let bestSplitSoFar: number | null = null
    const splitArrivals: Array<{ label: string; time: number }> = []
    enrichedUnits
      .filter((unit) => unit.splitTimeSeconds !== null)
      .slice()
      .sort(
        (left, right) =>
          ((left.startOrder - 1) * timeTrialReplayPresentation.visualStartIntervalSeconds +
            left.rideWindowSeconds *
              timeTrialReplayPresentation.splitElapsedFraction) -
            ((right.startOrder - 1) * timeTrialReplayPresentation.visualStartIntervalSeconds +
              right.rideWindowSeconds *
                timeTrialReplayPresentation.splitElapsedFraction) ||
          left.startOrder - right.startOrder
      )
      .forEach((unit) => {
        const splitTime = Number(unit.splitTimeSeconds ?? 0)
        const splitGap =
          bestSplitSoFar === null ? 0 : Math.max(0, splitTime - bestSplitSoFar)
        const isNewBest = bestSplitSoFar === null || splitTime < bestSplitSoFar

        splitArrivals.push({ label: unit.label, time: splitTime })
        splitArrivals.sort(
          (left, right) => left.time - right.time || left.label.localeCompare(right.label)
        )

        if (isNewBest) bestSplitSoFar = splitTime

        const currentLeaderTime = splitArrivals[0]?.time ?? splitTime
        const liveTopThree = splitArrivals
          .slice(0, 3)
          .map((entry, index) =>
            `${index + 1}. ${entry.label} ${
              index === 0
                ? '0s'
                : `+${formatGapValue(entry.time - currentLeaderTime)}`
            }`
          )
          .join(' · ')

        commentary.push({
          id: `${unit.id}:split`,
          progress: timeTrialReplayPresentation.splitDistanceFraction,
          kilometre: splitDistanceKm,
          raceSecond:
            (unit.startOrder - 1) *
              timeTrialReplayPresentation.visualStartIntervalSeconds +
            unit.rideWindowSeconds *
              timeTrialReplayPresentation.splitElapsedFraction,
          title: isNewBest
            ? 'New leader at the time check'
            : 'Time check',
          description: isNewBest
            ? `${unit.label} sets the new best midpoint time: ${formatRaceClock(splitTime)}. Live check: ${liveTopThree}.`
            : `${unit.label} reaches the midpoint in ${formatRaceClock(splitTime)} · +${formatGapValue(splitGap)}. Live check: ${liveTopThree}.`,
        })
      })

    let bestFinishSoFar: number | null = null
    const finishArrivals: Array<{ label: string; time: number }> = []
    enrichedUnits
      .filter((unit) => unit.finalTimeSeconds !== null)
      .slice()
      .sort(
        (left, right) =>
          ((left.startOrder - 1) * timeTrialReplayPresentation.visualStartIntervalSeconds +
            left.rideWindowSeconds) -
            ((right.startOrder - 1) * timeTrialReplayPresentation.visualStartIntervalSeconds +
              right.rideWindowSeconds) ||
          left.startOrder - right.startOrder
      )
      .forEach((unit) => {
        const finishTime = Number(unit.finalTimeSeconds ?? 0)
        const finishGap =
          bestFinishSoFar === null
            ? 0
            : Math.max(0, finishTime - bestFinishSoFar)
        const isNewLeader = bestFinishSoFar === null || finishTime < bestFinishSoFar

        finishArrivals.push({ label: unit.label, time: finishTime })
        finishArrivals.sort(
          (left, right) => left.time - right.time || left.label.localeCompare(right.label)
        )

        if (isNewLeader) bestFinishSoFar = finishTime

        const currentLeaderTime = finishArrivals[0]?.time ?? finishTime
        const livePlace =
          finishArrivals.findIndex(
            (entry) => entry.label === unit.label && entry.time === finishTime
          ) + 1
        const liveTopThree = finishArrivals
          .slice(0, 3)
          .map((entry, index) =>
            `${index + 1}. ${entry.label} ${
              index === 0
                ? '0s'
                : `+${formatGapValue(entry.time - currentLeaderTime)}`
            }`
          )
          .join(' · ')

        commentary.push({
          id: `${unit.id}:finish`,
          progress: 1,
          kilometre: input.stage.distanceKm,
          raceSecond:
            (unit.startOrder - 1) *
              timeTrialReplayPresentation.visualStartIntervalSeconds +
            unit.rideWindowSeconds,
          title: isNewLeader
            ? 'New leader at the finish'
            : 'Rider finishes',
          description: isNewLeader
            ? `${unit.label} stops the clock in ${formatRaceClock(finishTime)} and takes the live lead. Live finish: ${liveTopThree}.`
            : `${unit.label} finishes in ${formatRaceClock(finishTime)}, live place ${livePlace}, +${formatGapValue(finishTime - currentLeaderTime)}. Live finish: ${liveTopThree}.`,
        })
      })

    const stateOrder = {
      finished: 0,
      on_course: 1,
      waiting: 2,
    } as const

    const orderedUnits = enrichedUnits.slice().sort((left, right) => {
      if (left.state === 'finished' && right.state === 'finished') {
        return (
          Number(left.liveRank ?? Number.MAX_SAFE_INTEGER) -
            Number(right.liveRank ?? Number.MAX_SAFE_INTEGER) ||
          left.startOrder - right.startOrder
        )
      }

      if (left.state !== right.state) {
        return stateOrder[left.state] - stateOrder[right.state]
      }

      if (left.state === 'on_course' && right.state === 'on_course') {
        return (
          right.courseProgressFraction - left.courseProgressFraction ||
          left.startOrder - right.startOrder
        )
      }

      return left.startOrder - right.startOrder
    })

    return {
      splitDistanceKm,
      units: orderedUnits,
      splitStandings,
      commentary: commentary.sort(
        (left, right) =>
          right.raceSecond - left.raceSecond ||
          right.kilometre - left.kilometre ||
          right.id.localeCompare(left.id)
      ),
    }
  }, [
    input,
    isIndividualTimeTrialReplay,
    isTeamTimeTrialReplay,
    isTimeTrialReplay,
    participantRiderLookup,
    preStageStandingByRiderId,
    preStageStandingByTeamId,
    result,
    timeTrialReplayPresentation,
    visibleRiderRows,
  ])

  const timeTrialProfileMarkers = useMemo<StageProfileReplayEntityMarker[]>(
    () =>
      timeTrialReplayContext.units
        .filter((unit) => unit.state === 'on_course')
        .map((unit) => ({
          id: unit.id,
          label: unit.label,
          progressPercent: unit.courseProgressFraction * 100,
          startOrder: unit.startOrder,
          highlighted: unit.highlight,
          topLabel:
            unit.splitPassed &&
            unit.splitGapSeconds !== null &&
            (unit.splitRank ?? Number.MAX_SAFE_INTEGER) <= 10
              ? unit.splitGapSeconds === 0
                ? '0s'
                : `+${formatGapValue(unit.splitGapSeconds)}`
              : null,
          topLabelColor:
            unit.splitPassed && unit.splitGapSeconds !== null
              ? unit.splitGapSeconds === 0
                ? '#15803d'
                : '#dc2626'
              : undefined,
          tooltipTitle: unit.label,
          tooltipCountryCode:
            isTeamTimeTrialReplay ? null : unit.countryCode,
          tooltipLines: isTeamTimeTrialReplay
            ? [
                unit.secondaryLabel,
                `Current team classification: ${unit.classificationRank === null ? '—' : `#${unit.classificationRank}`}`,
                `Start order: #${unit.startOrder}`,
                `Distance: ${formatKm(input?.stage.distanceKm ? input.stage.distanceKm * unit.courseProgressFraction : 0)}`,
              ]
            : [
                `Team: ${unit.secondaryLabel}`,
                `Current GC: ${unit.classificationRank === null ? '—' : `#${unit.classificationRank}`}`,
                `Start order: #${unit.startOrder}`,
                `Distance: ${formatKm(input?.stage.distanceKm ? input.stage.distanceKm * unit.courseProgressFraction : 0)}`,
              ],
        })),
    [input?.stage.distanceKm, isTeamTimeTrialReplay, timeTrialReplayContext.units]
  )

  const commentary = useMemo((): UniversalShadowCommentaryItem[] => {
    if (!input || !result) return []

    const riderNames = new Map(
      input.riders.map(
        (rider) =>
          [
            rider.riderId,
            rider.snapshot.displayName?.trim() || rider.riderId,
          ] as const
      )
    )
    const teamNames = new Map(
      input.teams.map(
        (team) =>
          [
            team.teamId,
            team.snapshot.teamName?.trim() || team.teamId,
          ] as const
      )
    )

    return result.replayTimeline.checkpoints.flatMap((checkpoint) =>
      checkpoint.commentary.map((entry) => {
        let description = entry.description
        entry.riderIds.forEach((riderId) => {
          description = description.split(riderId).join(
            riderNames.get(riderId) ?? riderId
          )
        })
        entry.teamIds.forEach((teamId) => {
          description = description.split(teamId).join(
            teamNames.get(teamId) ?? teamId
          )
        })

        const elapsedFraction =
          getTerrainAwareElapsedProgressFractionForDistance(
            checkpoint.raceProgress.fraction,
            terrainReplayTimingModel
          )

        const authoritativeRaceSecond =
          checkpoint.raceProgress.authoritativeRaceSecond

        return {
          id: entry.commentaryId,
          progress: checkpoint.raceProgress.fraction,
          kilometre: checkpoint.raceProgress.kmFromStart,
          raceSecond:
            typeof authoritativeRaceSecond === 'number' &&
            Number.isFinite(authoritativeRaceSecond)
              ? authoritativeRaceSecond
              : durationSeconds * elapsedFraction,
          title: entry.title,
          description,
        }
      })
    )
  }, [durationSeconds, input, result, terrainReplayTimingModel])
  const roadCommentaryForDisplay = useMemo(() => {
    const compacted: typeof commentary = []
    let crackCluster: typeof commentary = []

    const flushCrackCluster = () => {
      if (crackCluster.length === 0) return
      if (crackCluster.length === 1) {
        compacted.push(crackCluster[0])
        crackCluster = []
        return
      }

      const first = crackCluster[0]
      const last = crackCluster[crackCluster.length - 1]
      const riderCount = crackCluster.reduce((sum, event) => {
        const match = event.description.match(/^(\d+)\s+riders?/i)
        return sum + (match ? Number(match[1]) : 1)
      }, 0)
      const gradientMatch = last.description.match(/on the ([0-9.]+)% climb/i)
      const gradientText = gradientMatch
        ? ` on the ${gradientMatch[1]}% climb`
        : ' on this climb section'

      compacted.push({
        ...last,
        id: `${first.id}|cluster|${last.id}`,
        title: 'Riders crack on the climb',
        description: `${riderCount} riders can no longer hold the main group${gradientText} between ${formatKm(
          first.kilometre
        )} and ${formatKm(last.kilometre)}.`,
      })
      crackCluster = []
    }

    commentary.forEach((event) => {
      if (event.title !== 'Riders crack on the climb') {
        flushCrackCluster()
        compacted.push(event)
        return
      }

      const clusterStartKm = crackCluster[0]?.kilometre
      if (
        clusterStartKm !== undefined &&
        event.kilometre - clusterStartKm > 1.5
      ) {
        flushCrackCluster()
      }
      crackCluster.push(event)
    })
    flushCrackCluster()

    return compacted
  }, [commentary])

  const visibleCommentary =
    replayProgress <= 0
      ? []
      : isTimeTrialReplay
        ? timeTrialReplayContext.commentary
            .filter(
              (event) =>
                event.raceSecond <= currentReplayDisplaySecond + 0.000001
            )
            .sort(
              (left, right) =>
                right.raceSecond - left.raceSecond ||
                right.kilometre - left.kilometre ||
                right.id.localeCompare(left.id)
            )
        : roadCommentaryForDisplay
            .filter(
              (event) =>
                event.progress <= distanceReplayProgress + 0.000001
            )
            .sort(
              (left, right) =>
                right.progress - left.progress ||
                right.kilometre - left.kilometre ||
                right.id.localeCompare(left.id)
            )

  const effectiveStagePoints = useMemo(
    () =>
      buildUniversalStagePointDefinitions(
        stage,
        profile,
        Math.max(
          1,
          Number(profile?.distance_km ?? stage.distance_km ?? 1)
        )
      ),
    [profile, stage]
  )

  const pointResults = useMemo(
    () =>
      input && result
        ? buildUniversalReplayPointResults(
            effectiveStagePoints,
            input,
            currentFrame,
            result
          )
        : [],
    [currentFrame, effectiveStagePoints, input, result]
  )

  const shadowStageResults = useMemo(
    () =>
      input && result && resultsVisible
        ? buildUniversalShadowStageResults(input, result, pointResults)
        : [],
    [input, pointResults, result, resultsVisible]
  )

  const shadowClassifications = useMemo(
    () =>
      input && resultsVisible
        ? buildUniversalShadowClassifications(
            input,
            shadowStageResults,
            participantTeams
          )
        : [],
    [input, participantTeams, resultsVisible, shadowStageResults]
  )

  useEffect(() => {
    if (
      !resultsVisible ||
      !input ||
      !result ||
      shadowStageResults.length === 0
    ) {
      return
    }

    onShadowPreview?.({
      stageId: stage.id,
      rows: shadowStageResults,
      pointRows: pointResults,
      classifications: shadowClassifications,
      leaderSnapshot: {
        source: 'universal_shadow_preview',
        readOnly: true,
        phase6FinishResolutionActive: true,
        finishMode: result.finishResolution.finishMode,
        finishModelVersion: result.finishResolution.modelVersion,
        winnerRiderId: result.finishResolution.winnerRiderId,
        winnerTeamId: result.finishResolution.winnerTeamId,
        synchronized:
          result.intermediatePointFinalization.synchronization.synchronized,
      },
    })
  }, [
    input,
    onShadowPreview,
    pointResults,
    result,
    resultsVisible,
    shadowClassifications,
    shadowStageResults,
    stage.id,
  ])

  const replayWeather = useMemo(() => {
    const weather =
      profile?.stage_weather ??
      profile?.weather_snapshot ??
      stage.weather_snapshot ??
      {}
    const temperature = universalOptionalNumber(
      weather.avg_temp_c ??
        weather.average_temp_c ??
        weather.temperature_c ??
        weather.temp_c
    )
    const wind = universalOptionalNumber(
      weather.avg_wind_kmh ?? weather.wind_kmh
    )
    const rain = universalOptionalNumber(
      weather.avg_precip_mm ?? weather.precipitation_mm ?? weather.rain_mm
    )
    const rainChance = universalOptionalNumber(
      weather.rain_probability_percent ?? weather.rain_probability_pct
    )

    return {
      temperature:
        temperature === null ? '—' : `${temperature.toFixed(1)}°C`,
      wind: wind === null ? '—' : `${wind.toFixed(0)} km/h`,
      rain: rain !== null
        ? `${rain.toFixed(1)} mm`
        : rainChance !== null
          ? `${Math.max(0, Math.min(100, rainChance)).toFixed(0)}% chance`
          : '—',
    }
  }, [profile, stage.weather_snapshot])

  const chartPoints: BackendStageProfilePoint[] = useMemo(() => {
    const authoritativePoints = profile?.profile_points?.length
      ? profile.profile_points
      : [
          { km: 0, elevation: 0 },
          { km: Math.max(1, Number(stage.distance_km ?? 1)), elevation: 0 },
        ]

    return getDisplayOnlyStageProfilePoints(
      stage.id,
      authoritativePoints,
      stage.terrain_type
    )
  }, [profile, stage.id, stage.distance_km])

  const chartMarkers = useMemo(() => {
    if (profile?.route_markers?.length) return profile.route_markers

    const distanceKm = Math.max(1, Number(stage.distance_km ?? 1))

    return [
      { type: 'start', km: 0, label: trRaceDetail('stage.start'), category: null },
      ...effectiveStagePoints
        .filter((point) =>
          [
            'INTERMEDIATE_SPRINT',
            'BONUS_SPRINT',
            'KOM',
          ].includes(String(point.point_type).toUpperCase())
        )
        .map((point) => ({
          type: String(point.point_type).toLowerCase(),
          km: Number(point.km_from_start),
          label: getLocalizedRouteMarkerLabel(point.name, point.point_type),
          category: point.kom_category ?? null,
        })),
      {
        type: 'finish',
        km: distanceKm,
        label: trRaceDetail('stage.finish'),
        category: null,
      },
    ]
  }, [effectiveStagePoints, profile, stage.distance_km])

  function togglePlayback() {
    if (replayControlsLocked) return

    if (replayProgress >= 1) {
      setReplayProgress(0)
    }

    setPlaying((value) => !value)
  }

  function finishReplay() {
    if (replayControlsLocked) return
    setPlaying(false)
    setReplayProgress(1)
  }

  function restartReplay() {
    if (replayControlsLocked) return
    setPlaying(false)
    setReplayProgress(0)
  }

  return (
    <div className="min-h-screen bg-slate-50 p-3 sm:p-4 lg:p-6">
      <div className="mb-4 flex flex-wrap items-center gap-4">
        <button
          type="button"
          onClick={onClose}
          className="text-sm font-medium text-slate-600 hover:text-slate-900"
        >
          ← Back
        </button>
      </div>

      <div className="mx-auto flex min-h-[calc(100vh-7rem)] max-w-[1500px] flex-col overflow-hidden rounded-3xl bg-white shadow-xl">
        <div className="grid grid-cols-1 gap-4 border-b border-slate-200 px-5 py-3 xl:grid-cols-[minmax(0,1fr)_auto] xl:items-start">
          <div className="min-w-0">
            <div className="text-xs font-semibold uppercase tracking-[0.18em] text-red-700">
              {t('replay.title')}
            </div>

            <div className="mt-1 flex min-w-0 items-center gap-2">
              <RaceTitleFlag
                code={
                  race.country_code ||
                  stage.host_country_code ||
                  'ME'
                }
              />
              <h1 className="min-w-0 truncate text-xl font-semibold text-slate-950">
                {race.name}
              </h1>
            </div>

            <div className="mt-1 text-sm text-slate-500">
              Stage {stage.stage_number} ·{' '}
              {stage.name || formatStageRoute(stage)}
            </div>

            <div className="mt-1 break-words text-sm text-slate-500">
              {profile?.route_label ||
                stage.route_label ||
                formatStageRoute(stage)}
            </div>
          </div>

          <div className="flex shrink-0 flex-wrap items-start justify-start gap-3 xl:justify-self-end">
            <div className="w-full rounded-2xl border border-slate-200 bg-white px-4 py-3 shadow-sm sm:w-auto sm:min-w-[205px]">
              <div className="text-[11px] font-semibold uppercase tracking-[0.18em] text-slate-500">
                {t('weather.title')}
              </div>

              <div className="mt-2 grid grid-cols-3 gap-4">
                <div>
                  <div className="text-[10px] uppercase tracking-wide text-slate-400">
                    Temp
                  </div>
                  <div className="mt-0.5 whitespace-nowrap text-xs font-semibold text-slate-800">
                    {replayWeather.temperature}
                  </div>
                </div>

                <div>
                  <div className="text-[10px] uppercase tracking-wide text-slate-400">
                    {t('weather.wind')}
                  </div>
                  <div className="mt-0.5 whitespace-nowrap text-xs font-semibold text-slate-800">
                    {replayWeather.wind}
                  </div>
                </div>

                <div>
                  <div className="text-[10px] uppercase tracking-wide text-slate-400">
                    {t('weather.rain')}
                  </div>
                  <div className="mt-0.5 whitespace-nowrap text-xs font-semibold text-slate-800">
                    {replayWeather.rain}
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div className="flex min-h-0 flex-1 flex-col gap-4 overflow-auto p-4 sm:p-5">
          {result &&
          !result.intermediatePointFinalization.synchronization.synchronized ? (
            <div className="rounded-2xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800">
              Intermediate-point replay synchronization failed. One or more configured
              sprint/KOM points is missing a battle, replay event, commentary
              entry, cost, or unique ledger result.
            </div>
          ) : null}

          {input && result && currentFrame ? (
            <>
              <section className="shrink-0 rounded-3xl border border-slate-200 bg-slate-50 p-4 shadow-sm">
                <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
                  <div className="flex flex-wrap items-center gap-2">
                    <div className="text-sm font-semibold text-slate-950">
                      {t('replay.profile')}
                    </div>
                    {liveReplayActive ? (
                      <span className="inline-flex items-center gap-1.5 rounded-full border border-red-200 bg-red-50 px-2.5 py-1 text-[10px] font-bold uppercase tracking-[0.12em] text-red-700">
                        <span className="h-2 w-2 rounded-full bg-red-600" />
                        LIVE · 1×
                      </span>
                    ) : null}
                  </div>

                  <div className="flex flex-wrap items-center gap-2">
                    <button
                      type="button"
                      onClick={togglePlayback}
                      disabled={replayControlsLocked}
                      className={
                        isTimeTrialReplay
                          ? `rounded-full px-4 py-2 text-xs font-semibold text-white ${
                              replaySpeedLocked
                                ? 'cursor-not-allowed bg-red-600'
                                : 'bg-slate-950'
                            }`
                          : `rounded-full px-3 py-1.5 text-[10px] font-semibold text-white ${
                              replaySpeedLocked
                                ? 'cursor-not-allowed bg-red-600'
                                : 'bg-slate-950'
                            }`
                      }
                    >
                      {liveReplayActive
                        ? 'LIVE · 1×'
                        : replayPublicationRetrying
                          ? 'Publication retrying'
                          : replayFinalizing
                            ? 'Finalizing'
                            : replayPublicationError && !replayResultsVisible
                              ? 'Publication error'
                              : playing
                                ? 'Pause'
                                : 'Play'}
                    </button>

                    {[1, 2, 4, 8].map((value) => (
                      <button
                        key={value}
                        type="button"
                        onClick={() => {
                          if (replayControlsLocked) return
                          setPlaybackSpeed(
                            value as 1 | 2 | 4 | 8
                          )
                        }}
                        disabled={replayControlsLocked}
                        className={`rounded-full border ${
                          isTimeTrialReplay
                            ? 'px-3 py-2 text-xs'
                            : 'px-2.5 py-1.5 text-[10px]'
                        } font-semibold disabled:cursor-not-allowed disabled:opacity-40 ${
                          playbackSpeed === value
                            ? 'border-slate-950 bg-slate-950 text-white'
                            : 'border-slate-200 bg-white text-slate-600'
                        }`}
                      >
                        {value}x
                      </button>
                    ))}

                    <button
                      type="button"
                      onClick={finishReplay}
                      disabled={replayControlsLocked}
                      className={
                        isTimeTrialReplay
                          ? 'rounded-full border border-slate-200 bg-white px-3 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40'
                          : 'rounded-full border border-slate-200 bg-white px-2.5 py-1.5 text-[10px] font-semibold text-slate-600 hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40'
                      }
                    >
                      Finish replay
                    </button>

                    <button
                      type="button"
                      onClick={restartReplay}
                      disabled={replayControlsLocked || replayProgress <= 0}
                      className={
                        isTimeTrialReplay
                          ? 'rounded-full border border-slate-200 bg-white px-3 py-2 text-xs font-semibold text-slate-600 hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40'
                          : 'rounded-full border border-slate-200 bg-white px-2.5 py-1.5 text-[10px] font-semibold text-slate-600 hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40'
                      }
                    >
                      {t('replay.restart')}
                    </button>

                    <div
                      className={
                        isTimeTrialReplay
                          ? 'w-10 text-right text-xs font-semibold text-slate-500'
                          : 'w-9 text-right text-[10px] font-semibold text-slate-500'
                      }
                    >
                      {Math.round((isTimeTrialReplay ? replayProgress : distanceReplayProgress) * 100)}%
                    </div>
                  </div>
                </div>

                {replayPublicationRetrying ? (
                  <div className="mb-3 rounded-2xl border border-amber-200 bg-amber-50 px-4 py-3 text-xs text-amber-900">
                    <div className="font-semibold">Official results publication was delayed. Automatic server retry is active.</div>
                    <div className="mt-1 break-words font-mono text-[11px] text-amber-800">
                      {replayPublicationError}
                    </div>
                  </div>
                ) : replayFinalizing ? (
                  <div className="mb-3 rounded-2xl border border-slate-200 bg-white px-4 py-3 text-xs font-semibold text-slate-600">
                    Finalizing official results…
                  </div>
                ) : replayPublicationError && !replayResultsVisible ? (
                  <div className="mb-3 rounded-2xl border border-red-200 bg-red-50 px-4 py-3 text-xs text-red-800">
                    <div className="font-semibold">Official results publication needs server retry.</div>
                    <div className="mt-1 break-words font-mono text-[11px]">
                      {replayPublicationError}
                    </div>
                  </div>
                ) : null}

                <StageProfileChart
                  points={chartPoints}
                  markers={chartMarkers}
                  distanceKm={input.stage.distanceKm}
                  terrainType={input.stage.terrainType}
                  mountainClimbs={profile?.mountain_climbs ?? []}
                  replayProgressPercent={
                    isTimeTrialReplay ? null : distanceReplayProgress * 100
                  }
                  replayEntityMarkers={
                    isTimeTrialReplay ? timeTrialProfileMarkers : []
                  }
                  replayEntityMarkerStyle={
                    isTimeTrialReplay ? 'line' : 'badge'
                  }
                  auxiliaryMarkers={
                    isTimeTrialReplay
                      ? [
                          {
                            id: 'tt-time-check',
                            km: timeTrialReplayContext.splitDistanceKm,
                            label: 'Time check',
                            color: '#16a34a',
                          },
                        ]
                      : []
                  }
                  compact
                  roadReplayCompactUi={!isTimeTrialReplay}
                  minimumVerticalSpanOverride={getDisplayOnlyProfileMinimumVerticalSpan(
                    input.stage.terrainType
                  )}
                />

                {isTimeTrialReplay ? (
                  <div className="mt-3 space-y-2 text-[11px] font-semibold">
                    <div className="flex flex-wrap items-center gap-2">
                      <span className="rounded-full border border-sky-200 bg-sky-50 px-3 py-1 text-sky-800">
                        On course {timeTrialReplayPresentation.onCourseCount}
                      </span>
                      <span className="rounded-full border border-slate-200 bg-white px-3 py-1 text-slate-600">
                        Waiting {timeTrialReplayPresentation.waitingCount}
                      </span>
                      <span className="rounded-full border border-emerald-200 bg-emerald-50 px-3 py-1 text-emerald-800">
                        Finished {timeTrialReplayPresentation.finishedCount}
                      </span>
                      <span className="rounded-full border border-emerald-200 bg-white px-3 py-1 text-emerald-700">
                        Time check · {formatKm(timeTrialReplayContext.splitDistanceKm)}
                      </span>
                      <span className="text-slate-500">
                        Compressed replay starts · {timeTrialReplayPresentation.visualStartIntervalSeconds.toFixed(1)}s apart
                      </span>
                    </div>

                    {timeTrialReplayContext.splitStandings.length > 0 ? (
                      <div className="flex flex-wrap items-center gap-2">
                        {timeTrialReplayContext.splitStandings.map((entry, index) => (
                          <span
                            key={entry.id}
                            className={`rounded-full border px-3 py-1 ${
                              index === 0
                                ? 'border-emerald-200 bg-emerald-50 text-emerald-800'
                                : 'border-red-200 bg-red-50 text-red-700'
                            }`}
                          >
                            {index === 0
                              ? `${entry.label} 0s`
                              : `${entry.label} +${formatGapValue(entry.gapSeconds)}`}
                          </span>
                        ))}
                      </div>
                    ) : (
                      <div className="text-slate-500">
                        The live time check activates once the first rider reaches halfway.
                      </div>
                    )}
                  </div>
                ) : null}
              </section>

              <section className="grid min-h-[430px] gap-4 xl:grid-cols-[minmax(0,0.95fr)_minmax(0,1.05fr)]">
                <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white">
                  <div className="border-b border-slate-200 bg-slate-50 px-4 py-3 text-xs font-semibold uppercase tracking-[0.16em] text-slate-500">
                    {t('replay.liveCommentary')}
                  </div>

                  <div className="max-h-[430px] divide-y divide-slate-100 overflow-auto">
                    {visibleCommentary.length === 0 ? (
                      <div className="px-4 py-8 text-sm text-slate-500">
                        {liveReplayActive
                          ? 'Live commentary is running automatically.'
                          : 'Press Play to start replay commentary.'}
                      </div>
                    ) : (
                      visibleCommentary.map((event) => (
                        <article
                          key={event.id}
                          className="grid grid-cols-[82px_minmax(0,1fr)] gap-3 px-4 py-3 text-sm"
                        >
                          <div>
                            <div className="font-semibold text-slate-500">
                              {formatKm(event.kilometre)}
                            </div>
                            <div className="mt-0.5 text-xs text-slate-400">
                              {formatRaceClock(event.raceSecond)}
                            </div>
                          </div>

                          <div>
                            <div className="font-semibold text-slate-950">
                              {event.title}
                            </div>
                            <p className="mt-1 leading-5 text-slate-600">
                              <ReplayCommentaryDescription event={event} />
                            </p>
                          </div>
                        </article>
                      ))
                    )}
                  </div>
                </div>

                <aside className="overflow-hidden rounded-3xl border border-slate-200 bg-slate-50">
                  <div className="flex items-center justify-between gap-3 border-b border-slate-200 bg-white px-4 py-3">
                    <div className="text-xs font-semibold uppercase tracking-[0.16em] text-slate-500">
                      {resultsVisible
                        ? 'Final stage result · riders'
                        : isIndividualTimeTrialReplay
                          ? 'Time trial · riders'
                          : isTeamTimeTrialReplay
                            ? 'Time trial · teams'
                            : 'Stage standing · riders'}
                    </div>
                    <div className="text-xs font-semibold text-slate-500">
                      {resultsVisible && winnerOfficialTimeSeconds !== null
                        ? `Winner ${formatRaceClock(winnerOfficialTimeSeconds)}`
                        : formatRaceClock(currentReplayDisplaySecond)}
                    </div>
                  </div>

                  <div className="max-h-[430px] overflow-auto">
                    {isTimeTrialReplay && !resultsVisible ? (
                      <div className="min-w-[850px]">
                        <div className="grid grid-cols-[52px_68px_190px_58px_100px_150px_100px_82px] gap-1.5 border-b border-slate-200 bg-slate-100 px-2.5 py-2 text-[10px] font-semibold uppercase tracking-[0.10em] text-slate-500">
                          <div className="text-center">Start</div>
                          <div className="text-center">Status</div>
                          <div>Rider / team</div>
                          <div className="text-center">GC Pos.</div>
                          <div className="text-right">GC Time</div>
                          <div>Energy</div>
                          <div className="text-right">Time</div>
                          <div className="text-right">Gap</div>
                        </div>

                        {timeTrialReplayContext.units.map((unit) => {
                          const distanceKm =
                            input.stage.distanceKm * unit.courseProgressFraction
                          const statusLabel =
                            unit.state === 'waiting'
                              ? 'WAIT'
                              : unit.state === 'on_course'
                                ? 'COURSE'
                                : 'FIN'
                          const statusClass =
                            unit.state === 'waiting'
                              ? 'border-slate-200 bg-slate-100 text-slate-600'
                              : unit.state === 'on_course'
                                ? 'border-sky-200 bg-sky-100 text-sky-800'
                                : 'border-emerald-200 bg-emerald-100 text-emerald-800'
                          const gapLabel =
                            unit.state === 'finished'
                              ? unit.liveGapSeconds === 0
                                ? '0s'
                                : `+${formatGapValue(unit.liveGapSeconds)}`
                              : unit.splitPassed && unit.splitGapSeconds !== null
                                ? unit.splitGapSeconds === 0
                                  ? '0s'
                                  : `+${formatGapValue(unit.splitGapSeconds)}`
                                : '—'
                          const gapClass =
                            unit.state === 'finished'
                              ? unit.liveGapSeconds === 0
                                ? 'text-emerald-700'
                                : 'text-red-600'
                              : unit.splitPassed && unit.splitGapSeconds !== null
                                ? unit.splitGapSeconds === 0
                                  ? 'text-emerald-700'
                                  : 'text-red-600'
                                : 'text-slate-400'

                          return (
                            <div
                              key={unit.id}
                              className="grid grid-cols-[52px_68px_190px_58px_100px_150px_100px_82px] items-center gap-1.5 border-b border-slate-100 bg-white px-2.5 py-2.5 text-xs"
                            >
                              <div className="text-center">
                                <div className="font-semibold text-slate-700">#{unit.startOrder}</div>
                                <div className="mt-0.5 text-[10px] text-slate-400">
                                  {unit.liveRank !== null ? `P${unit.liveRank}` : '—'}
                                </div>
                              </div>

                              <div className="flex justify-center">
                                <span
                                  className={`rounded-full border px-2.5 py-1 text-[9px] font-bold ${statusClass}`}
                                >
                                  {statusLabel}
                                </span>
                              </div>

                              <div className="min-w-0">
                                <div className="flex min-w-0 items-center gap-2">
                                  {isIndividualTimeTrialReplay ? (
                                    <SmallCountryFlag code={unit.countryCode} />
                                  ) : null}
                                  {isIndividualTimeTrialReplay && unit.riderIds[0] ? (
                                    <ReplayRiderNameHover
                                      key={unit.riderIds[0]} riderId={unit.riderIds[0]} name={unit.label}
                                      countryCode={unit.countryCode} teamName={unit.secondaryLabel}
                                      participant={participantRiderLookup.get(unit.riderIds[0])}
                                      preStage={preStageStandingByRiderId[unit.riderIds[0]]}
                                    />
                                  ) : (
                                    <span className="truncate font-semibold text-slate-950">{unit.label}</span>
                                  )}
                                </div>
                                <div className="mt-0.5 truncate text-[11px] text-slate-500">
                                  {unit.secondaryLabel}
                                </div>
                              </div>

                              <div className="text-center font-semibold text-slate-700">
                                {unit.classificationRank === null
                                  ? '—'
                                  : `#${unit.classificationRank}`}
                              </div>

                              <div className="text-right font-semibold text-slate-700">
                                {unit.classificationTimeSeconds === null
                                  ? '—'
                                  : formatRaceClock(unit.classificationTimeSeconds)}
                              </div>

                              <div className="space-y-1">
                                <div className="flex items-center gap-1.5">
                                  <div className="h-1.5 min-w-0 flex-1 overflow-hidden rounded-full bg-red-100">
                                    <div
                                      className="h-full rounded-full bg-red-500"
                                      style={{
                                        width: `${universalClamp(
                                          unit.startEnergy,
                                          0,
                                          100
                                        )}%`,
                                      }}
                                    />
                                  </div>
                                  <span className="w-7 text-right text-[9px] font-semibold text-red-700">
                                    {Math.round(unit.startEnergy)}%
                                  </span>
                                </div>

                                <div className="flex items-center gap-1.5">
                                  <div className="h-1.5 min-w-0 flex-1 overflow-hidden rounded-full bg-emerald-100">
                                    <div
                                      className="h-full rounded-full bg-emerald-500"
                                      style={{
                                        width: `${universalClamp(
                                          unit.currentEnergy,
                                          0,
                                          100
                                        )}%`,
                                      }}
                                    />
                                  </div>
                                  <span className="w-7 text-right text-[9px] font-semibold text-emerald-700">
                                    {Math.round(unit.currentEnergy)}%
                                  </span>
                                </div>
                              </div>

                              <div className="text-right">
                                <div className="font-semibold text-slate-700">
                                  {unit.state === 'waiting'
                                    ? '—'
                                    : unit.state === 'finished'
                                      ? formatRaceClock(unit.finalTimeSeconds)
                                      : formatRaceClock(unit.elapsedTimeSeconds)}
                                </div>
                                <div className="mt-0.5 text-[10px] text-slate-400">
                                  {unit.state === 'waiting'
                                    ? t('replay.startsIn', { time: formatRaceClock(unit.countdownSeconds) })
                                    : unit.state === 'finished'
                                      ? 'Finished'
                                      : `${formatKm(distanceKm)} · ${Math.round(
                                          unit.courseProgressFraction * 100
                                        )}%`}
                                </div>
                              </div>

                              <div className="text-right">
                                <div className={`font-semibold ${gapClass}`}>
                                  {gapLabel}
                                </div>
                                <div className="mt-0.5 text-[10px] text-slate-400">
                                  {unit.state === 'finished'
                                    ? 'Finish'
                                    : unit.splitPassed
                                      ? 'Time check'
                                      : unit.state === 'on_course'
                                        ? 'Before check'
                                        : 'Waiting'}
                                </div>
                              </div>
                            </div>
                          )
                        })}
                      </div>
                    ) : (
                      <div className="w-full min-w-[600px]">
                        <div className="grid grid-cols-[38px_96px_minmax(140px,1fr)_128px_76px_142px] items-center gap-0 border-b border-slate-200 bg-slate-100 px-2.5 py-2 text-[9px] font-semibold uppercase tracking-[0.08em] text-slate-500">
                          <div className="px-1 text-center">Pos.</div>
                          <div className="border-l border-slate-200 px-2 text-center">Group</div>
                          <div className="border-l border-slate-200 px-2.5">Rider</div>
                          <div className="border-l border-slate-200 px-2.5">Energy</div>
                          <div className="border-l border-slate-200 px-2 text-right">{t('results.stageResultColumn')}</div>
                          <div className="border-l border-slate-200 px-2.5">General classification</div>
                        </div>

                        {participatingRoadRiderRows.map((row) => {
                          const preStage =
                            preStageStandingByRiderId[row.riderId] ?? null

                          return (
                            <div
                              key={row.riderId}
                              className="grid grid-cols-[38px_96px_minmax(140px,1fr)_128px_76px_142px] items-center gap-0 border-b border-slate-100 bg-white px-2.5 py-2.5 text-xs"
                            >
                              <div className="px-1 text-center font-semibold text-slate-500">
                                {replayProgress <= 0 || row.position === null
                                  ? '—'
                                  : row.position}
                              </div>

                              <div className="flex min-w-0 flex-col items-center justify-center gap-1 border-l border-slate-200 px-1">
                                <span
                                  className={`rounded-full px-3 py-1 text-[10px] font-bold text-white ${getUniversalReplayGroupBadgeClass(
                                    row.displayCode,
                                    row.colorKey
                                  )}`}
                                  title={row.groupLabel}
                                >
                                  {getUniversalReplayGroupBadge(
                                    row.displayCode
                                  )}
                                </span>
                                {row.groupLabel !== row.displayCode &&
                                row.groupLabel !== 'Peloton' ? (
                                  <span
                                    className="max-w-[88px] truncate text-center text-[8px] font-semibold leading-3 text-slate-500"
                                    title={row.groupLabel}
                                  >
                                    {row.groupLabel}
                                  </span>
                                ) : null}
                              </div>

                              <div className="min-w-0 border-l border-slate-200 px-2.5">
                                <div className="flex min-w-0 items-center gap-1.5">
                                  <SmallCountryFlag
                                    code={row.countryCode}
                                  />
                                  <ReplayRiderNameHover
                                    key={row.riderId} riderId={row.riderId} name={row.riderName}
                                    countryCode={row.countryCode} teamName={row.teamName}
                                    participant={participantRiderLookup.get(row.riderId)}
                                    preStage={preStage}
                                  />
                                </div>
                                <div className="mt-0.5 truncate text-[10px] text-slate-500">
                                  <CurrentClubName fallbackName={row.teamName}>{row.teamName}</CurrentClubName>
                                </div>
                              </div>

                              <div className="space-y-1 border-l border-slate-200 px-2.5">
                                <div className="flex items-center gap-1">
                                  <div className="h-1.5 min-w-0 flex-1 overflow-hidden rounded-full bg-red-100">
                                    <div
                                      className="h-full rounded-full bg-red-500"
                                      style={{
                                        width: `${universalClamp(
                                          row.startEnergy,
                                          0,
                                          100
                                        )}%`,
                                      }}
                                    />
                                  </div>
                                  <span className="w-6 text-right text-[8px] font-semibold text-red-700">
                                    {Math.round(row.startEnergy)}%
                                  </span>
                                </div>

                                <div className="flex items-center gap-1">
                                  <div className="h-1.5 min-w-0 flex-1 overflow-hidden rounded-full bg-emerald-100">
                                    <div
                                      className="h-full rounded-full bg-emerald-500"
                                      style={{
                                        width: `${
                                          row.energy > 0
                                            ? Math.max(
                                                1,
                                                universalClamp(
                                                  row.energy,
                                                  0,
                                                  100
                                                )
                                              )
                                            : 0
                                        }%`,
                                      }}
                                    />
                                  </div>
                                  <span className="w-6 text-right text-[8px] font-semibold text-emerald-700">
                                    {row.energy > 0 && row.energy < 0.5
                                      ? '<1%'
                                      : `${Math.round(row.energy)}%`}
                                  </span>
                                </div>
                              </div>

                              <div className="border-l border-slate-200 px-2 text-right font-semibold text-slate-600">
                                {replayProgress <= 0
                                  ? '—'
                                  : isRoadReplayWithdrawnStatus(row.status)
                                    ? 'DNF'
                                    : resultsVisible
                                    ? row.status !== 'finished'
                                      ? row.status.toUpperCase()
                                      : row.position === 1
                                        ? 'Winner'
                                        : `+${formatGapValue(row.gapSeconds)}`
                                    : row.gapSeconds <= 0
                                      ? row.position === 1
                                        ? 'Leader'
                                        : 's.t.'
                                      : `+${formatGapValue(
                                          row.gapSeconds
                                        )}`}
                              </div>

                              <div className="min-w-0 border-l border-slate-200 px-2.5 leading-tight">
                                <div className="flex items-center justify-between gap-2 text-[10px] font-semibold text-slate-700">
                                  <span>GC: {preStage?.generalRank ?? '—'}</span>
                                  <span className="text-slate-500">
                                    {preStage
                                      ? formatClassificationGap(
                                          preStage.generalGapSeconds
                                        )
                                      : '—'}
                                  </span>
                                </div>
                                <div className="mt-1 whitespace-nowrap text-[9px] text-slate-500">
                                  KOM {preStage?.mountainPoints ?? 0}
                                  {' · '}SPR {preStage?.sprintPoints ?? 0}
                                </div>
                              </div>
                            </div>
                          )
                        })}
                      </div>
                    )}
                  </div>
                </aside>
              </section>

              <section className="rounded-3xl border border-slate-200 bg-white p-4 shadow-sm">
                <SimpleReplayStagePointsPanel
                  pointResults={pointResults}
                  stagePoints={effectiveStagePoints}
                  currentKm={currentKm}
                />
              </section>
            </>
          ) : loading ? (
            <div className="rounded-2xl bg-white px-4 py-12 text-center text-sm text-slate-500">
              Loading universal engine inputs…
            </div>
          ) : (
            <div className="rounded-2xl bg-white px-4 py-12 text-center text-sm text-slate-500">
              {loadError ?? 'Universal engine calculation is not available for this stage.'}
            </div>
          )}
        </div>
      </div>
    </div>
  )
}

function SimpleRaceReplayPage(props: {
  race: Race
  stage: RaceStage
  participantTeams: RaceParticipantTeam[]
  onClose: () => void
  onShadowPreview?: (preview: RaceStageResultsOverride) => void
}) {
  const { t } = useTranslation('raceDetail')
  return <UniversalRaceReplayPage {...props} />
}


function RaceStageProfilePanel({
  selectedStageId,
  classificationResultsStageId,
  selectedStage,
  race,
  currentGameDate,
  currentClubId,
  viewerClubFamilyIds,
  participantTeams,
  hideLiveResults,
  onOpenReplay,
  reportAction,
  chartOnly = false,
}: {
  selectedStageId: string | null
  classificationResultsStageId: string | null
  selectedStage: RaceStage | null
  race: Race | null
  currentGameDate: string | null
  currentClubId?: string | null
  viewerClubFamilyIds?: string[]
  participantTeams: RaceParticipantTeam[]
  hideLiveResults: boolean
  onOpenReplay: (stage: RaceStage) => void
  reportAction?: React.ReactNode
  chartOnly?: boolean
}) {
  const { t } = useTranslation('raceDetail')
  const [profile, setProfile] = useState<StageProfileDetailPayload | null>(null)
  const [loading, setLoading] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)

  useEffect(() => {
    if (!selectedStageId) {
      setProfile(null)
      setLoading(false)
      setErrorMessage(null)
      return
    }

    let cancelled = false

    async function loadProfile() {
      setLoading(true)
      setErrorMessage(null)

      const { data, error } = await raceDetailReadRpc('get_race_stage_profile_detail_v1', {
        p_stage_id: selectedStageId,
      })

      if (cancelled) return

      if (error) {
        setProfile(null)
        setErrorMessage(error.message)
        setLoading(false)
        return
      }

      setProfile(normalizeStageProfileDetailPayload(data))
      setLoading(false)
    }

    loadProfile()

    return () => {
      cancelled = true
    }
  }, [selectedStageId])

  if (chartOnly) {
    if (loading) return <div className="p-4 text-sm text-slate-500">{t('stage.loadingProfile')}</div>
    const distance = profile?.distance_km ?? selectedStage?.distance_km
    const terrain = profile?.terrain_type ?? selectedStage?.terrain_type
    const profileType = profile?.profile_type ?? selectedStage?.profile_type
    const elevation = profile?.elevation_gain_m ?? selectedStage?.elevation_gain_m
    const facts = [
      { label: t('stage.distance'), value: distance != null ? formatKm(distance) : null },
      { label: t('stage.terrain'), value: terrain ? getLocalizedTerrainLabel(terrain) : null },
      { label: t('stage.profileLabel'), value: profileType ? getLocalizedRiderProfileLabel(profileType) : null },
      { label: t('stage.elevation'), value: elevation != null ? formatMeters(Number(elevation)) : null },
    ].filter(fact => fact.value != null)
    const hasChart = !errorMessage && profile?.has_profile && (profile.profile_points?.length ?? 0) >= 2
    return <div className="flex h-full flex-col gap-3 bg-white p-3">
      {hasChart && profile ? <StageProfileChart
        points={getDisplayOnlyStageProfilePoints(selectedStage?.id, profile.profile_points ?? [], profile.terrain_type)}
        markers={profile.route_markers ?? []}
        distanceKm={Number(profile.distance_km ?? 0)}
        terrainType={profile.terrain_type}
        mountainClimbs={profile.mountain_climbs ?? []}
        minimumVerticalSpanOverride={getDisplayOnlyProfileMinimumVerticalSpan(profile.terrain_type)}
      /> : <p className="rounded-xl bg-slate-50 p-3 text-sm text-slate-500">{t('stage.profileUnavailable')}</p>}
      <section className="flex flex-1 flex-col justify-center rounded-xl border border-slate-200 bg-slate-50 p-4">
        <h3 className="mb-3 text-sm font-bold text-slate-900">{t('stage.profile')}</h3>
        <dl className="grid grid-cols-2 gap-x-4 gap-y-3 sm:grid-cols-4">
          {facts.map(fact => <div key={fact.label}><dt className="text-xs text-slate-500">{fact.label}</dt><dd className="mt-1 font-semibold text-slate-950">{fact.value}</dd></div>)}
        </dl>
        {profile?.terrain_split && <div className="mt-4 border-t border-slate-200 pt-3">
          <div className="mb-2 text-xs font-medium text-slate-600">{t('stage.terrainSplit')}</div>
          <div className="flex h-2 overflow-hidden rounded-full bg-slate-200">
            {(['flat', 'hilly', 'mountain', 'cobbled'] as const).map((key, index) => <span key={key} className={['bg-emerald-500','bg-yellow-400','bg-rose-500','bg-slate-600'][index]} style={{width: Math.max(0, Math.min(100, profile.terrain_split?.[key] ?? 0)) + '%'}} />)}
          </div>
          <div className="mt-2 grid grid-cols-2 gap-2 text-xs text-slate-600 sm:grid-cols-4">
            {(['flat', 'hilly', 'mountain', 'cobbled'] as const).map((key, index) => <div key={key} className="flex items-center gap-1.5"><span className={'h-2 w-2 shrink-0 rounded-full ' + ['bg-emerald-500','bg-yellow-400','bg-rose-500','bg-slate-600'][index]} /><span>{t('stage.'+key)}: {Math.round(profile.terrain_split?.[key] ?? 0)}%</span></div>)}
          </div>
        </div>}
      </section>
    </div>
  }

  if (loading) {
    return (
      <div className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
        <div className="text-sm text-slate-500">{t('stage.loadingProfile')}</div>
      </div>
    )
  }

  if (errorMessage) {
    return (
      <div className="rounded-3xl border border-rose-200 bg-rose-50 p-6 text-sm text-rose-700">
        {errorMessage}
      </div>
    )
  }

  if (!profile || !profile.has_profile) {
    return (
      <div className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
        <div className="text-xs font-semibold uppercase tracking-[0.18em] text-slate-500">
          {t('stage.profile')}
        </div>
        <div className="mt-4 rounded-2xl bg-slate-50 px-4 py-8 text-sm text-slate-500">
          {t('stage.profileUnavailable')}
        </div>
      </div>
    )
  }

  const profileTerrainSplit: RaceTerrainSplit = profile.terrain_split ?? DEFAULT_TERRAIN_SPLIT
  const isTimeTrialProfileStage = isTimeTrialLikeStage(selectedStage)
  const isTeamTimeTrialProfileStage = isTeamTimeTrialLikeStage(selectedStage)
  const allowSmallTimeTrialFinishPoints =
    isPrologueOrIndividualTimeTrialStage(selectedStage)
  const finishPoint = (selectedStage?.points ?? []).find((point) => point.point_type === 'FINISH')
  const finishMarker = (profile.route_markers ?? []).find(
    (marker) => marker.type.toLowerCase() === 'finish'
  )
  const finishPointRecord = finishPoint ? getRecord(finishPoint) : {}
  const finishPointMetadata = getRecord(finishPointRecord.metadata)
  const finishPointType = [
    finishPointRecord.finish_type,
    finishPointMetadata.finish_type,
    selectedStage?.finish_type,
  ]
    .find((value): value is string => typeof value === 'string')
    ?.toLowerCase()

  const mountainClimbs = profile.mountain_climbs ?? []
  const fallbackFinishKm =
    asNumber(
      finishPoint?.km_from_start ??
        (finishPointRecord.km as number | string | null | undefined)
    ) ??
    asNumber(finishMarker?.km) ??
    profile.distance_km
  const stageFinishKm = Number(selectedStage?.distance_km ?? profile.distance_km)
  const finishKm = Number.isFinite(stageFinishKm) ? stageFinishKm : fallbackFinishKm

  const hasMountainFinish = mountainClimbs.some((climb) =>
    isSameKm(climb.km, finishKm)
  )

  const visibleMountainClimbs = mountainClimbs.filter((climb) => {
    if (!hasMountainFinish) return true
    return !isSameKm(climb.km, finishKm)
  })

  const finishClimb = hasMountainFinish
    ? mountainClimbs.find((climb) => isSameKm(climb.km, finishKm)) ?? null
    : getFinishClimb(mountainClimbs, finishKm)
  const finishClimbCategory = formatProfileDetailValue(finishClimb?.['category']).toLowerCase()

  const finishIsMountain = Boolean(
    hasMountainFinish ||
      selectedStage?.is_summit_finish ||
      finishPointType?.includes('mountain') ||
      finishClimb ||
      finishClimbCategory.includes('cat')
  )

  const finishPointHasConfiguredPoints = hasConfiguredPointValues(
    finishPoint?.points_scheme
  )

  const shouldShowFinishCard = isTeamTimeTrialProfileStage
    ? false
    : isTimeTrialProfileStage
      ? allowSmallTimeTrialFinishPoints || finishPointHasConfiguredPoints
      : Boolean(
          finishPoint || finishMarker || profile.distance_km !== null || selectedStage?.finish_city
        )

  const stagePoints = (isTimeTrialProfileStage
    ? []
    : [
        ...(profile.intermediate_sprints ?? []).map((sprint, index) => ({
          ...sprint,
          pointType: 'sprint' as const,
          sortKm: toKmNumber(sprint.km),
          sortIndex: index,
        })),

        ...(visibleMountainClimbs ?? []).map((climb, index) => ({
          ...climb,
          pointType: 'kom' as const,
          sortKm: toKmNumber(climb.km),
          sortIndex: index,
        })),
      ]
  ).sort((a, b) => {
    if (a.sortKm !== b.sortKm) return a.sortKm - b.sortKm
    return a.sortIndex - b.sortIndex
  })

  function FinishSprintCard() {
    if (!shouldShowFinishCard) return null

    return (
      <StageFinishPointCard
        isMountainFinish={finishIsMountain}
        finishKm={finishKm}
        finishPoint={finishPoint}
        finishClimb={finishClimb}
        suppressTimeBonuses={isTimeTrialProfileStage}
        allowDefaultFinishPoints={!isTeamTimeTrialProfileStage}
        defaultFinishPointsScheme={
          allowSmallTimeTrialFinishPoints
            ? DEFAULT_TIME_TRIAL_FINISH_POINTS_SCHEME
            : DEFAULT_FINISH_POINTS_SCHEME
        }
      />
    )
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[1fr_360px]">
      <div className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
        <div className="text-xs font-semibold uppercase tracking-[0.18em] text-slate-500">
          {t('stage.profile')}
        </div>

        <div className="mt-4">
          <div className="flex flex-col gap-4 xl:flex-row xl:items-start xl:justify-between">
            <div className="min-w-0 flex-1">
              <h3 className="text-xl font-semibold text-slate-950">
                {profile.stage_title ?? t('stage.stageNumber', { stage: profile.stage_number })}
              </h3>
              <p className="mt-1 text-sm text-slate-600">{profile.route_label ?? t('stage.routeTbd')}</p>
              {getLocalizedStageSummary(profile) ? (
                <p className="mt-3 text-sm leading-6 text-slate-600">
                  {getLocalizedStageSummary(profile)}
                </p>
              ) : null}
            </div>

            <div className="grid min-w-[280px] grid-cols-2 gap-x-8 gap-y-3 xl:pt-1">
              <div>
                <div className="text-xs text-slate-500">{t('stage.distance')}</div>
                <div className="mt-1 font-semibold text-slate-950">
                  {formatKm(profile.distance_km)}
                </div>
              </div>

              <div>
                <div className="text-xs text-slate-500">{t('stage.terrain')}</div>
                <div className="mt-1 font-semibold text-slate-950">
                  {profile.terrain_type ? getLocalizedTerrainLabel(profile.terrain_type) : '—'}
                </div>
              </div>

              <div>
                <div className="text-xs text-slate-500">{t('stage.profileLabel')}</div>
                <div className="mt-1 font-semibold text-slate-950">
                  {profile.profile_type ? getLocalizedRiderProfileLabel(profile.profile_type) : '—'}
                </div>
              </div>

              <div>
                <div className="text-xs text-slate-500">{t('stage.elevation')}</div>
                <div className="mt-1 font-semibold text-slate-950">
                  {formatMeters(profile.elevation_gain_m)}
                </div>
              </div>
            </div>
          </div>
        </div>

        {isStageWeatherCanceled(selectedStage) ? (
          <div className="mt-4">
            <WeatherCancellationNotice stage={selectedStage} race={race} />
          </div>
        ) : null}

        <div data-tutorial-target="race-profile" className="mt-4">
          <StageProfileChart
            points={getDisplayOnlyStageProfilePoints(
              selectedStage?.id,
              profile.profile_points ?? [],
              profile.terrain_type
            )}
            markers={profile.route_markers ?? []}
            distanceKm={Number(profile.distance_km ?? 0)}
            terrainType={profile.terrain_type}
            mountainClimbs={profile.mountain_climbs ?? []}
            minimumVerticalSpanOverride={getDisplayOnlyProfileMinimumVerticalSpan(
              profile.terrain_type
            )}
          />
        </div>

        {stagePoints.length > 0 || shouldShowFinishCard || !isTimeTrialProfileStage ? (
          <div className="mt-6">
            <section data-tutorial-target="race-points">
              <h3 className="text-lg font-semibold text-slate-900">{t('stage.points')}</h3>

              <div className="mt-4 space-y-3">
                {stagePoints.map((point) => {
                if (point.pointType === 'sprint') {
                  return (
                    <SprintCard
                      key={`sprint-${point.sortKm}-${point.sortIndex}`}
                      sprint={point}
                    />
                  )
                }

                return (
                  <KOMCard
                    key={`kom-${point.sortKm}-${point.sortIndex}-${point.name ?? 'climb'}`}
                    climb={point}
                  />
                )
              })}

              <FinishSprintCard />

                {stagePoints.length === 0 && !shouldShowFinishCard ? (
                  <div className="rounded-2xl border border-slate-200 bg-slate-50 px-4 py-3 text-sm text-slate-500">
                    {t('stage.noPoints')}
                  </div>
                ) : null}
              </div>
            </section>
          </div>
        ) : null}
      </div>

      <div data-tutorial-target="race-weather" className="space-y-6">
        <StageReplayAccessCard
          race={race}
          stage={selectedStage}
          currentClubId={currentClubId}
          viewerClubFamilyIds={viewerClubFamilyIds}
          participantTeams={participantTeams}
          currentGameDate={currentGameDate}
          onOpenReplay={onOpenReplay}
          reportAction={reportAction}
        />
        <TerrainSplitCard terrainSplit={profileTerrainSplit} />

        {selectedStage ? (
          <StageWeatherCard stage={selectedStage} currentGameDate={currentGameDate} />
        ) : null}

        {race && !hideLiveResults ? (
          <RaceLeadersCard
            race={race}
            classificationResultsStageId={classificationResultsStageId}
          />
        ) : null}
      </div>
    </div>
  )
}

type RaceDetailPageProps = {
  raceIdOverride?: string | null
  currentClubId?: string | null
  onBack?: () => void
  onOpenTeamProfile?: (teamId: string) => void
  onOpenRiderProfile?: (riderId: string) => void
  replayStageIdOverride?: string | null
  onCloseReplayOverride?: () => void
  stageResultsOverride?: RaceStageResultsOverride | null
  engineTestModeLabel?: string | null
}

type ClubFamilyLookupRow = {
  id: string
  parent_club_id?: string | null
  club_type?: string | null
}


const RACE_ENTRY_RULES_DETAIL_SELECT = `
  metadata,
  applications_status,
  applications_open_season_number,
  applications_open_month_number,
  applications_open_day_number,
  applications_close_season_number,
  applications_close_month_number,
  applications_close_day_number,
  team_list_announcement_season_number,
  team_list_announcement_month_number,
  team_list_announcement_day_number,
  rider_submission_deadline_game_at,
  rider_submission_deadline_season_number,
  rider_submission_deadline_month_number,
  rider_submission_deadline_day_number,
  min_riders_per_team,
  max_riders_per_team,
  min_teams,
  target_teams,
  max_teams,
  prize_fund_cash
`

export default function RaceDetailPage({
  raceIdOverride = null,
  currentClubId = null,
  onBack,
  onOpenTeamProfile,
  onOpenRiderProfile,
  replayStageIdOverride = null,
  onCloseReplayOverride,
  stageResultsOverride = null,
}: RaceDetailPageProps) {
  const { t, i18n } = useTranslation('raceDetail')
  void i18n
  const navigate = useNavigate()
  const location = useLocation()
  const [searchParams, setSearchParams] = useSearchParams()
  const requestedCalendarStageId = searchParams.get('stageId')
  const requestedCalendarStageDate = searchParams.get('stageDate')
  const routeRaceId = useRaceIdFromRoute()
  const raceId = raceIdOverride ?? routeRaceId
  const explicitViewerClubId = getViewerTeamId(currentClubId)
  const [authenticatedViewerClubId, setAuthenticatedViewerClubId] = useState<string | null>(
    explicitViewerClubId
  )
  const resolvedViewerClubId = explicitViewerClubId ?? authenticatedViewerClubId

  function getRaceDetailReturnState(): RaceDetailReturnState | null {
    return location.state as RaceDetailReturnState | null
  }

  function getStoredRaceProfileReturnState() {
    if (typeof window === 'undefined') return null

    try {
      const rawValue = window.sessionStorage.getItem(RACE_PROFILE_RETURN_STORAGE_KEY)
      if (!rawValue) return null

      return JSON.parse(rawValue) as {
        returnTo?: string
        restoreScrollX?: number
        restoreScrollY?: number
        returnRaceId?: string
        raceInfoExpanded?: boolean
        raceInfoTab?: RaceInfoTab
      }
    } catch {
      return null
    }
  }


  function isCurrentRaceDetailReturnPath(value?: string | null): boolean {
    if (!value) return false

    try {
      const baseUrl =
        typeof window !== 'undefined' ? window.location.origin : 'http://localhost'
      const url = new URL(value, baseUrl)
      const normalizedValue = url.pathname + url.search + url.hash
      const currentValue = location.pathname + location.search + location.hash

      return normalizedValue === currentValue
    } catch {
      return value === location.pathname + location.search + location.hash
    }
  }

  function isValidRaceDetailSourceReturnState(
    state?: RaceDetailReturnState | null
  ): state is RaceDetailReturnState {
    if (!state?.returnTo) return false
    if (state.from === 'race_detail') return false
    if (isCurrentRaceDetailReturnPath(state.returnTo)) return false

    return true
  }

  function getStoredRaceDetailSourceReturnState(): RaceDetailReturnState | null {
    if (typeof window === 'undefined') return null

    try {
      const rawValue = window.sessionStorage.getItem(
        RACE_DETAIL_SOURCE_RETURN_STORAGE_KEY
      )
      if (!rawValue) return null

      const storedState = JSON.parse(rawValue) as RaceDetailReturnState

      if (
        raceId &&
        storedState.sourceRaceId &&
        storedState.sourceRaceId !== raceId
      ) {
        return null
      }

      if (!isValidRaceDetailSourceReturnState(storedState)) return null

      return storedState
    } catch {
      return null
    }
  }

  function saveRaceDetailSourceReturnState(
    state?: RaceDetailReturnState | null
  ): void {
    if (typeof window === 'undefined') return
    if (!isValidRaceDetailSourceReturnState(state)) return

    window.sessionStorage.setItem(
      RACE_DETAIL_SOURCE_RETURN_STORAGE_KEY,
      JSON.stringify({
        ...state,
        sourceRaceId: raceId ?? state.returnRaceId,
        createdAtMs: Date.now(),
      })
    )
  }

  function clearStoredRaceDetailSourceReturnState(): void {
    if (typeof window === 'undefined') return

    window.sessionStorage.removeItem(RACE_DETAIL_SOURCE_RETURN_STORAGE_KEY)
  }

  function getSafeRaceDetailSourceReturnState(): RaceDetailReturnState | null {
    const state = getRaceDetailReturnState()

    if (isValidRaceDetailSourceReturnState(state)) return state

    return getStoredRaceDetailSourceReturnState()
  }

  function saveRaceProfileReturnState(state: {
    returnTo?: string
    returnScrollX?: number
    returnScrollY?: number
    returnRaceId?: string
    raceInfoExpanded?: boolean
    raceInfoTab?: RaceInfoTab
  }) {
    if (typeof window === 'undefined') return

    window.sessionStorage.setItem(
      RACE_PROFILE_RETURN_STORAGE_KEY,
      JSON.stringify({
        returnTo: state.returnTo,
        restoreScrollX: state.returnScrollX,
        restoreScrollY: state.returnScrollY,
        returnRaceId: state.returnRaceId,
        raceInfoExpanded: state.raceInfoExpanded,
        raceInfoTab: state.raceInfoTab,
      })
    )
  }

  function restorePreviousScroll(scrollX?: number, scrollY?: number) {
    if (typeof window === 'undefined') return
    if (typeof scrollY !== 'number' && typeof scrollX !== 'number') return

    const left = typeof scrollX === 'number' ? scrollX : 0
    const top = typeof scrollY === 'number' ? scrollY : 0

    pendingScrollRestoreRef.current = { left, top }

    ;[0, 80, 250, 600, 1000].forEach((delay) => {
      window.setTimeout(() => {
        window.scrollTo({ left, top, behavior: 'auto' })
      }, delay)
    })
  }


  function normalizeRaceInfoTab(value?: string | null): RaceInfoTab | undefined {
    return value === 'participants' || value === 'results' ? value : undefined
  }

  function getRaceInformationRestoreState() {
    const state = getRaceDetailReturnState()
    const storedReturnState = getStoredRaceProfileReturnState()
    const currentPath = `${location.pathname}${location.search}${location.hash}`
    const storedMatchesCurrentRace =
      storedReturnState?.returnTo === currentPath ||
      Boolean(raceId && storedReturnState?.returnRaceId === raceId)

    const expanded =
      state?.restoreRaceInfoExpanded === true ||
      state?.raceInfoExpanded === true ||
      (storedMatchesCurrentRace && storedReturnState?.raceInfoExpanded === true)

    const tab = normalizeRaceInfoTab(
      state?.raceInfoTab ??
        (storedMatchesCurrentRace ? storedReturnState?.raceInfoTab : undefined)
    )

    return { expanded, tab }
  }

  function handleBackToPreviousPage() {
    if (onBack) {
      onBack()
      return
    }

    const state = getSafeRaceDetailSourceReturnState()

    if (state?.from === 'calendar' && state.returnTo) {
      clearStoredRaceDetailSourceReturnState()
      navigate(state.returnTo, {
        state: {
          restoreCalendar: true,
          restoreScrollY: state.returnScrollY,
          restoreRaceId: state.returnRaceId,
          restoreCalendarView: state.returnCalendarView,
          restoreMonthNumber: state.returnMonthNumber,
        },
      })
      return
    }

    if (state?.returnTo) {
      clearStoredRaceDetailSourceReturnState()
      navigate(state.returnTo)
      restorePreviousScroll(state.returnScrollX, state.returnScrollY)
      return
    }

    navigate('/dashboard/calendar')
  }

  useEffect(() => {
    const state = getRaceDetailReturnState()

    if (isValidRaceDetailSourceReturnState(state)) {
      saveRaceDetailSourceReturnState(state)
    }
  }, [raceId, location.key])

  useEffect(() => {
    if (typeof window === 'undefined') return

    const state = getRaceDetailReturnState()
    const storedReturnState = getStoredRaceProfileReturnState()
    const currentPath = `${location.pathname}${location.search}${location.hash}`
    const storedMatchesCurrentRace =
      storedReturnState?.returnTo === currentPath ||
      Boolean(raceId && storedReturnState?.returnRaceId === raceId)

    const restoreScrollX =
      typeof state?.restoreScrollX === 'number'
        ? state.restoreScrollX
        : storedMatchesCurrentRace && typeof storedReturnState?.restoreScrollX === 'number'
          ? storedReturnState.restoreScrollX
          : undefined
    const restoreScrollY =
      typeof state?.restoreScrollY === 'number'
        ? state.restoreScrollY
        : storedMatchesCurrentRace && typeof storedReturnState?.restoreScrollY === 'number'
          ? storedReturnState.restoreScrollY
          : undefined

    if (typeof restoreScrollX === 'number' || typeof restoreScrollY === 'number') {
      restorePreviousScroll(restoreScrollX, restoreScrollY)
      return
    }

    window.scrollTo({
      top: 0,
      behavior: 'auto',
    })
  }, [raceId, location.key])


  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [race, setRace] = useState<Race | null>(null)
  const [entry, setEntry] = useState<RaceRewardsEntryOverview | null>(null)
  const [stages, setStages] = useState<RaceStage[]>([])
  const [selectedStage, setSelectedStage] = useState<RaceStage | null>(null)
  const stageSliderRef = useRef<HTMLDivElement | null>(null)
  const pendingScrollRestoreRef = useRef<{ left: number; top: number } | null>(null)
  const [raceEntryStatus, setRaceEntryStatus] = useState<string | null>(null)
  const [currentGameDate, setCurrentGameDate] = useState<string | null>(null)
  const [currentSeasonNumber, setCurrentSeasonNumber] = useState<number>(1)
  const [currentMonthNumber, setCurrentMonthNumber] = useState<number>(1)
  const [currentDayNumber, setCurrentDayNumber] = useState<number>(1)
  const [participantTeams, setParticipantTeams] = useState<RaceParticipantTeam[]>([])
  const [viewerClubFamilyIds, setViewerClubFamilyIds] = useState<string[]>(
    getViewerTeamIds(resolvedViewerClubId)
  )
  const [participantsLoading, setParticipantsLoading] = useState(false)
  const [participantsError, setParticipantsError] = useState<string | null>(null)
  const [participantsRetryKey, setParticipantsRetryKey] = useState(0)
  const participantRecoveryRef = useRef<{ raceId: string; teams: RaceParticipantTeam[] } | null>(null)
  const [applicationActionLoading, setApplicationActionLoading] = useState<
    'apply' | 'cancel' | null
  >(null)
  const [applicationActionError, setApplicationActionError] = useState<string | null>(null)
  const [applicationActionMessage, setApplicationActionMessage] = useState<string | null>(null)
  const [showApplicationModal, setShowApplicationModal] = useState(false)
  const [liveState, setLiveState] = useState<RaceStageLiveState | null>(null)
  const [applicationQuote, setApplicationQuote] = useState<RaceApplicationQuote | null>(null)
  const [applicationQuoteLoading, setApplicationQuoteLoading] = useState(false)
  const [applicationQuoteError, setApplicationQuoteError] = useState<string | null>(null)
  const [raceDetailReloadKey, setRaceDetailReloadKey] = useState(0)
  const [tutorialLoading, setTutorialLoading] = useState(true)
  const [tutorialMode, setTutorialMode] = useState<'closed' | 'steps'>('closed')
  const [tutorialStepIndex, setTutorialStepIndex] = useState(0)
  const [
    availableClassificationStageIds,
    setAvailableClassificationStageIds,
  ] = useState<string[]>([])
  const [universalShadowResultsPreview, setUniversalShadowResultsPreview] =
    useState<RaceStageResultsOverride | null>(null)

  // Internal preview results may never replace official persisted stage standings
  // in a public production build. The normal live replay remains available.
  const effectiveStageResultsOverride =
    __PPM_PUBLIC_PRODUCTION__
      ? null
      : (stageResultsOverride ?? universalShadowResultsPreview)

  const replayStageIdFromUrl =
    replayStageIdOverride ?? searchParams.get('replayStageId')

  useEffect(() => {
    setUniversalShadowResultsPreview(null)
  }, [raceId])

  const replayStage = useMemo(
    () =>
      replayStageIdFromUrl
        ? stages.find((stage) => stage.id === replayStageIdFromUrl) ?? null
        : null,
    [replayStageIdFromUrl, stages]
  )

  function handleOpenReplayPage(stage: RaceStage): void {
    setUniversalShadowResultsPreview(null)
    const nextSearchParams = new URLSearchParams(searchParams)
    nextSearchParams.set('replayStageId', stage.id)
    setSearchParams(nextSearchParams)

    if (typeof window !== 'undefined') {
      window.scrollTo({ top: 0, behavior: 'auto' })
    }
  }

  function handleCloseReplayPage(): void {
    if (onCloseReplayOverride) {
      onCloseReplayOverride()
      return
    }

    const nextSearchParams = new URLSearchParams(searchParams)
    nextSearchParams.delete('replayStageId')
    setSearchParams(nextSearchParams, { replace: true })

    if (typeof window !== 'undefined') {
      window.scrollTo({ top: 0, behavior: 'auto' })
    }
  }


  useEffect(() => {
    let alive = true

    if (!race || race.name !== tourName) { setTutorialMode('closed'); return }
    async function loadRaceDetailTutorialProgress() {
      setTutorialLoading(true)

      const autoStartTutorial =
        window.sessionStorage.getItem('ppm:auto-start-tutorial') === 'race-detail'

      if (autoStartTutorial) {
        window.sessionStorage.removeItem('ppm:auto-start-tutorial')

        const firstStep = raceDetailTutorialSteps[0]

        await saveTutorialProgress('race-detail', 'started', firstStep?.key ?? null)

        if (!alive) return

        setTutorialStepIndex(0)
        setTutorialMode('steps')
        setTutorialLoading(false)
        return
      }

      const progress = await getTutorialProgress('race-detail')

      if (!alive) return

      if (progress?.status === 'started') {
        const savedStepIndex = raceDetailTutorialSteps.findIndex(
          (step) => step.key === progress.last_step_key,
        )

        setTutorialStepIndex(savedStepIndex >= 0 ? savedStepIndex : 0)
        setTutorialMode('steps')
      } else {
        setTutorialMode('closed')
      }

      setTutorialLoading(false)
    }

    void loadRaceDetailTutorialProgress()

    return () => {
      alive = false
    }
  }, [race?.id])

  const guideStep = tourSteps(i18n.resolvedLanguage ?? i18n.language)[tutorialStepIndex + 1]
  useEffect(() => {
    if (tutorialMode !== 'steps' || tutorialLoading || loading || race?.name !== tourName) return
    const focus = () => {
      const section = document.querySelector<HTMLElement>('[data-tutorial-target="' + guideStep.target + '"]')
      if (!section) return false
      section.scrollIntoView({block: 'center'})
      return true
    }
    if (focus()) return
    const observer = new MutationObserver(() => { if (focus()) observer.disconnect() })
    observer.observe(document.body, { childList: true, subtree: true })
    return () => observer.disconnect()
  }, [guideStep.target, tutorialMode, tutorialLoading, loading, race?.name, selectedStage?.id])

  useEffect(() => {
    if (loading || participantsLoading) return

    const pending = pendingScrollRestoreRef.current
    if (!pending) return

    restorePreviousScroll(pending.left, pending.top)
    pendingScrollRestoreRef.current = null

    if (typeof window !== 'undefined') {
      window.sessionStorage.removeItem(RACE_PROFILE_RETURN_STORAGE_KEY)
    }
  }, [loading, participantsLoading, participantTeams.length, stages.length])

  useEffect(() => {
    if (!selectedStage?.id || !stageSliderRef.current) return

    const selectedNode = stageSliderRef.current.querySelector(
      `[data-stage-id="${selectedStage.id}"]`
    )

    if (!(selectedNode instanceof HTMLElement)) return

    selectedNode.scrollIntoView({
      behavior: 'smooth',
      block: 'nearest',
      inline: 'center',
    })
  }, [selectedStage?.id])

  useEffect(() => {
    let cancelled = false

    if (explicitViewerClubId) {
      setAuthenticatedViewerClubId(explicitViewerClubId)
      return () => {
        cancelled = true
      }
    }

    // Never fall back to a fixed/test club while the authenticated viewer is resolving.
    setAuthenticatedViewerClubId(null)
    setViewerClubFamilyIds([])

    async function loadAuthenticatedViewerClubId() {
      let resolvedClubId: string | null = null

      const primaryClubRes = await raceDetailReadRpc('get_my_primary_club_id')

      if (cancelled) return

      if (!primaryClubRes.error && typeof primaryClubRes.data === 'string') {
        resolvedClubId = getViewerTeamId(primaryClubRes.data)
      } else {
        const fallbackClubRes = await raceDetailReadRpc('get_my_club_id')

        if (cancelled) return

        if (!fallbackClubRes.error && typeof fallbackClubRes.data === 'string') {
          resolvedClubId = getViewerTeamId(fallbackClubRes.data)
        } else if (primaryClubRes.error || fallbackClubRes.error) {
          console.warn(
            'Could not resolve the authenticated viewer club:',
            primaryClubRes.error?.message ?? fallbackClubRes.error?.message ?? 'Unknown error'
          )
        }
      }

      setAuthenticatedViewerClubId(
        resolvedClubId && isUuid(resolvedClubId) ? resolvedClubId : null
      )
    }

    void loadAuthenticatedViewerClubId()

    return () => {
      cancelled = true
    }
  }, [explicitViewerClubId])

  useEffect(() => {
    let cancelled = false

    async function loadViewerClubFamily() {
      const fallbackIds = getViewerTeamIds(resolvedViewerClubId)

      if (!resolvedViewerClubId || !isUuid(resolvedViewerClubId)) {
        setViewerClubFamilyIds(fallbackIds)
        return
      }

      const { data: currentClub, error: currentClubError } = await supabase
        .from('clubs')
        .select('id,parent_club_id,club_type')
        .eq('id', resolvedViewerClubId)
        .maybeSingle()

      if (cancelled) return

      if (currentClubError || !currentClub) {
        setViewerClubFamilyIds(fallbackIds)
        return
      }

      const currentClubRow = currentClub as ClubFamilyLookupRow
      const rootClubId =
        currentClubRow.club_type === 'developing' && currentClubRow.parent_club_id
          ? currentClubRow.parent_club_id
          : currentClubRow.id

      const { data: familyRows, error: familyError } = await supabase
        .from('clubs')
        .select('id')
        .or(`id.eq.${rootClubId},parent_club_id.eq.${rootClubId}`)

      if (cancelled) return

      if (familyError) {
        setViewerClubFamilyIds(getViewerTeamIds(rootClubId, [resolvedViewerClubId]))
        return
      }

      const familyIds = Array.from(
        new Set([
          rootClubId,
          resolvedViewerClubId,
          ...((familyRows ?? []) as Array<{ id?: string | null }>)
            .map((row) => row.id)
            .filter((value): value is string => Boolean(value)),
        ])
      )

      setViewerClubFamilyIds(familyIds.length > 0 ? familyIds : fallbackIds)
    }

    loadViewerClubFamily()

    return () => {
      cancelled = true
    }
  }, [resolvedViewerClubId])

  useEffect(() => {
    let cancelled = false

    async function loadRaceDetail() {
      if (!raceId || !isUuid(raceId)) {
        setError('Invalid or missing race id.')
        setRace(null)
        setEntry(null)
        setStages([])
        setSelectedStage(null)
        setLoading(false)
        return
      }

      setLoading(true)
      setError(null)

      const [
        raceDetailRes,
        gameDateRes,
        gameDatePartsRes,
        entryRulesRes,
        stageStartTimesRes,
      ] = await Promise.all([
        raceDetailReadRpc('get_race_release_detail_v1', {
          p_race_id: raceId,
        }),
        raceDetailReadRpc('get_current_game_date_date'),
        raceDetailReadRpc('get_current_game_date_parts'),
        supabase
          .from('race_entry_rules')
          .select(RACE_ENTRY_RULES_DETAIL_SELECT)
          .eq('race_id', raceId)
          .maybeSingle(),
        supabase
          .from('race_stages')
          .select(
            `
            id,
            start_time_region_code,
            planned_start_hour_number,
            planned_start_minute,
            planned_start_time_label,
            weather_summary,
            weather_snapshot,
            weather_cancelled,
            weather_cancellation_reason,
            weather_cancelled_at
          `
          )
          .eq('race_id', raceId),
      ])

      if (cancelled) return

      if (raceDetailRes.error) {
        setError(raceDetailRes.error.message)
        setRace(null)
        setEntry(null)
        setStages([])
        setSelectedStage(null)
        setLoading(false)
        return
      }

      const releaseData = (raceDetailRes.data ?? {}) as RaceDetailResponse
      const entryRules = entryRulesRes.error
        ? null
        : ((entryRulesRes.data ?? null) as RaceEntryRulesRow | null)

      if (entryRulesRes.error) {
        console.warn('Could not load race entry rules for detail page:', entryRulesRes.error.message)
      }

      if (stageStartTimesRes.error) {
        console.warn('Could not load race stage start times:', stageStartTimesRes.error.message)
      }

      const stageStartTimeRows = stageStartTimesRes.error
        ? []
        : ((stageStartTimesRes.data ?? []) as RaceStageStartTimeRow[])
      const stageStartTimeById = new Map(
        stageStartTimeRows.map((row) => [row.id, row])
      )

      const loadedEntry = entryRules
        ? ({ ...(releaseData.entry ?? {}), ...entryRules } as RaceRewardsEntryOverview)
        : releaseData.entry ?? null
      const loadedRace = releaseData.race
        ? {
            ...releaseData.race,
            applications_status:
              releaseData.race.applications_status ??
              loadedEntry?.applications_status ??
              releaseData.applications_status ??
              null,
            applications_open_game_date:
              releaseData.race.applications_open_game_date ??
              loadedEntry?.applications_open_game_date ??
              null,
            applications_open_display:
              releaseData.race.applications_open_display ??
              loadedEntry?.applications_open_display ??
              null,
            applications_open_season_number:
              releaseData.race.applications_open_season_number ??
              loadedEntry?.applications_open_season_number ??
              null,
            applications_open_month_number:
              releaseData.race.applications_open_month_number ??
              loadedEntry?.applications_open_month_number ??
              null,
            applications_open_day_number:
              releaseData.race.applications_open_day_number ??
              loadedEntry?.applications_open_day_number ??
              null,
            applications_close_game_date:
              releaseData.race.applications_close_game_date ??
              loadedEntry?.applications_close_game_date ??
              null,
            applications_close_display:
              releaseData.race.applications_close_display ??
              loadedEntry?.applications_close_display ??
              null,
            applications_close_season_number:
              releaseData.race.applications_close_season_number ??
              loadedEntry?.applications_close_season_number ??
              null,
            applications_close_month_number:
              releaseData.race.applications_close_month_number ??
              loadedEntry?.applications_close_month_number ??
              null,
            applications_close_day_number:
              releaseData.race.applications_close_day_number ??
              loadedEntry?.applications_close_day_number ??
              null,
            min_teams: releaseData.race.min_teams ?? loadedEntry?.min_teams ?? null,
            target_teams: releaseData.race.target_teams ?? loadedEntry?.target_teams ?? null,
            max_teams: releaseData.race.max_teams ?? loadedEntry?.max_teams ?? null,
            min_riders_per_team:
              releaseData.race.min_riders_per_team ?? loadedEntry?.min_riders_per_team ?? null,
            max_riders_per_team:
              releaseData.race.max_riders_per_team ?? loadedEntry?.max_riders_per_team ?? null,
            prize_fund_cash:
              releaseData.race.prize_fund_cash ?? loadedEntry?.prize_fund_cash ?? null,
            accepted_teams:
              releaseData.race.accepted_teams ??
              loadedEntry?.accepted_teams ??
              releaseData.accepted_teams ??
              null,
            existing_application_status:
              releaseData.race.existing_application_status ??
              loadedEntry?.existing_application_status ??
              releaseData.existing_application_status ??
              null,
            team_list_announcement_game_date:
              releaseData.race.team_list_announcement_game_date ??
              loadedEntry?.team_list_announcement_game_date ??
              null,
            team_list_announcement_display:
              releaseData.race.team_list_announcement_display ??
              loadedEntry?.team_list_announcement_display ??
              null,
            team_list_announcement_season_number:
              releaseData.race.team_list_announcement_season_number ??
              loadedEntry?.team_list_announcement_season_number ??
              null,
            team_list_announcement_month_number:
              releaseData.race.team_list_announcement_month_number ??
              loadedEntry?.team_list_announcement_month_number ??
              null,
            team_list_announcement_day_number:
              releaseData.race.team_list_announcement_day_number ??
              loadedEntry?.team_list_announcement_day_number ??
              null,
            rider_submission_deadline_game_at: loadedEntry?.rider_submission_deadline_game_at ?? releaseData.race.rider_submission_deadline_game_at ?? null,
            rider_submission_deadline_game_date:
              releaseData.race.rider_submission_deadline_game_date ??
              loadedEntry?.rider_submission_deadline_game_date ??
              null,
            rider_submission_deadline_display:
              releaseData.race.rider_submission_deadline_display ??
              loadedEntry?.rider_submission_deadline_display ??
              null,
            rider_submission_deadline_season_number:
              releaseData.race.rider_submission_deadline_season_number ??
              loadedEntry?.rider_submission_deadline_season_number ??
              null,
            rider_submission_deadline_month_number:
              releaseData.race.rider_submission_deadline_month_number ??
              loadedEntry?.rider_submission_deadline_month_number ??
              null,
            rider_submission_deadline_day_number:
              releaseData.race.rider_submission_deadline_day_number ??
              loadedEntry?.rider_submission_deadline_day_number ??
              null,
          }
        : null
      const loadedStages = hydrateStageDates(
        loadedRace,
        (Array.isArray(releaseData.stages) ? releaseData.stages : []).map((stage) => {
          const stageStartTime = stageStartTimeById.get(stage.id)

          return stageStartTime
            ? {
                ...stage,
                start_time_region_code:
                  stageStartTime.start_time_region_code ??
                  stage.start_time_region_code ??
                  null,
                planned_start_hour_number:
                  stageStartTime.planned_start_hour_number ??
                  stage.planned_start_hour_number ??
                  null,
                planned_start_minute:
                  stageStartTime.planned_start_minute ??
                  stage.planned_start_minute ??
                  null,
                planned_start_time_label:
                  stageStartTime.planned_start_time_label ??
                  stage.planned_start_time_label ??
                  null,
                weather_summary:
                  stageStartTime.weather_summary ??
                  stage.weather_summary ??
                  null,
                weather_snapshot:
                  Object.keys(getRecord(stageStartTime.weather_snapshot)).length > 0
                    ? stageStartTime.weather_snapshot
                    : stage.weather_snapshot ?? null,
                weather_cancelled:
                  stageStartTime.weather_cancelled ?? stage.weather_cancelled ?? false,
                weather_cancellation_reason:
                  stageStartTime.weather_cancellation_reason ??
                  stage.weather_cancellation_reason ??
                  null,
                weather_cancelled_at:
                  stageStartTime.weather_cancelled_at ??
                  stage.weather_cancelled_at ??
                  null,
              }
            : stage
        })
      )

      const gameDate = String(gameDateRes.data ?? '')
      const gameDateParts = Array.isArray(gameDatePartsRes.data)
        ? gameDatePartsRes.data[0]
        : gameDatePartsRes.data

      setCurrentGameDate(gameDate || null)
      setCurrentSeasonNumber(Number(gameDateParts?.season_number ?? 1))
      setCurrentMonthNumber(Number(gameDateParts?.month_number ?? 1))
      setCurrentDayNumber(Number(gameDateParts?.day_number ?? 1))

      const loadedRaceMetadata = getRecord(loadedRace?.metadata)
      const isNationalChampionship =
        loadedRaceMetadata.national_championship === true ||
        loadedRaceMetadata.national_championship === 'true'
      const nationalEditionId =
        typeof loadedRaceMetadata.edition_id === 'string'
          ? loadedRaceMetadata.edition_id
          : null
      const nationalEventType =
        typeof loadedRaceMetadata.event_type === 'string'
          ? loadedRaceMetadata.event_type
          : null
      const nationalHeatNumber = Number(loadedRaceMetadata.heat_number)

      if (
        !raceIdOverride &&
        isNationalChampionship &&
        nationalEditionId &&
        (nationalEventType === 'final' ||
          (nationalEventType === 'qualification' &&
            Number.isInteger(nationalHeatNumber) &&
            nationalHeatNumber > 0))
      ) {
        const nationalPath =
          nationalEventType === 'qualification'
            ? `/dashboard/national-championships/${nationalEditionId}/qualification/${nationalHeatNumber}`
            : `/dashboard/national-championships/${nationalEditionId}/final`

        navigate(nationalPath, { replace: true })
        setLoading(false)
        return
      }

      setRace(loadedRace)
      setEntry(loadedEntry)
      setRaceEntryStatus(loadedRace?.existing_application_status ?? null)
      setStages(loadedStages)
      // Prefer the calendar's exact stage id, then its date, before the
      // usual current-game-day default. Only match stages of this loaded race.
      const linkedStage = loadedStages.find(stage => stage.id === searchParams.get('reportStageId'))
        ?? loadedStages.find(stage => stage.id === requestedCalendarStageId)
        ?? (requestedCalendarStageDate
          ? loadedStages.find(stage => getStageDateOrFallback(stage, loadedRace) === requestedCalendarStageDate)
          : undefined)
      setSelectedStage(linkedStage ?? getStageForCurrentGameDate(loadedRace, loadedStages, gameDate || null))

      try {
        let resolvedClubId: string | null = null

        const primaryClubRes = await raceDetailReadRpc('get_my_primary_club_id')

        if (!primaryClubRes.error && primaryClubRes.data) {
          resolvedClubId = primaryClubRes.data as string
        } else {
          const fallbackClubRes = await raceDetailReadRpc('get_my_club_id')
          if (!fallbackClubRes.error) {
            resolvedClubId = (fallbackClubRes.data as string | null) ?? null
          }
        }

        if (resolvedClubId && raceId) {
          const entryStatusRes = await supabase
            .from('race_team_entries')
            .select('status')
            .eq('club_id', resolvedClubId)
            .eq('race_id', raceId)
            .maybeSingle()

          if (!entryStatusRes.error) {
            setRaceEntryStatus(
              (entryStatusRes.data as { status?: string | null } | null)?.status ?? null
            )
          } else {
            setRaceEntryStatus(null)
          }
        } else {
          setRaceEntryStatus(loadedRace?.existing_application_status ?? null)
        }
      } catch {
        setRaceEntryStatus(loadedRace?.existing_application_status ?? null)
      }

      if (!cancelled) {
        setLoading(false)
      }
    }

    loadRaceDetail()

    return () => {
      cancelled = true
    }
  }, [raceId, raceDetailReloadKey, requestedCalendarStageId, requestedCalendarStageDate])

  useEffect(() => {
    if (!raceId || !isUuid(raceId)) {
      participantRecoveryRef.current = null
      setParticipantTeams([])
      setParticipantsLoading(false)
      return
    }

    let cancelled = false
    let inFlight = false
    let retryTimer: ReturnType<typeof setTimeout> | null = null
    let attempts = 0
    const delays = [2000, 5000, 10000, 20000, 60000]
    const currentRaceId = raceId
    if (participantRecoveryRef.current?.raceId !== currentRaceId) {
      participantRecoveryRef.current = { raceId: currentRaceId, teams: [] }
      setParticipantTeams([])
    }
    function scheduleRetry() {
      if (cancelled || retryTimer !== null || attempts >= delays.length) return
      retryTimer = setTimeout(() => {
        retryTimer = null
        void loadParticipants()
      }, delays[attempts++])
    }
    function retryAfterReconnect() {
      if (cancelled || inFlight) return
      if (retryTimer !== null) clearTimeout(retryTimer)
      retryTimer = null
      attempts = 0
      void loadParticipants()
    }

    async function loadParticipants() {
      if (cancelled || inFlight) return
      inFlight = true
      let assetsIncomplete = false
      try {
      if (!participantRecoveryRef.current?.teams.length) setParticipantsLoading(true)
      setParticipantsError(null)

      const { data: teamsData, error: teamsError } = await supabase
        .from('race_participant_teams_v1')
        .select('*')
        .eq('race_id', raceId)
        .eq('status', 'accepted')
        .order('club_name', { ascending: true })

      if (teamsError) {
        if (!cancelled) {
          setParticipantsError(teamsError.message)
          setParticipantsLoading(false)
          scheduleRetry()
        }
        return
      }

      const { data: ridersData, error: ridersError } = await supabase
        .from('race_participant_riders_v1')
        .select(
          `
          id,
          race_id,
          team_id,
          club_id,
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
        `
        )
        .eq('race_id', raceId)
        .order('start_number', { ascending: true })

      if (ridersError) {
        if (!cancelled) {
          setParticipantsError(ridersError.message)
          setParticipantsLoading(false)
          scheduleRetry()
        }
        return
      }

      const teams = await loadParticipantTeamLogos(
        normalizeRaceParticipantTeamViewRows(teamsData),
        raceId,
        () => { assetsIncomplete = true }
      )
      const normalizedViewRiders = normalizeRaceParticipantRiderRows(ridersData)

      const { data: directRiderData, error: directRiderError } = await supabase
        .from('race_participant_riders')
        .select(
          `
          id,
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
        `
        )
        .eq('race_id', raceId)
        .order('start_number', { ascending: true })

      if (directRiderError) {
        console.warn('Could not load direct race participant riders:', directRiderError.message)
      }

      const directRiders = normalizeRaceParticipantRiderRows(directRiderData)
      const ridersByParticipantId = new Map<string, RaceParticipantRider>()

      // Insert direct/base rows first, then view rows second.
      // This makes race_participant_riders_v1 the source of truth for visible team names
      // while still keeping the base-table query as a fallback for missing riders.
      for (const rider of [...directRiders, ...normalizedViewRiders]) {
        ridersByParticipantId.set(rider.id || rider.rider_id, rider)
      }

      const riders = await hydrateParticipantRiderFullNames(
        sortParticipantRiders(Array.from(ridersByParticipantId.values()))
      )

      const teamsWithRiders = await hydrateParticipantTeamCurrentNames(
        attachRidersToParticipantTeams(teams, riders)
      )

      if (!cancelled) {
        const previous = participantRecoveryRef.current?.teams ?? []
        const recoveredTeams = assetsIncomplete ? teamsWithRiders.map((team) => {
          const old = previous.find(candidate => candidate.id === team.id || candidate.team_id === team.team_id)
          return old ? {
            ...team,
            jersey_url_snapshot: raceJerseyAssetUrl(old.jersey_url_snapshot, old.logo_url_snapshot) || raceJerseyAssetUrl(team.jersey_url_snapshot, team.logo_url_snapshot),
            logo_url_snapshot: old.logo_url_snapshot || team.logo_url_snapshot,
            primary_color: team.primary_color || old.primary_color,
            secondary_color: team.secondary_color || old.secondary_color,
          } : team
        }) : teamsWithRiders
        participantRecoveryRef.current = { raceId: currentRaceId, teams: recoveredTeams }
        setParticipantTeams(recoveredTeams)
        setParticipantsLoading(false)
        if (assetsIncomplete) scheduleRetry()
        else attempts = 0
      }
      } catch (error) {
        if (!cancelled) {
          setParticipantsError(error instanceof Error ? error.message : String(error))
          setParticipantsLoading(false)
          scheduleRetry()
        }
      } finally {
        inFlight = false
      }
    }

    void loadParticipants()
    window.addEventListener('online', retryAfterReconnect)

    return () => {
      cancelled = true
      if (retryTimer !== null) clearTimeout(retryTimer)
      window.removeEventListener('online', retryAfterReconnect)
    }
  }, [raceId, participantsRetryKey])


  useEffect(() => {
    if (!selectedStage?.id) {
      setLiveState(null)
      return
    }

    let cancelled = false

    let requestInFlight = false
    let nextAttemptAt = 0
    let failures = 0
    setLiveState(null)
    async function loadSelectedStageLiveState() {
      if (!selectedStage?.id || cancelled || requestInFlight || Date.now() < nextAttemptAt) return
      requestInFlight = true
      try {
      const { data, error } = await raceDetailReadRpc(
        'get_race_stage_live_state_v1',
        {
          p_stage_id: selectedStage.id,
        }
      )

      if (cancelled) return

      if (error) {
        console.error(
          'Could not load race stage live state:',
          error
        )
        nextAttemptAt = Date.now() + Math.min(30000, 5000 * 2 ** Math.min(failures++, 3))
        return
      }

      failures = 0
      nextAttemptAt = 0
      const value = Array.isArray(data) ? data[0] : data

      setLiveState(
        value && typeof value === 'object'
          ? (value as RaceStageLiveState)
          : null
      )
      } catch {
        nextAttemptAt = Date.now() + Math.min(30000, 5000 * 2 ** Math.min(failures++, 3))
      } finally {
        requestInFlight = false
      }
    }

    loadSelectedStageLiveState()

    const interval = window.setInterval(
      loadSelectedStageLiveState,
      5000
    )

    return () => {
      cancelled = true
      window.clearInterval(interval)
    }
  }, [selectedStage?.id])

  useEffect(() => {
    const classificationRaceId = race?.id

    if (!classificationRaceId) {
      setAvailableClassificationStageIds([])
      return
    }

    let cancelled = false

    async function loadAvailableClassificationStages() {
      const { data, error } = await supabase
        .from('race_classification_standings')
        .select('after_stage_id')
        .eq('race_id', classificationRaceId)
        .eq('classification_type', 'general')
        .eq('entity_type', 'rider')
        // One GC leader per stage avoids PostgREST's 1,000-row cap for long tours.
        .eq('rank', 1)

      if (cancelled) return

      if (error) {
        console.error(
          'Could not load available classification stages for leaders:',
          error
        )
        setAvailableClassificationStageIds([])
        return
      }

      setAvailableClassificationStageIds(
        Array.from(
          new Set(
            (data ?? [])
              .map((row) => row.after_stage_id)
              .filter(
                (stageId): stageId is string =>
                  typeof stageId === 'string' &&
                  stageId.length > 0
              )
          )
        )
      )
    }

    loadAvailableClassificationStages()

    return () => {
      cancelled = true
    }
  }, [race?.id])

  const latestClassificationStage = useMemo(() => {
    const availableStageIds = new Set(
      availableClassificationStageIds
    )

    return (
      [...stages]
        .filter((stage) =>
          availableStageIds.has(stage.id)
        )
        .sort(
          (left, right) =>
            Number(right.stage_number) -
            Number(left.stage_number)
        )[0] ?? null
    )
  }, [availableClassificationStageIds, stages])

  const classificationResultsStageId =
    latestClassificationStage?.id ?? null

  const selectedStageLiveState =
    liveState?.stage_id === selectedStage?.id
      ? liveState
      : null
  const hideRaceInformation = selectedStageLiveState?.is_live === true
  const lockReplaySpeed = selectedStageLiveState?.speed_locked === true

  const currentMonthStart = useMemo(() => {
    if (!currentGameDate) return null
    return getMonthStartFromGameDate(currentGameDate, currentDayNumber)
  }, [currentGameDate, currentDayNumber])

  const applicationsStatus = race?.applications_status ?? entry?.applications_status ?? null
  const clubApplicationRestricted = isClubApplicationRestrictedRace(race)

  const normalizedRaceStatus = race?.status?.toLowerCase() ?? null
  const startlistLocked = isRaceStartlistLocked(normalizedRaceStatus)
  const raceLifecycleNotice = getRaceLifecycleNotice(normalizedRaceStatus)

  const rawTeamEntryStatus =
    raceEntryStatus ?? race?.existing_application_status ?? entry?.existing_application_status ?? null
  const effectiveTeamEntryStatus = readRegistrationTimelineV2(entry?.metadata) &&
    ['applied', 'provisionally_accepted'].includes(rawTeamEntryStatus?.toLowerCase() ?? '')
    ? 'under_review'
    : rawTeamEntryStatus

  const raceDetailStatus = useMemo(() => {
    if (clubApplicationRestricted && normalizedRaceStatus === 'scheduled' && applicationsStatus === 'open') {
      return 'Club entry unavailable'
    }
    return (
      getRaceWeatherCancellationDisplayStatus(race) ??
      getRaceDetailStatusLabel(
        applicationsStatus,
        normalizedRaceStatus,
        effectiveTeamEntryStatus
      )
    )
  }, [race, applicationsStatus, normalizedRaceStatus, effectiveTeamEntryStatus, clubApplicationRestricted])

  const canApplyForRaceButton = !clubApplicationRestricted && canApplyForRace(
    applicationsStatus,
    effectiveTeamEntryStatus,
    normalizedRaceStatus
  )
  const cancellationTimeline = readRegistrationTimelineV2(entry?.metadata)
  const isRegistrationV2 = Boolean(cancellationTimeline)
  const [registrationClock, setRegistrationClock] = useState<{ raceId: string; gameAt: number } | null>(null)
  // Share one game clock between the timeline and the v2 cancellation control. The
  // database remains authoritative if a click arrives between refreshes.
  useEffect(() => {
    if (!raceId) return
    let disposed = false
    let inFlight = false
    async function refreshRegistrationClock() {
      if (inFlight || document.hidden) return
      inFlight = true
      try {
        const { data, error } = await raceDetailReadRpc('get_current_game_timestamp')
        const gameAt = error ? null : parseRegistrationGameTime(data)
        if (!disposed) setRegistrationClock(gameAt === null ? null : { raceId: raceId!, gameAt })
      } catch {
        if (!disposed) setRegistrationClock(null)
      } finally {
        inFlight = false
      }
    }
    void refreshRegistrationClock()
    const timer = window.setInterval(refreshRegistrationClock, 15000)
    document.addEventListener('visibilitychange', refreshRegistrationClock)
    return () => {
      disposed = true
      window.clearInterval(timer)
      document.removeEventListener('visibilitychange', refreshRegistrationClock)
    }
  }, [raceId])
  const cancellationStatus = effectiveTeamEntryStatus?.toLowerCase() ?? ''
  const cancellationNow = registrationClock && registrationClock.raceId === raceId ? registrationClock.gameAt : null
  const cancellationDeadline = parseRegistrationGameTime(
    cancellationStatus === 'accepted' ? cancellationTimeline?.rider_lock_game_at : cancellationTimeline?.application_close_game_at
  )
  const canCancelApplication = !startlistLocked && (isRegistrationV2
    ? ['accepted', 'applied', 'under_review', 'provisionally_accepted'].includes(cancellationStatus)
      && cancellationNow !== null && cancellationDeadline !== null && cancellationNow < cancellationDeadline
    : ['accepted', 'applied'].includes(cancellationStatus))
  const applicationActionInProgress = applicationActionLoading !== null

  function getRaceActionErrorMessage(value: unknown): string {
    if (!value) return 'Race action failed.'
    if (typeof value === 'string') return value
    if (typeof value === 'object' && 'message' in value) {
      const message = (value as { message?: unknown }).message
      if (typeof message === 'string' && message.trim()) return message
    }
    return 'Race action failed.'
  }


  function getRaceApplicationQuoteErrorMessage(value: unknown): string {
    if (!value) return 'Could not load application preview.'
    if (typeof value === 'string') return value
    if (typeof value === 'object') {
      const record = value as { message?: unknown; error?: unknown }
      if (typeof record.message === 'string' && record.message.trim()) return record.message
      if (typeof record.error === 'string' && record.error.trim()) return record.error
    }
    return 'Could not load application preview.'
  }

  function formatApplicationNumber(value?: number | null): string {
    const parsed = Number(value)
    return Number.isFinite(parsed) ? parsed.toLocaleString() : '—'
  }

  function formatApplicationChance(value?: number | null): string {
    const parsed = Number(value)
    if (!Number.isFinite(parsed)) return '—'
    return `${Math.max(0, Math.min(100, Math.round(parsed)))}%`
  }

  function getApplicationChanceBarWidth(value?: number | null): string {
    const parsed = Number(value)
    if (!Number.isFinite(parsed)) return '0%'
    return `${Math.max(0, Math.min(100, Math.round(parsed)))}%`
  }

  function getApplicationPreviewStatusText(quote: RaceApplicationQuote | null): string {
    if (!quote) return t('application.loadingPreview')

    if (quote.existing_application_status === 'accepted') {
      return t('application.alreadyAccepted')
    }

    if (isPendingRaceApplicationStatus(quote.existing_application_status)) {
      return t('application.alreadyApplied')
    }

    if (quote.can_apply === false) {
      return isRaceDetailEnglish() ? (quote.message ?? t('application.cannotApply')) : t('application.cannotApply')
    }

    return t('application.review')
  }

  async function loadRaceApplicationQuote(): Promise<void> {
    if (!race?.id) return

    setApplicationQuoteLoading(true)
    setApplicationQuoteError(null)
    setApplicationQuote(null)

    const { data, error } = await supabase.functions.invoke('quote-race-application', {
      body: {
        race_id: race.id,
      },
    })

    if (error) {
      setApplicationQuoteError(getRaceApplicationQuoteErrorMessage(error))
      setApplicationQuoteLoading(false)
      return
    }

    const result = (data ?? {}) as RaceApplicationQuote

    if (result.success === false) {
      setApplicationQuote(result)
      setApplicationQuoteError(
        isRaceDetailEnglish() ? (result.error ?? result.message ?? 'Could not load application preview.') : t('application.previewLoadFailed')
      )
      setApplicationQuoteLoading(false)
      return
    }

    setApplicationQuote(result)
    setApplicationQuoteLoading(false)
  }

  function syncLocalEntryStatus(nextStatus: string | null): void {
    setRaceEntryStatus(nextStatus)
    setRace((previousRace) =>
      previousRace
        ? {
            ...previousRace,
            existing_application_status: nextStatus,
          }
        : previousRace
    )
    setEntry((previousEntry) =>
      previousEntry
        ? {
            ...previousEntry,
            existing_application_status: nextStatus,
          }
        : previousEntry
    )
  }

  async function handleNextRaceDetailTutorialStep() {
    const currentStep = raceDetailTutorialSteps[tutorialStepIndex]
    const isLastStep = tutorialStepIndex >= raceDetailTutorialSteps.length - 1

    if (!isLastStep) {
      const nextIndex = tutorialStepIndex + 1
      const nextStep = raceDetailTutorialSteps[nextIndex]

      await saveTutorialProgress('race-detail', 'started', nextStep.key)

      setTutorialStepIndex(nextIndex)
      return
    }

    await saveTutorialProgress('race-detail', 'completed', currentStep?.key ?? null)

    window.sessionStorage.setItem('ppm:auto-start-tutorial', 'race-preparation')
    navigate('/dashboard/race-preparation')
  }

  async function handleFinishRaceDetailTutorialForNow() {
    const currentStep = raceDetailTutorialSteps[tutorialStepIndex]

    await saveTutorialProgress('race-detail', 'completed', currentStep?.key ?? null)

    setTutorialMode('closed')
  }

  async function handleCloseRaceDetailTutorial() {
    const currentStep = raceDetailTutorialSteps[tutorialStepIndex]

    await saveTutorialProgress(
      'race-detail',
      'started',
      currentStep?.key ?? null,
    )

    setTutorialMode('closed')
  }

  async function handleApplyForRace(): Promise<void> {
    if (!race?.id || clubApplicationRestricted || applicationActionInProgress) return

    setApplicationActionError(null)
    setApplicationActionMessage(null)
    setShowApplicationModal(true)
    await loadRaceApplicationQuote()
  }

  async function handleConfirmApplyForRace(): Promise<void> {
    if (!race?.id || clubApplicationRestricted || applicationActionInProgress) return

    setApplicationActionLoading('apply')
    setApplicationActionError(null)
    setApplicationActionMessage(null)

    const { data, error } = await supabase.functions.invoke('apply-for-race', {
      body: {
        race_id: race.id,
      },
    })

    if (error) {
      setApplicationActionError(getRaceActionErrorMessage(error))
      setApplicationActionLoading(null)
      return
    }

    const result = (data ?? {}) as {
      success?: boolean
      error?: string
      message?: string
      entry_status?: string | null
    }

    if (result.success === false) {
      setApplicationActionError(isRaceDetailEnglish() ? (result.error ?? result.message ?? 'Race application failed.') : t('application.applyFailed'))
      setApplicationActionLoading(null)
      return
    }

    syncLocalEntryStatus(result.entry_status ?? (readRegistrationTimelineV2(entry?.metadata) ? 'under_review' : 'applied'))
    setApplicationActionMessage(isRaceDetailEnglish() ? (result.message ?? 'Application submitted.') : t('application.submittedSuccess'))
    setShowApplicationModal(false)
    setApplicationQuote(null)
    setApplicationQuoteError(null)
    setRaceDetailReloadKey((value) => value + 1)
    setApplicationActionLoading(null)
  }

  async function handleCancelApplication(): Promise<void> {
    if (!race?.id || applicationActionInProgress || !canCancelApplication) return

    setApplicationActionLoading('cancel')
    setApplicationActionError(null)
    setApplicationActionMessage(null)

    const { data, error } = await supabase.functions.invoke('cancel-race-application', {
      body: {
        race_id: race.id,
      },
    })

    if (error) {
      setApplicationActionError(getRaceActionErrorMessage(error))
      setApplicationActionLoading(null)
      return
    }

    const result = (data ?? {}) as {
      success?: boolean
      error?: string
      message?: string
      entry_status?: string | null
    }

    if (result.success === false) {
      setApplicationActionError(isRaceDetailEnglish() ? (result.error ?? result.message ?? 'Cancel application failed.') : t('application.cancelFailed'))
      setApplicationActionLoading(null)
      return
    }

    syncLocalEntryStatus(result.entry_status ?? 'withdrawn')
    setApplicationActionMessage(isRaceDetailEnglish() ? (result.message ?? 'Application cancelled.') : t('application.cancelledSuccess'))
    setRaceDetailReloadKey((value) => value + 1)
    setApplicationActionLoading(null)
  }

  function scrollStages(direction: 'left' | 'right'): void {
    const node = stageSliderRef.current
    if (!node) return

    node.scrollBy({
      left: direction === 'left' ? -320 : 320,
      behavior: 'smooth',
    })
  }

  function getProfileNavigationReturnState(context?: {
    raceInfoExpanded?: boolean
    raceInfoTab?: RaceInfoTab
  }) {
    const returnTo = `${location.pathname}${location.search}${location.hash}`

    return {
      from: 'race_detail',
      returnTo,
      returnLabel: t('page.back'),
      returnRaceId: raceId ?? undefined,
      returnScrollX: typeof window !== 'undefined' ? window.scrollX : 0,
      returnScrollY: typeof window !== 'undefined' ? window.scrollY : 0,
      raceInfoExpanded: context?.raceInfoExpanded ?? true,
      raceInfoTab: context?.raceInfoTab ?? 'participants',
    }
  }

  function handleOpenTeamProfile(
    teamId: string,
    context?: { raceInfoExpanded?: boolean; raceInfoTab?: RaceInfoTab }
  ) {
    const normalizedTeamId = teamId?.trim()

    if (!normalizedTeamId) return

    const returnState = getProfileNavigationReturnState(context)
    saveRaceProfileReturnState(returnState)

    if (onOpenTeamProfile) {
      onOpenTeamProfile(normalizedTeamId)
      return
    }

    navigate(`/dashboard/teams/${normalizedTeamId}`, {
      state: returnState,
    })
  }

  function handleOpenRiderProfile(
    riderId: string,
    context?: { raceInfoExpanded?: boolean; raceInfoTab?: RaceInfoTab }
  ) {
    const normalizedRiderId = riderId?.trim()

    if (!normalizedRiderId) return

    const returnState = getProfileNavigationReturnState(context)
    saveRaceProfileReturnState(returnState)

    const viewerTeamIds = getViewerTeamIds(resolvedViewerClubId, viewerClubFamilyIds)
    const viewerRaceRiderIds = getUserRiderIdSet(participantTeams, viewerTeamIds)
    const isViewerRaceRider = viewerRaceRiderIds.has(normalizedRiderId)

    if (isViewerRaceRider) {
      navigate(`/dashboard/my-riders/${normalizedRiderId}`, {
        state: returnState,
      })
      return
    }

    if (onOpenRiderProfile) {
      onOpenRiderProfile(normalizedRiderId)
      return
    }

    navigate(`/dashboard/external-riders/${normalizedRiderId}`, {
      state: returnState,
    })
  }

  function renderStageCard(stage: RaceStage, compact = false) {
    const active = selectedStage?.id === stage.id
    const weatherCanceled = isStageWeatherCanceled(stage)
    const cancellationRiskReason = getStageWeatherCancellationRiskReason(stage)

    return (
      <button
        key={stage.id}
        type="button"
        data-stage-id={stage.id}
        onClick={() => setSelectedStage(stage)}
        className={[
          compact
            ? 'min-h-[92px] min-w-[220px] snap-start rounded-2xl border px-4 py-3 text-left transition'
            : 'min-h-[92px] rounded-2xl border px-4 py-3 text-left transition',
          weatherCanceled
            ? 'border-sky-200 bg-sky-50 text-sky-950 shadow-sm'
            : active
              ? 'border-yellow-200 bg-yellow-50 text-slate-950 shadow-sm'
              : 'border-slate-200 bg-white text-slate-900 hover:bg-slate-50',
        ].join(' ')}
      >
        <div className="text-sm font-medium text-slate-500">
          {getStageDateTimeLabel(
            stage,
            race,
            currentMonthStart,
            currentSeasonNumber,
            currentMonthNumber
          )}
        </div>

        <div className="mt-1 truncate text-base font-semibold">
          {t('stage.stageNumber', { stage: stage.stage_number })}
        </div>

        <div className="mt-1 truncate text-xs opacity-80">
          {formatStageRoute(stage)}
        </div>

        <div className="mt-1 text-xs opacity-75">
          {TERRAIN_TRANSLATION_KEYS[stage.terrain_type]
            ? t(TERRAIN_TRANSLATION_KEYS[stage.terrain_type])
            : humanizeCode(stage.terrain_type)} · {formatKm(stage.distance_km)}
        </div>

        {weatherCanceled ? (
          <div className="mt-2 inline-flex rounded-full bg-red-100 px-2 py-1 text-[11px] font-semibold text-red-800 ring-1 ring-red-200">
            {t('stage.canceledReason', { reason: getStageWeatherCancellationReasonLabel(stage) })}
          </div>
        ) : cancellationRiskReason ? (
          <div className="mt-2 inline-flex rounded-full bg-orange-100 px-2 py-1 text-[11px] font-semibold text-orange-800">
            {t('stage.weatherCancellationLikely')}
          </div>
        ) : null}
      </button>
    )
  }

  if (loading) {
    return (
      <div className="p-6">
        <div className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm">
          {t('page.loading')}
        </div>
      </div>
    )
  }

  if (error || !race) {
    return (
      <div className="p-6">
        <div className="flex flex-wrap items-center gap-4">
          <button
            type="button"
            onClick={handleBackToPreviousPage}
            className="text-sm font-medium text-slate-600 hover:text-slate-900"
          >
            {t('page.back')}
          </button>
        </div>

        <div className="mt-4 rounded-2xl border border-red-200 bg-red-50 p-6 text-red-900">
          {error ?? t('page.notFound')}
        </div>
      </div>
    )
  }

  if (selectedStage && searchParams.get('reportStageId') === selectedStage.id && resolvedViewerClubId && selectedStageLiveState?.results_visible === true &&
            !hideRaceInformation && !isStageWeatherCanceled(selectedStage) &&
            userTeamParticipatedInRace(participantTeams, [resolvedViewerClubId])) {
    return (
      <div className="min-h-screen space-y-5 bg-background text-foreground p-4 sm:p-6">
        <button type="button" className="rounded-xl border border-border bg-card px-4 py-2 text-sm font-semibold" onClick={() => {
          const next = new URLSearchParams(searchParams)
          next.delete('reportStageId')
          setSearchParams(next)
        }}>{t('application.close')}</button>
        <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-sm">
          <div className="flex flex-wrap items-center gap-4 border-b border-yellow-300 bg-yellow-400 p-5 text-slate-950">
            {race.logo_url && <img src={race.logo_url} alt="" className="h-20 w-20 rounded-xl bg-white object-contain p-2" />}
            <div className="flex-1">
              <div className="text-xs font-semibold uppercase tracking-wide">{race.country_code} · {race.category}</div>
              <h1 className="text-2xl font-bold">{race.name}</h1>
              {race.is_stage_race && <p className="font-medium">{selectedStage.stage_number} · {selectedStage.name}</p>}
              <p className="text-sm">{formatStageRoute(selectedStage)} · {selectedStage.distance_km} km</p>
            </div>
            {participantTeams.filter(team => getRoadStageReplayTeamId(team) === resolvedViewerClubId).slice(0,1).map(team => <div key={team.id} className="flex items-center gap-3 rounded-xl bg-white p-3">
              {team.logo_url_snapshot && <img src={team.logo_url_snapshot} alt="" className="h-12 w-12 object-contain" />}
              <div><div className="font-semibold">{getParticipantTeamName(team)}</div><ReportCountry code={team.country_code || team.country_code_snapshot} /></div>
            </div>)}
          </div>
          <div className="grid gap-3 p-3 xl:grid-cols-[minmax(0,45fr)_minmax(0,55fr)]">
            <div className="min-w-0"><RaceStageProfilePanel chartOnly selectedStageId={selectedStage.id} classificationResultsStageId={classificationResultsStageId} selectedStage={selectedStage} race={race} currentGameDate={currentGameDate} participantTeams={participantTeams} hideLiveResults={true} onOpenReplay={handleOpenReplayPage} /></div>
            <StageReportResultsPanel key={selectedStage.id} raceId={race.id} stageId={selectedStage.id} participantTeams={participantTeams} currentClubId={resolvedViewerClubId} viewerClubFamilyIds={viewerClubFamilyIds} onOpenTeamProfile={handleOpenTeamProfile} onOpenRiderProfile={handleOpenRiderProfile}/>
          </div>
        </div>
        <StagePerformanceReportButton key={selectedStage.id + ':' + resolvedViewerClubId} stageId={selectedStage.id} teamId={resolvedViewerClubId} raceId={race.id} oneDay={!race.is_stage_race} autoOpen locale={i18n.resolvedLanguage || i18n.language || 'en'} renderRiderCountry={(id) => {
          const rider = participantTeams.flatMap(team => team.riders).find(item => item.rider_id === id)
          return <ReportCountry code={rider?.country_code_snapshot || rider?.country_code} />
        }} t={(key) => t('stagePerformanceReport.' + key, { defaultValue: key })} />
      </div>
    )
  }

  if (replayStageIdFromUrl && replayStage) {
    return (
      <SimpleRaceReplayPage
        race={race}
        stage={replayStage}
        participantTeams={participantTeams}
        onClose={handleCloseReplayPage}
        onShadowPreview={setUniversalShadowResultsPreview}
      />
    )
  }


  return (
    <>
      {showApplicationModal ? (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/45 p-4">
          <div className="max-h-[90vh] w-full max-w-3xl overflow-y-auto rounded-3xl border border-slate-200 bg-white p-6 shadow-2xl">
            <div className="flex items-start justify-between gap-4">
              <div>
                <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
                  {t('application.preview')}
                </div>

                <h2 className="mt-2 text-2xl font-bold tracking-tight text-slate-950">
                  {race.name}
                </h2>

                <p className="mt-2 text-sm text-slate-600">
                  {getApplicationPreviewStatusText(applicationQuote)}
                </p>
              </div>

              <button
                type="button"
                onClick={() => {
                  if (applicationActionInProgress) return
                  setShowApplicationModal(false)
                  setApplicationQuoteError(null)
                }}
                disabled={applicationActionInProgress}
                className="rounded-full border border-slate-200 bg-white px-3 py-1 text-sm font-semibold text-slate-600 hover:bg-slate-50 disabled:cursor-not-allowed disabled:text-slate-400"
              >
                {t('application.close')}
              </button>
            </div>

            {applicationQuoteLoading ? (
              <div className="mt-6 rounded-2xl border border-slate-200 bg-slate-50 px-4 py-5 text-sm font-medium text-slate-600">
                {t('application.loadingPreview')}
              </div>
            ) : null}

            {applicationQuoteError ? (
              <div className="mt-6 rounded-2xl border border-red-200 bg-red-50 px-4 py-3 text-sm font-medium text-red-800">
                {applicationQuoteError}
              </div>
            ) : null}

            {applicationQuote ? (
              <div className="mt-6 grid gap-4 lg:grid-cols-[1fr_1fr]">
                <div className="rounded-2xl border border-slate-200 bg-white p-4">
                  <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
                    {t('application.acceptanceEstimate')}
                  </div>

                  <div className="mt-3 flex items-end justify-between gap-3">
                    <div>
                      <div className="text-3xl font-bold text-slate-950">
                        {formatApplicationChance(applicationQuote.estimated_acceptance_chance_pct)}
                      </div>
                      <div className="mt-1 text-sm font-semibold text-slate-700">
                        {getLocalizedApplicationChanceLabel(applicationQuote.chance_label)}
                      </div>
                    </div>

                    <div className="text-right text-xs text-slate-500">
                      {getLocalizedCompetitionPressure(applicationQuote.competition_pressure_label)}
                    </div>
                  </div>

                  <div className="mt-4 h-2 overflow-hidden rounded-full bg-slate-100">
                    <div
                      className="h-full rounded-full bg-slate-800"
                      style={{
                        width: getApplicationChanceBarWidth(
                          applicationQuote.estimated_acceptance_chance_pct
                        ),
                      }}
                    />
                  </div>

                  <p className="mt-3 text-xs leading-5 text-slate-500">
                    {getLocalizedApplicationChanceSummary(applicationQuote.chance_summary)}
                  </p>
                </div>

                <div className="rounded-2xl border border-slate-200 bg-white p-4">
                  <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
                    {t('application.prestigeCommitment')}
                  </div>

                  <div className="mt-3 flex items-end justify-between gap-3">
                    <div>
                      <div className="text-3xl font-bold text-slate-950">
                        {formatApplicationNumber(applicationQuote.commitment_score)}
                      </div>
                      <div className="mt-1 text-sm font-semibold text-slate-700">
                        {t('application.applicationStrength')}
                      </div>
                    </div>

                    <div className="text-right text-xs text-slate-500">
                      {t('application.scorePreview', { score: formatApplicationNumber(applicationQuote.acceptance_score_preview) })}
                    </div>
                  </div>

                  <div className="mt-4 h-2 overflow-hidden rounded-full bg-slate-100">
                    <div
                      className="h-full rounded-full bg-slate-800"
                      style={{
                        width: getApplicationChanceBarWidth(applicationQuote.commitment_score),
                      }}
                    />
                  </div>

                  <p className="mt-3 text-xs leading-5 text-slate-500">
                    {t('application.scoreExplanation')}
                  </p>
                </div>

                <div className="rounded-2xl border border-slate-200 bg-slate-50 p-4 lg:col-span-2">
                  <div className="grid gap-3 text-sm md:grid-cols-4">
                    <div>
                      <div className="text-xs text-slate-500">{t('application.appliedTeams')}</div>
                      <div className="mt-1 font-bold text-slate-950">
                        {formatApplicationNumber(applicationQuote.submitted_application_teams)}
                      </div>
                    </div>

                    <div>
                      <div className="text-xs text-slate-500">{t('application.acceptedTeams')}</div>
                      <div className="mt-1 font-bold text-slate-950">
                        {formatApplicationNumber(applicationQuote.accepted_teams)}
                      </div>
                    </div>

                    <div>
                      <div className="text-xs text-slate-500">{t('application.targetTeams')}</div>
                      <div className="mt-1 font-bold text-slate-950">
                        {formatApplicationNumber(applicationQuote.target_teams)}
                      </div>
                    </div>

                    <div>
                      <div className="text-xs text-slate-500">{t('application.maxTeams')}</div>
                      <div className="mt-1 font-bold text-slate-950">
                        {formatApplicationNumber(applicationQuote.max_teams)}
                      </div>
                    </div>
                  </div>

                  <div className="mt-4 grid gap-3 text-sm md:grid-cols-3">
                    <div className="rounded-xl bg-white px-3 py-2">
                      <div className="text-xs text-slate-500">{t('application.ridersRequired')}</div>
                      <div className="mt-1 font-semibold text-slate-950">
                        {formatApplicationNumber(applicationQuote.min_riders_per_team)}–{formatApplicationNumber(applicationQuote.max_riders_per_team)}
                      </div>
                    </div>

                    <div className="rounded-xl bg-white px-3 py-2">
                      <div className="text-xs text-slate-500">{t('application.teamListAnnouncement')}</div>
                      <div className="mt-1 font-semibold text-slate-950">
                        {applicationQuote.team_list_announcement_label ?? '—'}
                      </div>
                    </div>

                    <div className="rounded-xl bg-white px-3 py-2">
                      <div className="text-xs text-slate-500">{t('application.riderDeadline')}</div>
                      <div className="mt-1 font-semibold text-slate-950">
                        {applicationQuote.rider_submission_deadline_label ?? '—'}
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            ) : null}

            <div className="mt-6 flex flex-wrap justify-end gap-2 border-t border-slate-100 pt-4">
              <button
                type="button"
                onClick={() => {
                  if (applicationActionInProgress) return
                  setShowApplicationModal(false)
                  setApplicationQuoteError(null)
                }}
                disabled={applicationActionInProgress}
                className="rounded-full border border-slate-200 bg-white px-4 py-2 text-sm font-semibold text-slate-700 hover:bg-slate-50 disabled:cursor-not-allowed disabled:text-slate-400"
              >
                {t('application.notNow')}
              </button>

              <button
                type="button"
                onClick={handleConfirmApplyForRace}
                disabled={
                  applicationActionInProgress ||
                  applicationQuoteLoading ||
                  !applicationQuote ||
                  applicationQuote.can_apply === false
                }
                className={`rounded-full border px-4 py-2 text-sm font-semibold transition ${
                  applicationActionInProgress ||
                  applicationQuoteLoading ||
                  !applicationQuote ||
                  applicationQuote.can_apply === false
                    ? 'cursor-not-allowed border-slate-200 bg-slate-100 text-slate-400'
                    : 'border-yellow-200 bg-yellow-50 text-slate-950 hover:bg-yellow-100'
                }`}
              >
                {applicationActionLoading === 'apply' ? t('application.submitting') : t('application.submit')}
              </button>
            </div>
          </div>
        </div>
      ) : null}

      <div className="space-y-6 p-6">
        <div className="flex flex-wrap items-center gap-4">
          <button
            type="button"
            onClick={handleBackToPreviousPage}
            className="text-sm font-medium text-slate-600 hover:text-slate-900"
          >
            {t('page.back')}
          </button>
        </div>

      <div className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm">
        <div className="grid grid-cols-1 gap-6 xl:grid-cols-[minmax(0,1fr)_340px] xl:items-stretch">
          <div>
            <div className="mb-2 flex flex-wrap gap-2">
              <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
                {race.category}
              </span>

              <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
                {race.is_stage_race
                  ? t(race.stage_count === 1 ? 'page.stageCountOne' : 'page.stageCount', { count: race.stage_count })
                  : t('page.oneDayRace')}
              </span>

              <span
                className={`rounded-full px-3 py-1 text-xs font-semibold ${getRaceDetailStatusBadgeClass(
                  raceDetailStatus
                )}`}
              >
                {raceDetailStatus === 'Race active'
                  ? t('status.raceActive')
                  : raceDetailStatus === 'Race finished'
                    ? t('status.raceFinished')
                    : raceDetailStatus === 'Race canceled'
                      ? t('status.raceCanceled')
                      : raceDetailStatus === 'Applications closed'
                        ? t('status.applicationsClosed')
                        : raceDetailStatus}
              </span>
            </div>

            <div className="flex items-center gap-3">
              {isWorldRoadChampionshipRace(race) ? (
                race.logo_url ? (
                  <img
                    src={race.logo_url}
                    alt="World Road Championship"
                    className="h-9 w-9 rounded-lg border border-slate-200 bg-white object-contain p-1"
                  />
                ) : (
                  <div className="flex h-9 w-9 items-center justify-center rounded-lg border border-sky-200 bg-sky-50 text-lg" aria-hidden="true">
                    🌐
                  </div>
                )
              ) : (
                <RaceTitleFlag code={race.country_code} />
              )}

              <h1 className="text-3xl font-bold tracking-tight text-slate-950">
                {race.name}
              </h1>
            </div>

            <div className="mt-3 text-sm font-medium text-slate-600">
              {formatRaceHeaderHostLine(
                race,
                currentMonthStart,
                currentSeasonNumber,
                currentMonthNumber
              )}
            </div>

            {race.description ? (
              <div className="mt-2 max-w-3xl text-sm text-slate-600">
                {race.description}
              </div>
            ) : null}

            {isWorldRoadChampionshipRace(race) ? (
              <div className="mt-4 max-w-4xl rounded-2xl border border-sky-200 bg-gradient-to-r from-sky-50 via-white to-amber-50 px-4 py-4">
                <div className="flex items-start gap-3">
                  {race.logo_url ? (
                    <img
                      src={race.logo_url}
                      alt="World Road Championship"
                      className="h-12 w-12 shrink-0 rounded-lg border border-slate-200 bg-white object-contain p-1"
                    />
                  ) : (
                    <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-lg border border-sky-200 bg-sky-50 text-xl" aria-hidden="true">
                      🌐
                    </div>
                  )}
                  <div>
                    <div className="text-sm font-bold text-slate-950">
                      World Road Championship Grand Finale
                    </div>
                    <p className="mt-1 text-sm leading-6 text-slate-600">
                      This one-day race is reserved for the current season's National Road Champions.
                      Each national champion is invited automatically after winning the national final.
                      The club manager may allow or refuse participation before the decision deadline;
                      unavailable or injured riders are removed from the startlist.
                    </p>
                    <div className="mt-3 flex flex-wrap gap-2 text-xs font-semibold">
                      <span className="rounded-full bg-sky-100 px-2.5 py-1 text-sky-800">{t('summary.nationalChampionsOnly')}</span>
                      <span className="rounded-full bg-emerald-100 px-2.5 py-1 text-emerald-800">{t('summary.allTeamCostsCovered')}</span>
                      <span className="rounded-full bg-slate-100 px-2.5 py-1 text-slate-700">
                        No prize money
                      </span>
                      <span className="rounded-full bg-amber-100 px-2.5 py-1 text-amber-800">
                        Winner becomes World Road Champion
                      </span>
                      <span className="rounded-full bg-violet-100 px-2.5 py-1 text-violet-800">
                        Normal fatigue & morale effects
                      </span>
                    </div>
                  </div>
                </div>
              </div>
            ) : null}

<div data-tutorial-target="race-detail-overview">
            <RaceEntryHeaderSummary
              race={race}
              entry={entry}
              acceptedTeamsCount={
                participantTeams.length > 0
                  ? participantTeams.length
                  : race.accepted_teams ?? entry?.accepted_teams ?? 0
              }
            />
</div>

            {raceLifecycleNotice ? (
              <div className="mt-5 rounded-2xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm font-medium text-emerald-800">
                {raceLifecycleNotice === 'Race active. The startlist is locked and this race is awaiting race simulation.'
                  ? t('status.activeNotice')
                  : raceLifecycleNotice === 'Race finished. Applications and rider submissions are closed.'
                    ? t('status.finishedNotice')
                    : raceLifecycleNotice === 'Race cancelled. Applications and rider submissions are closed.'
                      ? t('status.cancelledNotice')
                      : raceLifecycleNotice}
              </div>
            ) : null}

            {getRaceWeatherCancellationStatus(race) ? (
              <div className="mt-5">
                <WeatherCancellationNotice race={race} />
              </div>
            ) : null}

            {applicationActionError ? (
              <div className="mt-5 rounded-2xl border border-red-200 bg-red-50 px-4 py-3 text-sm font-medium text-red-800">
                {applicationActionError}
              </div>
            ) : null}

            {applicationActionMessage ? (
              <div className="mt-5 rounded-2xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm font-medium text-emerald-800">
                {applicationActionMessage}
              </div>
            ) : null}

            <div data-tutorial-target="race-application" className="mt-5 flex flex-wrap gap-2">
              {clubApplicationRestricted ? (
                <span className="rounded-full border border-slate-200 bg-slate-50 px-3 py-2 text-xs font-semibold text-slate-700">
                  Individual / national-team event — club applications are not allowed.
                </span>
              ) : startlistLocked ? (
                <span className="rounded-full border border-slate-200 bg-slate-50 px-3 py-1 text-xs font-semibold text-slate-600">
                  {t('summary.startlistLocked')}
                </span>
              ) : (
                <>
                  {canApplyForRaceButton ? (
                    <button
                      type="button"
                      onClick={handleApplyForRace}
                      disabled={tutorialMode === "steps" || applicationActionInProgress}
                      className={`rounded-full border px-3 py-1 text-xs font-semibold transition ${
                        applicationActionInProgress
                          ? 'cursor-wait border-slate-200 bg-slate-100 text-slate-400'
                          : 'border-yellow-200 bg-yellow-50 text-slate-900 hover:bg-yellow-100'
                      }`}
                    >
                      {applicationActionLoading === 'apply' ? t('summary.applying') : t('summary.apply')}
                    </button>
                  ) : null}

                  <button
                    type="button"
                    onClick={handleCancelApplication}
                    disabled={tutorialMode === "steps" || !canCancelApplication || applicationActionInProgress}
                    className={`rounded-full border px-3 py-1 text-xs font-semibold transition ${
                      canCancelApplication && !applicationActionInProgress
                        ? 'border-red-200 bg-white text-red-700 hover:bg-red-50'
                        : 'cursor-not-allowed border-slate-200 bg-white text-slate-400'
                    }`}
                  >
                    {applicationActionLoading === 'cancel' ? t('summary.cancelling') : t('summary.cancelApplication')}
                  </button>
                </>
              )}
            </div>
          </div>

          <div className="flex min-h-[188px] flex-col items-center justify-center gap-4 p-6 xl:self-stretch">
            {isWorldRoadChampionshipRace(race) ? (
              <WorldChampionshipPastWinners
                seasonNumber={getGameDatePartsFromStoredRaceDate(race.start_date)?.seasonNumber ?? 0}
              />
            ) : null}
            {race.logo_url ? (
              <img
                src={race.logo_url}
                alt={`${race.name} logo`}
                className="max-h-[220px] max-w-full object-contain"
              />
            ) : (
              <div className="text-center text-sm text-slate-500">
                {t('page.tourLogoUnavailable')}
              </div>
            )}
          </div>
        </div>
      </div>

<div data-tutorial-target="race-timeline">
      <RaceEntryTimeline key={race.id} race={race} entry={entry} stages={stages}
        today={currentGameDate} now={cancellationNow}
        acceptedTeams={participantTeams.length || race.accepted_teams || entry?.accepted_teams || 0} />
</div>

      <div data-tutorial-target="race-stages" className="rounded-3xl border border-slate-200 bg-white p-4 shadow-sm">
        <div className="mb-3 flex items-center justify-between gap-3">
          <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
            {t('page.stages')}
          </div>

          {stages.length > 1 ? (
            <div className="flex gap-2 md:hidden" aria-label={t('page.stages')}>
              <button
                type="button"
                onClick={() => {
                  const index = Math.max(0, stages.findIndex(stage => stage.id === selectedStage?.id))
                  setSelectedStage(stages[Math.max(0, index - 1)])
                }}
                disabled={!selectedStage || selectedStage.id === stages[0]?.id}
                aria-label={t('page.stages') + ' ←'}
                className="flex h-11 w-11 items-center justify-center rounded-lg border border-slate-200 bg-white text-lg text-slate-700 disabled:opacity-35"
              >←</button>
              <span className="flex min-w-[64px] items-center justify-center text-xs text-slate-500" aria-live="polite">
                {Math.max(1, stages.findIndex(stage => stage.id === selectedStage?.id) + 1)} / {stages.length}
              </span>
              <button
                type="button"
                onClick={() => {
                  const index = Math.max(0, stages.findIndex(stage => stage.id === selectedStage?.id))
                  setSelectedStage(stages[Math.min(stages.length - 1, index + 1)])
                }}
                disabled={!selectedStage || selectedStage.id === stages[stages.length - 1]?.id}
                aria-label={t('page.stages') + ' →'}
                className="flex h-11 w-11 items-center justify-center rounded-lg border border-slate-200 bg-white text-lg text-slate-700 disabled:opacity-35"
              >→</button>
            </div>
          ) : null}

          {stages.length > 5 ? (
            <div className="hidden gap-2 md:flex">
              <button
                type="button"
                onClick={() => scrollStages('left')}
                className="rounded-full border border-slate-200 bg-white px-3 py-1 text-sm font-semibold text-slate-700 hover:bg-slate-50"
              >
                ←
              </button>

              <button
                type="button"
                onClick={() => scrollStages('right')}
                className="rounded-full border border-slate-200 bg-white px-3 py-1 text-sm font-semibold text-slate-700 hover:bg-slate-50"
              >
                →
              </button>
            </div>
          ) : null}
        </div>

        {stages.length > 0 ? (
          <div className="md:hidden" data-ppm-mobile-single-stage="true">
            {renderStageCard(selectedStage ?? stages[0])}
          </div>
        ) : null}
        <div className="hidden md:block">
        {stages.length <= 5 ? (
          <div
            className={[
              'grid gap-2',
              stages.length <= 1
                ? 'grid-cols-1'
                : stages.length === 2
                  ? 'grid-cols-1 md:grid-cols-2'
                  : stages.length === 3
                    ? 'grid-cols-1 md:grid-cols-3'
                    : stages.length === 4
                      ? 'grid-cols-1 md:grid-cols-4'
                      : 'grid-cols-1 md:grid-cols-5',
            ].join(' ')}
          >
            {stages.map((stage) => renderStageCard(stage))}
          </div>
        ) : (
          <div
            ref={stageSliderRef}
            className="flex snap-x gap-2 overflow-x-auto scroll-smooth pb-1"
          >
            {stages.map((stage) => renderStageCard(stage, true))}
          </div>
        )}
        </div>
      </div>

      {selectedStage ? (
        <div className="w-full space-y-6">
          <RaceStageProfilePanel
            selectedStageId={selectedStage?.id ?? null}
            classificationResultsStageId={classificationResultsStageId}
            selectedStage={selectedStage}
            race={race}
            currentGameDate={currentGameDate}
            currentClubId={resolvedViewerClubId}
            viewerClubFamilyIds={viewerClubFamilyIds}
            participantTeams={participantTeams}
            hideLiveResults={hideRaceInformation}
            onOpenReplay={handleOpenReplayPage}
            reportAction={resolvedViewerClubId && selectedStageLiveState?.results_visible === true &&
            !hideRaceInformation && !isStageWeatherCanceled(selectedStage) &&
            userTeamParticipatedInRace(participantTeams, [resolvedViewerClubId]) ? (
              <StagePerformanceReportEntry key={selectedStage.id + ':' + resolvedViewerClubId} stageId={selectedStage.id} teamId={resolvedViewerClubId} oneDay={!race.is_stage_race} t={(key)=>t('stagePerformanceReport.'+key,{defaultValue:key})} onOpen={()=>{
                const next = new URLSearchParams(searchParams)
                next.set('reportStageId', selectedStage.id)
                next.delete('replayStageId')
                setSearchParams(next)
                window.scrollTo({ top: 0, behavior: 'auto' })
              }} />
            ) : null}
          />



          {!hideRaceInformation ? (
<div data-tutorial-target="race-review">
            <RaceResultsHub
              race={race}
              stages={stages}
              preferredStageId={selectedStage.id}
              participantTeams={participantTeams}
              participantsLoading={participantsLoading}
              participantsError={participantsError}
              onRetryParticipants={() => setParticipantsRetryKey((value) => value + 1)}
              currentClubId={resolvedViewerClubId}
              viewerClubFamilyIds={viewerClubFamilyIds}
              teamEntryStatus={effectiveTeamEntryStatus}
              restoreRaceInformationOpen={getRaceInformationRestoreState().expanded}
              restoreRaceInformationTab={getRaceInformationRestoreState().tab}
              onOpenTeamProfile={handleOpenTeamProfile}
              onOpenRiderProfile={handleOpenRiderProfile}
              stageResultsOverride={effectiveStageResultsOverride}
            />
</div>
          ) : null}
        </div>
      ) : (
        <div className="rounded-2xl border border-slate-200 bg-white p-6 text-slate-500 shadow-sm">
          {t('page.noStages')}
        </div>
      )}

      {race.name === tourName && !tutorialLoading && tutorialMode === 'steps' ? (
        <TutorialTargetFrame
          target={raceDetailTutorialSteps[tutorialStepIndex].target ?? 'dashboard-page-body'}
        />
      ) : null}

      {race.name === tourName && !tutorialLoading && tutorialMode === 'steps' ? (
        <TutorialOverlay
          open
          variant="panel"
          title={[t('tutorial.profileTitle'), t('summary.apply'), registrationLabels(i18n.resolvedLanguage ?? i18n.language).timeline,
            t('page.stages'), t('stage.profile'), t('stage.points'), t('weather.title'), t('participants.raceInformation')][tutorialStepIndex]}
          body={guideStep.body}
          accessNote={raceDetailTutorialSteps[tutorialStepIndex].accessNote}
          tip={raceDetailTutorialSteps[tutorialStepIndex].tip}
          stepLabel={`${tutorialStepIndex + 1}/${raceDetailTutorialSteps.length}`}
          primaryAction={
            tutorialStepIndex === raceDetailTutorialSteps.length - 1 ? guideStep.primaryAction : t('tutorial.next')
          }
          secondaryAction={
            tutorialStepIndex === raceDetailTutorialSteps.length - 1
              ? t('tutorial.finish')
              : t('tutorial.skip')
          }
          onPrimary={handleNextRaceDetailTutorialStep}
          onSecondary={
            tutorialStepIndex === raceDetailTutorialSteps.length - 1
              ? handleFinishRaceDetailTutorialForNow
              : handleFinishRaceDetailTutorialForNow
          }
          onClose={handleCloseRaceDetailTutorial}
        />
      ) : null}

      </div>
    </>
  )
}

