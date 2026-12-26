import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { Link, useLocation, useNavigate } from 'react-router'
import { useTranslation } from 'react-i18next'
import {
  Activity,
  Calculator,
  CalendarRange,
  GraduationCap,
  Flag,
  ScanSearch,
  HeartPulse,
  Building2,
  AlertTriangle,
  ChevronLeft,
  ChevronRight,
  Crown,
  Gauge,
  LockKeyhole,
  RefreshCw,
  Save,
  Settings2,
  ShoppingCart,
  Target,
  Trash2,
  TrendingUp,
  WandSparkles,
  Zap,
} from 'lucide-react'
import { supabase } from '../../lib/supabase'
import appI18n from '../../i18n'
import PremiumSeasonPlannerPanel from './calendar/PremiumSeasonPlannerPanel'
import {
  PremiumFinancialSimulator,
  PremiumSponsorIntelligence,
} from './finance/PremiumFinanceTools'

type TabKey =
  | 'summary'
  | 'strategy'
  | 'season'
  | 'transfers'
  | 'finance'
  | 'sponsors'
  | 'development'
  | 'youth'
  | 'national'
  | 'scouting'
  | 'staff'
  | 'infrastructure'
  | 'templates'

type PremiumStatusRow = {
  is_premium: boolean
  access_tier?: string
  access_until?: string | null
}

type SeasonPlannerRow = {
  race_preparation_id: string
  race_id: string
  race_name: string
  country_code?: string | null
  start_city?: string | null
  finish_city?: string | null
  category: string | null
  race_type: string | null
  start_date: string
  end_date: string
  preparation_status: string | null
  startlist_status: string | null
  rider_submission_deadline_on: string | null
  setup_window_opens_on: string | null
  total_stages: number
  saved_stage_plans: number
  sponsor_target_count: number
  planning_state: string
}

type ShortlistRow = {
  shortlist_id: string
  rider_id: string
  rider_name: string
  country_code: string | null
  role: string | null
  age_years: number | null
  overall_label: string | null
  potential_label: string | null
  current_club_name: string | null
  availability_type?: string | null
  availability_label: string | null
  transfer_price: number | null
  expected_salary_weekly: number | null
  is_scouted: boolean
}

type TransferAlert = {
  id: string
  search_name: string | null
  target_name: string
  alert_type: string
  message: string
  created_at: string
  is_read: boolean
}

type SponsorObjective = {
  objective_id: string
  club_sponsor_id?: string | null
  sponsor_name: string
  sponsor_kind?: string | null
  objective_title: string
  objective_code?: string | null
  required_result?: string | null
  target_race_id?: string | null
  target_race_country?: string | null
  target_race_category?: string | null
  target_race_type?: string | null
  target_race_start_date?: string | null
  target_race_end_date?: string | null
  user_visible_deadline_label?: string | null
  display_status_label?: string | null
  reward_amount: number
  target_value: number
  current_value: number
  objective_status: string
  objective_result_state: string | null
  target_race_name: string | null
  target_check_game_date: string | null
  eligible_to_game_date: string | null
  progress_text: string | null
  target_text: string | null
  remaining_value: number
  progress_pct: number
  risk_band: string
}

type RiderDevelopment = {
  rider_id: string
  display_name: string
  country_code: string | null
  role: string | null
  birth_date: string | null
  overall: number | null
  potential: number | null
  fatigue: number | null
  morale: number | null
  availability_status: string | null
  latest_net_change: number | null
  latest_overall_delta: number | null
  development_8w: number
  overall_delta_8w: number
  weeks_recorded: number
}

type Workspace = {
  scope_note: string
  game_now: string
  club: {
    id: string
    name: string
    cash_balance: number
  } | null
  summary: {
    weekly_income: number
    weekly_expenses: number
    weekly_net: number
    rider_wages_weekly: number
    staff_wages_weekly: number
    active_sponsor_monthly_income: number
    policy_cost_last_30_game_days: number
    upcoming_races_60d: number
    unread_transfer_alerts: number
    shortlist_count: number
    active_sponsor_objectives: number
  }
  season_planner: SeasonPlannerRow[]
  transfer_command: {
    shortlist: ShortlistRow[]
    saved_searches: Array<Record<string, any>>
    alerts: TransferAlert[]
    pipeline: {
      open_transfer_offers: number
      open_transfer_negotiations: number
      open_free_agent_negotiations: number
    }
  }
  finance: {
    balance: number
    weekly_income: number
    weekly_expenses: number
    weekly_net: number
    rider_wages_weekly: number
    staff_wages_weekly: number
    active_sponsor_monthly_income: number
    policy_cost_last_30_game_days: number
    cashflow: Array<{
      bucket_date: string
      income: number
      expenses: number
      net: number
    }>
  }
  sponsor_intelligence: SponsorObjective[]
  rider_development: RiderDevelopment[]
  youth_command: {
    available: boolean
    has_academy: boolean
    riders_count: number
    rider_limit: number
    upcoming_races: number
    pending_invitations: number
    scouting_reports_pending: number
    scouting_reports_total: number
    graduation_decisions_pending: number
    riders_nearing_graduation: number
    latest_races: Array<{race_id: string; race_name: string; race_date: string; status: string | null}>
    graduation_candidates: Array<{id: string; youth_rider_id: string; rider_name: string; decision: string; became_eligible_on: string}>
  }
  national_command: {
    has_association: boolean
    association_name: string | null
    country_code: string | null
    role: string | null
    is_coach: boolean
    national_championships_upcoming: number
    next_event_date: string | null
    squad_ready: boolean
    selected_riders: number
    squad_target: number
    lineups_ready: number
    lineup_target: number
    pending_lineup_deadlines: number
    upcoming_events: Array<{event_id: string; event_date: string; race_day: number; race_type: string; lineup_deadline: string; lineup_ready: boolean}>
  }
  scouting_command: {
    unread_reports: number
    reports_total: number
    active_tasks: number
    shortlist_matches: number
    active_task_details: Array<{id: string; rider_id: string; rider_name: string; status: string; completes_at_game_ts: string | null}>
    recent_reports: Array<{
      id: string; rider_id: string; rider_name: string; precision_tier: string | null;
      review_status: string | null; created_at: string
    }>
  }
  staff_command: {
    active_staff: number
    vacant_key_roles: number
    expiring_contracts: number
    fatigue_watch: number
    injured_or_unavailable: number
    recovery_watch: Array<{rider_id: string; rider_name: string; fatigue: number; availability_status: string; unavailable_until: string | null}>
    upcoming_contracts: Array<{
      id: string; staff_name: string; role_type: string; contract_expires_at: string
    }>
  }
  infrastructure_command: {
    jobs_in_progress: number
    facility_upgrades_completed: number
    repair_jobs_in_progress: number
    equipment_under_50_condition: number
    supply_shortages: number
    monthly_maintenance: number
    next_upgrades: Array<{facility_key: string; target_level: number; cost_cash: number; duration_game_days: number}>
    upcoming_projects: Array<{
      target_key: string; job_type: string; status: string; complete_game_date: string | null
    }>
  }
  attention_queue: Array<{
    issue_id: string
    severity: 'info' | 'warning' | 'danger'
    title: string
    description: string
    route: string
    priority: number
  }>
}

type StrategyCandidate = {
  rider_id: string
  display_name: string
  country_code: string | null
  role: string | null
  overall: number | null
  potential: number | null
  fatigue: number | null
  morale: number | null
  currently_selected: boolean
  suitability_score: number
}

type StrategyStage = {
  stage_id: string
  stage_number: number
  stage_name: string | null
  stage_date: string
  terrain_type: string | null
  profile_type: string | null
  stage_format: string | null
  distance_km: number | null
  elevation_gain_m: number | null
  current_plan: {
    stage_plan_id: string
    status: string
    stage_objective: string | null
    team_strategy: string | null
    risk_level: string | null
    last_saved_at: string | null
  } | null
  top_candidates: StrategyCandidate[]
}

type StrategyLab = {
  scope_note: string
  race: {
    race_preparation_id: string
    race_id: string
    race_name: string
    category: string | null
    race_type: string | null
    start_date: string
    end_date: string
    preparation_status: string | null
    startlist_status: string | null
  }
  stages: StrategyStage[]
}

type PremiumTemplate = {
  id: string
  club_id: string
  user_id: string
  template_type:
    | 'race_strategy'
    | 'training'
    | 'financial_scenario'
    | 'season_plan'
  name: string
  payload_json: Record<string, any>
  is_default: boolean
  created_at: string
  updated_at: string
}

type AutomationRule = {
  id: string
  rule_type: 'strategy_prefill' | 'training_prefill'
  name: string
  template_id: string
  template_name: string
  template_type: string
  match_json: Record<string, string>
  is_enabled: boolean
  last_matched_at: string | null
}

const TABS: Array<{
  key: TabKey
  icon: React.ComponentType<{ size?: number; className?: string }>
}> = [
  { key: 'summary', icon: Gauge },
  { key: 'strategy', icon: Activity },
  { key: 'season', icon: CalendarRange },
  { key: 'transfers', icon: ShoppingCart },
  { key: 'finance', icon: Calculator },
  { key: 'sponsors', icon: Target },
  { key: 'development', icon: TrendingUp },
  { key: 'youth', icon: GraduationCap },
  { key: 'national', icon: Flag },
  { key: 'scouting', icon: ScanSearch },
  { key: 'staff', icon: HeartPulse },
  { key: 'infrastructure', icon: Building2 },
  { key: 'templates', icon: WandSparkles },
]

function parseStoredMainClubId(): string | null {
  if (typeof window === 'undefined') return null

  try {
    const raw = window.localStorage.getItem('ppm-main-club')
    if (!raw) return null
    const parsed = JSON.parse(raw) as Record<string, unknown>
    return typeof parsed.id === 'string' && parsed.id ? parsed.id : null
  } catch {
    return null
  }
}

function formatCurrency(value: number | null | undefined): string {
  const numeric = Number(value ?? 0)
  const amount = Math.round(Number.isFinite(numeric) ? numeric : 0)
  const sign = amount < 0 ? '-' : ''
  return sign + String.fromCharCode(36) + Math.abs(amount).toLocaleString('en-US')
}

function formatNumber(value: number | null | undefined): string {
  return new Intl.NumberFormat(appI18n.resolvedLanguage || appI18n.language || undefined, {
    maximumFractionDigits: 1,
  }).format(Number(value ?? 0))
}

function formatGameDate(value: string | null | undefined): string {
  if (!value) return '—'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value

  const season = Math.max(1, date.getUTCFullYear() - 1999)
  const month = date.toLocaleString(appI18n.resolvedLanguage || appI18n.language || undefined, {
    month: 'short',
    timeZone: 'UTC',
  })

  return appI18n.t('premiumCenter:common.seasonDate', { season, day: String(date.getUTCDate()).padStart(2, '0'), month })
}

function formatGameDateShort(value: string | null | undefined): string {
  if (!value) return '—'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value

  const month = date.toLocaleString(appI18n.resolvedLanguage || appI18n.language || undefined, {
    month: 'short',
    timeZone: 'UTC',
  })

  return `${String(date.getUTCDate()).padStart(2, '0')} ${month}`
}

function formatGameDateParts(value: string | null | undefined): {
  seasonLabel: string
  dateLabel: string
} {
  if (!value) return { seasonLabel: '—', dateLabel: '—' }
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) {
    return { seasonLabel: value, dateLabel: '' }
  }

  const season = Math.max(1, date.getUTCFullYear() - 1999)
  const month = date.toLocaleString(appI18n.resolvedLanguage || appI18n.language || undefined, {
    month: 'long',
    timeZone: 'UTC',
  })
  const full = appI18n.t('premiumCenter:common.seasonDate', {
    season,
    day: String(date.getUTCDate()).padStart(2, '0'),
    month,
  })
  const separatorIndex = full.indexOf('·')

  if (separatorIndex >= 0) {
    return {
      seasonLabel: full.slice(0, separatorIndex).trim(),
      dateLabel: full.slice(separatorIndex + 1).trim(),
    }
  }

  return {
    seasonLabel: `Season ${season}`,
    dateLabel: `${String(date.getUTCDate()).padStart(2, '0')} ${month}`,
  }
}

function formatGameDateTime(value: string | null | undefined): string {
  if (!value) return '—'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value

  return `${formatGameDate(value)} · ${String(date.getUTCHours()).padStart(2, '0')}:${String(
    date.getUTCMinutes(),
  ).padStart(2, '0')}`
}

function formatRealDate(value: string | null | undefined): string {
  if (!value) return '—'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value
  return date.toLocaleString(appI18n.resolvedLanguage || appI18n.language || undefined)
}

function getFlagImageUrl(code?: string | null): string | null {
  if (!code) return null
  const normalized = code.trim().toUpperCase() === 'UK' ? 'GB' : code.trim().toUpperCase()
  return /^[A-Z]{2}$/.test(normalized)
    ? `https://flagcdn.com/w40/${normalized.toLowerCase()}.png`
    : null
}

function daysBetweenGameDates(from: string | null | undefined, to: string | null | undefined): number | null {
  if (!from || !to) return null
  const start = new Date(from)
  const end = new Date(to)
  if (Number.isNaN(start.getTime()) || Number.isNaN(end.getTime())) return null
  return Math.round((end.getTime() - start.getTime()) / 86400000)
}

function raceDurationDays(row: SeasonPlannerRow): number {
  const difference = daysBetweenGameDates(row.start_date, row.end_date)
  return difference === null ? 1 : Math.max(1, difference + 1)
}

function statusClasses(value: string): string {
  const normalized = value.toLowerCase()

  if (
    normalized.includes('complete') ||
    normalized.includes('on_track') ||
    normalized.includes('target_met') ||
    normalized.includes('success')
  ) {
    return 'border-emerald-200 bg-emerald-50 text-emerald-800'
  }

  if (
    normalized.includes('failed') ||
    normalized.includes('high') ||
    normalized.includes('missed')
  ) {
    return 'border-red-200 bg-red-50 text-red-800'
  }

  if (
    normalized.includes('deadline') ||
    normalized.includes('medium') ||
    normalized.includes('incomplete')
  ) {
    return 'border-amber-200 bg-amber-50 text-amber-800'
  }

  return 'border-slate-200 bg-slate-50 text-slate-700'
}

function humanize(value: string | null | undefined): string {
  if (!value) return '—'
  const fallback = value
    .replaceAll('_', ' ')
    .replace(/\b\w/g, letter => letter.toUpperCase())
  return appI18n.t(`premiumCenter:values.${value}`, { defaultValue: fallback })
}

function formatPremiumValue(value: unknown): string {
  if (value === null || value === undefined) return '—'
  if (typeof value !== 'string') return String(value)

  const key = `premiumCenter:values.${value}`
  return appI18n.exists(key) ? appI18n.t(key) : value
}

function getTransferAlertMessage(
  alert: Pick<TransferAlert, 'alert_type' | 'message'>,
  t: (key: string, options?: Record<string, unknown>) => string,
): string {
  if (alert.alert_type === 'new_match') {
    return t('transfers.alertNewMatch')
  }

  return alert.message
}

function Card({
  children,
  className = '',
}: {
  children: React.ReactNode
  className?: string
}): JSX.Element {
  return (
    <div
      className={`rounded-2xl border border-slate-200 bg-white shadow-sm ${className}`}
    >
      {children}
    </div>
  )
}

function StatCard({
  label,
  value,
  hint,
}: {
  label: string
  value: React.ReactNode
  hint?: string
}): JSX.Element {
  return (
    <Card className="p-4">
      <div className="text-[11px] font-semibold uppercase tracking-[0.12em] text-slate-400">
        {label}
      </div>
      <div className="mt-2 text-2xl font-semibold text-slate-950">
        {value}
      </div>
      {hint ? <div className="mt-1 text-xs text-slate-500">{hint}</div> : null}
    </Card>
  )
}

function MiniSparkline({values}:{values:number[]}): JSX.Element {
  const v=values.filter(Number.isFinite), w=240,h=76;
  const min=Math.min(0,...v),max=Math.max(0,...v),range=max-min||1;
  const y=(n:number)=>8+(max-n)/range*60;
  const pts=v.map((n,i)=>[8+i*224/Math.max(1,v.length-1),y(n)]);
  return <svg viewBox="0 0 240 76" className="h-20 w-full" aria-hidden="true">
    {[8,28,48,68].map(n=><line key={n} x1="8" x2="232" y1={n} y2={n} stroke="#e2e8f0" strokeDasharray="3 4"/>)}
    <line x1="8" x2="232" y1={y(0)} y2={y(0)} stroke="#94a3b8"/>
    {pts.length>1 && <><polygon points={`8,${y(0)} ${pts.map(p=>p.join(',')).join(' ')} 232,${y(0)}`} fill="#eab308" opacity=".12"/><polyline points={pts.map(p=>p.join(',')).join(' ')} fill="none" stroke="#ca8a04" strokeWidth="2.5" strokeLinejoin="round"/></>}
    {pts.map(([x,yy],i)=><circle key={i} cx={x} cy={yy} r="3" fill={v[i]<0?'#dc2626':'#059669'} stroke="white" strokeWidth="1.5"/>)}
  </svg>
}
function MiniBars({values}:{values:number[]}): JSX.Element {
  const max=Math.max(1,...values.map(v=>Math.abs(v)||0));
  return <div className="relative flex h-20 items-end gap-3 border-b border-slate-300 px-2 pb-1" aria-hidden="true">
    <div className="absolute inset-x-0 top-1/3 border-t border-dashed border-slate-200"/><div className="absolute inset-x-0 top-2/3 border-t border-dashed border-slate-200"/>
    {values.map((v,i)=><div key={i} className="relative flex h-full flex-1 flex-col items-center justify-end"><span className="mb-1 text-[10px] font-semibold tabular-nums text-slate-600">{v}</span><div className={'w-full max-w-12 rounded-t-sm '+(v<0?'bg-red-500':'bg-slate-600')} style={{height:Math.abs(v)/max*52}}/></div>)}
  </div>
}
function SegmentedBar({segments}:{segments:Array<{value:number;className:string}>}): JSX.Element {
  const total=segments.reduce((sum,s)=>sum+Math.max(0,s.value),0);
  return <div className="flex h-20 flex-col justify-center gap-2" aria-hidden="true">
    <div className="flex h-4 overflow-hidden rounded-md bg-slate-200">{segments.map((s,i)=><div key={i} className={s.className} style={{width:total?Math.max(0,s.value)/total*100+'%':'0%'}}/>)}</div>
    <div className="flex flex-wrap gap-3">{segments.map((s,i)=><span key={i} className="flex items-center gap-1 text-xs tabular-nums text-slate-600"><span className={'h-2 w-2 rounded-sm '+s.className}/>{s.value}</span>)}</div>
  </div>
}
function BriefingRows({children}:{children:React.ReactNode}): JSX.Element {
  const [expanded,setExpanded]=useState(false);
  const rows=[children].flat(Infinity).filter(Boolean) as React.ReactNode[];
  const {t}=useTranslation('premiumCenter');
  return <>{expanded?rows:rows.slice(0,7)}{rows.length>7&&<button type="button" className="mt-2 text-xs font-semibold text-yellow-700 hover:underline" onClick={()=>setExpanded(v=>!v)}>{expanded?t('briefing.showLess'):t('briefing.showMore',{count:rows.length-7})}</button>}</>
}

function CommandSummaryCard({
  title,
  metric,
  body,
  detailLeft,
  detailRight,
  visual,
  tone = 'default',
  onClick,
  actionLabel,
}: {
  title: string
  metric: React.ReactNode
  body: string
  detailLeft: React.ReactNode
  detailRight: React.ReactNode
  visual: React.ReactNode
  tone?: 'default' | 'warning' | 'danger' | 'positive'
  onClick: () => void
  actionLabel: string
}): JSX.Element {
  const toneClass =
    tone === 'danger'
      ? 'border-red-200'
      : tone === 'warning'
        ? 'border-amber-200'
        : tone === 'positive'
          ? 'border-emerald-200'
          : 'border-slate-200'

  return (
    <button
      type="button"
      onClick={onClick}
      className={`group flex w-full flex-col rounded-xl border bg-white p-3 text-left shadow-sm transition hover:border-yellow-400 hover:shadow-md ${toneClass}`}
    >
      <div className="flex items-start justify-between gap-3">
        <div className="text-sm font-medium text-slate-700">{title}</div>
        <ChevronRight size={17} className="shrink-0 text-slate-400 transition group-hover:translate-x-0.5" />
      </div>

      <div className="mt-1 text-xl font-semibold tracking-tight text-slate-950">{metric}</div>
      <p className="mt-1 text-xs leading-4 text-slate-600">{body}</p>

      <div className="mt-3 rounded-lg border border-slate-100 bg-slate-50 p-3">
        {visual}
        <div className="mt-2 flex items-center justify-between gap-3 text-[11px] text-slate-500">
          <span className="min-w-0 truncate">{detailLeft}</span>
          <span className="shrink-0 font-medium text-slate-700">{detailRight}</span>
        </div>
      </div>

      <div className="mt-auto pt-3 text-xs font-semibold text-yellow-700">
        {actionLabel}
      </div>
    </button>
  )
}


function CommandWorkspaceDetail({
  title, description, metrics, links, children,
}: {
  title: string
  description: string
  metrics: Array<{ label: string; value: string | number; note?: string }>
  links: Array<{ to: string; label: string }>
  children?: React.ReactNode
}): JSX.Element {
  return (
    <div className="space-y-3">
      <Card className="p-3">
        <h2 className="text-lg font-semibold text-slate-950">{title}</h2>
        <p className="mt-1 text-sm leading-6 text-slate-500">{description}</p>
      </Card>
      <div className="grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
        {metrics.map(item => (
          <Card key={item.label} className="p-3">
            <div className="text-sm font-medium text-slate-600">{item.label}</div>
            <div className="mt-1 text-xl font-semibold tracking-tight text-slate-950">{item.value}</div>
            {item.note ? <div className="mt-2 text-xs text-slate-500">{item.note}</div> : null}
          </Card>
        ))}
      </div>
      {children}
      <Card className="p-3">
        <div className="mb-3 text-sm font-semibold text-slate-900">Open management pages</div>
        <div className="flex flex-wrap gap-3">
          {links.map(link => (
            <Link key={link.to} to={link.to}
              className="inline-flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2.5 text-sm font-semibold text-slate-800 no-underline shadow-sm hover:border-yellow-300 hover:bg-yellow-50 hover:no-underline">
              {link.label}<ChevronRight size={15} />
            </Link>
          ))}
        </div>
      </Card>
    </div>
  )
}

function CommandDataList({
  title, items, empty,
}: {
  title: string
  items: Array<{ id: string; title: string; subtitle: string; to: string }>
  empty: string
}): JSX.Element {
  return (
    <Card className="p-5">
      <h3 className="mb-3 font-semibold text-slate-950">{title}</h3>
      {items.length ? (
        <div className="grid gap-2 md:grid-cols-2">
          {items.map(item => (
            <Link key={item.id} to={item.to}
              className="flex min-w-0 items-center justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50 p-3 text-slate-900 no-underline hover:border-yellow-300 hover:bg-white hover:no-underline">
              <div className="min-w-0">
                <div className="truncate text-sm font-semibold">{item.title}</div>
                <div className="mt-1 truncate text-xs text-slate-500">{item.subtitle}</div>
              </div>
              <ChevronRight size={15} className="shrink-0 text-slate-400"/>
            </Link>
          ))}
        </div>
      ) : <p className="text-sm text-slate-500">{empty}</p>}
    </Card>
  )
}

function PremiumPreview(): JSX.Element {
  const { t } = useTranslation('premiumCenter')
  const featureCards = [
    [t('preview.features.strategyTitle'), t('preview.features.strategyDesc')],
    [t('preview.features.seasonTitle'), t('preview.features.seasonDesc')],
    [t('preview.features.transfersTitle'), t('preview.features.transfersDesc')],
    [t('preview.features.financeTitle'), t('preview.features.financeDesc')],
    [t('preview.features.sponsorsTitle'), t('preview.features.sponsorsDesc')],
    [t('preview.features.developmentTitle'), t('preview.features.developmentDesc')],
    [t('preview.features.templatesTitle'), t('preview.features.templatesDesc')],
  ]

  return (
    <div className="space-y-6">
      <Card className="overflow-hidden">
        <div className="bg-white p-5">
          <div className="flex items-center gap-2 text-sm font-medium text-slate-500">
            <Crown size={16} />
            {t('preview.workspace')}
          </div>
          <h2 className="mt-2 max-w-4xl text-xl font-semibold text-slate-900">
            {t('preview.headline')}
          </h2>
          <p className="mt-3 max-w-4xl text-sm leading-7 text-slate-600">
            {t('preview.body')}
          </p>
          <Link
            to="/dashboard/pro"
            className="mt-4 inline-flex items-center gap-2 rounded-lg bg-slate-900 px-4 py-2.5 text-sm font-medium text-white hover:bg-black"
          >
            <Crown size={16} />
            {t('upgrade')}
          </Link>
        </div>
      </Card>

      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
        {featureCards.map(([title, description]) => (
          <Card key={title} className="p-5">
            <div className="flex items-start justify-between gap-3">
              <div className="text-base font-semibold text-slate-950">{title}</div>
              <LockKeyhole size={17} className="shrink-0 text-yellow-600" />
            </div>
            <p className="mt-2 text-sm leading-6 text-slate-600">{description}</p>
          </Card>
        ))}
      </div>

      <Card className="p-5">
        <div className="font-semibold text-slate-900">{t('preview.whyTitle')}</div>
        <p className="mt-2 text-sm leading-6 text-slate-600">
          {t('preview.whyBody')}
        </p>
      </Card>
    </div>
  )
}

export default function PremiumCommandCenter(): JSX.Element {
  const { t } = useTranslation('premiumCenter')
  const { t: navT } = useTranslation('navigation')
  const location = useLocation()
  const navigate = useNavigate()

  const initialTab = useMemo<TabKey>(() => {
    const candidate = new URLSearchParams(location.search).get('tab') as TabKey | null
    return TABS.some(tab => tab.key === candidate) ? (candidate as TabKey) : 'summary'
  }, [location.search])

  const queryRacePreparationId = useMemo(
    () => new URLSearchParams(location.search).get('racePreparationId'),
    [location.search],
  )

  const [tab, setTab] = useState<TabKey>(initialTab)
  const [clubId, setClubId] = useState<string | null>(null)
  const [premiumLoading, setPremiumLoading] = useState(true)
  const [isPremium, setIsPremium] = useState(false)
  const tabScrollRef = useRef<HTMLDivElement | null>(null)
  const [tabScroll, setTabScroll] = useState({ left: false, right: false })

  const updateTabScroll = useCallback(() => {
    const el = tabScrollRef.current
    if (!el) return
    const maxScrollLeft = Math.max(0, el.scrollWidth - el.clientWidth)
    setTabScroll(previous => {
      const left = el.scrollLeft > 2
      const right = el.scrollLeft < maxScrollLeft - 2
      return previous.left === left && previous.right === right
        ? previous
        : { left, right }
    })
  }, [])

  // The tab row is always one line; check both viewport and translated
  // content width so scrolling is offered only when there is overflow.
  useEffect(() => {
    const el = tabScrollRef.current
    if (!el) return

    updateTabScroll()
    const observer = typeof ResizeObserver !== 'undefined'
      ? new ResizeObserver(updateTabScroll)
      : null
    observer?.observe(el)
    if (el.firstElementChild) observer?.observe(el.firstElementChild)
    window.addEventListener('resize', updateTabScroll)

    return () => {
      observer?.disconnect()
      window.removeEventListener('resize', updateTabScroll)
    }
  }, [isPremium, clubId, updateTabScroll])

  // When a tab is selected through a button, URL or another page, bring it
  // into view without horizontally scrolling the whole game dashboard.
  useEffect(() => {
    const el = tabScrollRef.current
    const selectedTab = el?.querySelector<HTMLButtonElement>('[aria-current="page"]')
    if (!el || !selectedTab) return

    const viewport = el.getBoundingClientRect()
    const selected = selectedTab.getBoundingClientRect()
    const delta = selected.left < viewport.left
      ? selected.left - viewport.left - 8
      : selected.right > viewport.right
        ? selected.right - viewport.right + 8
        : 0
    if (delta !== 0) el.scrollBy({ left: delta, behavior: 'smooth' })
  }, [tab, isPremium, clubId])

  const scrollTabs = useCallback((direction: -1 | 1) => {
    const el = tabScrollRef.current
    if (!el) return
    el.scrollBy({ left: direction * Math.max(180, el.clientWidth * 0.65), behavior: 'smooth' })
  }, [])
  const [workspace, setWorkspace] = useState<Workspace | null>(null)
  const [templates, setTemplates] = useState<PremiumTemplate[]>([])
  const [automationRules, setAutomationRules] = useState<AutomationRule[]>([])
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const [selectedPreparationId, setSelectedPreparationId] = useState<string>(
    queryRacePreparationId ?? '',
  )
  const [strategyLab, setStrategyLab] = useState<StrategyLab | null>(null)
  const [strategyLoading, setStrategyLoading] = useState(false)
  const [selectedStageId, setSelectedStageId] = useState<string>('')
  const [selectedLeaderByStage, setSelectedLeaderByStage] = useState<Record<string, string>>({})
  const [aggressionByStage, setAggressionByStage] = useState<Record<string, number>>({})
  const [objectiveByStage, setObjectiveByStage] = useState<Record<string, string>>({})
  const [strategyByStage, setStrategyByStage] = useState<Record<string, string>>({})
  const [riskByStage, setRiskByStage] = useState<Record<string, string>>({})
  const [prefillMatch, setPrefillMatch] = useState<Record<string, any> | null>(null)
  const strategyAutoAppliedStageIdsRef = React.useRef<Set<string>>(new Set())

  const [templateSection, setTemplateSection] = useState<'race' | 'training' | 'finance' | 'automation'>('race')

  const [templateName, setTemplateName] = useState('')
  const [raceTerrain, setRaceTerrain] = useState('all')
  const [raceObjective, setRaceObjective] = useState('balanced')
  const [raceStrategy, setRaceStrategy] = useState('balanced')
  const [raceRisk, setRaceRisk] = useState('normal')
  const [trainingFocus, setTrainingFocus] = useState('general')
  const [trainingIntensity, setTrainingIntensity] = useState('normal')

  const [automationName, setAutomationName] = useState('')
  const [automationTemplateId, setAutomationTemplateId] = useState('')
  const [automationMatchKey, setAutomationMatchKey] = useState('terrain_type')
  const [automationMatchValue, setAutomationMatchValue] = useState('hilly')

  useEffect(() => {
    setTab(initialTab)
  }, [initialTab])

  const changeTab = useCallback(
    (nextTab: TabKey) => {
      setTab(nextTab)
      const params = new URLSearchParams(location.search)
      params.set('tab', nextTab)
      navigate(`/dashboard/premium-center?${params.toString()}`, { replace: true })
    },
    [location.search, navigate],
  )

  const resolveClub = useCallback(async (): Promise<string | null> => {
    const stored = parseStoredMainClubId()
    if (stored) return stored

    const { data: authData } = await supabase.auth.getUser()
    const userId = authData.user?.id
    if (!userId) return null

    const { data } = await supabase
      .from('clubs')
      .select('id')
      .eq('owner_user_id', userId)
      .eq('club_type', 'main')
      .maybeSingle()

    return typeof data?.id === 'string' ? data.id : null
  }, [])

  const loadWorkspace = useCallback(
    async (targetClubId: string): Promise<void> => {
      setLoading(true)
      setError(null)

      try {
        const [workspaceResult, templateResult, automationResult] = await Promise.all([
          supabase.rpc('premium_get_command_center_v2', {
            p_club_id: targetClubId,
          }),
          supabase.rpc('premium_list_templates_v1', {
            p_club_id: targetClubId,
            p_template_type: null,
          }),
          supabase.rpc('premium_list_automation_rules_v1', {
            p_club_id: targetClubId,
          }),
        ])

        if (workspaceResult.error) throw workspaceResult.error
        if (templateResult.error) throw templateResult.error
        if (automationResult.error) throw automationResult.error

        let nextWorkspace = workspaceResult.data as Workspace
        const visibleTemplates = ((templateResult.data ?? []) as Array<Record<string, any>>)
          .filter(row => row.template_type !== 'equipment') as PremiumTemplate[]
        const visibleAutomationRules = ((automationResult.data ?? []) as Array<Record<string, any>>)
          .filter(row => row.rule_type !== 'equipment_prefill') as AutomationRule[]

        const raceIds = nextWorkspace.season_planner.map(row => row.race_id).filter(Boolean)
        if (raceIds.length > 0) {
          const raceMetaResult = await supabase
            .from('races')
            .select('id,country_code,host_city,category,race_type,is_stage_race,stage_count')
            .in('id', raceIds)

          if (!raceMetaResult.error) {
            const raceMeta = new Map(
              (raceMetaResult.data ?? []).map(row => [
                String(row.id),
                {
                  country_code: row.country_code,
                  start_city: row.host_city,
                  category: row.category,
                  race_type: row.race_type,
                  total_stages: row.stage_count,
                },
              ]),
            )
            nextWorkspace = {
              ...nextWorkspace,
              season_planner: nextWorkspace.season_planner.map(row => ({
                ...row,
                ...(raceMeta.get(row.race_id) ?? {}),
              })),
            }
          }
        }

        setWorkspace(nextWorkspace)
        setTemplates(visibleTemplates)
        setAutomationRules(visibleAutomationRules)

        setSelectedPreparationId(current => {
          if (
            current &&
            nextWorkspace.season_planner.some(
              row => row.race_preparation_id === current,
            )
          ) {
            return current
          }
          return nextWorkspace.season_planner[0]?.race_preparation_id ?? ''
        })
      } catch (loadError: any) {
        console.error('Failed to load Premium Command Center:', loadError)
        setError(loadError?.message ?? t('errors.workspaceLoad'))
      } finally {
        setLoading(false)
      }
    },
    [t],
  )

  useEffect(() => {
    let active = true

    const boot = async (): Promise<void> => {
      setPremiumLoading(true)
      setError(null)

      try {
        const [statusResult, resolvedClubId] = await Promise.all([
          supabase.rpc('get_my_premium_status'),
          resolveClub(),
        ])

        if (!active) return
        if (statusResult.error) throw statusResult.error

        const statusRows = (statusResult.data ?? []) as PremiumStatusRow[]
        const premium = statusRows[0]?.is_premium === true

        setIsPremium(premium)
        setClubId(resolvedClubId)

        if (premium && resolvedClubId) {
          await loadWorkspace(resolvedClubId)
        }
      } catch (bootError: any) {
        console.error('Failed to initialize Premium Command Center:', bootError)
        if (active) {
          setError(bootError?.message ?? t('errors.premiumCheck'))
        }
      } finally {
        if (active) setPremiumLoading(false)
      }
    }

    void boot()

    return () => {
      active = false
    }
  }, [loadWorkspace, resolveClub, t])

  const loadStrategy = useCallback(async (): Promise<void> => {
    if (!selectedPreparationId || !isPremium) {
      setStrategyLab(null)
      return
    }

    setStrategyLoading(true)
    setPrefillMatch(null)

    try {
      const { data, error: strategyError } = await supabase.rpc(
        'premium_get_race_strategy_lab_v1',
        {
          p_race_preparation_id: selectedPreparationId,
        },
      )

      if (strategyError) throw strategyError
      const next = data as StrategyLab
      setStrategyLab(next)
      setSelectedStageId(current =>
        current && next.stages.some(stage => stage.stage_id === current)
          ? current
          : next.stages[0]?.stage_id ?? '',
      )
    } catch (strategyError: any) {
      console.error('Failed to load Race Strategy Lab:', strategyError)
      setError(strategyError?.message ?? t('errors.strategyLoad'))
    } finally {
      setStrategyLoading(false)
    }
  }, [isPremium, selectedPreparationId, t])

  useEffect(() => {
    if (tab === 'strategy') {
      void loadStrategy()
    }
  }, [loadStrategy, tab])

  const selectedStage = useMemo(
    () => strategyLab?.stages.find(stage => stage.stage_id === selectedStageId) ?? null,
    [selectedStageId, strategyLab],
  )

  useEffect(() => {
    if (!selectedStage) return

    setSelectedLeaderByStage(current => {
      if (current[selectedStage.stage_id]) return current
      return {
        ...current,
        [selectedStage.stage_id]: selectedStage.top_candidates[0]?.rider_id ?? '',
      }
    })

    setAggressionByStage(current => {
      if (typeof current[selectedStage.stage_id] === 'number') return current
      return { ...current, [selectedStage.stage_id]: 50 }
    })

    setObjectiveByStage(current => ({
      ...current,
      [selectedStage.stage_id]:
        current[selectedStage.stage_id] ??
        selectedStage.current_plan?.stage_objective ??
        'balanced',
    }))

    setStrategyByStage(current => ({
      ...current,
      [selectedStage.stage_id]:
        current[selectedStage.stage_id] ??
        selectedStage.current_plan?.team_strategy ??
        'balanced',
    }))

    setRiskByStage(current => ({
      ...current,
      [selectedStage.stage_id]:
        current[selectedStage.stage_id] ??
        selectedStage.current_plan?.risk_level ??
        'normal',
    }))
  }, [selectedStage])

  const seasonPlanningInsights = useMemo(() => {
    if (!workspace) return { raceDays: 0, freeDays: 60, overlapCount: 0, largestGap: 60, rows: [] as Array<SeasonPlannerRow & { gapBefore: number | null; overlapsPrevious: boolean }> }

    const rows = workspace.season_planner
      .slice()
      .sort((a, b) => new Date(a.start_date).getTime() - new Date(b.start_date).getTime())

    let raceDays = 0
    let overlapCount = 0
    let largestGap = 0
    let previousEnd: string | null = null

    const enriched = rows.map(row => {
      raceDays += raceDurationDays(row)
      const gapBefore = previousEnd ? daysBetweenGameDates(previousEnd, row.start_date) : null
      const overlapsPrevious = gapBefore !== null && gapBefore <= 0
      if (overlapsPrevious) overlapCount += 1
      if (gapBefore !== null && gapBefore > 1) largestGap = Math.max(largestGap, gapBefore - 1)

      if (!previousEnd || new Date(row.end_date).getTime() > new Date(previousEnd).getTime()) {
        previousEnd = row.end_date
      }

      return { ...row, gapBefore, overlapsPrevious }
    })

    return {
      raceDays,
      freeDays: Math.max(0, 60 - raceDays),
      overlapCount,
      largestGap,
      rows: enriched,
    }
  }, [workspace])

  const commandSummaryStats = useMemo(() => {
    if (!workspace) return null

    const upcomingRaces = workspace.summary.upcoming_races_60d
    const readyRaces = workspace.season_planner.filter(
      row => row.total_stages > 0 && row.saved_stage_plans >= row.total_stages,
    ).length
    const attentionRaces = workspace.season_planner.filter(
      row => row.planning_state !== 'on_track',
    ).length

    const transferPipeline = [
      workspace.transfer_command.pipeline.open_transfer_offers,
      workspace.transfer_command.pipeline.open_transfer_negotiations,
      workspace.transfer_command.pipeline.open_free_agent_negotiations,
    ]
    const activeDeals = transferPipeline.reduce((sum, value) => sum + value, 0)

    const financeTrend = [0, 1, 2, 3, 4].map(
      week => workspace.finance.balance + workspace.finance.weekly_net * week,
    )

    const sponsorAverageProgress = workspace.sponsor_intelligence.length
      ? Math.round(
          workspace.sponsor_intelligence.reduce(
            (sum, row) => sum + Number(row.progress_pct || 0),
            0,
          ) / workspace.sponsor_intelligence.length,
        )
      : 0
    const sponsorAtRisk = workspace.sponsor_intelligence.filter(row =>
      ['high', 'failed'].includes(row.risk_band),
    ).length

    const improvingRiders = workspace.rider_development.filter(
      row => row.development_8w > 0,
    ).length
    const developmentCoverage = workspace.rider_development.length
      ? Math.round(
          (workspace.rider_development.filter(row => row.weeks_recorded > 0).length /
            workspace.rider_development.length) *
            100,
        )
      : 0
    const fatigueWatch = workspace.rider_development.filter(
      row => Number(row.fatigue ?? 0) >= 60,
    ).length
    const developmentBars = workspace.rider_development
      .slice()
      .sort((a, b) => Number(b.development_8w) - Number(a.development_8w))
      .slice(0, 6)
      .map(row => Number(row.development_8w || 0))

    const enabledRules = automationRules.filter(rule => rule.is_enabled).length

    return {
      upcomingRaces,
      readyRaces,
      attentionRaces,
      transferPipeline,
      activeDeals,
      financeTrend,
      sponsorAverageProgress,
      sponsorAtRisk,
      improvingRiders,
      developmentCoverage,
      fatigueWatch,
      developmentBars,
      enabledRules,
    }
  }, [automationRules, workspace])

  const saveTemplate = useCallback(
    async (
      type: PremiumTemplate['template_type'],
      name: string,
      payload: Record<string, any>,
    ): Promise<void> => {
      if (!clubId || !name.trim()) return

      const { error: saveError } = await supabase.rpc('premium_save_template_v1', {
        p_club_id: clubId,
        p_template_id: null,
        p_template_type: type,
        p_name: name.trim(),
        p_payload_json: payload,
        p_is_default: false,
      })

      if (saveError) {
        setError(saveError.message)
        return
      }

      const { data, error: listError } = await supabase.rpc(
        'premium_list_templates_v1',
        {
          p_club_id: clubId,
          p_template_type: null,
        },
      )

      if (!listError) {
        setTemplates(
          ((data ?? []) as Array<Record<string, any>>)
            .filter(row => row.template_type !== 'equipment') as PremiumTemplate[],
        )
      }
    },
    [clubId],
  )

  const deleteTemplate = useCallback(
    async (templateId: string): Promise<void> => {
      if (!clubId) return
      const { error: deleteError } = await supabase.rpc(
        'premium_delete_template_v1',
        {
          p_club_id: clubId,
          p_template_id: templateId,
        },
      )

      if (deleteError) {
        setError(deleteError.message)
        return
      }

      setTemplates(current => current.filter(row => row.id !== templateId))
      setAutomationRules(current =>
        current.filter(row => row.template_id !== templateId),
      )
    },
    [clubId],
  )

  const saveAutomationRule = useCallback(async (): Promise<void> => {
    if (!clubId || !automationTemplateId || !automationName.trim()) return

    const selectedTemplate = templates.find(row => row.id === automationTemplateId)
    if (!selectedTemplate) return

    const ruleType =
      selectedTemplate.template_type === 'training'
        ? 'training_prefill'
        : 'strategy_prefill'

    const { error: saveError } = await supabase.rpc(
      'premium_save_automation_rule_v1',
      {
        p_club_id: clubId,
        p_rule_id: null,
        p_rule_type: ruleType,
        p_name: automationName.trim(),
        p_template_id: automationTemplateId,
        p_match_json: {
          [automationMatchKey]: automationMatchValue,
        },
        p_is_enabled: true,
      },
    )

    if (saveError) {
      setError(saveError.message)
      return
    }

    const { data, error: listError } = await supabase.rpc(
      'premium_list_automation_rules_v1',
      { p_club_id: clubId },
    )

    if (!listError) {
      setAutomationRules(
        ((data ?? []) as Array<Record<string, any>>)
          .filter(row => row.rule_type !== 'equipment_prefill') as AutomationRule[],
      )
      setAutomationName('')
    }
  }, [
    automationMatchKey,
    automationMatchValue,
    automationName,
    automationTemplateId,
    clubId,
    templates,
  ])

  const checkStrategyPrefill = useCallback(async (): Promise<void> => {
    if (!clubId || !selectedStage) return

    const { data, error: matchError } = await supabase.rpc(
      'premium_match_automation_template_v1',
      {
        p_club_id: clubId,
        p_rule_type: 'strategy_prefill',
        p_context: {
          terrain_type: selectedStage.terrain_type ?? '',
          stage_format: selectedStage.stage_format ?? '',
          profile_type: selectedStage.profile_type ?? '',
        },
      },
    )

    if (matchError) {
      setError(matchError.message)
      return
    }

    const match = (data ?? null) as Record<string, any> | null
    setPrefillMatch(match)

    if (match?.matched === true && selectedStage) {
      const payload = (match.payload_json ?? {}) as Record<string, unknown>

      if (typeof payload.stage_objective === 'string') {
        setObjectiveByStage(current => ({
          ...current,
          [selectedStage.stage_id]: String(payload.stage_objective),
        }))
      }

      if (typeof payload.team_strategy === 'string') {
        setStrategyByStage(current => ({
          ...current,
          [selectedStage.stage_id]: String(payload.team_strategy),
        }))
      }

      if (typeof payload.risk_level === 'string') {
        setRiskByStage(current => ({
          ...current,
          [selectedStage.stage_id]: String(payload.risk_level),
        }))
      }
    }
  }, [clubId, selectedStage])

  useEffect(() => {
    const stageId = selectedStage?.stage_id
    if (!clubId || !stageId || strategyAutoAppliedStageIdsRef.current.has(stageId)) {
      return
    }

    strategyAutoAppliedStageIdsRef.current.add(stageId)
    void checkStrategyPrefill()
  }, [checkStrategyPrefill, clubId, selectedStage?.stage_id])

  const deleteAutomationRule = useCallback(
    async (ruleId: string): Promise<void> => {
      if (!clubId) return

      const { error: deleteError } = await supabase.rpc(
        'premium_delete_automation_rule_v1',
        {
          p_club_id: clubId,
          p_rule_id: ruleId,
        },
      )

      if (deleteError) {
        setError(deleteError.message)
        return
      }

      setAutomationRules(current => current.filter(row => row.id !== ruleId))
    },
    [clubId],
  )

  const [dailySeasonStats, setDailySeasonStats] = useState<Record<string, unknown> | null>(null)
  const briefingSeasonYear = workspace?.game_now ? new Date(workspace.game_now).getUTCFullYear() : null
  useEffect(() => {
    let active = true
    setDailySeasonStats(null)
    if (!isPremium || !clubId || !briefingSeasonYear) return
    void (async () => {
      try {
        const { data, error } = await supabase.rpc('get_overview_season_snapshot_v1', {
          p_club_id: clubId,
          p_season_year: briefingSeasonYear,
        })
        if (active && !error && data && typeof data === 'object' && !Array.isArray(data)) setDailySeasonStats(data as Record<string, unknown>)
      } catch {
        // Keep unavailable statistics distinct from zero results.
      }
    })()
    return () => { active = false }
  }, [isPremium, clubId, briefingSeasonYear])

  const [recentTeamRaces, setRecentTeamRaces] = useState<Array<{id:string; name:string; end_date:string; start_date:string; country_code:string|null; category:string|null; stage_count:number; is_stage_race:boolean}> | null>(null)
  useEffect(() => {
    let active = true
    setRecentTeamRaces(null)
    if (!isPremium || !clubId || !workspace?.game_now) return
    const gameDay = workspace.game_now.slice(0,10)
    void (async () => {
      try {
        const {data: entries,error: entryError} = await supabase.from('race_team_entries').select('race_id').eq('club_id',clubId).eq('status','accepted')
        if (entryError) return
        const ids = Array.from(new Set((entries ?? []).map(row => row.race_id)))
        if (!ids.length) { if(active) setRecentTeamRaces([]); return }
        const {data: races,error: raceError} = await supabase.from('races').select('id,name,end_date,start_date,country_code,category,stage_count,is_stage_race').in('id',ids).lte('end_date',gameDay).order('end_date',{ascending:false}).limit(15)
        if (raceError) return
        const raceIds = (races ?? []).map(row => row.id)
        if (!raceIds.length) { if(active) setRecentTeamRaces([]); return }
        const {data: results,error: resultError} = await supabase.from('race_stage_results').select('race_id').eq('team_id',clubId).in('race_id',raceIds)
        if (resultError) return
        const verified = new Set((results ?? []).map(row => row.race_id))
        if (active) setRecentTeamRaces((races ?? []).filter(row => verified.has(row.id)).slice(0,5))
      } catch { /* Do not display unverified results. */ }
    })()
    return () => { active = false }
  }, [isPremium,clubId,workspace?.game_now])

  const [dismissedIssues,setDismissedIssues] = useState<string[]>([])
  useEffect(() => {
    try { setDismissedIssues(JSON.parse(localStorage.getItem('ppm-briefing-dismissed:'+clubId) || '[]')) } catch { setDismissedIssues([]) }
  },[clubId])
  const visibleIssues = (workspace?.attention_queue ?? []).filter(issue => !dismissedIssues.includes(issue.issue_id))
  function dismissIssue(id:string) {
    const next = Array.from(new Set([...dismissedIssues,id]))
    setDismissedIssues(next)
    try { localStorage.setItem('ppm-briefing-dismissed:'+clubId,JSON.stringify(next)) } catch {}
  }
  const briefingLink = (route:string,label:string) => <Link to={route} className="mt-3 block border-t border-slate-100 pt-2 text-xs font-medium text-slate-600 hover:underline">{label} →</Link>
  const briefingFlag = (country?:string|null) => { const url=getFlagImageUrl(country); return url ? <img src={url} alt={country ?? ''} className="inline-block h-3 w-5 object-cover mr-1 align-middle"/> : null }

  const [briefingRiders,setBriefingRiders] = useState<Record<string,{display_name:string;country_code:string|null;role:string;age:number|null;club_id:string|null}>>({})
  const briefingRiderIds = (workspace?.scouting_command.recent_reports ?? []).slice().sort((a,b)=>b.created_at.localeCompare(a.created_at)).map(row=>row.rider_id).filter(Boolean).join(',')
  const briefingGameDate = workspace?.game_now?.slice(0,10)
  useEffect(() => {
    let active = true
    setBriefingRiders({})
    if (!isPremium || !clubId || !briefingRiderIds || !briefingGameDate) return
    void (async () => {
      const {data,error} = await supabase.from('rider_statistics_page_international_v1').select('*').eq('season_year',Number(briefingGameDate.slice(0,4))).in('rider_id',briefingRiderIds.split(','))
      if (!active || error) return
      setBriefingRiders(Object.fromEntries((data ?? []).map(row=>{
        const birth = String(row.birth_date ?? row.dob ?? row.date_of_birth ?? '').slice(0,10)
        const age = /^\d{4}-\d{2}-\d{2}$/.test(birth) ? Number(briefingGameDate.slice(0,4))-Number(birth.slice(0,4))-(briefingGameDate.slice(5)<birth.slice(5)?1:0) : null
        return [row.rider_id,{display_name:[row.first_name,row.last_name].filter(Boolean).join(' ') || row.display_name || row.name || '',country_code:row.country_code ?? row.nationality_code ?? null,role:row.role ?? '',age,club_id:row.club_id ?? null}]
      })))
    })().catch(console.warn)
    return () => {active=false}
  },[isPremium,clubId,briefingRiderIds,briefingGameDate])

  if (premiumLoading) {
    return (
      <div className="mx-auto max-w-[1700px] p-6">
        <div className="h-40 animate-pulse rounded-2xl bg-slate-100" />
      </div>
    )
  }

  return (
    <div className="w-full space-y-3">
      <div className="flex flex-col gap-4 xl:flex-row xl:items-end xl:justify-between">
        <div>
          <div className="flex items-center gap-2">
            <h1 className="text-xl font-semibold text-slate-900">{navT('premiumCenter')}</h1>
            <span className="rounded-full border border-slate-200 bg-slate-50 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-slate-600">
              Premium
            </span>
          </div>
          <p className="mt-1 max-w-4xl text-sm leading-6 text-slate-500">
            {t('subtitle')}
          </p>
        </div>

        {isPremium && clubId ? (
          <button
            type="button"
            onClick={() => void loadWorkspace(clubId)}
            disabled={loading}
            className="inline-flex items-center justify-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-2.5 text-sm font-semibold text-slate-900 shadow-sm hover:bg-slate-50 disabled:opacity-50"
          >
            <RefreshCw size={16} className={loading ? 'animate-spin' : ''} />
            {t('common.refresh')}
          </button>
        ) : null}
      </div>

      {!isPremium ? (
        <PremiumPreview />
      ) : !clubId ? (
        <Card className="p-6 text-sm text-red-700">
          {t('common.mainClubMissing')}
        </Card>
      ) : (
        <>
          {error ? (
            <Card className="border-red-200 bg-red-50 p-4 text-sm text-red-800">
              {error}
            </Card>
          ) : null}

          {loading && !workspace ? (
            <div className="grid gap-4 md:grid-cols-3">
              {[1, 2, 3].map(key => (
                <div key={key} className="h-32 animate-pulse rounded-2xl bg-slate-100" />
              ))}
            </div>
          ) : null}

          {workspace && tab === 'summary' ? (
            <div className="space-y-3">
              <Card className="p-3">
                <div className="flex flex-wrap items-center justify-between gap-4">
                  <div>
                    <h2 className="text-lg font-semibold text-slate-950">{workspace.club?.name || navT('premiumCenter')} · {t('briefing.title', {defaultValue:'Daily team briefing'})}</h2>
                    <p className="mt-1 max-w-4xl text-sm leading-6 text-slate-500">
                      {t('commandOverview.description')}
                    </p>
                  </div>
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-700">
                      {formatGameDateTime(workspace.game_now)}
                    </span>
                    <span className="rounded-full bg-yellow-50 px-3 py-1 text-xs font-medium text-yellow-800">
                      {workspace.summary.upcoming_races_60d} {t('summary.upcomingRaces').toLowerCase()}
                    </span>
                  </div>
                </div>
              </Card>


              <Card className="p-3">
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div>
                    <h3 className="flex items-center gap-2 font-semibold text-slate-950">
                      <AlertTriangle size={17} className="text-amber-600"/>
                      {t('newWorkspaces.attention', { defaultValue: 'Manager Attention Queue' })}
                    </h3>
                    <p className="mt-1 text-xs text-slate-500">
                      {t('newWorkspaces.attentionDetail', { defaultValue: 'Important decisions and upcoming deadlines across your club.' })}
                    </p>
                  </div>
                  <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-600">
                    {visibleIssues.length} {t('newWorkspaces.items', { defaultValue: 'items' })}
                  </span>
                </div>
                {visibleIssues.length ? (
                  <div className="mt-3 flex flex-col divide-y divide-slate-100">
                    {visibleIssues.slice().sort((a, b) => {
                      const priority = (severity: string) => severity === 'danger' ? 0 : severity === 'warning' ? 1 : 2
                      return priority(a.severity) - priority(b.severity)
                    }).map(issue => (
                      <div key={issue.issue_id} className="flex items-center gap-1"><Link to={issue.route}
                        className={'flex flex-1 items-center justify-between gap-3 px-3 py-2 no-underline hover:bg-white hover:no-underline ' +
                          (issue.severity === 'danger' ? 'border-red-200 bg-red-50 text-red-900' :
                           issue.severity === 'warning' ? 'border-amber-200 bg-amber-50 text-amber-950' :
                           'border-slate-200 bg-slate-50 text-slate-900')}>
                        <div className="min-w-0">
                          <div className="text-sm font-semibold">{issue.title}</div>
                          <div className="mt-1 text-xs opacity-75">{issue.description}</div>
                        </div>
                        <ChevronRight size={15} className="mt-0.5 shrink-0"/>
                      </Link><button type="button" aria-label={t("briefing.dismiss",{defaultValue:"Dismiss warning"})} title={t("briefing.dismiss",{defaultValue:"Dismiss warning"})} onClick={() => dismissIssue(issue.issue_id)} className="px-3 py-2 text-slate-500 hover:text-red-700">×</button></div>
                    ))}
                  </div>
                ) : (
                  <div className="mt-4 rounded-xl border border-slate-100 bg-slate-50 p-4 text-sm text-slate-600">
                    {t('newWorkspaces.clear', { defaultValue: 'No immediate decisions detected in the monitored systems.' })}
                  </div>
                )}
              </Card>

              {recentTeamRaces && recentTeamRaces.length > 0 ? (
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{t('briefing.recentRaces', {defaultValue:'Recent team races'})}</h3>
                  {recentTeamRaces.map(race => <Link key={race.id} to={'/dashboard/races/'+race.id} className="flex items-center justify-between gap-2 border-t border-slate-100 py-2 text-xs text-slate-700 hover:bg-slate-50"><span className="flex items-center gap-3"><span>{formatGameDateShort(race.start_date)}</span><span>{briefingFlag(race.country_code)}{race.name}</span><span>{humanize(race.category)}</span><span>{race.stage_count} {t("briefing.stages")} · {humanize(race.is_stage_race ? "stage_race" : "one_day")}</span></span><span>{formatGameDateShort(race.end_date)} <ChevronRight size={12} className="inline"/></span></Link>)}
                </Card>
              ) : null}
              {dailySeasonStats ? (
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{navT('statistics')} · {t('tabs.season')}</h3>
                  <div className="grid grid-cols-2 gap-2 sm:grid-cols-4 xl:grid-cols-7">
                    {[
                      [t('briefing.races',{defaultValue:'Races'}), dailySeasonStats.races],
                      [t('briefing.stages',{defaultValue:'Stages'}), dailySeasonStats.stages],
                      [t('briefing.points',{defaultValue:'International points'}), dailySeasonStats.internationalPoints ?? dailySeasonStats.international_points],
                      [t('briefing.wins',{defaultValue:'Wins'}), dailySeasonStats.wins],
                      [t('briefing.podiums',{defaultValue:'Podiums'}), dailySeasonStats.podiums],
                      ['Top 10', dailySeasonStats.top10s ?? dailySeasonStats.top10],
                      [t('briefing.jerseys',{defaultValue:'Jerseys'}), dailySeasonStats.jerseys],
                    ].map(([label,value]) => (
                      <div key={String(label)} className="rounded-md bg-slate-50 px-2 py-1.5">
                        <div className="text-xs text-slate-500">{String(label)}</div>
                        <div className="text-lg font-semibold tabular-nums">{value == null ? '—' : formatNumber(Number(value))}</div>
                      </div>
                    ))}
                  </div>
                </Card>
              ) : null}
              <div className="grid grid-cols-2 gap-2 lg:grid-cols-4">
                {[
                  [t('finance.currentBalance'), formatCurrency(workspace.finance.balance)],
                  [t('summary.weeklyNet'), formatCurrency(workspace.finance.weekly_net)],
                  [t('summary.upcomingRaces'), workspace.summary.upcoming_races_60d],
                  [t('strategy.attentionNeeded'), visibleIssues.length],
                ].map(([label,value]) => (
                  <div key={label} className="rounded-lg border border-slate-200 bg-white px-3 py-2">
                    <div className="text-xs text-slate-500">{label}</div>
                    <div className={'mt-1 text-lg font-semibold tabular-nums '+(label===t('summary.weeklyNet')?(workspace.finance.weekly_net<0?'text-red-700':workspace.finance.weekly_net>0?'text-emerald-700':'text-slate-900'):'text-slate-900')}>{value}</div>
                  </div>
                ))}
              </div>
              <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{navT('racePreparation')}</h3>
                  <BriefingRows>{workspace.season_planner.slice().sort((a,b) => a.start_date.localeCompare(b.start_date)).map(race => (
                    <Link key={race.race_preparation_id} to="/dashboard/race-preparation" className="flex items-center justify-between gap-2 border-t border-slate-100 py-2 text-xs text-slate-700 hover:bg-slate-50">
                      <span>{briefingFlag(race.country_code)}{race.race_name} · {humanize(race.category)}<span className="block text-slate-500">{formatGameDateShort(race.start_date)}</span></span>
                      <span className="text-right">{humanize(race.planning_state)}<span className="block">{race.saved_stage_plans}/{race.total_stages}</span></span>
                    </Link>
                  ))}</BriefingRows>
                {briefingLink('/dashboard/race-preparation',navT('racePreparation'))}
                </Card>
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{navT('equipment')} / {navT('infrastructure')}</h3>
                  <BriefingRows>{[
                    [t('newWorkspaces.lowEquipment', {defaultValue:'Equipment below 50% condition'}), workspace.infrastructure_command.equipment_under_50_condition],
                    [t('newWorkspaces.lowSupplies', {defaultValue:'Supply shortages'}), workspace.infrastructure_command.supply_shortages],
                    [t('newWorkspaces.repairs', {defaultValue:'Repairs in progress'}), workspace.infrastructure_command.repair_jobs_in_progress],
                    [t('newWorkspaces.completedUpgrades', {defaultValue:'Completed facility upgrades'}), workspace.infrastructure_command.facility_upgrades_completed],
                  ].map(([label,value]) => <div key={label} className="flex justify-between gap-2 border-t border-slate-100 py-2 text-xs"><span>{label}</span><strong>{value}</strong></div>)}
                  {workspace.infrastructure_command.upcoming_projects.map((job,i) => <div key={i} className="flex justify-between gap-2 border-t border-slate-100 py-2 text-xs"><span>{humanize(job.target_key)}</span><span>{formatGameDateShort(job.complete_game_date)}</span></div>)}</BriefingRows>
                {briefingLink('/dashboard/equipment',navT('equipment'))}{briefingLink('/dashboard/infrastructure',navT('infrastructure'))}
                </Card>
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{navT('staff')} / {navT('squad')}</h3>
                  <BriefingRows>{[
                    [t('newWorkspaces.activeStaff', {defaultValue:'Active staff'}), workspace.staff_command.active_staff],
                    [t('newWorkspaces.expiringContracts', {defaultValue:'Expiring contracts'}), workspace.staff_command.expiring_contracts],
                    [t('development.fatigueWatch'), workspace.staff_command.fatigue_watch],
                    [t('newWorkspaces.unavailable', {defaultValue:'Injured or unavailable'}), workspace.staff_command.injured_or_unavailable],
                  ].map(([label,value]) => <div key={label} className="flex justify-between gap-2 border-t border-slate-100 py-2 text-xs"><span>{label}</span><strong>{value}</strong></div>)}
                  {workspace.staff_command.upcoming_contracts.map(staff => <div key={staff.id} className="flex justify-between gap-2 border-t border-slate-100 py-2 text-xs"><span>{staff.staff_name}</span><span>{formatGameDateShort(staff.contract_expires_at)}</span></div>)}</BriefingRows>
                {briefingLink('/dashboard/staff',navT('staff'))}{briefingLink('/dashboard/squad',navT('squad'))}
                </Card>
              </div>

              <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{t('tabs.sponsors')}</h3>
                  <BriefingRows>{workspace.sponsor_intelligence.slice().sort((a,b) => Number(a.progress_pct)-Number(b.progress_pct)).map(objective => (
                    <div key={objective.objective_id} className="border-t border-slate-100 py-2">
                      <div className="flex justify-between gap-2 text-xs"><span>{briefingFlag(objective.target_race_country)}{objective.sponsor_name} · {objective.objective_title} {objective.target_race_category ? " · "+humanize(objective.target_race_category):""}</span><strong>{formatNumber(objective.progress_pct)}%</strong></div>
                      <div className="mt-1 h-1 rounded bg-slate-100"><div className="h-full rounded bg-yellow-400" style={{width: Math.max(0,Math.min(100,Number(objective.progress_pct)||0))+'%'}} /></div>
                    </div>
                  ))}
                </BriefingRows>{briefingLink('/dashboard/premium-center?tab=sponsors',t('tabs.sponsors'))}
                </Card>
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{t('tabs.finance')}</h3>
                  <div className="grid grid-cols-4 gap-1 text-xs text-slate-500"><span>{t('briefing.date',{defaultValue:'Date'})}</span><span className="text-right">{t('briefing.income',{defaultValue:'Income'})}</span><span className="text-right">{t('briefing.expenses',{defaultValue:'Expenses'})}</span><span className="text-right">{t('briefing.net',{defaultValue:'Net'})}</span></div>
                  <BriefingRows>{workspace.finance.cashflow.slice().sort((a,b) => b.bucket_date.localeCompare(a.bucket_date)).map(bucket => (
                    <div key={bucket.bucket_date} className="grid grid-cols-4 gap-1 border-t border-slate-100 py-2 text-xs">
                      <span>{formatGameDateShort(bucket.bucket_date)}</span><span className="text-right tabular-nums">{formatCurrency(bucket.income)}</span><span className="text-right tabular-nums">{formatCurrency(bucket.expenses)}</span><strong className={"text-right "+(bucket.net<0?"text-red-700":"text-emerald-700")}>{formatCurrency(bucket.net)}</strong>
                    </div>
                  ))}
                </BriefingRows>{briefingLink('/dashboard/finance',navT('finance'))}
                </Card>
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{t('tabs.scouting')}</h3>
                  <BriefingRows>{workspace.scouting_command.recent_reports.slice().sort((a,b) => b.created_at.localeCompare(a.created_at)).map(report => (
                    <div key={report.id} className="grid grid-cols-[minmax(0,1fr)_auto_auto] items-center gap-2 border-t border-slate-100 py-2 text-xs"><span>{briefingFlag(briefingRiders[report.rider_id]?.country_code)}{briefingRiders[report.rider_id]?.display_name || report.rider_name}</span><span>{briefingRiders[report.rider_id]?.age ?? '—'} · {humanize(briefingRiders[report.rider_id]?.role)}</span><Link className="text-slate-600 hover:underline" to={(briefingRiders[report.rider_id]?.club_id===clubId?'/dashboard/my-riders/':'/dashboard/external-riders/')+encodeURIComponent(report.rider_id)}>{t('briefing.profile',{defaultValue:'Profile'})} →</Link></div>
                  ))}
                </BriefingRows>{briefingLink('/dashboard/scouting',navT('scouting'))}
                </Card>
              </div>
              <div className="grid gap-3 md:grid-cols-2">
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{t('development.fatigueWatch')}</h3>
                  {!workspace.staff_command.recovery_watch.length && <p className="text-xs text-slate-500">✓ {t('briefing.noFatigue',{defaultValue:'No riders currently on fatigue watch.'})}</p>}
                  <BriefingRows>{workspace.staff_command.recovery_watch.slice().sort((a,b) => b.fatigue-a.fatigue).map(rider => (
                    <Link key={rider.rider_id} to="/dashboard/squad" className="flex items-center justify-between gap-2 border-t border-slate-100 py-2 text-xs text-slate-700">
                      <span>{rider.rider_name}</span><span>{humanize(rider.availability_status)}</span><strong className="tabular-nums">{formatNumber(rider.fatigue)}</strong>
                    </Link>
                  ))}
                </BriefingRows>{briefingLink('/dashboard/squad',navT('squad'))}
                </Card>
                <Card className="p-3">
                  <h3 className="mb-2 text-sm font-semibold">{t('tabs.transfers')}</h3>
                  {!workspace.transfer_command.alerts.length && <p className="text-xs text-slate-500">✓ {t('briefing.noTransfers',{defaultValue:'No recent transfer alerts.'})}</p>}
                  <BriefingRows>{workspace.transfer_command.alerts.slice().sort((a,b) => b.created_at.localeCompare(a.created_at)).map(alert => (
                    <Link key={alert.id} to="/dashboard/transfers" className="block border-t border-slate-100 py-2 text-xs text-slate-700">
                      <span className={alert.is_read?'font-normal':'font-semibold'}>{alert.target_name}</span>
                      <span className="block text-slate-500">{getTransferAlertMessage(alert,t)}</span>
                    </Link>
                  ))}
                </BriefingRows>{briefingLink('/dashboard/transfers',navT('transfers'))}
                </Card>
              </div>
              <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-4">
                <CommandSummaryCard
                  title={t('tabs.strategy')}
                  metric={t('commandOverview.racesValue', {
                    count: commandSummaryStats?.upcomingRaces ?? 0,
                  })}
                  body={
                    (commandSummaryStats?.attentionRaces ?? 0) > 0
                      ? t('commandOverview.strategyDeadline')
                      : t('commandOverview.strategyClear')
                  }
                  detailLeft={`${t('strategy.readyPlans')}: ${commandSummaryStats?.readyRaces ?? 0}`}
                  detailRight={`${t('strategy.attentionNeeded')}: ${commandSummaryStats?.attentionRaces ?? 0}`}
                  visual={
                    <SegmentedBar
                      segments={[
                        {
                          value: commandSummaryStats?.readyRaces ?? 0,
                          className: 'bg-emerald-400',
                        },
                        {
                          value: Math.max(
                            0,
                            (commandSummaryStats?.upcomingRaces ?? 0) -
                              (commandSummaryStats?.readyRaces ?? 0),
                          ),
                          className: 'bg-amber-300',
                        },
                      ]}
                    />
                  }
                  tone={(commandSummaryStats?.attentionRaces ?? 0) > 0 ? 'warning' : 'positive'}
                  onClick={() => changeTab('strategy')}
                  actionLabel={t('commandOverview.openDetail')}
                />

                <CommandSummaryCard
                  title={t('tabs.season')}
                  metric={t('commandOverview.freeDaysValue', {
                    count: seasonPlanningInsights.freeDays,
                  })}
                  body={
                    seasonPlanningInsights.overlapCount > 0
                      ? t('commandOverview.seasonOverlap', {
                          count: seasonPlanningInsights.overlapCount,
                        })
                      : t('commandOverview.seasonGap', {
                          count: seasonPlanningInsights.largestGap,
                        })
                  }
                  detailLeft={`${t('season.raceDays')}: ${seasonPlanningInsights.raceDays}`}
                  detailRight={`${t('season.overlaps')}: ${seasonPlanningInsights.overlapCount}`}
                  visual={
                    <SegmentedBar
                      segments={[
                        {
                          value: seasonPlanningInsights.raceDays,
                          className: 'bg-slate-500',
                        },
                        {
                          value: seasonPlanningInsights.freeDays,
                          className: 'bg-emerald-300',
                        },
                      ]}
                    />
                  }
                  tone={seasonPlanningInsights.overlapCount > 0 ? 'danger' : 'positive'}
                  onClick={() => changeTab('season')}
                  actionLabel={t('commandOverview.openDetail')}
                />

                <CommandSummaryCard
                  title={t('tabs.transfers')}
                  metric={t('commandOverview.pipelineValue', {
                    count: commandSummaryStats?.activeDeals ?? 0,
                  })}
                  body={
                    workspace.summary.unread_transfer_alerts > 0
                      ? t('commandOverview.transferAlerts', {
                          count: workspace.summary.unread_transfer_alerts,
                        })
                      : t('commandOverview.transferQuiet')
                  }
                  detailLeft={`${t('transfers.openOffers')}: ${workspace.transfer_command.pipeline.open_transfer_offers}`}
                  detailRight={`${t('summary.transferAlerts')}: ${workspace.summary.unread_transfer_alerts}`}
                  visual={<MiniBars values={commandSummaryStats?.transferPipeline ?? [0, 0, 0]} />}
                  tone={workspace.summary.unread_transfer_alerts > 0 ? 'warning' : 'default'}
                  onClick={() => changeTab('transfers')}
                  actionLabel={t('commandOverview.openDetail')}
                />

                <CommandSummaryCard
                  title={t('tabs.finance')}
                  metric={formatCurrency(workspace.finance.weekly_net)}
                  body={
                    workspace.finance.weekly_net < 0
                      ? t('commandOverview.financeNegative')
                      : t('commandOverview.financePositive', {
                          balance: formatCurrency(workspace.finance.balance),
                        })
                  }
                  detailLeft={`${t('finance.currentBalance')}: ${formatCurrency(workspace.finance.balance)}`}
                  detailRight={t('summary.weeklyNet')}
                  visual={<MiniSparkline values={commandSummaryStats?.financeTrend ?? [0, 0]} />}
                  tone={workspace.finance.weekly_net < 0 ? 'danger' : 'positive'}
                  onClick={() => changeTab('finance')}
                  actionLabel={t('commandOverview.openDetail')}
                />

                <CommandSummaryCard
                  title={t('tabs.sponsors')}
                  metric={t('commandOverview.objectivesValue', {
                    count: workspace.summary.active_sponsor_objectives,
                  })}
                  body={
                    (commandSummaryStats?.sponsorAtRisk ?? 0) > 0
                      ? t('commandOverview.sponsorRisk', {
                          count: commandSummaryStats?.sponsorAtRisk ?? 0,
                        })
                      : t('commandOverview.sponsorClear')
                  }
                  detailLeft={`${t('sponsors.atRisk')}: ${commandSummaryStats?.sponsorAtRisk ?? 0}`}
                  detailRight={`${commandSummaryStats?.sponsorAverageProgress ?? 0}%`}
                  visual={
                    <SegmentedBar
                      segments={[
                        {
                          value: commandSummaryStats?.sponsorAverageProgress ?? 0,
                          className: 'bg-yellow-400',
                        },
                        {
                          value: 100 - (commandSummaryStats?.sponsorAverageProgress ?? 0),
                          className: 'bg-slate-200',
                        },
                      ]}
                    />
                  }
                  tone={(commandSummaryStats?.sponsorAtRisk ?? 0) > 0 ? 'warning' : 'positive'}
                  onClick={() => changeTab('sponsors')}
                  actionLabel={t('commandOverview.openDetail')}
                />

                <CommandSummaryCard
                  title={t('tabs.development')}
                  metric={t('commandOverview.improvingValue', {
                    count: commandSummaryStats?.improvingRiders ?? 0,
                  })}
                  body={t('commandOverview.developmentCoverage', {
                    count: workspace.rider_development.filter(row => row.weeks_recorded > 0).length,
                    total: workspace.rider_development.length,
                  })}
                  detailLeft={`${t('development.coverage')}: ${commandSummaryStats?.developmentCoverage ?? 0}%`}
                  detailRight={`${t('development.fatigueWatch')}: ${commandSummaryStats?.fatigueWatch ?? 0}`}
                  visual={<MiniBars values={commandSummaryStats?.developmentBars ?? [0, 0, 0, 0, 0, 0]} />}
                  tone="default"
                  onClick={() => changeTab('development')}
                  actionLabel={t('commandOverview.openDetail')}
                />


                <CommandSummaryCard
                  title={t('tabs.youth', { defaultValue: 'Youth Academy & Talent Pipeline' })}
                  metric={workspace.youth_command.available
                    ? workspace.youth_command.riders_count + ' / ' + workspace.youth_command.rider_limit + ' riders'
                    : t('newWorkspaces.notActive', { defaultValue: 'Not activated' })}
                  body={workspace.youth_command.pending_invitations + ' pending invitations · ' +
                    workspace.youth_command.graduation_decisions_pending + ' graduation decisions'}
                  detailLeft={'Upcoming U16 races: ' + workspace.youth_command.upcoming_races}
                  detailRight={'Scouting reports: ' + workspace.youth_command.scouting_reports_total}
                  visual={<SegmentedBar segments={[
                    { value: workspace.youth_command.riders_count, className: 'bg-emerald-400' },
                    { value: Math.max(0,workspace.youth_command.rider_limit - workspace.youth_command.riders_count), className: 'bg-slate-200' },
                  ]}/>}
                  tone={workspace.youth_command.pending_invitations + workspace.youth_command.graduation_decisions_pending > 0 ? 'warning' : 'default'}
                  onClick={() => changeTab('youth')}
                  actionLabel={t('commandOverview.openDetail')}
                />
                <CommandSummaryCard
                  title={t('tabs.national', { defaultValue: 'National Competitions Command' })}
                  metric={workspace.national_command.is_coach
                    ? t('newWorkspaces.nationalCoach', { defaultValue: 'National Coach' })
                    : workspace.national_command.has_association
                      ? t('newWorkspaces.member', { defaultValue: 'Association member' })
                      : t('newWorkspaces.noAssociation', { defaultValue: 'No association' })}
                  body={workspace.national_command.association_name ??
                    'National Championship and World Nations deadlines'}
                  detailLeft={'Squad: ' + workspace.national_command.selected_riders + '/10'}
                  detailRight={'Ready lineups: ' + workspace.national_command.lineups_ready + '/3'}
                  visual={<SegmentedBar segments={[
                    { value: workspace.national_command.lineups_ready, className: 'bg-emerald-400' },
                    { value: Math.max(0,3 - workspace.national_command.lineups_ready), className: 'bg-slate-200' },
                  ]}/>}
                  tone={workspace.national_command.is_coach && workspace.national_command.pending_lineup_deadlines > 0 ? 'warning' : 'default'}
                  onClick={() => changeTab('national')}
                  actionLabel={t('commandOverview.openDetail')}
                />
                <CommandSummaryCard
                  title={t('tabs.scouting', { defaultValue: 'Scouting Intelligence' })}
                  metric={workspace.scouting_command.unread_reports + ' unread reports'}
                  body={workspace.scouting_command.active_tasks + ' scouting tasks in progress'}
                  detailLeft={'Total reports: ' + workspace.scouting_command.reports_total}
                  detailRight={'Shortlist matches: ' + workspace.scouting_command.shortlist_matches}
                  visual={<MiniBars values={[
                    workspace.scouting_command.reports_total,
                    workspace.scouting_command.active_tasks,
                    workspace.scouting_command.shortlist_matches,
                  ]}/>}
                  tone={workspace.scouting_command.unread_reports > 0 ? 'warning' : 'default'}
                  onClick={() => changeTab('scouting')}
                  actionLabel={t('commandOverview.openDetail')}
                />
                <CommandSummaryCard
                  title={t('tabs.staff', { defaultValue: 'Staff, Training & Recovery' })}
                  metric={workspace.staff_command.fatigue_watch + ' riders on fatigue watch'}
                  body={workspace.staff_command.injured_or_unavailable + ' unavailable riders · ' +
                    workspace.staff_command.expiring_contracts + ' expiring staff contracts'}
                  detailLeft={'Active staff: ' + workspace.staff_command.active_staff}
                  detailRight={'Vacant core roles: ' + workspace.staff_command.vacant_key_roles}
                  visual={<MiniBars values={[
                    workspace.staff_command.fatigue_watch,
                    workspace.staff_command.injured_or_unavailable,
                    workspace.staff_command.expiring_contracts,
                    workspace.staff_command.vacant_key_roles,
                  ]}/>}
                  tone={workspace.staff_command.injured_or_unavailable + workspace.staff_command.expiring_contracts > 0 ? 'warning' : 'default'}
                  onClick={() => changeTab('staff')}
                  actionLabel={t('commandOverview.openDetail')}
                />
                <CommandSummaryCard
                  title={t('tabs.infrastructure', { defaultValue: 'Infrastructure & Logistics Planner' })}
                  metric={workspace.infrastructure_command.jobs_in_progress + ' facility jobs'}
                  body={workspace.infrastructure_command.repair_jobs_in_progress + ' asset repairs · ' +
                    workspace.infrastructure_command.equipment_under_50_condition + ' worn equipment items'}
                  detailLeft={'Low supplies: ' + workspace.infrastructure_command.supply_shortages}
                  detailRight={formatCurrency(workspace.infrastructure_command.monthly_maintenance) + ' / month'}
                  visual={<MiniBars values={[
                    workspace.infrastructure_command.jobs_in_progress,
                    workspace.infrastructure_command.repair_jobs_in_progress,
                    workspace.infrastructure_command.equipment_under_50_condition,
                    workspace.infrastructure_command.supply_shortages,
                  ]}/>}
                  tone={workspace.infrastructure_command.equipment_under_50_condition + workspace.infrastructure_command.supply_shortages > 0 ? 'warning' : 'default'}
                  onClick={() => changeTab('infrastructure')}
                  actionLabel={t('commandOverview.openDetail')}
                />

                <CommandSummaryCard
                  title={t('tabs.templates')}
                  metric={t('commandOverview.workflowsValue', { count: templates.length })}
                  body={t('commandOverview.automationStatus', {
                    count: commandSummaryStats?.enabledRules ?? 0,
                  })}
                  detailLeft={`${t('templates.saved')}: ${templates.length}`}
                  detailRight={`${t('templates.rules')}: ${commandSummaryStats?.enabledRules ?? 0}`}
                  visual={
                    <MiniBars
                      values={[
                        templates.length,
                        commandSummaryStats?.enabledRules ?? 0,
                      ]}
                    />
                  }
                  tone="default"
                  onClick={() => changeTab('templates')}
                  actionLabel={t('commandOverview.openDetail')}
                />
              </div>

              <Card className="p-5">
                <div className="flex flex-wrap items-start justify-between gap-4">
                  <div>
                    <div className="text-sm font-semibold text-slate-950">{t('commandOverview.nextActions')}</div>
                    <div className="mt-1 text-sm text-slate-500">{t('commandOverview.nextActionsHint')}</div>
                  </div>
                </div>

                <div className="mt-4 grid gap-3 lg:grid-cols-3">
                  {workspace.season_planner.slice(0, 2).map(row => {
                    const flagUrl = getFlagImageUrl(row.country_code)
                    const route = [row.start_city, row.finish_city].filter(Boolean).join(' → ')
                    const startDate = formatGameDate(row.start_date)
                    const endDate =
                      row.end_date !== row.start_date
                        ? formatGameDate(row.end_date)
                        : null

                    return (
                      <Link
                        key={row.race_preparation_id}
                        to={`/dashboard/race-preparation?raceId=${row.race_id}`}
                        className={`rounded-xl border p-4 text-left transition hover:border-slate-300 hover:bg-white ${
                          row.planning_state === 'deadline_close'
                            ? 'border-amber-200 bg-amber-50/40'
                            : 'border-slate-200 bg-slate-50'
                        }`}
                      >
                        <div className="flex min-w-0 flex-wrap items-center gap-2">
                          <div className="flex h-4 w-6 shrink-0 items-center justify-center overflow-hidden rounded-sm border border-slate-200 bg-white">
                            {flagUrl ? (
                              <img
                                src={flagUrl}
                                alt={row.country_code ?? ''}
                                className="h-full w-full object-cover"
                              />
                            ) : (
                              <span aria-hidden="true" className="text-[9px]">🏁</span>
                            )}
                          </div>

                          <span className="min-w-0 truncate text-sm font-semibold text-slate-900">
                            {row.race_name}
                          </span>

                          {row.category ? (
                            <span className="rounded-full bg-purple-100 px-2 py-0.5 text-[10px] font-medium text-purple-700">
                              {row.category}
                            </span>
                          ) : null}

                          <span className={`rounded-full border px-2 py-0.5 text-[10px] font-medium ${statusClasses(row.planning_state)}`}>
                            {humanize(row.planning_state)}
                          </span>
                        </div>

                        <div className="mt-2 text-xs leading-5 text-slate-500">
                          <div>
                            {startDate}
                            {endDate ? ` → ${endDate}` : ''}
                            {' · '}
                            {t('season.durationDays', {
                              count: Math.max(
                                1,
                                Math.round(
                                  (new Date(row.end_date).getTime() -
                                    new Date(row.start_date).getTime()) /
                                    86400000,
                                ) + 1,
                              ),
                            })}
                          </div>
                          {route ? <div className="truncate">{route}</div> : null}
                        </div>
                      </Link>
                    )
                  })}

                  {workspace.sponsor_intelligence.slice(0, 1).map(objective => (
                    <button
                      key={objective.objective_id}
                      type="button"
                      onClick={() => changeTab('sponsors')}
                      className="rounded-xl border border-slate-200 bg-slate-50 p-4 text-left transition hover:border-slate-300 hover:bg-white"
                    >
                      <div className="text-sm font-medium text-slate-900">{objective.objective_title}</div>
                      <div className="mt-2 h-2 overflow-hidden rounded-full bg-slate-200">
                        <div
                          className="h-full rounded-full bg-yellow-400"
                          style={{ width: `${Math.max(0, Math.min(100, objective.progress_pct))}%` }}
                        />
                      </div>
                      <div className="mt-2 flex justify-between gap-3 text-xs text-slate-500">
                        <span>{objective.sponsor_name}</span>
                        <span>{objective.progress_pct}%</span>
                      </div>
                    </button>
                  ))}
                </div>
              </Card>
            </div>
          ) : null}


          {workspace && tab === 'youth' ? (
            <CommandWorkspaceDetail
              title={t('tabs.youth', { defaultValue: 'Youth Academy & Talent Pipeline' })}
              description="Track U16 invitations and squad readiness, scouting and graduation decisions, with direct access to the Developing Team pathway. Academy activation remains subject to its normal Premium and Coins rules."
              metrics={[
                { label: 'Youth Academy status', value: workspace.youth_command.available ? 'Active' : 'Inactive',
                  note: workspace.youth_command.has_academy ? 'Academy exists' : 'Activation is managed on the Youth Academy page' },
                { label: 'U16 rider occupancy', value: workspace.youth_command.riders_count + ' / ' + workspace.youth_command.rider_limit },
                { label: 'Upcoming U16 entries', value: workspace.youth_command.upcoming_races },
                { label: 'Invitations pending', value: workspace.youth_command.pending_invitations },
                { label: 'Graduation decisions', value: workspace.youth_command.graduation_decisions_pending },
                { label: 'Riders nearing age 16', value: workspace.youth_command.riders_nearing_graduation,
                  note: 'Within 60 game days' },
                { label: 'Scouting reports', value: workspace.youth_command.scouting_reports_total },
                { label: 'Unreviewed discoveries', value: workspace.youth_command.scouting_reports_pending },
              ]}
              links={[
                {to:'/dashboard/youth-academy',label:'Manage U16 academy'},
                {to:'/dashboard/developing-team',label:'Developing Team / U23'},
                {to:'/dashboard/staff',label:'Academy staff'},
              ]}
            >
              <CommandDataList title="Graduation decisions awaiting review"
                items={workspace.youth_command.graduation_candidates.map(candidate => ({
                  id: candidate.id,
                  title: candidate.rider_name,
                  subtitle: 'Eligible since ' + formatGameDate(candidate.became_eligible_on),
                  to:'/dashboard/youth-academy',
                }))}
                empty="No graduation decisions currently pending."
              />
              <CommandDataList title="Next U16 races & invitations"
                items={workspace.youth_command.latest_races.map(race => ({
                  id: race.race_id,
                  title: race.race_name,
                  subtitle: formatGameDate(race.race_date) + ' · ' + humanize(race.status ?? 'available'),
                  to: '/dashboard/youth-academy/races/' + race.race_id,
                }))}
                empty={workspace.youth_command.available
                  ? 'No U16 race entries or invitations currently pending.'
                  : 'Activate the Youth Academy to manage race invitations.'}
              />
            </CommandWorkspaceDetail>
          ) : null}

          {workspace && tab === 'national' ? (
            <CommandWorkspaceDetail
              title={t('tabs.national', { defaultValue: 'National Competitions Command' })}
              description="Monitor championships and national-team readiness. Association management and coach decisions remain subject to existing membership and coach permissions."
              metrics={[
                {label:'Your national role',value:workspace.national_command.is_coach ? 'National Coach'
                  : workspace.national_command.has_association ? 'Member' : 'Not joined'},
                {label:'National Association',value:workspace.national_command.association_name ?? 'None'},
                {label:'Championships involving your riders',value:workspace.national_command.national_championships_upcoming},
                {label:'10-rider national squad',value:workspace.national_command.selected_riders + ' / ' + workspace.national_command.squad_target},
                {label:'Seven-rider lineups confirmed',value:workspace.national_command.lineups_ready + ' / ' + workspace.national_command.lineup_target},
                {label:'Upcoming lineup deadlines',value:workspace.national_command.pending_lineup_deadlines,
                  note:'Within the next 21 game days'},
                {label:'Next World Nations event',value:workspace.national_command.next_event_date
                  ? formatGameDate(workspace.national_command.next_event_date) : 'Not scheduled'},
              ]}
              links={[
                {to:'/dashboard/national-ranking',label:'National Championships'},
                {to:'/dashboard/national-association',label:'National Association'},
                {to:'/dashboard/national-association/squad',label:'National squad'},
                {to:'/dashboard/national-association/world-nations',label:'World Nations'},
              ]}
            >
              <CommandDataList title="Next World Nations race days"
                items={workspace.national_command.upcoming_events.map(event => ({
                  id: event.event_id,
                  title: 'Race Day ' + event.race_day + ': ' + humanize(event.race_type),
                  subtitle: formatGameDate(event.event_date) + ' · ' +
                    (event.lineup_ready ? 'Lineup submitted' : 'Lineup pending') +
                    ' · Deadline ' + formatGameDate(event.lineup_deadline),
                  to:'/dashboard/national-association/world-nations/events/' + event.event_id,
                }))}
                empty="No upcoming national race days."
              />
              <Card className="p-5">
                <div className="text-sm font-semibold text-slate-900">
                  {workspace.national_command.squad_ready ? 'National squad confirmed' : 'National squad not yet confirmed'}
                </div>
                <p className="mt-2 text-sm leading-6 text-slate-600">
                  {workspace.national_command.is_coach
                    ? 'As National Coach, check rider call-ups, confirm your 10-rider squad and submit seven-rider lineups before each event deadline.'
                    : workspace.national_command.has_association
                      ? 'You are an association member. Only the active National Coach can submit and confirm national-team selections.'
                      : 'You have no current National Association membership. Championship entries still depend on your riders and the tournament rules.'}
                </p>
              </Card>
            </CommandWorkspaceDetail>
          ) : null}

          {workspace && tab === 'scouting' ? (
            <CommandWorkspaceDetail
              title={t('tabs.scouting', { defaultValue: 'Scouting Intelligence' })}
              description="Review scouting workload and reports and connect discoveries to your transfer shortlist. Scouting reports remain private to your club."
              metrics={[
                {label:'Unread scout reports',value:workspace.scouting_command.unread_reports},
                {label:'All scouting reports',value:workspace.scouting_command.reports_total},
                {label:'Active scouting tasks',value:workspace.scouting_command.active_tasks},
                {label:'Scouted shortlist targets',value:workspace.scouting_command.shortlist_matches},
              ]}
              links={[
                {to:'/dashboard/scouting',label:'Scout reports'},
                {to:'/dashboard/transfers',label:'Transfers & shortlist'},
                {to:'/dashboard/staff',label:'Scouting staff'},
              ]}
            >
              <CommandDataList title="Scouting tasks in progress"
                items={workspace.scouting_command.active_task_details.map(task => ({
                  id: task.id,
                  title: task.rider_name,
                  subtitle: humanize(task.status) +
                    (task.completes_at_game_ts ? ' · Due ' + formatGameDate(task.completes_at_game_ts) : ''),
                  to:'/dashboard/scouting',
                }))}
                empty="No scouting assignments in progress."
              />
              <CommandDataList title="Recent scouting reports"
                items={workspace.scouting_command.recent_reports.map(report => ({
                  id: report.id,
                  title: report.rider_name,
                  subtitle: humanize(report.precision_tier) + ' · ' + humanize(report.review_status) +
                    ' · ' + formatRealDate(report.created_at),
                  to: '/dashboard/external-riders/' + report.rider_id,
                }))}
                empty="No completed scouting reports yet."
              />
            </CommandWorkspaceDetail>
          ) : null}

          {workspace && tab === 'staff' ? (
            <CommandWorkspaceDetail
              title={t('tabs.staff', { defaultValue: 'Staff, Training & Recovery' })}
              description="Track staff coverage, contract renewals, rider availability and training fatigue. Fatigue watch uses the 70-point threshold."
              metrics={[
                {label:'Active staff',value:workspace.staff_command.active_staff},
                {label:'Vacant core staff roles',value:workspace.staff_command.vacant_key_roles,
                  note:'Head Coach, Team Doctor, Sport Director'},
                {label:'Contracts expiring soon',value:workspace.staff_command.expiring_contracts,
                  note:'Within 30 game days'},
                {label:'Fatigue watch',value:workspace.staff_command.fatigue_watch,
                  note:'Riders with fatigue of 70 or higher'},
                {label:'Unavailable riders',value:workspace.staff_command.injured_or_unavailable},
              ]}
              links={[
                {to:'/dashboard/staff',label:'Staff & contracts'},
                {to:'/dashboard/training',label:'Training & recovery'},
                {to:'/dashboard/squad',label:'Rider squad'},
              ]}
            >
              <CommandDataList title="Rider recovery watch"
                items={workspace.staff_command.recovery_watch.map(rider => ({
                  id: rider.rider_id,
                  title: rider.rider_name,
                  subtitle: 'Fatigue ' + rider.fatigue + ' · ' + humanize(rider.availability_status) +
                    (rider.unavailable_until ? ' · Until ' + formatGameDate(rider.unavailable_until) : ''),
                  to:'/dashboard/my-riders/' + rider.rider_id,
                }))}
                empty="No riders are on the recovery watch list."
              />
              <CommandDataList title="Staff contract watch (next 60 days)"
                items={workspace.staff_command.upcoming_contracts.map(staff => ({
                  id: staff.id,
                  title: staff.staff_name,
                  subtitle: humanize(staff.role_type) + ' · Expires ' + formatGameDate(staff.contract_expires_at),
                  to:'/dashboard/staff',
                }))}
                empty="No active staff contracts expire within the next 60 game days."
              />
            </CommandWorkspaceDetail>
          ) : null}

          {workspace && tab === 'infrastructure' ? (
            <CommandWorkspaceDetail
              title={t('tabs.infrastructure', { defaultValue: 'Infrastructure & Logistics Planner' })}
              description="Track construction and repairs, equipment condition, supplies and facility maintenance. Shortages mean fewer than five units remaining."
              metrics={[
                {label:'Facility jobs in progress',value:workspace.infrastructure_command.jobs_in_progress},
                {label:'Facility upgrades completed',value:workspace.infrastructure_command.facility_upgrades_completed},
                {label:'Asset repairs in progress',value:workspace.infrastructure_command.repair_jobs_in_progress},
                {label:'Equipment below 50% condition',value:workspace.infrastructure_command.equipment_under_50_condition},
                {label:'Low race supplies',value:workspace.infrastructure_command.supply_shortages},
                {label:'Facility maintenance per month',value:formatCurrency(workspace.infrastructure_command.monthly_maintenance),
                  note:'Based on current facility levels'},
              ]}
              links={[
                {to:'/dashboard/infrastructure',label:'Infrastructure & asset repairs'},
                {to:'/dashboard/equipment',label:'Equipment & race supplies'},
                {to:'/dashboard/finance',label:'Club finances'},
              ]}
            >
              <CommandDataList title="Next available facility upgrades (cost comparison)"
                items={workspace.infrastructure_command.next_upgrades.map((upgrade,index) => ({
                  id: upgrade.facility_key + ':' + index,
                  title: humanize(upgrade.facility_key) + ' · Level ' + upgrade.target_level,
                  subtitle: formatCurrency(upgrade.cost_cash) + ' · ' + upgrade.duration_game_days + ' game-day build',
                  to:'/dashboard/infrastructure',
                }))}
                empty="No additional facility upgrades are currently configured."
              />
              <CommandDataList title="Upcoming facility projects"
                items={workspace.infrastructure_command.upcoming_projects.map((project,index) => ({
                  id: project.target_key + ':' + index,
                  title: humanize(project.target_key),
                  subtitle: humanize(project.status) +
                    (project.complete_game_date ? ' · Due ' + formatGameDate(project.complete_game_date) : ''),
                  to:'/dashboard/infrastructure',
                }))}
                empty="No active facility construction jobs."
              />
            </CommandWorkspaceDetail>
          ) : null}

          {workspace && tab === 'strategy' ? (
            <div className="space-y-5">
              <Card className="p-5">
                <div className="flex flex-wrap items-start justify-between gap-4">
                  <div>
                    <h2 className="text-lg font-semibold text-slate-900">{t('strategy.title')}</h2>
                    <p className="mt-1 max-w-3xl text-sm leading-6 text-slate-500">{t('strategy.description')}</p>
                  </div>
                  <Link
                    to="/dashboard/race-preparation"
                    className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-medium text-slate-700 hover:bg-slate-50"
                  >
                    {t('integrations.overview.openItem')}
                    <ChevronRight size={15} />
                  </Link>
                </div>
              </Card>

              <div className="grid gap-3 sm:grid-cols-3">
                <StatCard
                  label={t('summary.upcomingRaces')}
                  value={workspace.summary.upcoming_races_60d}
                  hint={t('summary.next60Days')}
                />
                <StatCard
                  label={t('strategy.readyPlans')}
                  value={workspace.season_planner.filter(
                    row => row.saved_stage_plans >= row.total_stages && row.total_stages > 0,
                  ).length}
                  hint={t('strategy.readyPlansHint')}
                />
                <StatCard
                  label={t('strategy.attentionNeeded')}
                  value={workspace.season_planner.filter(row => row.planning_state !== 'on_track').length}
                  hint={t('strategy.attentionNeededHint')}
                />
              </div>

              <Card className="overflow-hidden">
                <div className="border-b border-slate-100 px-5 py-4">
                  <div className="text-sm font-semibold text-slate-900">{t('summary.upcomingRaces')}</div>
                  <div className="mt-1 text-xs text-slate-500">{t('strategy.raceListHint')}</div>
                </div>

                <div className="space-y-3 p-5">
                  {workspace.season_planner.slice(0, 8).map(row => {
                    const flagUrl = getFlagImageUrl(row.country_code)
                    const route = [row.start_city, row.finish_city].filter(Boolean).join(' → ')
                    const isStageRace = row.total_stages > 1
                    const startDay = formatGameDateShort(row.start_date)
                    const endDay =
                      row.end_date !== row.start_date
                        ? formatGameDateShort(row.end_date)
                        : null
                    const missedStartlist = row.startlist_status === 'missed_startlist'
                    const submitted =
                      row.startlist_status === 'submitted' ||
                      row.preparation_status === 'submitted'

                    return (
                      <div
                        key={row.race_preparation_id}
                        className={`rounded-2xl border p-4 transition ${
                          missedStartlist
                            ? 'border-red-200 bg-red-50'
                            : row.planning_state === 'deadline_close'
                              ? 'border-yellow-300 bg-yellow-50'
                              : 'border-slate-200 bg-white hover:bg-slate-50'
                        }`}
                      >
                        <div className="grid gap-4 md:grid-cols-[80px_minmax(0,1fr)_auto] md:items-center">
                          <div className="flex items-center gap-4">
                            <div className="w-16 text-right text-sm font-semibold leading-tight text-slate-950">
                              <div>{startDay}</div>
                              {endDay ? <div>{endDay}</div> : null}
                            </div>

                            <div className="h-14 w-px bg-emerald-400" />
                          </div>

                          <Link
                            to={`/dashboard/race-preparation?raceId=${row.race_id}`}
                            className="min-w-0 text-left"
                          >
                            <div className="flex min-w-0 flex-wrap items-center gap-2">
                              <div className="flex h-4 w-6 shrink-0 items-center justify-center overflow-hidden rounded-sm border border-slate-200 bg-white">
                                {flagUrl ? (
                                  <img
                                    src={flagUrl}
                                    alt={row.country_code ?? ''}
                                    className="h-full w-full object-cover"
                                  />
                                ) : (
                                  <span aria-hidden="true" className="text-[9px]">🏁</span>
                                )}
                              </div>

                              <div className="truncate text-base font-semibold text-slate-900">
                                {row.race_name}
                              </div>

                              {row.category ? (
                                <span className="rounded-full bg-purple-100 px-3 py-1 text-xs font-semibold text-purple-700">
                                  {row.category}
                                </span>
                              ) : null}

                              <span
                                className={`rounded-full px-3 py-1 text-xs font-semibold ${
                                  isStageRace
                                    ? 'bg-blue-100 text-blue-700'
                                    : 'bg-emerald-100 text-emerald-700'
                                }`}
                              >
                                {isStageRace ? humanize('stage_race') : humanize('one_day')}
                              </span>
                            </div>

                            <div className="mt-1 truncate text-xs text-slate-500">
                              {route || humanize(row.race_type)}
                              {row.saved_stage_plans > 0 || row.total_stages > 0
                                ? ` · ${t('strategy.plansProgress', {
                                    saved: row.saved_stage_plans,
                                    total: row.total_stages,
                                  })}`
                                : ''}
                            </div>
                          </Link>

                          <div className="flex flex-nowrap items-center justify-start gap-2 md:justify-end">
                            {missedStartlist ? (
                              <span className="inline-flex items-center gap-2 whitespace-nowrap rounded-xl border border-red-200 bg-red-50 px-3 py-2 text-xs font-semibold text-red-800">
                                <span>{humanize(row.startlist_status)}</span>
                                <span className="shrink-0 rounded-full bg-red-100 px-2.5 py-0.5">
                                  {humanize('not_participating')}
                                </span>
                              </span>
                            ) : (
                              <span
                                className={`rounded-full px-3 py-1 text-xs font-semibold ${
                                  submitted
                                    ? 'bg-blue-100 text-blue-700'
                                    : row.planning_state === 'deadline_close'
                                      ? 'bg-amber-100 text-amber-700 ring-1 ring-amber-200'
                                      : 'bg-slate-100 text-slate-700'
                                }`}
                              >
                                {submitted
                                  ? humanize('stage_plans_open')
                                  : humanize(row.planning_state)}
                              </span>
                            )}

                            <Link
                              to={`/dashboard/race-preparation?raceId=${row.race_id}`}
                              className={`rounded-full px-3 py-1 text-xs font-semibold ${
                                missedStartlist
                                  ? 'cursor-not-allowed bg-slate-100 text-slate-400'
                                  : 'bg-yellow-400 text-slate-950 hover:bg-yellow-300'
                              }`}
                              aria-disabled={missedStartlist}
                              onClick={event => {
                                if (missedStartlist) event.preventDefault()
                              }}
                            >
                              {submitted ? humanize('stage_plans') : t('integrations.overview.openItem')}
                            </Link>
                          </div>
                        </div>
                      </div>
                    )
                  })}
                </div>
              </Card>
            </div>
          ) : null}

          {workspace && tab === 'season' ? (
            <PremiumSeasonPlannerPanel
              clubId={clubId}
              showHeaderLink
              className="mb-0"
            />
          ) : null}

          {workspace && tab === 'transfers' ? (
            <div className="space-y-5">
              <Card className="p-5">
                <div className="flex flex-wrap items-start justify-between gap-4">
                  <div>
                    <h2 className="text-lg font-semibold text-slate-900">{t('transfers.title')}</h2>
                    <p className="mt-1 max-w-3xl text-sm leading-6 text-slate-500">
                      {t('transfers.description')}
                    </p>
                  </div>
                  <Link
                    to="/dashboard/transfers"
                    className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-medium text-slate-700 hover:bg-slate-50"
                  >
                    {t('transfers.openTransfers')}
                    <ChevronRight size={15} />
                  </Link>
                </div>
              </Card>

              <div className="grid gap-3 sm:grid-cols-4">
                <StatCard label={t('transfers.openOffers')} value={workspace.transfer_command.pipeline.open_transfer_offers} />
                <StatCard label={t('transfers.transferNegotiations')} value={workspace.transfer_command.pipeline.open_transfer_negotiations} />
                <StatCard label={t('transfers.freeAgentNegotiations')} value={workspace.transfer_command.pipeline.open_free_agent_negotiations} />
                <StatCard label={t('summary.transferAlerts')} value={workspace.summary.unread_transfer_alerts} />
              </div>

              <Card className="overflow-hidden">
                <div className="border-b border-slate-100 px-5 py-4 text-sm font-semibold text-slate-900">
                  {t('transfers.shortlist', { count: workspace.transfer_command.shortlist.length })}
                </div>
                <div className="divide-y divide-slate-100">
                  {workspace.transfer_command.shortlist.slice(0, 6).map(rider => (
                    <Link
                      key={rider.shortlist_id}
                      to={`/dashboard/external-riders/${rider.rider_id}`}
                      className="flex items-center justify-between gap-4 px-5 py-3 hover:bg-slate-50"
                    >
                      <div className="min-w-0">
                        <div className="truncate text-sm font-medium text-slate-900">{rider.rider_name}</div>
                        <div className="mt-0.5 text-xs text-slate-500">
                          {[humanize(rider.role), rider.current_club_name, rider.transfer_price != null ? formatCurrency(rider.transfer_price) : null].filter(Boolean).join(' · ')}
                        </div>
                      </div>
                      <ChevronRight size={16} className="shrink-0 text-slate-400" />
                    </Link>
                  ))}
                  {workspace.transfer_command.shortlist.length === 0 ? (
                    <div className="px-5 py-5 text-sm text-slate-500">{t('transfers.emptyShortlist')}</div>
                  ) : null}
                </div>
              </Card>
            </div>
          ) : null}

          {workspace && tab === 'finance' ? (
            <PremiumFinancialSimulator
              clubId={clubId}
              snapshot={{
                balance: workspace.finance.balance,
                weeklyIncome: workspace.finance.weekly_income,
                weeklyExpenses: workspace.finance.weekly_expenses,
              }}
              assumePremium
              showHeaderLink
              className="mt-0"
            />
          ) : null}

          {workspace && tab === 'sponsors' ? (
            <PremiumSponsorIntelligence
              clubId={clubId}
              assumePremium
              showHeaderLink
              className="mt-0"
            />
          ) : null}

          {workspace && tab === 'development' ? (
            <div className="space-y-5">
              <Card className="p-5">
                <div className="flex flex-wrap items-start justify-between gap-4">
                  <div>
                    <h2 className="text-lg font-semibold text-slate-900">{t('development.title')}</h2>
                    <p className="mt-1 max-w-3xl text-sm leading-6 text-slate-500">
                      {t('development.description')}
                    </p>
                  </div>
                  <Link
                    to="/dashboard/training?tab=development"
                    className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-medium text-slate-700 hover:bg-slate-50"
                  >
                    {t('integrations.overview.openItem')}
                    <ChevronRight size={15} />
                  </Link>
                </div>
              </Card>

              <Card className="overflow-hidden">
                <div className="overflow-x-auto">
                  <table className="w-full min-w-[760px] text-sm">
                    <thead>
                      <tr className="bg-slate-50 text-left text-xs font-medium text-slate-500">
                        <th className="px-4 py-3">{t('transfers.rider')}</th>
                        <th className="px-4 py-3">{t('transfers.role')}</th>
                        <th className="px-4 py-3">{t('development.overall')}</th>
                        <th className="px-4 py-3">{t('development.potential')}</th>
                        <th className="px-4 py-3">{t('development.eightWeekDevelopment')}</th>
                        <th className="px-4 py-3">{t('development.fatigue')}</th>
                      </tr>
                    </thead>
                    <tbody>
                      {workspace.rider_development
                        .slice()
                        .sort((a, b) => b.development_8w - a.development_8w)
                        .slice(0, 8)
                        .map(rider => (
                          <tr key={rider.rider_id} className="border-t border-slate-100">
                            <td className="px-4 py-3">
                              <Link to={`/dashboard/my-riders/${rider.rider_id}`} className="font-medium text-slate-900 hover:text-yellow-700">
                                {rider.display_name}
                              </Link>
                            </td>
                            <td className="px-4 py-3 text-slate-600">{humanize(rider.role)}</td>
                            <td className="px-4 py-3 text-slate-900">{rider.overall ?? '—'}</td>
                            <td className="px-4 py-3 text-slate-700">{rider.potential ?? '—'}</td>
                            <td className="px-4 py-3 text-slate-700">
                              {rider.development_8w > 0 ? '+' : ''}{formatNumber(rider.development_8w)}
                            </td>
                            <td className="px-4 py-3 text-slate-700">{rider.fatigue ?? 0}</td>
                          </tr>
                        ))}
                    </tbody>
                  </table>
                </div>
              </Card>
            </div>
          ) : null}

          {workspace && tab === 'templates' ? (
            <div className="space-y-5">
              <Card className="p-5">
                <div className="flex items-start gap-3">
                  <Settings2 size={20} className="mt-0.5 text-yellow-600" />
                  <div>
                    <h2 className="text-xl font-semibold text-slate-950">{t('templates.title')}</h2>
                    <p className="mt-1 max-w-4xl text-sm leading-6 text-slate-600">{t('templates.description')}</p>
                  </div>
                </div>
              </Card>

              <div className="flex flex-wrap gap-2 border-b border-slate-200">
                {[
                  ['race', t('templates.raceTemplates')],
                  ['training', t('templates.trainingTemplates')],
                  ['finance', t('templates.financeScenarios')],
                  ['automation', t('templates.automationRules')],
                ].map(([key, label]) => (
                  <button
                    key={key}
                    type="button"
                    onClick={() => {
                      const section = key as 'race' | 'training' | 'finance' | 'automation'
                      setTemplateSection(section)
                    }}
                    className={`border-b-2 px-3 pb-3 pt-1 text-sm font-medium ${
                      templateSection === key
                        ? 'border-yellow-400 text-slate-900'
                        : 'border-transparent text-slate-500 hover:text-slate-700'
                    }`}
                  >
                    {label}
                  </button>
                ))}
              </div>

              {templateSection === 'race' || templateSection === 'training' ? (
                <div className="grid gap-5 xl:grid-cols-[0.8fr_1.2fr]">
                  <Card className="p-5">
                    <div className="font-semibold text-slate-950">
                      {templateSection === 'race' ? t('templates.createRaceTemplate') : t('templates.createTrainingTemplate')}
                    </div>

                    <label className="mt-4 block text-xs font-semibold uppercase tracking-wide text-slate-500">
                      {t('templates.name')}
                    </label>
                    <input
                      value={templateName}
                      onChange={event => setTemplateName(event.target.value)}
                      placeholder={t('templates.namePlaceholder')}
                      className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2.5 text-sm"
                    />

                    {templateSection === 'race' ? (
                      <div className="mt-4 grid gap-3">
                        <label>
                          <span className="text-xs font-semibold text-slate-500">{t('templates.terrainMatch')}</span>
                          <select value={raceTerrain} onChange={event => setRaceTerrain(event.target.value)} className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2">
                            <option value="all">{t('values.all')}</option>
                            <option value="flat">{t('values.flat')}</option>
                            <option value="hilly">{t('values.hilly')}</option>
                            <option value="mountain">{t('values.mountain')}</option>
                            <option value="cobbles">{t('values.cobbles')}</option>
                          </select>
                        </label>
                        <label>
                          <span className="text-xs font-semibold text-slate-500">{t('templates.objective')}</span>
                          <select value={raceObjective} onChange={event => setRaceObjective(event.target.value)} className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2">
                            <option value="balanced">{t('values.balanced')}</option>
                            <option value="stage_win">{t('values.stage_win')}</option>
                            <option value="protect_gc">{t('values.protect_gc')}</option>
                            <option value="breakaway">{t('values.breakaway')}</option>
                          </select>
                        </label>
                        <label>
                          <span className="text-xs font-semibold text-slate-500">{t('strategy.teamStrategy')}</span>
                          <select value={raceStrategy} onChange={event => setRaceStrategy(event.target.value)} className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2">
                            <option value="balanced">{t('values.balanced')}</option>
                            <option value="sprint_control">{t('values.sprint_control')}</option>
                            <option value="climber_support">{t('values.climber_support')}</option>
                            <option value="breakaway_focus">{t('values.breakaway_focus')}</option>
                          </select>
                        </label>
                        <label>
                          <span className="text-xs font-semibold text-slate-500">{t('templates.risk')}</span>
                          <select value={raceRisk} onChange={event => setRaceRisk(event.target.value)} className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2">
                            <option value="conservative">{t('values.conservative')}</option>
                            <option value="normal">{t('values.normal')}</option>
                            <option value="aggressive">{t('values.aggressive')}</option>
                          </select>
                        </label>
                      </div>
                    ) : (
                      <div className="mt-4 grid gap-3">
                        <label>
                          <span className="text-xs font-semibold text-slate-500">{t('templates.focus')}</span>
                          <select value={trainingFocus} onChange={event => setTrainingFocus(event.target.value)} className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2">
                            <option value="general">{t('values.general')}</option>
                            <option value="sprint">{t('values.sprint')}</option>
                            <option value="climbing">{t('values.climbing')}</option>
                            <option value="endurance">{t('values.endurance')}</option>
                            <option value="recovery">{t('values.recovery')}</option>
                            <option value="day_off">{t('values.day_off')}</option>
                          </select>
                        </label>
                        <label>
                          <span className="text-xs font-semibold text-slate-500">{t('templates.intensity')}</span>
                          <select value={trainingIntensity} onChange={event => setTrainingIntensity(event.target.value)} className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2">
                            <option value="recovery">{t('values.recovery')}</option>
                            <option value="light">{t('values.light')}</option>
                            <option value="normal">{t('values.normal')}</option>
                            <option value="hard">{t('values.hard')}</option>
                          </select>
                        </label>
                      </div>
                    )}

                    <button
                      type="button"
                      disabled={!templateName.trim()}
                      onClick={() => {
                        const type = templateSection === 'race' ? 'race_strategy' : 'training'
                        const payload =
                          type === 'race_strategy'
                            ? {
                                terrain_type: raceTerrain,
                                stage_objective: raceObjective,
                                team_strategy: raceStrategy,
                                risk_level: raceRisk,
                              }
                            : {
                                focus_code: trainingFocus,
                                intensity: trainingIntensity,
                              }

                        void saveTemplate(type, templateName, payload)
                        setTemplateName('')
                      }}
                      className="mt-5 inline-flex items-center gap-2 rounded-xl bg-slate-950 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-40"
                    >
                      <Save size={15} />
                      {t('templates.save')}
                    </button>
                  </Card>

                  <Card className="p-5">
                    <div className="font-semibold text-slate-950">
                      {templateSection === 'race' ? t('templates.savedRaceTemplates') : t('templates.savedTrainingTemplates')}
                    </div>
                    <div className="mt-4 space-y-2">
                      {templates.filter(template =>
                        template.template_type === (templateSection === 'race' ? 'race_strategy' : 'training')
                      ).length === 0 ? (
                        <div className="text-sm text-slate-500">{t('templates.noneSaved')}</div>
                      ) : (
                        templates
                          .filter(template =>
                            template.template_type === (templateSection === 'race' ? 'race_strategy' : 'training')
                          )
                          .map(template => (
                            <div key={template.id} className="flex items-start justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50 p-3">
                              <div className="min-w-0">
                                <div className="font-semibold text-slate-900">{template.name}</div>
                                <div className="mt-2 flex flex-wrap gap-1.5">
                                  {Object.entries(template.payload_json ?? {}).map(([key, value]) => (
                                    <span key={key} className="rounded-full bg-white px-2 py-1 text-[11px] text-slate-600">
                                      {humanize(key)}: {formatPremiumValue(value)}
                                    </span>
                                  ))}
                                </div>
                              </div>
                              <button
                                type="button"
                                onClick={() => void deleteTemplate(template.id)}
                                className="rounded-lg p-2 text-slate-400 hover:bg-red-50 hover:text-red-600"
                              >
                                <Trash2 size={15} />
                              </button>
                            </div>
                          ))
                      )}
                    </div>
                  </Card>
                </div>
              ) : null}

              {templateSection === 'finance' ? (
                <Card className="p-5">
                  <div className="flex flex-wrap items-start justify-between gap-3">
                    <div>
                      <div className="font-semibold text-slate-950">{t('templates.financeScenarios')}</div>
                      <p className="mt-1 text-sm text-slate-500">{t('templates.financeScenariosHint')}</p>
                    </div>
                    <button
                      type="button"
                      onClick={() => changeTab('finance')}
                      className="text-sm font-medium text-yellow-700 hover:text-yellow-800"
                    >
                      {t('templates.openSimulator')}
                    </button>
                  </div>
                  <div className="mt-4 grid gap-3 lg:grid-cols-2">
                    {templates.filter(template => template.template_type === 'financial_scenario').length === 0 ? (
                      <div className="text-sm text-slate-500">{t('templates.noneSaved')}</div>
                    ) : (
                      templates
                        .filter(template => template.template_type === 'financial_scenario')
                        .map(template => (
                          <div key={template.id} className="flex items-start justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50 p-4">
                            <div>
                              <div className="font-semibold text-slate-900">{template.name}</div>
                              <div className="mt-2 flex flex-wrap gap-1.5">
                                {Object.entries(template.payload_json ?? {}).slice(0, 6).map(([key, value]) => (
                                  <span key={key} className="rounded-full bg-white px-2 py-1 text-[11px] text-slate-600">
                                    {humanize(key)}: {formatPremiumValue(value)}
                                  </span>
                                ))}
                              </div>
                            </div>
                            <button
                              type="button"
                              onClick={() => void deleteTemplate(template.id)}
                              className="rounded-lg p-2 text-slate-400 hover:bg-red-50 hover:text-red-600"
                            >
                              <Trash2 size={15} />
                            </button>
                          </div>
                        ))
                    )}
                  </div>
                </Card>
              ) : null}

              {templateSection === 'automation' ? (
                <div className="grid gap-5 xl:grid-cols-[0.8fr_1.2fr]">
                  <Card className="p-5">
                    <div className="flex items-center gap-2 font-semibold text-slate-950">
                      <Zap size={16} className="text-yellow-600" />
                      {t('templates.createRule')}
                    </div>
                    <p className="mt-1 text-sm leading-6 text-slate-600">{t('templates.ruleExample')}</p>

                    <label className="mt-4 block text-xs font-semibold uppercase tracking-wide text-slate-500">{t('templates.ruleName')}</label>
                    <input
                      value={automationName}
                      onChange={event => setAutomationName(event.target.value)}
                      className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2.5"
                      placeholder={t('templates.rulePlaceholder')}
                    />

                    <label className="mt-4 block text-xs font-semibold uppercase tracking-wide text-slate-500">{t('templates.template')}</label>
                    <select
                      value={automationTemplateId}
                      onChange={event => setAutomationTemplateId(event.target.value)}
                      className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2.5"
                    >
                      <option value="">{t('templates.chooseTemplate')}</option>
                      {templates
                        .filter(template => ['race_strategy', 'training'].includes(template.template_type))
                        .map(template => (
                          <option key={template.id} value={template.id}>
                            {template.name} · {humanize(template.template_type)}
                          </option>
                        ))}
                    </select>

                    <div className="mt-4 grid grid-cols-2 gap-3">
                      <label>
                        <span className="text-xs font-semibold text-slate-500">{t('templates.matchField')}</span>
                        <select
                          value={automationMatchKey}
                          onChange={event => setAutomationMatchKey(event.target.value)}
                          className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2"
                        >
                          <option value="terrain_type">{t('values.terrain_type')}</option>
                          <option value="stage_format">{t('values.stage_format')}</option>
                          <option value="profile_type">{t('values.profile_type')}</option>
                          <option value="availability_status">{t('values.availability_status')}</option>
                        </select>
                      </label>
                      <label>
                        <span className="text-xs font-semibold text-slate-500">{t('templates.equals')}</span>
                        <input
                          value={automationMatchValue}
                          onChange={event => setAutomationMatchValue(event.target.value)}
                          className="mt-1 w-full rounded-xl border border-slate-200 px-3 py-2"
                        />
                      </label>
                    </div>

                    <button
                      type="button"
                      disabled={!automationName.trim() || !automationTemplateId}
                      onClick={() => void saveAutomationRule()}
                      className="mt-5 inline-flex items-center gap-2 rounded-xl bg-slate-950 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-40"
                    >
                      <Zap size={15} />
                      {t('templates.saveRule')}
                    </button>
                  </Card>

                  <Card className="p-5">
                    <div className="font-semibold text-slate-950">{t('templates.rules')}</div>
                    <div className="mt-4 space-y-2">
                      {automationRules.length === 0 ? (
                        <div className="text-sm text-slate-500">{t('templates.noRules')}</div>
                      ) : (
                        automationRules.map(rule => (
                          <div key={rule.id} className="flex items-start justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50 p-3">
                            <div>
                              <div className="flex flex-wrap items-center gap-2">
                                <div className="font-semibold text-slate-900">{rule.name}</div>
                                <span className="rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-emerald-700">
                                  {rule.is_enabled ? t('templates.enabled') : t('templates.disabled')}
                                </span>
                              </div>
                              <div className="mt-1 text-xs text-slate-500">{rule.template_name} · {humanize(rule.rule_type)}</div>
                              <div className="mt-2 text-xs text-slate-600">
                                {Object.entries(rule.match_json ?? {})
                                  .map(([key, value]) => `${humanize(key)} = ${formatPremiumValue(value)}`)
                                  .join(' · ')}
                              </div>
                              {rule.last_matched_at ? (
                                <div className="mt-1 text-[11px] text-slate-400">
                                  {t('templates.lastMatched', { date: formatRealDate(rule.last_matched_at) })}
                                </div>
                              ) : null}
                            </div>
                            <button
                              type="button"
                              onClick={() => void deleteAutomationRule(rule.id)}
                              className="rounded-lg p-2 text-slate-400 hover:bg-red-50 hover:text-red-600"
                            >
                              <Trash2 size={15} />
                            </button>
                          </div>
                        ))
                      )}
                    </div>
                  </Card>
                </div>
              ) : null}
            </div>
          ) : null}
        </>
      )}
    </div>
  )
}
