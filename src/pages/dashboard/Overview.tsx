/**
 * Overview.tsx
 * Redesigned dashboard overview page for ProPeloton-style club management.
 * v28: compacts the Staff Briefing Centre placeholder while preserving existing dashboard data and Premium-gated widgets.
 *
 * Notes:
 * - Built for HashRouter links (`#/dashboard/...`).
 * - Dashboard data is loaded from Supabase RPC: `get_dashboard_overview`.
 * - Uses silent background refresh to avoid page flicker.
 * - Integrates with sponsor dashboard RPC to pull the signed main sponsor logo
 *   into the overview "Main Sponsor" panel when available.
 */

import React from "react";
import { useTranslation } from "react-i18next";
import TutorialOverlay from "../../components/tutorial/TutorialOverlay";
import TutorialTargetFrame from "../../components/tutorial/TutorialTargetFrame";
import {
  PremiumFeatureLoading,
  PremiumFeatureLock,
} from "../../components/premium/PremiumFeatureLock";
import { supabase } from "../../lib/supabase";
import { localizeNotificationFeedCopy } from "../../features/notifications/notificationLocalization";
import {
  menuTutorialSteps,
  menuWelcomeTutorial,
  overviewTutorialSteps,
  overviewWelcomeTutorial,
} from "../../lib/tutorials";
import {
  getTutorialProgress,
  saveTutorialProgress,
} from "../../lib/tutorialProgress";

type AlertLevel = "danger" | "warning" | "info" | "success";
type AttentionTone = AlertLevel | "violet";
type FeedLevel =
  | "finance"
  | "training"
  | "infrastructure"
  | "medical"
  | "inbox"
  | "sponsor"
  | "system";

type AlertItem = {
  id: string;
  label: string;
  level: AlertLevel;
  href?: string;
  status?: string;
  deadlineAt?: string;
  deadlineLabel?: string;
  icon?: string;
  tone?: AttentionTone;
  typeCode?: string;
  eventDate?: string;
  raceId?: string;
  stageId?: string;
  racePreparationId?: string;
  actionable?: boolean;
};

type KpiItem = {
  label: string;
  value: string;
  hint: string;
  trend?: string;
};

type OperationMetric = {
  label: string;
  value: string;
};

type OperationItem = {
  id: string;
  title: string;
  status: string;
  summary: string;
  href?: string;
  metrics: OperationMetric[];
  subtitle?: string;
  statusLabel?: string;
};

type SquadPulse = {
  fitness: number;
  morale: number;
  readiness: number;
  form: string;
  availableRiders: number;
  injured: number;
  sick: number;
  notFullyFit: number;
  expiringContracts: number;
};

type ScheduleItem = {
  id: string;
  dateLabel: string;
  title: string;
  subtitle: string;
  countryCode?: string | null;
  href?: string;
};

type FeedItem = {
  id: string;
  level: FeedLevel;
  title: string;
  subtitle: string;
  timeLabel: string;
  href?: string;
};

type DayRaceItem = {
  id: string;
  title: string;
  subtitle: string;
  timeLabel?: string;
  countryCode?: string | null;
  href?: string;
};

type NewsItem = {
  id: string;
  title: string;
  subtitle: string;
  timeLabel: string;
  href?: string;
  detail?: string;
  expandedText?: string;
  sourceType?: string;
  relatedType?: string;
  relatedHref?: string;
};

/**
 * ExternalCyclingNewsItem
 * Cached real-world cycling headline supplied by the backend.
 */
type ExternalCyclingNewsItem = {
  id: string;
  title: string;
  sourceName: string;
  articleUrl: string;
  publishedAt: string;
};

/**
 * ClubHonourItem
 * One historically significant result returned by the club honours RPC.
 */
type ClubHonourItem = {
  id: string;
  seasonLabel: string;
  dateLabel: string;
  raceName: string;
  raceCountryCode?: string | null;
  raceCategory?: string | null;
  achievementLabel: string;
  riderName?: string | null;
  href?: string;
};

type TransactionSummaryItem = {
  id: string;
  type: string;
  label: string;
  amount: number;
};

type FinancePeriodSummary = {
  weeklyOperatingIncome: number;
  weeklyOperatingExpense: number;
  monthlyOperatingIncome: number;
  monthlyOperatingExpense: number;
  seasonOperatingIncome: number;
  seasonOperatingExpense: number;
};

type FinanceHealth = FinancePeriodSummary & {
  balance: number;
  weeklyNet: number;
  sponsorIncome: number;
  recurringPolicyCost: number;
  nextTripForecast: number;
  latestTransactionLabel: string;
  latestTransactionAmount: number;
  topOperatingIncomes: TransactionSummaryItem[];
  topOperatingExpenses: TransactionSummaryItem[];
  debtMovements: TransactionSummaryItem[];
};

type EmergencyDebtHealth = {
  rescuesUsed: number;
  rescueLimit: number;
  outstandingPrincipal: number;
  nextRepaymentAmount: number;
  nextRepaymentDateLabel: string;
  liquidationRisk: string;
  totalEmergencyLoanDisbursed: number;
  totalPrincipalRepaid: number;
  totalInterestPaid: number;
};

type QuickActionItem = {
  id: string;
  label: string;
  href: string;
  accent: string;
};

type MainSponsor = {
  name: string;
  logoUrl?: string;
  subtitle?: string;
  href?: string;
  isActive?: boolean;
};

type OverviewSeasonSnapshot = {
  races: number;
  stages: number;
  internationalPoints: number;
  wins: number;
  podiums: number;
  top10s: number;
  jerseys: number;
  bestGc: number | null;
};

const EMPTY_SEASON_SNAPSHOT: OverviewSeasonSnapshot = {
  races: 0,
  stages: 0,
  internationalPoints: 0,
  wins: 0,
  podiums: 0,
  top10s: 0,
  jerseys: 0,
  bestGc: null,
};

type DashboardOverviewData = {
  club: {
    id?: string;
    name: string;
    handle: string;
    countryCode: string;
    tier: string;
    division: string;
    seasonLabel: string;
    dateLabel: string;
    weatherLabel: string;
    rankLabel: string;
    inboxUnread: number;
    notificationsUnread: number;
  };
  alerts: AlertItem[];
  kpis: KpiItem[];
  operations: OperationItem[];
  squadPulse: SquadPulse;
  schedule: ScheduleItem[];
  dayRaces: DayRaceItem[];
  news: NewsItem[];
  feed: FeedItem[];
  finance: FinanceHealth;
  emergencyDebt: EmergencyDebtHealth;
  quickActions: QuickActionItem[];
  mainSponsor: MainSponsor;
};

type PremiumStatusRow = {
  access_tier: string;
  is_premium: boolean;
  plan_code: string | null;
  plan_name: string | null;
  stripe_status: string;
  access_until: string | null;
  cancel_at_period_end: boolean;
  current_period_end: string | null;
  coins_per_paid_invoice: number;
};

type CoinStatusRow = {
  balance: number;
  can_play: boolean;
};

type StaffBriefingRole = {
  key: string;
  roleType: "head_coach" | "sport_director" | "team_doctor" | "mechanic" | "scout_analyst";
  label: string;
  skills: Array<{ key: StaffBriefingSkillKey; label: string }>;
};

type StaffBriefingSkillKey =
  | "expertise"
  | "experience"
  | "potential"
  | "leadership"
  | "efficiency"
  | "loyalty";

type StaffBriefingMember = {
  id: string;
  role_type: string;
  staff_name: string;
  country_code: string | null;
  expertise: number;
  experience: number;
  potential: number;
  leadership: number;
  efficiency: number;
  loyalty: number;
  is_active: boolean;
};


type StaffAdvisoryOverviewRow = {
  role_type: StaffBriefingRole["roleType"];
  eligible_staff_count: number;
  advisor_staff_id: string | null;
  advisor_staff_name: string | null;
  advisor_country_code: string | null;
  advisor_expertise: number | null;
  advisor_experience: number | null;
  advisor_potential: number | null;
  advisor_leadership: number | null;
  advisor_efficiency: number | null;
  advisor_loyalty: number | null;
  advisory_status: "no_staff" | "unassigned" | "active" | "paused" | "resumed" | "expired";
  advisory_expires_at: string | null;
  remaining_game_seconds: number;
  advisor_notification_count?: number | null;
};

type StaffAdvisoryQuoteRow = {
  staff_id: string;
  staff_name: string;
  role_type: string;
  coin_price: number;
  duration_game_months: number;
  current_expires_at: string | null;
  proposed_expires_at: string;
  is_renewal: boolean;
  automatic_renewal: boolean;
};

type StaffAdvisoryRoleRenewalQuoteRow = {
  role_type: StaffBriefingRole["roleType"];
  coin_price: number;
  duration_game_months: number;
  entitlement_state: "active" | "paused";
  remaining_paid_game_seconds: number;
  proposed_remaining_paid_game_seconds: number;
  current_expires_at: string | null;
  proposed_expires_at: string;
  automatic_renewal: boolean;
};

type OverviewNextRaceRow = {
  riderId: string;
  riderName: string;
  role: string | null;
  raceSharpness: number | null;
  raceSharpnessLabel: string | null;
};

type OverviewLastRaceRow = {
  riderId: string;
  riderName: string;
  role: string | null;
  position: number | null;
  resultLabel: string;
  points: number;
};

type OverviewRaceBase = {
  squadLabel: string;
  raceId: string | null;
  raceName: string | null;
  raceCategory: string | null;
  raceCountryCode: string | null;
  stageDate: string | null;
  stageLabel: string | null;
  routeLabel: string | null;
  stageCount: number;
};

type OverviewNextTeamRace = OverviewRaceBase & {
  rows: OverviewNextRaceRow[];
};

type OverviewLastTeamRace = OverviewRaceBase & {
  rows: OverviewLastRaceRow[];
};

type OverviewTeamRaceHub = {
  lastTeamRace: OverviewLastTeamRace | null;
  nextTeamRace: OverviewNextTeamRace | null;
};

type OverviewRaceWorldData = {
  upcomingSchedule: ScheduleItem[];
  todayRaces: DayRaceItem[];
  worldNews: NewsItem[];
};

type OverviewRecentRaceResult = {
  stageId: string;
  raceId: string;
  raceName: string;
  countryCode: string | null;
  stageNumber: number;
  stageCount: number;
  stageDate: string;
  stageName: string | null;
  startCity: string | null;
  finishCity: string | null;

  winnerRiderId: string | null;
  winnerName: string;
  winnerTeamId: string | null;
  winnerTeamName: string | null;

  gcRiderId: string | null;
  gcName: string | null;
  gcTeamId: string | null;
  gcTeamName: string | null;

  mountainRiderId: string | null;
  mountainName: string | null;
  mountainTeamId: string | null;
  mountainTeamName: string | null;
  mountainPoints: number | null;

  pointsRiderId: string | null;
  pointsName: string | null;
  pointsTeamId: string | null;
  pointsTeamName: string | null;
  pointsTotal: number | null;

  href: string;
};

type OverviewCopilotDomain =
  | "general"
  | "race"
  | "medical"
  | "training"
  | "equipment"
  | "scouting"
  | "morale";

type OverviewCopilotTone = "danger" | "warning" | "info" | "success";

type OverviewCopilotItem = {
  id: string;
  domain: OverviewCopilotDomain;
  tone: OverviewCopilotTone;
  priority: number;
  title: string;
  message: string;
  href?: string;
  actionLabel?: string;
};

type OverviewCopilotHealthRow = {
  rider_id: string;
  display_name: string;
  availability_status: string | null;
  unavailable_until: string | null;
  unavailable_reason: string | null;
  fatigue: number | null;
};

const EMPTY_RACE_WORLD_DATA: OverviewRaceWorldData = {
  upcomingSchedule: [],
  todayRaces: [],
  worldNews: [],
};

/**
 * SponsorKindForOverview
 * Narrowed sponsor kind union used for sponsor dashboard integration in overview.
 */
type SponsorKindForOverview = "main" | "secondary" | "technical";

/**
 * SignedSponsorForOverview
 * Minimal shape of a signed sponsor as returned by sponsor_get_dashboard,
 * restricted to fields needed by the overview page.
 */
interface SignedSponsorForOverview {
  sponsor_kind?: SponsorKindForOverview | string;
  logo_url?: string | null;
  metadata?: Record<string, unknown> | null;
  name?: string | null;
  status?: string | null;
}

/**
 * SponsorDashboardForOverview
 * Minimal shape of the sponsor dashboard payload needed by the overview page.
 */
interface SponsorDashboardForOverview {
  club_id?: string | null;
  signed_sponsors?: SignedSponsorForOverview[];
}

const currencyFormatter = new Intl.NumberFormat("en-US", {
  style: "currency",
  currency: "USD",
  maximumFractionDigits: 0,
});

const DEBT_TRANSACTION_TYPES = new Set([
  "emergency_loan_disbursement",
  "emergency_loan_principal_repayment",
]);

const REAL_EXPENSE_TRANSACTION_TYPES = new Set(["emergency_loan_interest"]);

const transactionTypeLabels: Record<string, string> = {
  emergency_loan_disbursement: "Emergency Loan",
  emergency_loan_principal_repayment: "Loan Principal",
  emergency_loan_interest: "Loan Interest",
  rider_salary_payday: "Rider Salary",
  staff_salary_payday: "Staff Salary",
  sponsor_contract_payment: "Sponsor",
  tax_withholding: "Tax",
  new_club_bonus: "Bonus",
};

/**
 * isDebtTransaction
 * Returns true for transaction types that are debt balance movements and should
 * not be mixed into operating income or operating costs.
 */
function isDebtTransaction(type: string): boolean {
  return DEBT_TRANSACTION_TYPES.has(type);
}

/**
 * shouldCountAsOperatingIncome
 * Counts real operating income while excluding loan disbursements.
 */
function shouldCountAsOperatingIncome(type: string, amount: number): boolean {
  if (isDebtTransaction(type)) return false;
  return amount > 0;
}

/**
 * shouldCountAsOperatingExpense
 * Counts real operating expenses while excluding loan principal repayment.
 * Emergency loan interest is a true expense and must remain in costs.
 */
function shouldCountAsOperatingExpense(type: string, amount: number): boolean {
  if (REAL_EXPENSE_TRANSACTION_TYPES.has(type)) return true;
  if (isDebtTransaction(type)) return false;
  return amount < 0;
}

/**
 * getTransactionTypeLabel
 * Returns a friendly label for known finance transaction types.
 */
function getTransactionTypeLabel(type: string, fallback?: string) {
  return transactionTypeLabels[type] || fallback || type.replace(/_/g, " ");
}

/**
 * formatCurrency
 * Formats a number as a USD currency string without decimals.
 */
function formatCurrency(value: number) {
  return currencyFormatter.format(value);
}

/**
 * formatSignedCurrency
 * Formats a number as a signed USD string, prefixing + for positive values.
 */
function formatSignedCurrency(value: number) {
  if (value > 0) return `+${formatCurrency(value)}`;
  if (value < 0) return `-${formatCurrency(Math.abs(value))}`;
  return formatCurrency(0);
}

/**
 * cn
 * Simple conditional class name joiner.
 */
function cn(...values: Array<string | false | null | undefined>) {
  return values.filter(Boolean).join(" ");
}

/**
 * asArray
 * Safe helper to coerce an unknown value into an array of T.
 */
function asArray<T>(value: unknown): T[] {
  return Array.isArray(value) ? (value as T[]) : [];
}

/**
 * asObject
 * Safe helper to coerce an unknown value into an object of type T with fallback.
 */
function asObject<T>(value: unknown, fallback: T): T {
  return value && typeof value === "object" ? (value as T) : fallback;
}

/**
 * asString
 * Safe helper to coerce an unknown value into a string with fallback.
 */
function asString(value: unknown, fallback = ""): string {
  return typeof value === "string" ? value : fallback;
}

/**
 * asBoolean
 * Safe helper to coerce an unknown value into a boolean with fallback.
 */
function asBoolean(value: unknown, fallback = false): boolean {
  return typeof value === "boolean" ? value : fallback;
}

/**
 * asNumber
 * Safe helper to coerce numbers or numeric strings into a number.
 */
function asNumber(value: unknown, fallback = 0): number {
  if (typeof value === "number" && Number.isFinite(value)) return value;

  if (typeof value === "string") {
    const normalized = value.trim().replace(/[$€£,\s]/g, "");
    const parsed = Number(normalized);
    return Number.isFinite(parsed) ? parsed : fallback;
  }

  return fallback;
}

/**
 * pickFinanceTotal
 * Uses an explicit non-zero total when supplied, otherwise falls back to a
 * transaction-derived total. This prevents the overview card from showing $0
 * when an optional overview RPC returns empty zero placeholders while the main
 * dashboard/finance payload still contains real transaction activity.
 */
function pickFinanceTotal(
  supplied: unknown,
  transactionTotal: number,
  finalFallback = 0,
): number {
  const parsed = asNumber(supplied, Number.NaN);

  if (Number.isFinite(parsed) && parsed !== 0) return parsed;
  if (Number.isFinite(transactionTotal) && transactionTotal !== 0) {
    return transactionTotal;
  }
  if (Number.isFinite(parsed)) return parsed;

  return finalFallback;
}

/**
 * stableStringify
 * Deterministic JSON stringify used for shallow change detection.
 */
function stableStringify(value: unknown) {
  return JSON.stringify(value);
}

/**
 * getMetadataValueFromObject
 * Returns a trimmed string value from a loose metadata object if present; otherwise null.
 */
function getMetadataValueFromObject(
  metadata: Record<string, unknown> | null | undefined,
  key: string,
): string | null {
  if (!metadata) return null;
  const value = metadata[key];
  return typeof value === "string" && value.trim().length > 0 ? value : null;
}

/**
 * resolveMainSponsorLogoUrlFromDashboard
 * Extracts the best-guess logo URL for a signed main sponsor coming from the
 * sponsor dashboard payload, preferring direct logo_url and falling back to
 * metadata.logo_url when set.
 */
function resolveMainSponsorLogoUrlFromDashboard(
  signedSponsor: SignedSponsorForOverview | null | undefined,
): string | null {
  if (!signedSponsor) return null;

  const direct =
    typeof signedSponsor.logo_url === "string" ? signedSponsor.logo_url : null;
  const metaLogo = getMetadataValueFromObject(
    signedSponsor.metadata ?? null,
    "logo_url",
  );
  const finalUrl = direct || metaLogo;

  if (!finalUrl || finalUrl.trim().length === 0) return null;
  return finalUrl;
}

/**
 * formatGameDateShort
 * Converts an in-game ISO date like 2000-07-03 into 03/07, Season 1.
 */
function formatGameDateShort(value: string): string {
  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(value);
  if (!match) return "";

  const year = Number(match[1]);
  const month = match[2];
  const day = match[3];
  const season = year - 1999;

  if (!Number.isFinite(year) || season < 1) return "";
  return `${day}/${month}, Season ${season}`;
}

/**
 * normalizeTransactionType
 * Ensures transaction type checks are consistent.
 */
function normalizeTransactionType(value: unknown): string {
  return asString(value).trim().toLowerCase();
}

/**
 * normalizeFinanceTransactionRows
 * Normalizes loose transaction rows into a consistent typed shape.
 */
function normalizeFinanceTransactionRows(
  value: unknown,
): TransactionSummaryItem[] {
  return asArray<Record<string, unknown>>(value)
    .map((row, index) => {
      const type = normalizeTransactionType(
        row.type ?? row.transaction_type ?? row.kind,
      );
      const rawLabel = asString(row.label ?? row.title ?? row.name);
      const amount = asNumber(
        row.amount ??
          row.amount_cash ??
          row.cash_amount ??
          row.netAmount ??
          row.net_amount ??
          row.total ??
          row.total_amount ??
          row.value ??
          row.delta ??
          row.cash_delta ??
          row.signed_amount,
        0,
      );

      if (!type && !rawLabel) return null;

      return {
        id: asString(
          row.id ?? row.transaction_id,
          `${type || "transaction"}:${index}`,
        ),
        type,
        label: getTransactionTypeLabel(type, rawLabel),
        amount,
      };
    })
    .filter((row): row is TransactionSummaryItem => Boolean(row));
}

/**
 * buildOperatingTransactionSummary
 * Builds frontend operating finance summaries from raw transaction rows.
 *
 * Important:
 * - Emergency loan disbursement is excluded from income.
 * - Emergency loan principal repayment is excluded from costs.
 * - Emergency loan interest remains a real operating expense.
 * - Displayed amounts keep their real signed value.
 */
function buildOperatingTransactionSummary(rows: TransactionSummaryItem[]) {
  const topOperatingIncomes = rows
    .filter((row) => shouldCountAsOperatingIncome(row.type, row.amount))
    .sort((a, b) => Math.abs(b.amount) - Math.abs(a.amount))
    .slice(0, 5);

  const topOperatingExpenses = rows
    .filter((row) => shouldCountAsOperatingExpense(row.type, row.amount))
    .sort((a, b) => Math.abs(b.amount) - Math.abs(a.amount))
    .slice(0, 5);

  const debtMovements = rows
    .filter((row) => isDebtTransaction(row.type))
    .sort((a, b) => Math.abs(b.amount) - Math.abs(a.amount))
    .slice(0, 5);

  return {
    monthlyOperatingIncome: topOperatingIncomes.reduce(
      (sum, row) => sum + row.amount,
      0,
    ),
    monthlyOperatingExpense: topOperatingExpenses.reduce(
      (sum, row) => sum + row.amount,
      0,
    ),
    topOperatingIncomes,
    topOperatingExpenses,
    debtMovements,
  };
}

/**
 * normalizeFinanceHealth
 * Normalizes finance payload and applies loan-aware operating transaction rules.
 */
function normalizeFinanceHealth(
  value: unknown,
  fallbackTransactions?: unknown,
): FinanceHealth {
  const safe = asObject<Record<string, unknown>>(value, {});

  const rawTransactions =
    safe.monthlyTransactions ??
    safe.monthly_transactions ??
    safe.statementRows ??
    safe.statement_rows ??
    safe.transactions ??
    fallbackTransactions ??
    [];

  const transactionRows = normalizeFinanceTransactionRows(rawTransactions);
  const summary = buildOperatingTransactionSummary(transactionRows);

  const suppliedTopIncomes = normalizeFinanceTransactionRows(
    safe.topOperatingIncomes ??
      safe.top_operating_incomes ??
      safe.topIncomes ??
      safe.top_incomes,
  ).filter((row) => shouldCountAsOperatingIncome(row.type, row.amount));

  const suppliedTopExpenses = normalizeFinanceTransactionRows(
    safe.topOperatingExpenses ??
      safe.top_operating_expenses ??
      safe.topCosts ??
      safe.top_costs ??
      safe.topExpenses ??
      safe.top_expenses,
  ).filter((row) => shouldCountAsOperatingExpense(row.type, row.amount));

  const suppliedDebtMovements = normalizeFinanceTransactionRows(
    safe.debtMovements ??
      safe.debt_movements ??
      safe.debtItems ??
      safe.debt_items,
  ).filter((row) => isDebtTransaction(row.type));

  const suppliedMonthlyIncome =
    safe.monthlyOperatingIncome ?? safe.monthly_operating_income;
  const suppliedMonthlyExpense =
    safe.monthlyOperatingExpense ?? safe.monthly_operating_expense;

  const monthlyOperatingIncome = pickFinanceTotal(
    suppliedMonthlyIncome,
    summary.monthlyOperatingIncome,
    asNumber(safe.sponsorIncome ?? safe.sponsor_income, 0),
  );

  const monthlyOperatingExpense = pickFinanceTotal(
    suppliedMonthlyExpense,
    summary.monthlyOperatingExpense,
    0,
  );

  return {
    balance: asNumber(safe.balance, 0),
    weeklyNet: asNumber(safe.weeklyNet ?? safe.weekly_net, 0),
    sponsorIncome: asNumber(safe.sponsorIncome ?? safe.sponsor_income, 0),
    recurringPolicyCost: asNumber(
      safe.recurringPolicyCost ?? safe.recurring_policy_cost,
      0,
    ),
    nextTripForecast: asNumber(
      safe.nextTripForecast ?? safe.next_trip_forecast,
      0,
    ),
    latestTransactionLabel: asString(
      safe.latestTransactionLabel ?? safe.latest_transaction_label,
      "No transactions",
    ),
    latestTransactionAmount: asNumber(
      safe.latestTransactionAmount ?? safe.latest_transaction_amount,
      0,
    ),
    weeklyOperatingIncome: pickFinanceTotal(
      safe.weeklyOperatingIncome ?? safe.weekly_operating_income,
      0,
      Math.round(monthlyOperatingIncome / 4),
    ),
    weeklyOperatingExpense: pickFinanceTotal(
      safe.weeklyOperatingExpense ?? safe.weekly_operating_expense,
      0,
      Math.round(monthlyOperatingExpense / 4),
    ),
    monthlyOperatingIncome,
    monthlyOperatingExpense,
    seasonOperatingIncome: pickFinanceTotal(
      safe.seasonOperatingIncome ?? safe.season_operating_income,
      0,
      monthlyOperatingIncome,
    ),
    seasonOperatingExpense: pickFinanceTotal(
      safe.seasonOperatingExpense ?? safe.season_operating_expense,
      0,
      monthlyOperatingExpense,
    ),
    topOperatingIncomes:
      suppliedTopIncomes.length > 0
        ? suppliedTopIncomes
        : summary.topOperatingIncomes,
    topOperatingExpenses:
      suppliedTopExpenses.length > 0
        ? suppliedTopExpenses
        : summary.topOperatingExpenses,
    debtMovements:
      suppliedDebtMovements.length > 0
        ? suppliedDebtMovements
        : summary.debtMovements,
  };
}

type OverviewFinanceStatementRow = Record<string, unknown>;

function extractFinanceStatementRows(
  value: unknown,
): OverviewFinanceStatementRow[] {
  if (Array.isArray(value)) return value as OverviewFinanceStatementRow[];

  const safe = asObject<Record<string, unknown>>(value, {});

  return asArray<OverviewFinanceStatementRow>(
    safe.rows ??
      safe.data ??
      safe.transactions ??
      safe.statementRows ??
      safe.statement_rows ??
      safe.items,
  );
}

function getFinanceStatementDate(
  row: OverviewFinanceStatementRow,
): Date | null {
  const raw = asString(
    row.occurred_at ?? row.transaction_date ?? row.date ?? row.created_at,
    "",
  );

  if (!raw) return null;

  const value = /^\d{4}-\d{2}-\d{2}$/.test(raw) ? `${raw}T00:00:00Z` : raw;

  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function parseFinanceGameDateValue(value: unknown): Date | null {
  if (!value) return null;

  if (typeof value === "string") {
    const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(value);
    if (!match) return null;

    const year = Number(match[1]);
    const month = Number(match[2]);
    const day = Number(match[3]);

    if (!year || !month || !day) return null;
    return new Date(Date.UTC(year, month - 1, day, 0, 0, 0, 0));
  }

  if (value && typeof value === "object" && !Array.isArray(value)) {
    const record = value as Record<string, unknown>;

    const nestedDate = parseFinanceGameDateValue(
      record.game_date ?? record.in_game_date ?? record.date,
    );
    if (nestedDate) return nestedDate;

    const season = asNumber(record.season, 0);
    const month = asNumber(record.month, 0);
    const day = asNumber(record.day, 0);

    if (season > 0 && month > 0 && day > 0) {
      return new Date(Date.UTC(1999 + season, month - 1, day, 0, 0, 0, 0));
    }
  }

  return null;
}

function getFinanceStatementGameDate(
  row: OverviewFinanceStatementRow,
): Date | null {
  const metadata = asObject<Record<string, unknown>>(row.metadata, {});

  return (
    parseFinanceGameDateValue(row.game_date) ??
    parseFinanceGameDateValue(metadata.game_date) ??
    parseFinanceGameDateValue(metadata.in_game_date) ??
    parseFinanceGameDateValue(metadata.submitted_on_game_date) ??
    parseFinanceGameDateValue(metadata.due_game_date) ??
    parseFinanceGameDateValue(metadata.started_game_date) ??
    parseFinanceGameDateValue(metadata.complete_game_date) ??
    null
  );
}

function getFinanceStatementType(row: OverviewFinanceStatementRow): string {
  return normalizeTransactionType(row.type ?? row.transaction_type ?? row.kind);
}

function getFinanceStatementSignedAmount(
  row: OverviewFinanceStatementRow,
): number {
  const hasNetAmount = row.net_amount !== null && row.net_amount !== undefined;

  const amount = asNumber(
    hasNetAmount
      ? row.net_amount
      : (row.amount ??
          row.amount_cash ??
          row.cash_amount ??
          row.total_amount ??
          row.signed_amount ??
          row.value),
    0,
  );

  const direction = asString(row.direction, "").toLowerCase();

  if (!hasNetAmount && direction === "expense" && amount > 0) {
    return -amount;
  }

  if (!hasNetAmount && direction === "income" && amount < 0) {
    return Math.abs(amount);
  }

  return amount;
}

function isDateInInclusiveRange(date: Date, start: Date, end: Date): boolean {
  const time = date.getTime();
  return time >= start.getTime() && time <= end.getTime();
}

function buildFinancePeriodSummaryFromStatementRows(
  rows: OverviewFinanceStatementRow[],
  seasonYear: number,
): Partial<FinancePeriodSummary> | null {
  const datedRows = rows
    .map((row) => ({
      row,
      date: getFinanceStatementDate(row),
      gameDate: getFinanceStatementGameDate(row),
    }))
    .filter(
      (
        item,
      ): item is {
        row: OverviewFinanceStatementRow;
        date: Date;
        gameDate: Date | null;
      } => Boolean(item.date),
    );

  if (datedRows.length === 0) return null;

  const latestDateMs = Math.max(
    ...datedRows.map((item) => item.date.getTime()),
  );
  if (!Number.isFinite(latestDateMs)) return null;

  const end = new Date(latestDateMs);
  end.setUTCHours(23, 59, 59, 999);

  const weekStart = new Date(end.getTime());
  weekStart.setUTCDate(weekStart.getUTCDate() - 6);
  weekStart.setUTCHours(0, 0, 0, 0);

  const monthStart = new Date(end.getTime());
  monthStart.setUTCDate(monthStart.getUTCDate() - 29);
  monthStart.setUTCHours(0, 0, 0, 0);

  const seasonStart = new Date(Date.UTC(seasonYear, 0, 1, 0, 0, 0, 0));
  const seasonEnd = new Date(Date.UTC(seasonYear, 11, 31, 23, 59, 59, 999));

  const totalsFor = (
    start: Date | null,
    rangeEnd: Date | null,
    dateSelector: (item: {
      row: OverviewFinanceStatementRow;
      date: Date;
      gameDate: Date | null;
    }) => Date | null,
  ) => {
    let income = 0;
    let expenses = 0;

    for (const item of datedRows) {
      const selectedDate = dateSelector(item);
      if (!selectedDate) continue;

      if (
        start &&
        rangeEnd &&
        !isDateInInclusiveRange(selectedDate, start, rangeEnd)
      ) {
        continue;
      }

      const type = getFinanceStatementType(item.row);
      const amount = getFinanceStatementSignedAmount(item.row);

      if (shouldCountAsOperatingIncome(type, amount)) {
        income += amount;
      }

      if (shouldCountAsOperatingExpense(type, amount)) {
        expenses += Math.abs(amount);
      }
    }

    return { income, expenses };
  };

  const week = totalsFor(weekStart, end, (item) => item.date);
  const month = totalsFor(monthStart, end, (item) => item.date);

  let season = totalsFor(
    seasonStart,
    seasonEnd,
    (item) => item.gameDate ?? null,
  );

  if (season.income === 0 && season.expenses === 0) {
    season = totalsFor(null, null, (item) => item.date);
  }

  const values = [
    week.income,
    week.expenses,
    month.income,
    month.expenses,
    season.income,
    season.expenses,
  ];

  if (!values.some((value) => Math.abs(value) > 0)) return null;

  return {
    weeklyOperatingIncome: week.income,
    weeklyOperatingExpense: week.expenses,
    monthlyOperatingIncome: month.income,
    monthlyOperatingExpense: month.expenses,
    seasonOperatingIncome: season.income,
    seasonOperatingExpense: season.expenses,
  };
}

async function loadOverviewFinanceStatementPeriodSummary(
  mainClubId: string | null,
  seasonYear: number,
): Promise<Partial<FinancePeriodSummary> | null> {
  if (!mainClubId) return null;

  const statementSources: Array<{
    functionName: string;
    args: Record<string, unknown>;
  }> = [
    {
      functionName: "finance_get_club_statement_v2",
      args: {
        p_club_id: mainClubId,
        p_limit: 10000,
        p_before: "2100-01-01T00:00:00+00:00",
      },
    },
    {
      functionName: "finance_get_club_statement_admin",
      args: {
        p_club_id: mainClubId,
        p_limit: 10000,
        p_before: "2100-01-01T00:00:00+00:00",
      },
    },
    {
      functionName: "finance_get_club_statement",
      args: {
        p_club_id: mainClubId,
        p_limit: 10000,
        p_before: "2100-01-01T00:00:00+00:00",
      },
    },
  ];

  for (const source of statementSources) {
    try {
      const { data, error } = await supabase.rpc(
        source.functionName,
        source.args,
      );

      if (error) {
        console.warn(
          `Could not load overview finance statement from ${source.functionName}:`,
          error.message,
        );
        continue;
      }

      const rows = extractFinanceStatementRows(data);
      const summary = buildFinancePeriodSummaryFromStatementRows(
        rows,
        seasonYear,
      );

      if (summary) {
        return summary;
      }
    } catch (err) {
      console.warn(
        `Overview finance statement lookup failed for ${source.functionName}:`,
        err,
      );
    }
  }

  return null;
}

/**
 * normalizeEmergencyDebt
 * Normalizes emergency-loan debt data from either top-level payload or finance payload.
 */
function normalizeEmergencyDebt(
  value: unknown,
  financeSafe: Record<string, unknown>,
): EmergencyDebtHealth {
  const safe = asObject<Record<string, unknown>>(
    value ??
      financeSafe.emergencyDebt ??
      financeSafe.emergency_debt ??
      financeSafe.debt ??
      {},
    {},
  );

  const rescuesUsed = asNumber(
    safe.rescuesUsed ??
      safe.rescues_used ??
      safe.emergencyRescueCount ??
      safe.emergency_rescue_count ??
      financeSafe.rescuesUsed ??
      financeSafe.rescues_used ??
      financeSafe.emergencyRescueCount ??
      financeSafe.emergency_rescue_count,
    0,
  );

  const rescueLimit = asNumber(
    safe.rescueLimit ??
      safe.rescue_limit ??
      safe.maxRescues ??
      safe.max_rescues ??
      financeSafe.rescueLimit ??
      financeSafe.rescue_limit ??
      financeSafe.maxRescues ??
      financeSafe.max_rescues,
    3,
  );

  const outstandingPrincipal = asNumber(
    safe.outstandingPrincipal ??
      safe.outstanding_principal ??
      safe.activeOutstandingPrincipal ??
      safe.active_outstanding_principal ??
      financeSafe.outstandingPrincipal ??
      financeSafe.outstanding_principal ??
      financeSafe.activeOutstandingPrincipal ??
      financeSafe.active_outstanding_principal,
    0,
  );

  const nextRepaymentAmount = asNumber(
    safe.nextRepaymentAmount ??
      safe.next_repayment_amount ??
      safe.actualWeeklyDueOptionB ??
      safe.actual_weekly_due_option_b ??
      safe.weeklyDue ??
      safe.weekly_due ??
      financeSafe.nextRepaymentAmount ??
      financeSafe.next_repayment_amount ??
      financeSafe.actualWeeklyDueOptionB ??
      financeSafe.actual_weekly_due_option_b,
    0,
  );

  const nextRepaymentDateRaw = asString(
    safe.nextRepaymentDate ??
      safe.next_repayment_date ??
      safe.nextUnprocessedDueGameDate ??
      safe.next_unprocessed_due_game_date ??
      financeSafe.nextRepaymentDate ??
      financeSafe.next_repayment_date ??
      financeSafe.nextUnprocessedDueGameDate ??
      financeSafe.next_unprocessed_due_game_date,
    "",
  );

  const nextRepaymentDateLabel =
    asString(
      safe.nextRepaymentDateLabel ??
        safe.next_repayment_date_label ??
        financeSafe.nextRepaymentDateLabel ??
        financeSafe.next_repayment_date_label,
      "",
    ) ||
    formatGameDateShort(nextRepaymentDateRaw) ||
    "No repayment scheduled";

  const totalEmergencyLoanDisbursed = asNumber(
    safe.totalEmergencyLoanDisbursed ??
      safe.total_emergency_loan_disbursed ??
      safe.emergencyLoanDisbursed ??
      safe.emergency_loan_disbursed ??
      financeSafe.totalEmergencyLoanDisbursed ??
      financeSafe.total_emergency_loan_disbursed,
    outstandingPrincipal,
  );

  const totalPrincipalRepaid = asNumber(
    safe.totalPrincipalRepaid ??
      safe.total_principal_repaid ??
      safe.principalRepaid ??
      safe.principal_repaid ??
      financeSafe.totalPrincipalRepaid ??
      financeSafe.total_principal_repaid,
    0,
  );

  const totalInterestPaid = asNumber(
    safe.totalInterestPaid ??
      safe.total_interest_paid ??
      safe.interestPaid ??
      safe.interest_paid ??
      financeSafe.totalInterestPaid ??
      financeSafe.total_interest_paid,
    0,
  );

  const liquidationRisk =
    asString(
      safe.liquidationRisk ??
        safe.liquidation_risk ??
        financeSafe.liquidationRisk ??
        financeSafe.liquidation_risk,
      "",
    ) ||
    (outstandingPrincipal > 0 && rescuesUsed >= 2
      ? "High"
      : outstandingPrincipal > 0
        ? "Medium"
        : "Low");

  return {
    rescuesUsed,
    rescueLimit,
    outstandingPrincipal,
    nextRepaymentAmount,
    nextRepaymentDateLabel,
    liquidationRisk,
    totalEmergencyLoanDisbursed,
    totalPrincipalRepaid,
    totalInterestPaid,
  };
}

/**
 * buildDebtMovementsFromEmergencyDebt
 * Creates debt movement rows for the Emergency Debt card when the RPC sends
 * aggregated debt totals instead of transaction rows.
 */
function buildDebtMovementsFromEmergencyDebt(
  debt: EmergencyDebtHealth,
  financeDebtMovements: TransactionSummaryItem[],
): TransactionSummaryItem[] {
  if (financeDebtMovements.length > 0) return financeDebtMovements;

  const rows: TransactionSummaryItem[] = [];

  if (debt.totalEmergencyLoanDisbursed !== 0) {
    rows.push({
      id: "emergency_loan_disbursement",
      type: "emergency_loan_disbursement",
      label: transactionTypeLabels.emergency_loan_disbursement,
      amount: Math.abs(debt.totalEmergencyLoanDisbursed),
    });
  }

  if (debt.totalPrincipalRepaid !== 0) {
    rows.push({
      id: "emergency_loan_principal_repayment",
      type: "emergency_loan_principal_repayment",
      label: transactionTypeLabels.emergency_loan_principal_repayment,
      amount:
        debt.totalPrincipalRepaid > 0
          ? -Math.abs(debt.totalPrincipalRepaid)
          : debt.totalPrincipalRepaid,
    });
  }

  if (debt.totalInterestPaid !== 0) {
    rows.push({
      id: "emergency_loan_interest",
      type: "emergency_loan_interest",
      label: transactionTypeLabels.emergency_loan_interest,
      amount:
        debt.totalInterestPaid > 0
          ? -Math.abs(debt.totalInterestPaid)
          : debt.totalInterestPaid,
    });
  }

  return rows;
}

/**
 * normalizeMainSponsor
 * Normalizes a loose main sponsor-like value into the MainSponsor type.
 */
function normalizeMainSponsor(
  value: unknown,
  fallbackIsActive = false,
): MainSponsor {
  const safe = asObject<Record<string, unknown>>(value, {});
  const metadata = asObject<Record<string, unknown>>(safe.metadata, {});
  const branding = asObject<Record<string, unknown>>(safe.branding, {});

  const name =
    asString(safe.name) ||
    asString(safe.companyName) ||
    asString(safe.company_name) ||
    asString(metadata.company_name) ||
    "Main Sponsor";

  const logoUrl =
    asString(safe.logoUrl) ||
    asString(safe.logo_url) ||
    asString(safe.logo) ||
    asString(safe.imageUrl) ||
    asString(safe.image_url) ||
    asString(safe.company_logo_url) ||
    asString(safe.companyLogoUrl) ||
    asString(metadata.logo_url) ||
    asString(metadata.logoUrl) ||
    asString(branding.logo_url) ||
    asString(branding.logoUrl);

  const subtitle =
    asString(safe.subtitle) ||
    (logoUrl ? "Signed main sponsor deal" : "No main sponsor deal signed yet.");

  const href = asString(safe.href, "#/dashboard/finance");
  const status = asString(safe.status).toLowerCase();
  const isSignedByStatus =
    status === "signed" ||
    status === "active" ||
    status === "running" ||
    status === "current";

  const isActive = asBoolean(
    safe.isActive,
    asBoolean(
      safe.is_active,
      asBoolean(
        safe.isSigned,
        asBoolean(
          safe.signed,
          Boolean(logoUrl) || isSignedByStatus || fallbackIsActive,
        ),
      ),
    ),
  );

  return {
    name,
    logoUrl,
    subtitle,
    href,
    isActive,
  };
}

function normalizeDashboardPayload(payload: unknown): DashboardOverviewData {
  const safe = asObject<Record<string, unknown>>(payload, {});
  const financeSafe = asObject<Record<string, unknown>>(safe.finance, {});

  const fallbackMainSponsor =
    safe.mainSponsor ??
    safe.main_sponsor ??
    safe.mainSponsorCompany ??
    safe.main_sponsor_company ??
    safe.sponsor ??
    safe.primarySponsor;

  const finance = normalizeFinanceHealth(
    safe.finance,
    safe.transactions ?? safe.statementRows ?? safe.statement_rows,
  );

  const emergencyDebt = normalizeEmergencyDebt(
    safe.emergencyDebt ?? safe.emergency_debt ?? safe.debt,
    financeSafe,
  );

  const mainSponsorSignedHint =
    asBoolean(safe.mainSponsorSigned) ||
    asBoolean(safe.main_sponsor_signed) ||
    asBoolean(safe.hasMainSponsor) ||
    asBoolean(safe.has_main_sponsor) ||
    asBoolean(financeSafe.mainSponsorSigned) ||
    asBoolean(financeSafe.main_sponsor_signed) ||
    asBoolean(financeSafe.hasMainSponsor) ||
    asBoolean(financeSafe.has_main_sponsor) ||
    asBoolean(financeSafe.mainSponsorActive) ||
    asBoolean(financeSafe.main_sponsor_active);

  return {
    club: asObject(safe.club, {
      id: "",
      name: "Club",
      handle: "Manager",
      countryCode: "",
      tier: "",
      division: "",
      seasonLabel: "Season 1",
      dateLabel: "",
      weatherLabel: "",
      rankLabel: "-",
      inboxUnread: 0,
      notificationsUnread: 0,
    }),
    alerts: normalizeOverviewAttentionItems(safe.alerts),
    kpis: asArray<KpiItem>(safe.kpis),
    operations: asArray<OperationItem>(safe.operations),
    squadPulse: asObject(safe.squadPulse, {
      fitness: 0,
      morale: 0,
      readiness: 0,
      form: "+0",
      availableRiders: 0,
      injured: 0,
      sick: 0,
      notFullyFit: 0,
      expiringContracts: 0,
    }),
    schedule: asArray<ScheduleItem>(safe.schedule),
    dayRaces: asArray<DayRaceItem>(safe.dayRaces),
    news: asArray<NewsItem>(safe.news),
    feed: asArray<FeedItem>(safe.feed),
    finance,
    emergencyDebt,
    quickActions: asArray<QuickActionItem>(safe.quickActions),
    mainSponsor: normalizeMainSponsor(
      fallbackMainSponsor ??
        financeSafe.mainSponsor ??
        financeSafe.main_sponsor,
      mainSponsorSignedHint,
    ),
  };
}

/**
 * getSeasonYearFromOverview
 * Converts "Season 1" into DB season_year 2000, "Season 2" into 2001, etc.
 */
function getSeasonYearFromOverview(data: DashboardOverviewData): number {
  const seasonText = `${data.club.seasonLabel} ${data.club.dateLabel}`;
  const match = /season\s*(\d+)/i.exec(seasonText);
  const seasonNumber = match ? Number(match[1]) : 1;

  return Number.isFinite(seasonNumber) && seasonNumber > 0
    ? 1999 + seasonNumber
    : 2000;
}

/**
 * countryCodeToFlagEmoji
 * Converts an ISO alpha-2 country code into a flag emoji.
 */
function countryCodeToFlagEmoji(countryCode?: string | null): string {
  const code = (countryCode ?? "").trim().toUpperCase();

  if (!/^[A-Z]{2}$/.test(code)) return "";

  return Array.from(code)
    .map((char) => String.fromCodePoint(127397 + char.charCodeAt(0)))
    .join("");
}

function inferCountryCodeFromRaceTitle(title?: string | null): string | null {
  const value = (title ?? "").toLowerCase();

  if (!value) return null;
  if (value.includes("black river gorges") || value.includes("mauritius"))
    return "MU";
  if (value.includes("guadeloupe")) return "GP";
  if (value.includes("namib")) return "NA";
  if (value.includes("faso")) return "BF";
  if (value.includes("israel") || value.includes("tel aviv")) return "IL";
  if (
    value.includes("dalmaciji") ||
    value.includes("dalmacija") ||
    value.includes("cro tour") ||
    value.includes("croatia")
  )
    return "HR";
  if (
    value.includes("perth") ||
    value.includes("hamilton to auckland") ||
    value.includes("victoria")
  )
    return "AU";
  if (value.includes("cape winelands") || value.includes("stellenbosch"))
    return "ZA";
  if (value.includes("zanzibar")) return "TZ";
  if (value.includes("fuerteventura")) return "ES";
  if (value.includes("aruba")) return "AW";
  if (value.includes("kingston") || value.includes("kings avenue")) return "JM";
  if (value.includes("veneto") || value.includes("giro del veneto"))
    return "IT";
  if (value.includes("montenegro")) return "ME";
  if (value.includes("guatemala")) return "GT";
  if (value.includes("rio")) return "BR";

  return null;
}

/**
 * formatShortOverviewDate
 * Converts 2000-11-02 into Nov 02 for compact race strips.
 */
function formatShortOverviewDate(value?: string | null): string {
  if (!value) return "—";

  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(value);
  if (!match) return value;

  const monthIndex = Number(match[2]) - 1;
  const day = match[3];
  const months = [
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  ];

  return `${months[monthIndex] ?? match[2]} ${day}`;
}

/**
 * normalizeOverviewRaceBase
 * Shared race metadata normalizer for squad-dashboard last/next race blocks.
 */
function normalizeOverviewRaceBase(
  value: Record<string, unknown>,
  squadLabel: string,
): OverviewRaceBase {
  return {
    squadLabel,
    raceId: asString(value.raceId ?? value.race_id, "") || null,
    raceName: asString(value.raceName ?? value.race_name, "") || null,
    raceCategory:
      asString(value.raceCategory ?? value.race_category, "") || null,
    raceCountryCode:
      asString(value.raceCountryCode ?? value.race_country_code, "") || null,
    stageDate: asString(value.stageDate ?? value.stage_date, "") || null,
    stageLabel: asString(value.stageLabel ?? value.stage_label, "") || null,
    routeLabel: asString(value.routeLabel ?? value.route_label, "") || null,
    stageCount: asNumber(value.stageCount ?? value.stage_count, 0),
  };
}

/**
 * Render backend rider-role identifiers as labels rather than raw enum names.
 * Works for free_role, team_leader, lead_out, etc. and keeps the API values
 * unchanged for gameplay logic.
 */
function formatOverviewRiderRole(value: unknown): string | null {
  // Presentation only. Keep the original role enum for racing rules.
  const text = asString(value, "")
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .toLowerCase()
  if (text === "tt" || text === "ttt") return text.toUpperCase()
  return text ? text.charAt(0).toUpperCase() + text.slice(1) : null
}

/**
 * normalizeOverviewNextRace
 * Converts the squad dashboard RPC payload into a compact next race widget payload.
 */
function normalizeOverviewNextRace(
  payload: unknown,
  squadLabel: string,
): OverviewNextTeamRace | null {
  const safePayload = Array.isArray(payload) ? payload[0] : payload;
  const safe = asObject<Record<string, unknown>>(safePayload, {});
  const nextRace = asObject<Record<string, unknown>>(
    safe.nextRaceSelection ?? safe.next_race_selection ?? {},
    {},
  );
  const rows = asArray<Record<string, unknown>>(nextRace.rows).map(
    (row, index) => ({
      riderId: asString(row.riderId ?? row.rider_id, `next-rider:${index}`),
      riderName: asString(row.riderName ?? row.rider_name, "Unnamed rider"),
      role: formatOverviewRiderRole(row.role),
      raceSharpness:
        row.raceSharpness === null || row.raceSharpness === undefined
          ? null
          : asNumber(row.raceSharpness ?? row.race_sharpness, 0),
      raceSharpnessLabel:
        asString(row.raceSharpnessLabel ?? row.race_sharpness_label, "") ||
        null,
    }),
  );

  const base = normalizeOverviewRaceBase(nextRace, squadLabel);

  if (!base.raceName && rows.length === 0) return null;

  return {
    ...base,
    rows,
  };
}

/**
 * normalizeOverviewLastRace
 * Converts the squad dashboard RPC payload into a compact last race widget payload.
 */
function normalizeOverviewLastRace(
  payload: unknown,
  squadLabel: string,
): OverviewLastTeamRace | null {
  const safePayload = Array.isArray(payload) ? payload[0] : payload;
  const safe = asObject<Record<string, unknown>>(safePayload, {});
  const lastRace = asObject<Record<string, unknown>>(
    safe.lastTeamRace ?? safe.last_team_race ?? {},
    {},
  );
  const rows = asArray<Record<string, unknown>>(lastRace.rows).map(
    (row, index) => ({
      riderId: asString(row.riderId ?? row.rider_id, `last-rider:${index}`),
      riderName: asString(row.riderName ?? row.rider_name, "Unnamed rider"),
      role: formatOverviewRiderRole(row.role),
      position:
        row.position === null || row.position === undefined
          ? null
          : asNumber(row.position ?? row.finish_position, 0),
      resultLabel:
        asString(row.resultLabel ?? row.result_label, "") ||
        formatOrdinal(asNumber(row.position ?? row.finish_position, 0)),
      points: asNumber(
        row.points ?? row.international_points ?? row.rider_points,
        0,
      ),
    }),
  );

  const base = normalizeOverviewRaceBase(lastRace, squadLabel);

  if (!base.raceName && rows.length === 0) return null;

  return {
    ...base,
    rows,
  };
}

/**
 * loadOverviewTeamRaceHub
 * Loads the latest completed race and earliest submitted race selection across
 * first squad and developing squads.
 */
async function loadCurrentGameDateOnly(): Promise<string | null> {
  try {
    const { data, error } = await supabase.rpc("get_current_game_date_date");

    if (error) {
      console.warn(
        "Could not load current game date for overview race hub:",
        error.message,
      );
      return null;
    }

    return asString(data, "") || null;
  } catch (err) {
    console.warn("Current game date lookup failed for overview race hub:", err);
    return null;
  }
}

function compareDateOnly(left?: string | null, right?: string | null): number {
  const leftTime = left ? Date.parse(`${left}T00:00:00`) : Number.NaN;
  const rightTime = right ? Date.parse(`${right}T00:00:00`) : Number.NaN;

  if (!Number.isFinite(leftTime) && !Number.isFinite(rightTime)) return 0;
  if (!Number.isFinite(leftTime)) return -1;
  if (!Number.isFinite(rightTime)) return 1;

  return leftTime - rightTime;
}

function isDateAfter(left?: string | null, right?: string | null): boolean {
  return compareDateOnly(left, right) > 0;
}

function isDateBefore(left?: string | null, right?: string | null): boolean {
  return compareDateOnly(left, right) < 0;
}

function isDateOnOrBefore(left?: string | null, right?: string | null): boolean {
  if (!left || !right) return false;
  return compareDateOnly(left, right) <= 0;
}

function getOverviewRaceStageDateRows(
  raceId: string,
  stagesByRaceId: Map<string, Record<string, unknown>[]>,
): Record<string, unknown>[] {
  return [...(stagesByRaceId.get(raceId) ?? [])].sort((left, right) => {
    const leftNumber = asNumber(left.stage_number, 0);
    const rightNumber = asNumber(right.stage_number, 0);

    if (leftNumber !== rightNumber) return leftNumber - rightNumber;

    return compareDateOnly(
      asString(left.stage_date ?? left.date, ""),
      asString(right.stage_date ?? right.date, ""),
    );
  });
}

function getOverviewRaceStartDate(
  race: Record<string, unknown>,
  stagesByRaceId: Map<string, Record<string, unknown>[]>,
): string {
  const raceId = asString(race.id, "");
  const stages = getOverviewRaceStageDateRows(raceId, stagesByRaceId);

  const firstStageDate =
    stages
      .map((stage) => asString(stage.stage_date ?? stage.date, ""))
      .filter(Boolean)
      .sort(compareDateOnly)[0] ?? "";

  return firstStageDate || asString(race.start_date, "");
}

function getOverviewRaceEndDate(
  race: Record<string, unknown>,
  stagesByRaceId: Map<string, Record<string, unknown>[]>,
): string {
  const raceId = asString(race.id, "");
  const stages = getOverviewRaceStageDateRows(raceId, stagesByRaceId);

  const stageDates = stages
    .map((stage) => asString(stage.stage_date ?? stage.date, ""))
    .filter(Boolean)
    .sort(compareDateOnly);

  const lastStageDate = stageDates[stageDates.length - 1] ?? "";

  return (
    lastStageDate ||
    asString(race.end_date, "") ||
    asString(race.start_date, "")
  );
}

function normalizeRaceStatusForOverview(value?: string | null): string {
  return (value ?? "").trim().toLowerCase();
}

function isFinishedRaceStatusForOverview(value?: string | null): boolean {
  const normalized = normalizeRaceStatusForOverview(value);

  return (
    normalized === "completed" ||
    normalized === "archived" ||
    normalized === "finished" ||
    normalized === "race_finished" ||
    normalized === "race_completed"
  );
}

function isCancelledRaceStatusForOverview(value?: string | null): boolean {
  const normalized = normalizeRaceStatusForOverview(value);

  return (
    normalized === "cancelled" ||
    normalized === "canceled" ||
    normalized === "weather_cancelled" ||
    normalized === "cancelled_by_weather" ||
    normalized === "race_cancelled" ||
    normalized === "race_canceled"
  );
}

function isSubmittedRacePreparationStatus(value?: string | null): boolean {
  const normalized = (value ?? "").trim().toLowerCase();

  return (
    normalized === "submitted" ||
    normalized === "finalised" ||
    normalized === "finalized" ||
    normalized === "locked"
  );
}

function buildOverviewRaceFromRaceRow(
  race: Record<string, unknown>,
  squadLabel: string,
  dateKey: "start_date" | "end_date",
): OverviewRaceBase {
  const raceId = asString(race.id, "") || null;
  const raceName = asString(race.name ?? race.short_name, "") || null;
  const stageCount = asNumber(race.stage_count, 0);

  return {
    squadLabel,
    raceId,
    raceName,
    raceCategory: asString(race.category, "") || null,
    raceCountryCode: asString(race.country_code, "") || null,
    stageDate: asString(race[dateKey], "") || null,
    stageLabel:
      stageCount && stageCount > 1 ? `${stageCount} stages` : "One-day race",
    routeLabel: null,
    stageCount,
  };
}

/**
 * loadOverviewTeamRaceHub
 * Loads race hub cards with strict timeline rules:
 * - Next Team Race = first accepted/submitted race whose race start date is after the current game date.
 *   Current-day active races are not considered next.
 * - Last Team Race = latest finished full race whose race end date is before the current game date
 *   and where the first team or developing team has persisted results.
 */
async function loadOverviewTeamRaceHub(
  mainClubId: string | null,
  seasonYear: number,
): Promise<OverviewTeamRaceHub> {
  void seasonYear;

  const emptyHub: OverviewTeamRaceHub = {
    lastTeamRace: null,
    nextTeamRace: null,
  };

  if (!mainClubId) return emptyHub;

  const currentGameDate = await loadCurrentGameDateOnly();

  if (!currentGameDate) {
    return emptyHub;
  }

  const candidateClubs: Array<{ id: string; label: string }> = [
    { id: mainClubId, label: "First Squad" },
  ];

  try {
    const { data: developingClubs, error: developingError } = await supabase
      .from("clubs")
      .select("id, name")
      .eq("parent_club_id", mainClubId)
      .eq("club_type", "developing");

    if (developingError) {
      console.warn(
        "Could not load developing club for overview race hub:",
        developingError.message,
      );
    } else {
      for (const club of asArray<Record<string, unknown>>(developingClubs)) {
        const id = asString(club.id);
        if (id) {
          candidateClubs.push({
            id,
            label: asString(club.name, "Developing Team"),
          });
        }
      }
    }
  } catch (err) {
    console.warn("Developing club lookup failed for overview race hub:", err);
  }

  const clubIds = candidateClubs.map((club) => club.id).filter(Boolean);
  const clubLabelById = new Map(
    candidateClubs.map((club) => [club.id, club.label]),
  );

  if (clubIds.length === 0) return emptyHub;

  try {
    const { data: entryData, error: entryError } = await supabase
      .from("race_team_entries")
      .select("id, race_id, club_id, status")
      .in("club_id", clubIds)
      .eq("status", "accepted");

    if (entryError) {
      console.warn(
        "Could not load accepted race entries for overview race hub:",
        entryError.message,
      );
      return emptyHub;
    }

    const entries = asArray<Record<string, unknown>>(entryData);
    const raceIds = Array.from(
      new Set(
        entries.map((entry) => asString(entry.race_id, "")).filter(Boolean),
      ),
    );

    if (raceIds.length === 0) return emptyHub;

    const [
      { data: preparationData, error: preparationError },
      { data: raceData, error: raceError },
      { data: stageData, error: stageError },
    ] = await Promise.all([
      supabase
        .from("race_preparations")
        .select("id, race_id, club_id, status, startlist_status")
        .in("club_id", clubIds)
        .in("race_id", raceIds),
      supabase
        .from("races")
        .select(
          "id, name, short_name, category, country_code, start_date, end_date, stage_count, is_stage_race, status",
        )
        .in("id", raceIds),
      supabase
        .from("race_stages")
        .select("id, race_id, stage_number, stage_date")
        .in("race_id", raceIds),
    ]);

    if (preparationError) {
      console.warn(
        "Could not load race preparations for overview race hub:",
        preparationError.message,
      );
    }

    if (raceError) {
      console.warn(
        "Could not load races for overview race hub:",
        raceError.message,
      );
      return emptyHub;
    }

    if (stageError) {
      console.warn(
        "Could not load race stages for overview race hub:",
        stageError.message,
      );
    }

    const preparations = asArray<Record<string, unknown>>(preparationData);
    const races = asArray<Record<string, unknown>>(raceData);
    const stages = asArray<Record<string, unknown>>(stageData);

    const raceById = new Map(
      races.map((race) => [asString(race.id, ""), race]),
    );

    const stagesByRaceId = new Map<string, Record<string, unknown>[]>();

    for (const stage of stages) {
      const raceId = asString(stage.race_id, "");
      if (!raceId) continue;

      const existing = stagesByRaceId.get(raceId) ?? [];
      existing.push(stage);
      stagesByRaceId.set(raceId, existing);
    }

    const preparationByClubRace = new Map(
      preparations.map((preparation) => [
        `${asString(preparation.club_id, "")}:${asString(preparation.race_id, "")}`,
        preparation,
      ]),
    );

    const submittedEntries = entries.filter((entry) => {
      const prep = preparationByClubRace.get(
        `${asString(entry.club_id, "")}:${asString(entry.race_id, "")}`,
      );

      return Boolean(
        prep &&
          (isSubmittedRacePreparationStatus(asString(prep.status, "")) ||
            isSubmittedRacePreparationStatus(
              asString(prep.startlist_status, ""),
            )),
      );
    });

    /*
     * Next Team Race rule:
     * Keep showing the next submitted team race until the race start date arrives.
     * Do not hide it early just because race.status changed to active/running.
     */
    const nextEntries = submittedEntries
      .map((entry) => {
        const race = raceById.get(asString(entry.race_id, ""));
        const clubId = asString(entry.club_id, "");

        if (!race) return null;

        const startDate = getOverviewRaceStartDate(race, stagesByRaceId);
        const status = asString(race.status, "");

        if (!isDateAfter(startDate, currentGameDate)) return null;
        if (isCancelledRaceStatusForOverview(status)) return null;

        return {
          entry,
          race,
          clubId,
          startDate,
        };
      })
      .filter(
        (
          item,
        ): item is {
          entry: Record<string, unknown>;
          race: Record<string, unknown>;
          clubId: string;
          startDate: string;
        } => Boolean(item),
      )
      .sort((left, right) => compareDateOnly(left.startDate, right.startDate));

    /*
     * Last Team Race rule:
     * Only show a race after the full race has actually ended for this team.
     * For stage races, every known stage must have a team result before it can
     * become the Last Team Race.
     */
    const finishedCandidateEntries = entries
      .map((entry) => {
        const race = raceById.get(asString(entry.race_id, ""));
        const clubId = asString(entry.club_id, "");

        if (!race) return null;

        const endDate = getOverviewRaceEndDate(race, stagesByRaceId);
        const status = asString(race.status, "");

        if (isCancelledRaceStatusForOverview(status)) return null;
        if (!isDateOnOrBefore(endDate, currentGameDate)) return null;

        return {
          entry,
          race,
          clubId,
          endDate,
        };
      })
      .filter(
        (
          item,
        ): item is {
          entry: Record<string, unknown>;
          race: Record<string, unknown>;
          clubId: string;
          endDate: string;
        } => Boolean(item),
      );

    const resultStageIdsByClubRace = new Map<string, Set<string>>();
    const raceIdsWithAnyTeamResultByClubRace = new Set<string>();
    const stageLookupSucceeded = !stageError;

    if (finishedCandidateEntries.length > 0) {
      try {
        const { data: resultData, error: resultError } = await supabase
          .from("race_stage_results")
          .select("race_id, stage_id, team_id")
          .in(
            "race_id",
            Array.from(
              new Set(
                finishedCandidateEntries
                  .map((item) => asString(item.race.id, ""))
                  .filter(Boolean),
              ),
            ),
          )
          .in("team_id", clubIds);

        if (resultError) {
          console.warn(
            "Could not verify team results for overview last race:",
            resultError.message,
          );
        } else {
          for (const row of asArray<Record<string, unknown>>(resultData)) {
            const raceId = asString(row.race_id, "");
            const clubId = asString(row.team_id, "");
            const stageId = asString(row.stage_id, "");

            if (!raceId || !clubId) continue;

            const key = `${clubId}:${raceId}`;
            raceIdsWithAnyTeamResultByClubRace.add(key);

            if (stageId) {
              const existing = resultStageIdsByClubRace.get(key) ?? new Set<string>();
              existing.add(stageId);
              resultStageIdsByClubRace.set(key, existing);
            }
          }
        }
      } catch (err) {
        console.warn("Team result lookup failed for overview last race:", err);
      }
    }

    const hasCompletedFullTeamRace = (item: {
      race: Record<string, unknown>;
      clubId: string;
    }): boolean => {
      const raceId = asString(item.race.id, "");
      if (!raceId || !item.clubId) return false;

      const key = `${item.clubId}:${raceId}`;
      const raceStages = getOverviewRaceStageDateRows(raceId, stagesByRaceId);
      const resultStageIds = resultStageIdsByClubRace.get(key) ?? new Set<string>();

      if (stageLookupSucceeded && raceStages.length > 0) {
        return raceStages.every((stage) => {
          const stageId = asString(stage.id, "");
          return Boolean(stageId && resultStageIds.has(stageId));
        });
      }

      return (
        isFinishedRaceStatusForOverview(asString(item.race.status, "")) &&
        raceIdsWithAnyTeamResultByClubRace.has(key)
      );
    };

    const lastEntries = finishedCandidateEntries
      .filter((item) => hasCompletedFullTeamRace(item))
      .sort((left, right) => compareDateOnly(right.endDate, left.endDate));

    const nextTeamRace = nextEntries[0]
      ? {
          ...buildOverviewRaceFromRaceRow(
            {
              ...nextEntries[0].race,
              start_date: nextEntries[0].startDate,
            },
            clubLabelById.get(nextEntries[0].clubId) ?? "Team",
            "start_date",
          ),
          rows: [],
        }
      : null;

    const lastTeamRace = lastEntries[0]
      ? {
          ...buildOverviewRaceFromRaceRow(
            {
              ...lastEntries[0].race,
              end_date: lastEntries[0].endDate,
            },
            clubLabelById.get(lastEntries[0].clubId) ?? "Team",
            "end_date",
          ),
          rows: [],
        }
      : null;

    return {
      lastTeamRace,
      nextTeamRace,
    };
  } catch (err) {
    console.warn("Overview team race hub direct lookup failed:", err);
    return emptyHub;
  }
}

/**
 * normalizeOverviewRaceWorldData
 * Converts the overview race-world RPC into frontend rows.
 */
function normalizeOverviewRaceWorldData(value: unknown): OverviewRaceWorldData {
  const safe = asObject<Record<string, unknown>>(value, {});

  const upcomingSchedule = asArray<Record<string, unknown>>(
    safe.upcomingSchedule ?? safe.upcoming_schedule,
  ).map((row, index) => {
    const title = asString(row.title, "Upcoming race");
    const subtitle = asString(row.subtitle, "");
    const countryCode =
      asString(
        row.countryCode ??
          row.country_code ??
          row.raceCountryCode ??
          row.race_country_code ??
          row.country_iso2 ??
          row.country,
        "",
      ) || inferCountryCodeFromRaceTitle(`${title} ${subtitle}`);

    return {
      id: asString(row.id, `upcoming:${index}`),
      dateLabel: asString(row.dateLabel ?? row.date_label, ""),
      title,
      subtitle,
      countryCode: countryCode || null,
      href: asString(row.href, "") || undefined,
    };
  });

  const todayRaces = asArray<Record<string, unknown>>(
    safe.todayRaces ?? safe.today_races,
  ).map((row, index) => {
    const title = asString(row.title, "Race");
    const subtitle = asString(row.subtitle, "");
    const countryCode =
      asString(
        row.countryCode ??
          row.country_code ??
          row.raceCountryCode ??
          row.race_country_code ??
          row.country_iso2 ??
          row.country,
        "",
      ) || inferCountryCodeFromRaceTitle(`${title} ${subtitle}`);

    return {
      id: asString(row.id, `today:${index}`),
      title,
      subtitle,
      timeLabel: asString(row.timeLabel ?? row.time_label, ""),
      countryCode: countryCode || null,
      href: asString(row.href, "") || undefined,
    };
  });

  const worldNews = asArray<Record<string, unknown>>(
    safe.worldNews ?? safe.world_news,
  ).map((row, index) => ({
    id: asString(row.id, `world-news:${index}`),
    title: asString(row.title, "World news"),
    subtitle: asString(row.subtitle, ""),
    timeLabel: asString(row.timeLabel ?? row.time_label, ""),
    href: asString(row.href, "") || undefined,
    detail: asString(
      row.detail ?? row.details ?? row.long_text ?? row.longText,
      "",
    ),
    expandedText: asString(
      row.expandedText ?? row.expanded_text ?? row.description ?? row.body,
      "",
    ),
    sourceType: asString(row.sourceType ?? row.source_type ?? row.type, ""),
    relatedType: asString(
      row.relatedType ?? row.related_type ?? row.entity_type,
      "",
    ),
    relatedHref: asString(
      row.relatedHref ?? row.related_href ?? row.related_url,
      "",
    ),
  }));

  return {
    upcomingSchedule,
    todayRaces,
    worldNews,
  };
}

/**
 * loadOverviewRaceScheduleData
 * Lightweight first-paint loader for Upcoming Schedule + Today's Races.
 *
 * This intentionally does NOT calculate world news/rankings/results. Those are
 * loaded separately in the background so the simple race cards are not blocked
 * by heavier world-peloton aggregation.
 */
async function loadOverviewRaceScheduleData(
  mainClubId: string | null,
): Promise<Pick<OverviewRaceWorldData, "upcomingSchedule" | "todayRaces">> {
  if (!mainClubId) {
    return {
      upcomingSchedule: [],
      todayRaces: [],
    };
  }

  try {
    const { data, error } = await supabase.rpc("get_overview_race_schedule_v1", {
      p_club_id: mainClubId,
    });

    if (error) {
      console.warn("Could not load fast overview race schedule:", error.message);
      return {
        upcomingSchedule: [],
        todayRaces: [],
      };
    }

    const normalized = normalizeOverviewRaceWorldData(data);

    return {
      upcomingSchedule: normalized.upcomingSchedule,
      todayRaces: normalized.todayRaces,
    };
  } catch (err) {
    console.warn("Fast overview race schedule lookup failed:", err);
    return {
      upcomingSchedule: [],
      todayRaces: [],
    };
  }
}

/**
 * loadOverviewRaceWorldData
 * Loads real accepted upcoming races, current-day races, and generated world news.
 *
 * World news is deliberately background work. Upcoming/today race cards use the
 * lightweight get_overview_race_schedule_v1 RPC for first paint.
 */
async function loadOverviewRaceWorldData(
  mainClubId: string | null,
  seasonYear: number,
): Promise<OverviewRaceWorldData> {
  if (!mainClubId) return EMPTY_RACE_WORLD_DATA;

  const retryDelaysMs = [0, 700, 1800];

  for (let attempt = 0; attempt < retryDelaysMs.length; attempt += 1) {
    const delayMs = retryDelaysMs[attempt] ?? 0;

    if (delayMs > 0) {
      await new Promise((resolve) => window.setTimeout(resolve, delayMs));
    }

    try {
      const { data, error } = await supabase.rpc("get_overview_race_world_v1", {
        p_club_id: mainClubId,
        p_season_year: seasonYear,
      });

      if (error) {
        console.warn(
          `Could not load overview race world data (attempt ${attempt + 1}/${retryDelaysMs.length}):`,
          error.message,
        );
        continue;
      }

      const normalized = normalizeOverviewRaceWorldData(data);

      // A race-world response normally contains world headlines even when the
      // user's own club has no accepted upcoming race. An empty headline array
      // can be a transient backend/aggregation result, so retry before accepting it.
      if (
        normalized.worldNews.length === 0 &&
        attempt < retryDelaysMs.length - 1
      ) {
        continue;
      }

      return normalized;
    } catch (err) {
      console.warn(
        `Overview race world lookup failed (attempt ${attempt + 1}/${retryDelaysMs.length}):`,
        err,
      );
    }
  }

  return EMPTY_RACE_WORLD_DATA;
}

function normalizeOverviewRecentRaceResults(
  value: unknown,
): OverviewRecentRaceResult[] {
  const rows = Array.isArray(value)
    ? value
    : asArray<Record<string, unknown>>(
        asObject<Record<string, unknown>>(value, {}).items,
      );

  return asArray<Record<string, unknown>>(rows)
    .map((row, index) => {
      const raceId = asString(row.race_id ?? row.raceId, "");
      const stageId = asString(row.stage_id ?? row.stageId, "");
      const raceName = asString(row.race_name ?? row.raceName, "").trim();
      const winnerName = asString(
        row.winner_name ?? row.winnerName,
        "",
      ).trim();

      if (!raceId || !stageId || !raceName || !winnerName) return null;

      return {
        stageId,
        raceId,
        raceName,
        countryCode:
          asString(row.country_code ?? row.countryCode, "") || null,
        stageNumber: Math.max(
          1,
          asNumber(row.stage_number ?? row.stageNumber, 1),
        ),
        stageCount: Math.max(
          1,
          asNumber(row.stage_count ?? row.stageCount, 1),
        ),
        stageDate: asString(row.stage_date ?? row.stageDate, ""),
        stageName:
          asString(row.stage_name ?? row.stageName, "") || null,
        startCity:
          asString(row.start_city ?? row.startCity, "") || null,
        finishCity:
          asString(row.finish_city ?? row.finishCity, "") || null,
        winnerRiderId:
          asString(row.winner_rider_id ?? row.winnerRiderId, "") || null,
        winnerName,
        winnerTeamId:
          asString(row.winner_team_id ?? row.winnerTeamId, "") || null,
        winnerTeamName:
          asString(row.winner_team_name ?? row.winnerTeamName, "") || null,

        gcRiderId:
          asString(row.gc_rider_id ?? row.gcRiderId, "") || null,
        gcName:
          asString(row.gc_name ?? row.gcName, "") || null,
        gcTeamId:
          asString(row.gc_team_id ?? row.gcTeamId, "") || null,
        gcTeamName:
          asString(row.gc_team_name ?? row.gcTeamName, "") || null,

        mountainRiderId:
          asString(row.mountain_rider_id ?? row.mountainRiderId, "") || null,
        mountainName:
          asString(row.mountain_name ?? row.mountainName, "") || null,
        mountainTeamId:
          asString(row.mountain_team_id ?? row.mountainTeamId, "") || null,
        mountainTeamName:
          asString(row.mountain_team_name ?? row.mountainTeamName, "") || null,
        mountainPoints: Number.isFinite(
          asNumber(row.mountain_points ?? row.mountainPoints, Number.NaN),
        )
          ? asNumber(row.mountain_points ?? row.mountainPoints, 0)
          : null,

        pointsRiderId:
          asString(row.points_rider_id ?? row.pointsRiderId, "") || null,
        pointsName:
          asString(row.points_name ?? row.pointsName, "") || null,
        pointsTeamId:
          asString(row.points_team_id ?? row.pointsTeamId, "") || null,
        pointsTeamName:
          asString(row.points_team_name ?? row.pointsTeamName, "") || null,
        pointsTotal: Number.isFinite(
          asNumber(row.points_total ?? row.pointsTotal, Number.NaN),
        )
          ? asNumber(row.points_total ?? row.pointsTotal, 0)
          : null,

        href: `#/dashboard/races/${raceId}`,
      };
    })
    .filter((item): item is OverviewRecentRaceResult => Boolean(item));
}

async function loadOverviewRecentRaceResults(): Promise<
  OverviewRecentRaceResult[]
> {
  try {
    const { data, error } = await supabase.rpc(
      "get_overview_recent_race_results_v1",
    );

    if (error) {
      console.warn("Could not load recent Overview race results:", error.message);
      return [];
    }

    return normalizeOverviewRecentRaceResults(data);
  } catch (err) {
    console.warn("Recent Overview race results lookup failed:", err);
    return [];
  }
}

function normalizeOverviewActiveOperations(value: unknown): OperationItem[] {
  const rows = Array.isArray(value) ? value : [];

  return rows.map((entry, index) => {
    const row = asObject<Record<string, unknown>>(entry, {});
    const title = asString(row.title ?? row.name, "Active operation");
    const subtitle = asString(
      row.subtitle ?? row.summary ?? row.description,
      "",
    );
    const statusLabel = asString(
      row.statusLabel ?? row.status_label ?? row.status,
      "",
    );

    const rawMetrics = asArray<Record<string, unknown>>(row.metrics);
    const metrics = rawMetrics.map((metric, metricIndex) => ({
      label: asString(metric.label, `Metric ${metricIndex + 1}`),
      value: asString(metric.value, "—"),
    }));

    return {
      id: asString(row.id, `operation:${index}`),
      title,
      subtitle,
      statusLabel,
      status: statusLabel || asString(row.status, "Active"),
      summary: subtitle,
      href: asString(row.href ?? row.action_url, "") || undefined,
      metrics,
    };
  });
}

function mergeOverviewOperations(
  existing: OperationItem[],
  loaded: OperationItem[],
): OperationItem[] {
  const merged: OperationItem[] = [];
  const seen = new Set<string>();

  [...loaded, ...existing].forEach((item, index) => {
    const key =
      item.id || `${item.title}:${item.subtitle ?? item.summary}:${index}`;
    if (seen.has(key)) return;
    seen.add(key);
    merged.push(item);
  });

  return merged;
}

async function loadOverviewActiveOperations(
  mainClubId: string | null,
): Promise<OperationItem[]> {
  if (!mainClubId) return [];

  try {
    const { data, error } = await supabase.rpc(
      "get_overview_active_operations_v1",
      {
        p_club_id: mainClubId,
      },
    );

    if (error) {
      console.warn("Could not load overview active operations:", error.message);
      return [];
    }

    return normalizeOverviewActiveOperations(data);
  } catch (err) {
    console.warn("Overview active operations lookup failed:", err);
    return [];
  }
}

function normalizeFinancePeriodSummary(
  value: unknown,
): Partial<FinancePeriodSummary> | null {
  const safe = asObject<Record<string, unknown>>(value, {});
  if (Object.keys(safe).length === 0) return null;

  const summary: Partial<FinancePeriodSummary> = {
    weeklyOperatingIncome: asNumber(
      safe.weeklyOperatingIncome ??
        safe.weekly_operating_income ??
        safe.weekIncome ??
        safe.week_income,
      Number.NaN,
    ),
    weeklyOperatingExpense: asNumber(
      safe.weeklyOperatingExpense ??
        safe.weekly_operating_expense ??
        safe.weekExpense ??
        safe.week_expense,
      Number.NaN,
    ),
    monthlyOperatingIncome: asNumber(
      safe.monthlyOperatingIncome ??
        safe.monthly_operating_income ??
        safe.monthIncome ??
        safe.month_income,
      Number.NaN,
    ),
    monthlyOperatingExpense: asNumber(
      safe.monthlyOperatingExpense ??
        safe.monthly_operating_expense ??
        safe.monthExpense ??
        safe.month_expense,
      Number.NaN,
    ),
    seasonOperatingIncome: asNumber(
      safe.seasonOperatingIncome ??
        safe.season_operating_income ??
        safe.seasonIncome ??
        safe.season_income,
      Number.NaN,
    ),
    seasonOperatingExpense: asNumber(
      safe.seasonOperatingExpense ??
        safe.season_operating_expense ??
        safe.seasonExpense ??
        safe.season_expense,
      Number.NaN,
    ),
  };

  const cleaned = Object.fromEntries(
    Object.entries(summary).filter(([, value]) => Number.isFinite(value)),
  ) as Partial<FinancePeriodSummary>;

  const values = Object.values(cleaned).filter((value) =>
    Number.isFinite(value),
  );
  const hasNonZeroValue = values.some((value) => Math.abs(Number(value)) > 0);

  // Ignore all-zero period summaries because they usually mean the optional
  // overview period RPC returned placeholder values. The card should then keep
  // the transaction/dashboard-derived finance totals instead of showing $0.
  if (!hasNonZeroValue) return null;

  return Object.keys(cleaned).length > 0 ? cleaned : null;
}

function mergeFinancePeriodSummary(
  finance: FinanceHealth,
  summary: Partial<FinancePeriodSummary> | null,
): FinanceHealth {
  if (!summary) return finance;

  return {
    ...finance,
    weeklyOperatingIncome:
      summary.weeklyOperatingIncome ?? finance.weeklyOperatingIncome,
    weeklyOperatingExpense:
      summary.weeklyOperatingExpense ?? finance.weeklyOperatingExpense,
    monthlyOperatingIncome:
      summary.monthlyOperatingIncome ?? finance.monthlyOperatingIncome,
    monthlyOperatingExpense:
      summary.monthlyOperatingExpense ?? finance.monthlyOperatingExpense,
    seasonOperatingIncome:
      summary.seasonOperatingIncome ?? finance.seasonOperatingIncome,
    seasonOperatingExpense:
      summary.seasonOperatingExpense ?? finance.seasonOperatingExpense,
  };
}

async function loadOverviewFinancePeriodSummary(
  mainClubId: string | null,
  _seasonYear: number,
): Promise<Partial<FinancePeriodSummary> | null> {
  if (!mainClubId) return null;

  try {
    const { data, error } = await supabase.rpc(
      "get_overview_finance_period_summary_v1",
      {
        p_club_id: mainClubId,
        p_before: "2100-01-01T00:00:00+00:00",
        p_limit: 10000,
      },
    );

    if (!error && data) {
      return normalizeFinancePeriodSummary(data);
    }

    if (error) {
      console.warn(
        "Could not load overview finance period summary:",
        error.message,
      );
    }
  } catch (err) {
    console.warn("Overview finance period summary lookup failed:", err);
  }

  return null;
}

function normalizeOverviewAttentionItems(value: unknown): AlertItem[] {
  return asArray<Record<string, unknown>>(value)
    .map((row, index): AlertItem => {
      const metadata = asObject<Record<string, unknown>>(
        row.metadata ?? row.payload_json ?? row.payload,
        {},
      );
      const rawLevel = asString(row.level, "info").toLowerCase();
      const level: AlertLevel =
        rawLevel === "danger" || rawLevel === "warning" || rawLevel === "success"
          ? rawLevel
          : "info";

      const rawTone = asString(row.tone ?? row.visual_tone, "").toLowerCase();
      const tone: AttentionTone | undefined =
        rawTone === "danger" ||
        rawTone === "warning" ||
        rawTone === "info" ||
        rawTone === "success" ||
        rawTone === "violet"
          ? rawTone
          : undefined;

      const rawActionable =
        row.actionable ??
        row.is_actionable ??
        metadata.actionable ??
        metadata.is_actionable;
      const actionable =
        typeof rawActionable === "boolean" ? rawActionable : undefined;

      return {
        id: asString(row.id, `attention:${index}`),
        label: asString(row.label ?? row.title, "Attention item"),
        level,
        href:
          asString(
            row.href ??
              row.action_url ??
              metadata.href ??
              metadata.action_url ??
              metadata.target_url,
            "",
          ) || undefined,
        status:
          asString(
            row.status ?? row.state ?? row.attention_status ?? metadata.status,
            "",
          ) || undefined,
        deadlineAt:
          asString(
            row.deadlineAt ??
              row.deadline_at ??
              row.deadlineDate ??
              row.deadline_date ??
              row.dueDate ??
              row.due_date ??
              row.activeUntil ??
              row.active_until ??
              row.expires_at ??
              metadata.deadline_at ??
              metadata.deadlineDate ??
              metadata.due_date ??
              metadata.expires_at,
            "",
          ) || undefined,
        deadlineLabel:
          asString(
            row.deadlineLabel ??
              row.deadline_label ??
              row.dueLabel ??
              row.due_label ??
              row.activeUntilLabel ??
              row.active_until_label ??
              metadata.deadline_label ??
              metadata.due_label,
            "",
          ) || undefined,
        icon: asString(row.icon ?? row.icon_name, "") || undefined,
        tone,
        typeCode:
          asString(
            row.typeCode ??
              row.type_code ??
              row.notification_type ??
              row.type ??
              metadata.type_code ??
              metadata.notification_type ??
              metadata.type,
            "",
          ) || undefined,
        eventDate:
          asString(
            row.eventDate ??
              row.event_date ??
              row.raceDate ??
              row.race_date ??
              row.stageDate ??
              row.stage_date ??
              row.startDate ??
              row.start_date ??
              metadata.event_date ??
              metadata.race_date ??
              metadata.stage_date ??
              metadata.start_date,
            "",
          ) || undefined,
        raceId:
          asString(
            row.raceId ??
              row.race_id ??
              metadata.race_id ??
              metadata.raceId,
            "",
          ) || undefined,
        stageId:
          asString(
            row.stageId ??
              row.stage_id ??
              metadata.stage_id ??
              metadata.stageId,
            "",
          ) || undefined,
        racePreparationId:
          asString(
            row.racePreparationId ??
              row.race_preparation_id ??
              row.preparation_id ??
              metadata.race_preparation_id ??
              metadata.racePreparationId ??
              metadata.preparation_id,
            "",
          ) || undefined,
        actionable,
      };
    })
    .filter(shouldShowAttentionItem);
}

function mergeOverviewAlerts(
  primary: AlertItem[],
  secondary: AlertItem[],
): AlertItem[] {
  const seen = new Set<string>();
  const merged: AlertItem[] = [];

  for (const item of [...secondary, ...primary]) {
    if (!shouldShowAttentionItem(item)) continue;

    const key = `${item.href ?? ""}:${item.label}`.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    merged.push(item);
  }

  return merged;
}

function buildAttentionAlertsFromFeed(feed: FeedItem[]): AlertItem[] {
  const actionKeywords = [
    "test attention",
    "race application",
    "deadline",
    "needs review",
    "needs attention",
    "contract",
    "sick",
    "injured",
    "repair",
    "condition low",
    "supplies low",
    "scout",
  ];

  return feed
    .filter((item) => {
      const searchable = `${item.title} ${item.subtitle}`.toLowerCase();
      return actionKeywords.some((keyword) => searchable.includes(keyword));
    })
    .map((item): AlertItem => ({
      id: `feed-attention:${item.id}`,
      label: item.title,
      level:
        item.level === "danger"
          ? "danger"
          : item.level === "warning"
            ? "warning"
            : "info",
      href: item.href,
    }))
    .filter(shouldShowAttentionItem);
}

async function loadOverviewAttentionItems(
  mainClubId: string | null,
): Promise<AlertItem[]> {
  if (!mainClubId) return [];

  try {
    const { data: userData } = await supabase.auth.getUser();
    const userId = userData.user?.id ?? null;

    const { data, error } = await supabase.rpc(
      "get_overview_attention_items_v1",
      {
        p_club_id: mainClubId,
        p_user_id: userId,
        p_limit: 100,
      },
    );

    if (error) {
      console.warn("Could not load overview attention items:", error.message);
      return [];
    }

    return normalizeOverviewAttentionItems(data);
  } catch (err) {
    console.warn("Overview attention lookup failed:", err);
    return [];
  }
}


const OVERVIEW_OPENED_ATTENTION_STORAGE_KEY =
  "ppm:overview-opened-attention-keys-v1";

const OVERVIEW_ATTENTION_DISMISSED_EVENT =
  "ppm:overview-attention-dismissed-v1";

/**
 * normalizeOverviewAttentionMatchValue
 * Produces a stable text fingerprint used to match Overview attention bubbles
 * with Notification Center items even when they come from different RPCs.
 */
function normalizeOverviewAttentionMatchValue(value: unknown): string {
  return String(value ?? "")
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/#/g, "")
    .replace(/['"`´’]/g, "")
    .replace(/&/g, " and ")
    .replace(/[^a-z0-9]+/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

/**
 * normalizeOverviewAttentionHref
 * Normalizes HashRouter and regular dashboard URLs to the same key.
 */
function normalizeOverviewAttentionHref(value: unknown): string {
  const raw = String(value ?? "").trim();
  if (!raw) return "";

  let normalized = raw;

  if (normalized.startsWith("#")) {
    normalized = normalized.slice(1);
  }

  try {
    if (/^https?:\/\//i.test(normalized)) {
      const url = new URL(normalized);
      normalized = `${url.pathname}${url.search}${url.hash}`;
    }
  } catch {
    // Keep original normalized value.
  }

  normalized = normalized.replace(/^#/, "");

  if (normalized.startsWith("/#")) {
    normalized = normalized.slice(2);
  }

  normalized = normalized.replace(/\/+$/, "");

  return normalizeOverviewAttentionMatchValue(normalized);
}

/**
 * getOverviewAttentionTopic
 * Groups text into the same broad action type used by both notifications and
 * Overview attention bubbles.
 */
function getOverviewAttentionTopic(text: string): string | null {
  if (!text) return null;
  if (text.includes("stage plan")) return "stage_plan";
  if (text.includes("race plan")) return "race_plan";
  if (text.includes("race result") || text.includes("stage result")) return "race_result";
  if (text.includes("race application") || text.includes("application")) return "race_application";
  if (text.includes("contract")) return "contract";
  if (text.includes("equipment") || text.includes("repair")) return "equipment";
  if (text.includes("scout")) return "scouting";
  if (text.includes("finance") || text.includes("loan")) return "finance";
  if (text.includes("sick") || text.includes("injured") || text.includes("health")) return "health";
  return null;
}

/**
 * buildOverviewAttentionSemanticKey
 * Creates a looser matching key like:
 *   semantic:race_plan:darwin top end classic
 * so notification titles and attention labels can match even with slightly
 * different wording.
 */
function buildOverviewAttentionSemanticKey(value: unknown): string | null {
  const normalized = normalizeOverviewAttentionMatchValue(value);
  const topic = getOverviewAttentionTopic(normalized);
  if (!topic) return null;

  let subject = normalized
    .replace(/\brace plan\b/g, " ")
    .replace(/\bstage plan\b/g, " ")
    .replace(/\brace result(s)?\b/g, " ")
    .replace(/\bstage result(s)?\b/g, " ")
    .replace(/\brace application\b/g, " ")
    .replace(/\b(open|opened|deadline|reminder|soon|missing|review|available|submitted|locked|lock|today|for|the|a|an|is|are|has|have|stage|race|plan|results?|classic|tour)\b/g, " ")
    .replace(/\s+/g, " ")
    .trim();

  // Avoid category-wide keys. The subject must contain a real race/stage/event name.
  if (!subject || subject.length < 6 || subject.split(" ").length < 2) return null;

  return `semantic:${topic}:${subject}`;
}

function isSpecificOverviewAttentionHrefKey(value: string): boolean {
  // Generic routes like /dashboard/race-preparation should not match every
  // race-plan notification. Only hrefs with a UUID are considered unique enough.
  return /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i.test(value);
}

/**
 * getAttentionDismissalKeysFromAlert
 * Generates every key by which an attention bubble may be dismissed.
 */
function getAttentionDismissalKeysFromAlert(alert: AlertItem): string[] {
  const keys = new Set<string>();

  const exactKey = getAttentionItemKey(alert);
  if (exactKey) keys.add(exactKey);

  const attentionId = getPersistableAttentionItemId(alert);
  if (attentionId) {
    keys.add(`id:${normalizeOverviewAttentionMatchValue(attentionId)}`);
  }

  const hrefKey = normalizeOverviewAttentionHref(alert.href);
  if (hrefKey && isSpecificOverviewAttentionHrefKey(hrefKey)) keys.add(`href:${hrefKey}`);

  const labelKey = normalizeOverviewAttentionMatchValue(alert.label);
  if (labelKey && labelKey.length >= 8) keys.add(`label:${labelKey}`);

  const semanticKey = buildOverviewAttentionSemanticKey(alert.label);
  if (semanticKey) keys.add(semanticKey);

  return Array.from(keys);
}

/**
 * isAttentionItemDismissed
 * Checks whether any persisted notification/attention key matches this bubble.
 */
function isAttentionItemDismissed(
  alert: AlertItem,
  openedKeys: Set<string>,
): boolean {
  return getAttentionDismissalKeysFromAlert(alert).some((key) =>
    openedKeys.has(key),
  );
}

/**
 * doAttentionDismissalKeysOverlap
 * Used for immediate local removal after opening a bubble.
 */
function doAttentionDismissalKeysOverlap(
  alert: AlertItem,
  dismissalKeys: Set<string>,
): boolean {
  return getAttentionDismissalKeysFromAlert(alert).some((key) =>
    dismissalKeys.has(key),
  );
}

function getAttentionItemKey(alert: AlertItem): string {
  return `${alert.id || ""}:${alert.href || ""}:${alert.label || ""}`
    .trim()
    .toLowerCase();
}

function readOpenedAttentionKeys(): Set<string> {
  if (typeof window === "undefined") return new Set();

  try {
    const raw = window.localStorage.getItem(
      OVERVIEW_OPENED_ATTENTION_STORAGE_KEY,
    );
    const values = raw ? JSON.parse(raw) : [];

    return new Set(
      Array.isArray(values)
        ? values.filter((value): value is string => typeof value === "string")
        : [],
    );
  } catch {
    return new Set();
  }
}

function persistOpenedAttentionKeys(keys: Set<string>) {
  if (typeof window === "undefined") return;

  try {
    const values = Array.from(keys).slice(-250);
    window.localStorage.setItem(
      OVERVIEW_OPENED_ATTENTION_STORAGE_KEY,
      JSON.stringify(values),
    );
    window.dispatchEvent(new CustomEvent(OVERVIEW_ATTENTION_DISMISSED_EVENT));
  } catch {
    // Local persistence is only a UI convenience. Ignore storage errors.
  }
}

function getPersistableAttentionItemId(alert: AlertItem): string | null {
  const cleanId = alert.id
    .replace(/^feed-attention:/, "")
    .replace(/^attention:/, "")
    .trim();

  if (!cleanId || cleanId.includes(":")) return null;

  return cleanId;
}

async function markOverviewAttentionItemOpened(
  alert: AlertItem,
  mainClubId: string | null,
): Promise<void> {
  const attentionId = getPersistableAttentionItemId(alert);
  let userId: string | null = null;

  try {
    const { data: userData } = await supabase.auth.getUser();
    userId = userData.user?.id ?? null;
  } catch {
    userId = null;
  }

  const rpcAttempts: Array<{
    functionName: string;
    args: Record<string, unknown>;
  }> = [
    {
      functionName: "mark_overview_attention_item_opened_v1",
      args: {
        p_attention_id: attentionId,
        p_notification_id: attentionId,
        p_club_id: mainClubId,
        p_user_id: userId,
        p_href: alert.href ?? null,
        p_label: alert.label,
      },
    },
    {
      functionName: "dismiss_overview_attention_item_v1",
      args: {
        p_attention_id: attentionId,
        p_club_id: mainClubId,
        p_user_id: userId,
      },
    },
    {
      functionName: "mark_game_notification_read_v1",
      args: {
        p_notification_id: attentionId,
        p_user_id: userId,
      },
    },
    {
      functionName: "mark_notification_read_v1",
      args: {
        p_notification_id: attentionId,
        p_user_id: userId,
      },
    },
  ];

  for (const attempt of rpcAttempts) {
    try {
      const { error } = await supabase.rpc(attempt.functionName, attempt.args);
      if (!error) return;
    } catch {
      // Try the next known notification/attention write shape.
    }
  }

  if (!attentionId) return;

  const now = new Date().toISOString();
  const updateAttempts: Record<string, unknown>[] = [
    {
      read_at: now,
      opened_at: now,
      dismissed_at: now,
      is_read: true,
      status: "read",
    },
    { read_at: now, is_read: true },
    { opened_at: now, status: "read" },
    { dismissed_at: now, status: "dismissed" },
    { status: "read" },
    { is_read: true },
  ];
  const tableNames = ["game_notifications", "notifications", "user_notifications"];

  for (const tableName of tableNames) {
    for (const patch of updateAttempts) {
      try {
        const { error } = await supabase
          .from(tableName)
          .update(patch)
          .eq("id", attentionId);

        if (!error) return;
      } catch {
        // Continue trying the remaining table/column combinations.
      }
    }
  }
}


type OverviewNotificationMatchRow = {
  user_notification_id?: number | string | null;
  notification_id?: number | string | null;
  id?: number | string | null;
  title?: string | null;
  message?: string | null;
  type_code?: string | null;
  source?: string | null;
  preference_group?: string | null;
  status?: string | null;
  metadata?: Record<string, unknown> | null;
  action_url?: string | null;
  href?: string | null;
  target_url?: string | null;
  route?: string | null;
  url?: string | null;
};

function getOverviewNotificationMetadataValues(
  row: OverviewNotificationMatchRow,
): string[] {
  const metadata = row.metadata && typeof row.metadata === "object" ? row.metadata : null;
  if (!metadata) return [];

  const keys = [
    "attention_key",
    "attentionKey",
    "race_id",
    "raceId",
    "stage_id",
    "stageId",
    "related_id",
    "relatedId",
    "target_id",
    "targetId",
  ];

  return keys
    .map((key) => metadata[key])
    .filter((value): value is string => typeof value === "string" && value.trim().length > 0);
}

function getOverviewNotificationActionUrl(row: OverviewNotificationMatchRow): string | null {
  const metadata = row.metadata && typeof row.metadata === "object" ? row.metadata : null;
  const metadataUrl = metadata
    ? (metadata.action_url ?? metadata.actionUrl ?? metadata.href ?? metadata.target_url ?? metadata.targetUrl)
    : null;

  const value =
    row.action_url ??
    row.href ??
    row.target_url ??
    row.route ??
    row.url ??
    metadataUrl ??
    null;

  return typeof value === "string" && value.trim().length > 0 ? value : null;
}

function getOverviewNotificationDismissalKeysFromRow(
  row: OverviewNotificationMatchRow,
): string[] {
  const keys = new Set<string>();
  const actionUrl = getOverviewNotificationActionUrl(row);
  const hrefKey = normalizeOverviewAttentionHref(actionUrl);
  if (hrefKey && isSpecificOverviewAttentionHrefKey(hrefKey)) keys.add(`href:${hrefKey}`);

  for (const rawId of [
    row.user_notification_id,
    row.notification_id,
    row.id,
    ...getOverviewNotificationMetadataValues(row),
  ]) {
    const idKey = normalizeOverviewAttentionMatchValue(rawId);
    if (idKey) keys.add(`id:${idKey}`);
  }

  // Only title/message are specific enough for cross-dismissal.
  // Do not use type_code/source/preference_group, because they are category-wide.
  for (const rawText of [
    row.title,
    row.message,
    `${row.title ?? ""} ${row.message ?? ""}`,
  ]) {
    const labelKey = normalizeOverviewAttentionMatchValue(rawText);
    if (labelKey && labelKey.length >= 8) keys.add(`label:${labelKey}`);

    const semanticKey = buildOverviewAttentionSemanticKey(rawText);
    if (semanticKey) keys.add(semanticKey);
  }

  return Array.from(keys);
}

function doOverviewAttentionKeyListsOverlap(
  left: Iterable<string>,
  right: Iterable<string>,
): boolean {
  const rightSet = right instanceof Set ? right : new Set(right);
  for (const key of left) {
    if (rightSet.has(key)) return true;
  }
  return false;
}

async function markMatchingUnreadNotificationsReadForAttention(
  alert: AlertItem,
): Promise<number> {
  const attentionKeys = getAttentionDismissalKeysFromAlert(alert);
  if (attentionKeys.length === 0) return 0;

  try {
    const { data, error } = await supabase.rpc("get_my_notifications", {
      p_status: "unread",
      p_page: 1,
      p_page_size: 500,
    });

    if (error) {
      console.warn("Could not load unread notifications for attention sync:", error.message);
      return 0;
    }

    const rows = asArray<OverviewNotificationMatchRow>(data);
    let markedCount = 0;

    for (const row of rows) {
      const notificationKeys = getOverviewNotificationDismissalKeysFromRow(row);
      if (!doOverviewAttentionKeyListsOverlap(attentionKeys, notificationKeys)) continue;

      const userNotificationId = row.user_notification_id;
      if (userNotificationId === null || userNotificationId === undefined) continue;

      const { data: marked, error: markError } = await supabase.rpc(
        "mark_my_notification_read",
        {
          p_user_notification_id: userNotificationId,
        },
      );

      if (markError) {
        console.warn("Could not mark matching notification read:", markError.message);
        continue;
      }

      if (marked === true) markedCount += 1;
    }

    return markedCount;
  } catch (err) {
    console.warn("Attention-to-notification sync failed:", err);
    return 0;
  }
}

function normalizeOverviewSquadPulse(value: unknown): SquadPulse | null {
  const safe = asObject<Record<string, unknown>>(value, {});
  if (Object.keys(safe).length === 0) return null;

  return {
    fitness: asNumber(safe.fitness, 0),
    morale: asNumber(safe.morale, 0),
    readiness: asNumber(safe.readiness, 0),
    form: asString(safe.form, "+0"),
    availableRiders: asNumber(safe.availableRiders ?? safe.available_riders, 0),
    injured: asNumber(safe.injured, 0),
    sick: asNumber(safe.sick, 0),
    notFullyFit: asNumber(safe.notFullyFit ?? safe.not_fully_fit, 0),
    expiringContracts: asNumber(
      safe.expiringContracts ?? safe.expiring_contracts,
      0,
    ),
  };
}

async function loadOverviewSquadPulse(
  mainClubId: string | null,
): Promise<SquadPulse | null> {
  if (!mainClubId) return null;

  try {
    const { data, error } = await supabase.rpc("get_overview_squad_pulse_v1", {
      p_club_id: mainClubId,
    });

    if (error) {
      console.warn("Could not load overview squad pulse:", error.message);
      return null;
    }

    return normalizeOverviewSquadPulse(data);
  } catch (err) {
    console.warn("Overview squad pulse lookup failed:", err);
    return null;
  }
}

function normalizeOverviewSeasonSnapshot(
  value: unknown,
): OverviewSeasonSnapshot {
  const safe = asObject<Record<string, unknown>>(value, {});

  return {
    races: asNumber(safe.races, 0),
    stages: asNumber(safe.stages, 0),
    internationalPoints: asNumber(
      safe.internationalPoints ?? safe.international_points,
      0,
    ),
    wins: asNumber(safe.wins, 0),
    podiums: asNumber(safe.podiums, 0),
    top10s: asNumber(safe.top10s ?? safe.top10, 0),
    jerseys: asNumber(safe.jerseys, 0),
    bestGc:
      safe.bestGc === null || safe.best_gc === null
        ? null
        : asNumber(safe.bestGc ?? safe.best_gc, 0) || null,
  };
}

async function loadOverviewSeasonSnapshot(
  mainClubId: string | null,
  seasonYear: number,
): Promise<OverviewSeasonSnapshot | null> {
  if (!mainClubId) return null;

  try {
    const { data, error } = await supabase.rpc(
      "get_overview_season_snapshot_v1",
      {
        p_club_id: mainClubId,
        p_season_year: seasonYear,
      },
    );

    if (error) {
      console.warn("Could not load overview season snapshot:", error.message);
      return null;
    }

    return normalizeOverviewSeasonSnapshot(data);
  } catch (err) {
    console.warn("Overview season snapshot lookup failed:", err);
    return null;
  }
}


function getAttentionSearchText(alertOrLabel: AlertItem | string): string {
  if (typeof alertOrLabel === "string") {
    return normalizeOverviewAttentionMatchValue(alertOrLabel);
  }

  return normalizeOverviewAttentionMatchValue(
    `${alertOrLabel.label} ${alertOrLabel.status ?? ""} ${alertOrLabel.deadlineLabel ?? ""} ${alertOrLabel.typeCode ?? ""}`,
  );
}

function shouldShowAttentionItem(alert: AlertItem): boolean {
  const text = getAttentionSearchText(alert);
  const status = normalizeOverviewAttentionMatchValue(alert.status ?? "");

  if (status === "expired" || status === "closed" || status === "resolved") {
    return false;
  }

  // Once a deadline has passed and the item becomes "locked", the manager
  // can no longer change it, so it should leave the attention tray.
  if (
    /\blocked\b/.test(text) &&
    !/\block soon\b/.test(text) &&
    !/\block reminder\b/.test(text)
  ) {
    return false;
  }

  if (
    text.includes("deadline passed") ||
    text.includes("window closed") ||
    text.includes("no longer editable") ||
    text.includes("cannot be changed")
  ) {
    return false;
  }

  return true;
}


function getAttentionDateOnly(value?: string | null): string | null {
  if (!value) return null;
  const match = /^(\d{4}-\d{2}-\d{2})/.exec(value.trim());
  return match?.[1] ?? null;
}

function getAttentionHrefUuid(value?: string | null): string | null {
  if (!value) return null;
  const match = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i.exec(
    value,
  );
  return match?.[0]?.toLowerCase() ?? null;
}

function isRaceRelatedPriorityAction(alert: AlertItem): boolean {
  const text = getAttentionSearchText(alert);
  const topic = getOverviewAttentionTopic(text);

  return Boolean(
    alert.raceId ||
      alert.stageId ||
      alert.racePreparationId ||
      topic === "race_plan" ||
      topic === "stage_plan" ||
      topic === "race_application" ||
      /\b(race|stage)\b/.test(text),
  );
}

function isCompletedPriorityNotificationType(value?: string | null): boolean {
  const typeCode = (value ?? "").trim().toUpperCase();
  if (!typeCode) return false;

  const completedTypes = new Set([
    "SPONSOR_DEAL_SIGNED",
    "INFRASTRUCTURE_UPGRADE_COMPLETED",
    "INFRASTRUCTURE_ASSET_DELIVERED",
    "TRANSFER_OFFER_REJECTED",
    "TRANSFER_COMPLETED",
    "FREE_AGENT_SIGNED",
    "SCOUT_REPORT_COMPLETED",
  ]);

  return (
    completedTypes.has(typeCode) ||
    /_(COMPLETED|DELIVERED|RESULT|RESULTS)$/.test(typeCode)
  );
}

/**
 * Priority actions means exactly: items the manager can still do something about.
 * Historical/results/completed information is kept in News/Notifications, not here.
 */
function shouldShowPriorityActionItem(
  alert: AlertItem,
  currentGameDate?: string | null,
): boolean {
  if (!shouldShowAttentionItem(alert)) return false;
  if (alert.actionable === false) return false;
  if (isCompletedPriorityNotificationType(alert.typeCode)) return false;

  const text = getAttentionSearchText(alert);
  const status = normalizeOverviewAttentionMatchValue(alert.status ?? "");

  if (
    [
      "completed",
      "done",
      "finished",
      "signed",
      "delivered",
      "rejected",
      "declined",
      "withdrawn",
      "cancelled",
      "canceled",
      "expired",
      "closed",
      "resolved",
    ].includes(status)
  ) {
    return false;
  }

  if (
    /\b(stage result|race result|final result|results available|report completed|scout report completed|transfer completed|free agent signed|deal signed|upgrade completed|asset delivered|completed successfully|has been completed|race finished|stage finished)\b/.test(
      text,
    )
  ) {
    return false;
  }

  const currentDate = getAttentionDateOnly(currentGameDate);
  const deadlineDate = getAttentionDateOnly(alert.deadlineAt);

  if (currentDate && deadlineDate && isDateBefore(deadlineDate, currentDate)) {
    return false;
  }

  const eventDate = getAttentionDateOnly(alert.eventDate);
  if (
    currentDate &&
    eventDate &&
    isRaceRelatedPriorityAction(alert) &&
    isDateBefore(eventDate, currentDate)
  ) {
    return false;
  }

  return true;
}

/**
 * Final live-state validation for race/stage Priority actions.
 * It removes actions tied to races/stages that are already finished, cancelled,
 * or whose relevant game date is in the past.
 */
async function filterOverviewPriorityActions(
  items: AlertItem[],
): Promise<AlertItem[]> {
  const currentGameDate = await loadCurrentGameDateOnly();
  const candidates = items.filter((item) =>
    shouldShowPriorityActionItem(item, currentGameDate),
  );

  if (!currentGameDate || candidates.length === 0) {
    return candidates;
  }

  const raceCandidates = candidates.filter(isRaceRelatedPriorityAction);
  if (raceCandidates.length === 0) return candidates;

  const possibleIds = Array.from(
    new Set(
      raceCandidates
        .flatMap((item) => [
          item.raceId,
          item.stageId,
          item.racePreparationId,
          getAttentionHrefUuid(item.href),
        ])
        .filter((value): value is string => Boolean(value)),
    ),
  );

  if (possibleIds.length === 0) return candidates;

  try {
    const [preparationResult, stageResult] = await Promise.all([
      supabase
        .from("race_preparations")
        .select("id, race_id, status, startlist_status")
        .in("id", possibleIds),
      supabase
        .from("race_stages")
        .select("id, race_id, stage_date")
        .in("id", possibleIds),
    ]);

    const preparations =
      preparationResult.error
        ? []
        : asArray<Record<string, unknown>>(preparationResult.data);
    const stages =
      stageResult.error ? [] : asArray<Record<string, unknown>>(stageResult.data);

    const raceIdByPreparationId = new Map(
      preparations.map((row) => [
        asString(row.id, "").toLowerCase(),
        asString(row.race_id, "").toLowerCase(),
      ]),
    );
    const stageById = new Map(
      stages.map((row) => [asString(row.id, "").toLowerCase(), row]),
    );

    const raceIds = Array.from(
      new Set(
        [
          ...possibleIds,
          ...raceCandidates.map((item) => item.raceId ?? ""),
          ...preparations.map((row) => asString(row.race_id, "")),
          ...stages.map((row) => asString(row.race_id, "")),
        ]
          .map((value) => value.toLowerCase())
          .filter(Boolean),
      ),
    );

    const raceResult =
      raceIds.length > 0
        ? await supabase
            .from("races")
            .select("id, start_date, end_date, status")
            .in("id", raceIds)
        : { data: [], error: null };

    const races =
      raceResult.error ? [] : asArray<Record<string, unknown>>(raceResult.data);
    const raceById = new Map(
      races.map((row) => [asString(row.id, "").toLowerCase(), row]),
    );

    return candidates.filter((item) => {
      if (!isRaceRelatedPriorityAction(item)) return true;

      const hrefUuid = getAttentionHrefUuid(item.href);
      const explicitStageId = item.stageId?.toLowerCase() ?? null;
      const possibleStageId =
        explicitStageId ??
        (hrefUuid && stageById.has(hrefUuid) ? hrefUuid : null);
      const stage = possibleStageId ? stageById.get(possibleStageId) : undefined;
      const stageDate = getAttentionDateOnly(
        stage ? asString(stage.stage_date, "") : null,
      );

      if (stageDate && isDateBefore(stageDate, currentGameDate)) {
        return false;
      }

      const explicitPreparationId =
        item.racePreparationId?.toLowerCase() ?? null;
      const possiblePreparationId =
        explicitPreparationId ??
        (hrefUuid && raceIdByPreparationId.has(hrefUuid) ? hrefUuid : null);

      const linkedRaceId =
        item.raceId?.toLowerCase() ??
        (possiblePreparationId
          ? raceIdByPreparationId.get(possiblePreparationId)
          : undefined) ??
        (stage ? asString(stage.race_id, "").toLowerCase() : undefined) ??
        (hrefUuid && raceById.has(hrefUuid) ? hrefUuid : undefined);

      if (!linkedRaceId) return true;

      const race = raceById.get(linkedRaceId);
      if (!race) return true;

      const raceStatus = asString(race.status, "");
      if (
        isFinishedRaceStatusForOverview(raceStatus) ||
        isCancelledRaceStatusForOverview(raceStatus)
      ) {
        return false;
      }

      const endDate = getAttentionDateOnly(
        asString(race.end_date ?? race.start_date, ""),
      );

      if (endDate && isDateBefore(endDate, currentGameDate)) {
        return false;
      }

      return true;
    });
  } catch (err) {
    console.warn("Priority action live-state validation failed:", err);
    return candidates;
  }
}

function formatAttentionDateLabel(value?: string): string | null {
  if (!value) return null;

  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(value.trim());

  if (!match) return value;

  const monthIndex = Number(match[2]) - 1;
  const day = match[3];
  const months = [
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  ];

  return `${months[monthIndex] ?? match[2]} ${day}`;
}

function getAttentionDeadlineLabel(alert: AlertItem): string {
  const text = getAttentionSearchText(alert);
  const explicitLabel = alert.deadlineLabel?.trim();

  if (explicitLabel) return explicitLabel;

  const dateLabel = formatAttentionDateLabel(alert.deadlineAt);

  if (dateLabel) {
    if (
      text.includes("deadline") ||
      text.includes("lock soon") ||
      text.includes("missing") ||
      text.includes("stage plan") ||
      text.includes("race plan")
    ) {
      return `Due ${dateLabel}`;
    }

    return `Until ${dateLabel}`;
  }

  if (text.includes("is today") || text.includes("today")) return "Due today";
  if (text.includes("tomorrow")) return "Due tomorrow";
  if (text.includes("deadline soon") || text.includes("lock soon")) return "Deadline";
  if (text.includes("missing")) return "Missing";
  if (text.includes("open") || text.includes("opened")) return "Open now";
  if (text.includes("review") || text.includes("result")) return "Review";
  if (text.includes("injured") || text.includes("sick") || text.includes("health")) return "Medical";

  if (alert.level === "danger") return "Urgent";
  if (alert.level === "warning") return "Action";
  if (alert.level === "success") return "Done";

  return "Info";
}

function getAttentionActionLabel(label: string) {
  const value = label.toLowerCase();

  if (value.includes("stage plan locked")) return "Closed setup";
  if (value.includes("stage plan missing")) return "Missing setup";
  if (value.includes("stage plans lock soon") || value.includes("stage plan lock soon")) {
    return "Stage deadline";
  }
  if (value.includes("stage plans open") || value.includes("stage plan open")) {
    return "Stage setup";
  }
  if (value.includes("stage plan")) return "Stage setup";

  if (value.includes("race plan deadline")) return "Race deadline";
  if (value.includes("race plan open")) return "Race entry";
  if (value.includes("race plan")) return "Race planning";

  if (value.includes("race result") || value.includes("stage result")) return "Results review";
  if (value.includes("application")) return "Applications";
  if (value.includes("contract")) return "Contracts";
  if (value.includes("equipment") || value.includes("repair")) return "Equipment";
  if (value.includes("scout")) return "Scouting";
  if (value.includes("finance") || value.includes("loan")) return "Finance";
  if (value.includes("sick") || value.includes("injured") || value.includes("health")) {
    return "Medical";
  }

  return "Review";
}

function getAttentionTone(alert: AlertItem): AttentionTone {
  if (alert.tone) return alert.tone;

  const text = getAttentionSearchText(alert);

  if (alert.level === "danger" || text.includes("missing") || text.includes("injured")) {
    return "danger";
  }

  if (
    text.includes("deadline") ||
    text.includes("lock soon") ||
    text.includes("due today") ||
    text.includes("sick")
  ) {
    return "warning";
  }

  if (text.includes("result") || text.includes("review")) return "violet";
  if (text.includes("finance") || text.includes("contract") || text.includes("sponsor")) {
    return "success";
  }

  if (alert.level === "success") return "success";
  if (alert.level === "warning") return "warning";

  return "info";
}

function getAttentionIcon(alert: AlertItem): string {
  if (alert.icon) return alert.icon;

  const text = getAttentionSearchText(alert);

  if (text.includes("race plan deadline")) return "📅";
  if (text.includes("race plan")) return "📋";
  if (text.includes("stage plan missing")) return "!";
  if (text.includes("stage plans lock soon") || text.includes("stage plan lock soon")) return "🚩";
  if (text.includes("stage plan")) return "🗺";
  if (text.includes("result") || text.includes("review")) return "🏁";
  if (text.includes("application")) return "✉";
  if (text.includes("contract") || text.includes("sponsor")) return "✍";
  if (text.includes("equipment") || text.includes("repair")) return "⚙";
  if (text.includes("scout")) return "⌕";
  if (text.includes("finance") || text.includes("loan")) return "$";
  if (text.includes("sick") || text.includes("injured") || text.includes("health")) return "+";

  switch (alert.level) {
    case "danger":
      return "!";
    case "warning":
      return "!";
    case "success":
      return "✓";
    case "info":
    default:
      return "i";
  }
}

function getAttentionBubbleClasses(tone: AttentionTone) {
  switch (tone) {
    case "danger":
      return "border-red-200 bg-white text-red-700 shadow-slate-200/70";
    case "warning":
      return "border-amber-200 bg-white text-amber-800 shadow-slate-200/70";
    case "success":
      return "border-emerald-200 bg-white text-emerald-700 shadow-slate-200/70";
    case "violet":
      return "border-violet-200 bg-white text-violet-700 shadow-slate-200/70";
    case "info":
    default:
      return "border-sky-200 bg-white text-sky-700 shadow-slate-200/70";
  }
}

function getAttentionBubbleIconClasses(tone: AttentionTone) {
  switch (tone) {
    case "danger":
      return "bg-red-600 text-white ring-red-100";
    case "warning":
      return "bg-amber-500 text-white ring-amber-100";
    case "success":
      return "bg-emerald-600 text-white ring-emerald-100";
    case "violet":
      return "bg-violet-600 text-white ring-violet-100";
    case "info":
    default:
      return "bg-sky-600 text-white ring-sky-100";
  }
}

function getAttentionBadgeClasses(tone: AttentionTone) {
  switch (tone) {
    case "danger":
      return "bg-red-100 text-red-700 ring-red-200";
    case "warning":
      return "bg-amber-100 text-amber-800 ring-amber-200";
    case "success":
      return "bg-emerald-100 text-emerald-700 ring-emerald-200";
    case "violet":
      return "bg-violet-100 text-violet-700 ring-violet-200";
    case "info":
    default:
      return "bg-sky-100 text-sky-700 ring-sky-200";
  }
}

/**
 * getAlertClasses
 * Returns Tailwind classes for the soft alert card surface.
 */
function getAlertClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "border-red-200 bg-red-50 text-red-800";
    case "warning":
      return "border-amber-200 bg-amber-50 text-amber-900";
    case "success":
      return "border-emerald-200 bg-emerald-50 text-emerald-800";
    case "info":
    default:
      return "border-sky-200 bg-sky-50 text-sky-800";
  }
}

function getAlertIconClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "bg-red-600 text-white shadow-red-100";
    case "warning":
      return "bg-amber-500 text-white shadow-amber-100";
    case "success":
      return "bg-emerald-600 text-white shadow-emerald-100";
    case "info":
    default:
      return "bg-sky-600 text-white shadow-sky-100";
  }
}

function getAlertBadgeClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "bg-red-100 text-red-700";
    case "warning":
      return "bg-amber-100 text-amber-800";
    case "success":
      return "bg-emerald-100 text-emerald-700";
    case "info":
    default:
      return "bg-sky-100 text-sky-700";
  }
}

function getAlertIcon(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "!";
    case "warning":
      return "⏱";
    case "success":
      return "✓";
    case "info":
    default:
      return "i";
  }
}

function getAlertLevelLabel(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "Urgent";
    case "warning":
      return "Soon";
    case "success":
      return "Done";
    case "info":
    default:
      return "Info";
  }
}

function splitAttentionLabel(label: string): { title: string; detail: string | null } {
  const normalized = label.trim().replace(/\s+/g, " ");
  const separatorIndex = normalized.indexOf(":");

  if (separatorIndex <= 0 || separatorIndex >= normalized.length - 1) {
    return {
      title: normalized || "Attention item",
      detail: null,
    };
  }

  return {
    title: normalized.slice(0, separatorIndex).trim(),
    detail: normalized.slice(separatorIndex + 1).trim() || null,
  };
}

function getAlertDotClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "bg-red-500";
    case "warning":
      return "bg-amber-500";
    case "success":
      return "bg-emerald-500";
    case "info":
    default:
      return "bg-sky-500";
  }
}

function getAlertCompactBorderClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "border-l-red-400";
    case "warning":
      return "border-l-amber-400";
    case "success":
      return "border-l-emerald-400";
    case "info":
    default:
      return "border-l-sky-400";
  }
}

function getAlertBubbleClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "border-red-200 bg-red-50 text-red-700 shadow-red-100/70";
    case "warning":
      return "border-amber-200 bg-amber-50 text-amber-800 shadow-amber-100/70";
    case "success":
      return "border-emerald-200 bg-emerald-50 text-emerald-700 shadow-emerald-100/70";
    case "info":
    default:
      return "border-sky-200 bg-sky-50 text-sky-700 shadow-sky-100/70";
  }
}

function getAlertBubbleIconClasses(level: AlertLevel) {
  switch (level) {
    case "danger":
      return "bg-red-600 text-white ring-red-100";
    case "warning":
      return "bg-amber-500 text-white ring-amber-100";
    case "success":
      return "bg-emerald-600 text-white ring-emerald-100";
    case "info":
    default:
      return "bg-sky-600 text-white ring-sky-100";
  }
}

function AttentionBubbleItem({
  alert,
  onOpen,
}: {
  alert: AlertItem;
  onOpen?: (alert: AlertItem) => void;
}) {
  const [expanded, setExpanded] = React.useState(false);
  const { title, detail } = splitAttentionLabel(alert.label);
  const displayTitle = detail ?? title;
  const contextLabel = detail ? title : "Click to expand";
  const actionLabel = getAttentionActionLabel(alert.label);
  const tone = getAttentionTone(alert);
  const attentionIcon = getAttentionIcon(alert);
  const deadlineLabel = getAttentionDeadlineLabel(alert);

  const handleOpenClick = (event: React.MouseEvent<HTMLAnchorElement>) => {
    event.preventDefault();
    event.stopPropagation();

    onOpen?.(alert);

    if (alert.href) {
      window.location.href = alert.href;
    }
  };

  return (
    <div
      className={cn(
        "relative h-11 shrink-0 snap-start transition-[width] duration-200 ease-out",
        expanded ? "w-[352px]" : "w-[194px]",
      )}
    >
      <button
        type="button"
        aria-expanded={expanded}
        title={alert.label}
        onClick={() => setExpanded((value) => !value)}
        className={cn(
          "group flex h-11 w-full items-center overflow-hidden rounded-full border text-left shadow-sm transition duration-150 hover:-translate-y-0.5 hover:shadow-md focus:outline-none focus:ring-2 focus:ring-slate-300 focus:ring-offset-2",
          expanded ? "px-2.5 pr-20" : "px-2.5 pr-3",
          getAttentionBubbleClasses(tone),
        )}
      >
        <span
          className={cn(
            "relative flex h-7 w-7 shrink-0 items-center justify-center rounded-full text-[10px] font-black ring-4",
            getAttentionBubbleIconClasses(tone),
          )}
        >
          {attentionIcon}
          <span className="absolute -right-0.5 -top-0.5 h-2 w-2 rounded-full border-2 border-white bg-current" />
        </span>

        <span className="ml-2 min-w-0 flex-1">
          <span className="block truncate text-xs font-black leading-4 text-slate-950">
            {actionLabel}
          </span>
          <span className="block truncate text-[10px] font-semibold leading-3 text-slate-500">
            {expanded ? contextLabel : displayTitle}
          </span>
        </span>
      </button>

      {expanded ? (
        <div className="pointer-events-none absolute right-1.5 top-1/2 flex -translate-y-1/2 items-center gap-1.5">
          <span
            className={cn(
              "rounded-full px-2 py-1 text-[9px] font-black uppercase tracking-wide shadow-sm ring-1",
              getAttentionBadgeClasses(tone),
            )}
          >
            {deadlineLabel}
          </span>
          {alert.href ? (
            <a
              href={alert.href}
              title={`Open ${actionLabel}`}
              className="pointer-events-auto flex h-8 w-8 items-center justify-center rounded-full bg-white text-xs font-black text-slate-600 shadow-sm ring-1 ring-slate-200 transition hover:bg-slate-950 hover:text-white"
              onClick={handleOpenClick}
            >
              →
            </a>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}

function AttentionBubbleSlider({
  alerts,
  onOpen,
}: {
  alerts: AlertItem[];
  onOpen?: (alert: AlertItem) => void;
}) {
  const visibleAlerts = alerts.filter(shouldShowAttentionItem);

  if (visibleAlerts.length === 0) {
    return (
      <div className="inline-flex h-10 items-center rounded-full border border-emerald-200 bg-emerald-50 px-4 text-xs font-semibold text-emerald-700">
        All clear — no urgent tasks right now.
      </div>
    );
  }

  return (
    <div className="flex w-full snap-x snap-mandatory items-center gap-2 overflow-x-auto overscroll-x-contain scroll-smooth px-1 pb-1 [scrollbar-width:thin]">
      {visibleAlerts.map((alert) => (
        <AttentionBubbleItem key={alert.id} alert={alert} onOpen={onOpen} />
      ))}
    </div>
  );
}


const STAFF_BRIEFING_ROLES: StaffBriefingRole[] = [
  {
    key: "head-coach",
    roleType: "head_coach",
    label: "Head Coach",
    skills: [
      { key: "expertise", label: "Training" },
      { key: "efficiency", label: "Recovery Planning" },
      { key: "potential", label: "Youth Development" },
    ],
  },
  {
    key: "sports-director",
    roleType: "sport_director",
    label: "Sports Director",
    skills: [
      { key: "expertise", label: "Tactics" },
      { key: "efficiency", label: "Organization" },
      { key: "leadership", label: "Motivation" },
    ],
  },
  {
    key: "team-doctor",
    roleType: "team_doctor",
    label: "Team Doctor",
    skills: [
      { key: "expertise", label: "Recovery" },
      { key: "experience", label: "Diagnosis" },
      { key: "efficiency", label: "Prevention" },
    ],
  },
  {
    key: "chief-mechanic",
    roleType: "mechanic",
    label: "Chief Mechanic",
    skills: [
      { key: "expertise", label: "Setup" },
      { key: "efficiency", label: "Reliability" },
      { key: "experience", label: "Experience" },
    ],
  },
  {
    key: "scout",
    roleType: "scout_analyst",
    label: "Scout",
    skills: [
      { key: "expertise", label: "Evaluation" },
      { key: "efficiency", label: "Accuracy" },
      { key: "experience", label: "Network" },
    ],
  },
];

/**
 * A mobile Overview section applies its saved visibility during React's first
 * render. This prevents the large load-time jump caused by the previous
 * MutationObserver + animation-frame collapse enhancer.
 */
function MobileOverviewSection({
  sectionId, title, defaultCollapsed = false, children,
}: {
  sectionId: string;
  title: string;
  defaultCollapsed?: boolean;
  children: React.ReactNode;
}) {
  const storageKey = `ppm-overview-mobile-section-v2:${sectionId}`;
  const [collapsed, setCollapsed] = React.useState(() => {
    if (typeof window === "undefined") return defaultCollapsed;
    try {
      const saved = window.localStorage.getItem(storageKey);
      return saved === null ? defaultCollapsed : saved === "collapsed";
    } catch {
      return defaultCollapsed;
    }
  });

  const toggle = () => {
    const next = !collapsed;
    try {
      window.localStorage.setItem(storageKey, next ? "collapsed" : "expanded");
    } catch {
      // Browser storage is optional, not a prerequisite for interaction.
    }
    setCollapsed(next);
  };

  return (
    <section className="relative min-w-0" data-ppm-native-overview-section={sectionId}>
      <button
        type="button"
        onClick={toggle}
        aria-expanded={!collapsed}
        aria-controls={`ppm-overview-panel-${sectionId}`}
        aria-label={`${collapsed ? "Expand" : "Collapse"} ${title}`}
        className={collapsed
          ? "flex min-h-[48px] w-full items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-left text-sm font-semibold text-slate-950 shadow-sm md:hidden"
          : "absolute right-3 top-3 z-10 flex h-11 w-11 items-center justify-center rounded-full border border-slate-200 bg-white text-slate-700 shadow-sm md:hidden"}
      >
        <span className={collapsed ? "min-w-0 flex-1 truncate" : "sr-only"}>{title}</span>
        <span aria-hidden="true" className="shrink-0 text-lg">{collapsed ? "+" : "−"}</span>
      </button>
      <div id={`ppm-overview-panel-${sectionId}`} className={collapsed ? "hidden md:block" : ""}>
        {children}
      </div>
    </section>
  );
}

function StaffBriefingCentre({
  clubId,
  inboxUnread,
  notificationsUnread,
  coinBalance,
  coinBalanceLoading,
  refreshing,
}: {
  clubId: string | null;
  inboxUnread: number;
  notificationsUnread: number;
  coinBalance: number | null;
  coinBalanceLoading: boolean;
  refreshing: boolean;
}) {
  const { t } = useTranslation("overview");
  const [overviewRows, setOverviewRows] = React.useState<StaffAdvisoryOverviewRow[]>([]);
  const [staffLoading, setStaffLoading] = React.useState(true);
  const [staffError, setStaffError] = React.useState<string | null>(null);

  const [assignRole, setAssignRole] = React.useState<StaffBriefingRole | null>(null);
  const [eligibleStaff, setEligibleStaff] = React.useState<StaffBriefingMember[]>([]);
  const [eligibleStaffLoading, setEligibleStaffLoading] = React.useState(false);
  const [selectedStaffId, setSelectedStaffId] = React.useState<string>("");
  const [quote, setQuote] = React.useState<StaffAdvisoryQuoteRow | null>(null);
  const [quoteLoading, setQuoteLoading] = React.useState(false);
  const [activationLoading, setActivationLoading] = React.useState(false);
  const [assignError, setAssignError] = React.useState<string | null>(null);
  const [pausedRenewalRole, setPausedRenewalRole] = React.useState<StaffBriefingRole | null>(null);
  const [pausedRenewalQuote, setPausedRenewalQuote] = React.useState<StaffAdvisoryRoleRenewalQuoteRow | null>(null);
  const [pausedRenewalQuoteLoading, setPausedRenewalQuoteLoading] = React.useState(false);
  const [pausedRenewalLoading, setPausedRenewalLoading] = React.useState(false);
  const [pausedRenewalError, setPausedRenewalError] = React.useState<string | null>(null);
  const [advisoryInfoOpen, setAdvisoryInfoOpen] = React.useState(false);
  const advisoryInfoHoverTimer = React.useRef<number | null>(null);

  const openAdvisoryInfoAfterDelay = React.useCallback(() => {
    if (advisoryInfoHoverTimer.current !== null) {
      window.clearTimeout(advisoryInfoHoverTimer.current);
    }

    advisoryInfoHoverTimer.current = window.setTimeout(() => {
      setAdvisoryInfoOpen(true);
      advisoryInfoHoverTimer.current = null;
    }, 3000);
  }, []);

  const cancelAdvisoryInfoDelay = React.useCallback(() => {
    if (advisoryInfoHoverTimer.current !== null) {
      window.clearTimeout(advisoryInfoHoverTimer.current);
      advisoryInfoHoverTimer.current = null;
    }
  }, []);

  React.useEffect(() => {
    return () => {
      if (advisoryInfoHoverTimer.current !== null) {
        window.clearTimeout(advisoryInfoHoverTimer.current);
      }
    };
  }, []);

const formatAdvisoryGameDate = React.useCallback((value: string | null) => {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;

  const monthKeys = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
  ] as const;
  const monthKey = monthKeys[date.getUTCMonth()] ?? "Jan";
  const season = date.getUTCFullYear() - 1999;

  if (season < 1) return value;

  return t("staffBriefing.gameDate", {
    season,
    day: date.getUTCDate(),
    month: t(`months.${monthKey}`),
  });
}, [t]);

const getAdvisoryGameDaysRemaining = React.useCallback(
  (seconds: number | null | undefined) =>
    Math.max(0, Math.ceil(Number(seconds ?? 0) / 86_400)),
  [],
);

  const loadOverview = React.useCallback(async () => {
    if (!clubId) {
      setOverviewRows([]);
      setStaffLoading(false);
      return;
    }

    setStaffLoading(true);
    setStaffError(null);

    try {
      const { data, error } = await supabase.rpc(
        "staff_advisory_get_overview_v2",
        { p_club_id: clubId },
      );

      if (error) throw error;

      setOverviewRows(asArray<StaffAdvisoryOverviewRow>(data));
    } catch (err) {
      console.warn("Could not load Staff Advisory overview:", err);
      setOverviewRows([]);
      setStaffError("Staff Advisory details are temporarily unavailable.");
    } finally {
      setStaffLoading(false);
    }
  }, [clubId]);

  React.useEffect(() => {
    void loadOverview();
  }, [loadOverview]);

  const overviewByRole = React.useMemo(() => {
    const map = new Map<string, StaffAdvisoryOverviewRow>();

    for (const row of overviewRows) {
      map.set(row.role_type, row);
    }

    return map;
  }, [overviewRows]);

  async function openAssignAdvisor(role: StaffBriefingRole, preferredStaffId?: string | null) {
    if (!clubId) return;

    setAssignRole(role);
    setEligibleStaff([]);
    setEligibleStaffLoading(true);
    setSelectedStaffId(preferredStaffId ?? "");
    setQuote(null);
    setAssignError(null);

    try {
      const { data, error } = await supabase.rpc(
        "get_club_staff_with_current_assignments",
        { p_club_id: clubId },
      );

      if (error) throw error;

      const matching = asArray<StaffBriefingMember>(data).filter(
        (member) =>
          member.is_active !== false &&
          member.role_type === role.roleType,
      );

      setEligibleStaff(matching);

      const nextSelected =
        preferredStaffId && matching.some((member) => member.id === preferredStaffId)
          ? preferredStaffId
          : matching[0]?.id ?? "";

      setSelectedStaffId(nextSelected);

      if (nextSelected) {
        await loadQuote(nextSelected);
      }
    } catch (err) {
      console.warn("Could not load eligible advisors:", err);
      setAssignError(
        err instanceof Error ? err.message : t("staffBriefing.couldNotLoadStaff"),
      );
    } finally {
      setEligibleStaffLoading(false);
    }
  }

  async function loadQuote(staffId: string) {
    if (!clubId || !staffId) {
      setQuote(null);
      return;
    }

    setQuoteLoading(true);
    setQuote(null);
    setAssignError(null);

    try {
      const { data, error } = await supabase.rpc("staff_advisory_quote_v2", {
        p_club_id: clubId,
        p_staff_id: staffId,
      });

      if (error) throw error;

      const nextQuote = asArray<StaffAdvisoryQuoteRow>(data)[0] ?? null;
      setQuote(nextQuote);
    } catch (err) {
      setAssignError(
        err instanceof Error ? err.message : t("staffBriefing.couldNotLoadQuote"),
      );
    } finally {
      setQuoteLoading(false);
    }
  }

  async function handleAdvisorSelection(staffId: string) {
    setSelectedStaffId(staffId);
    await loadQuote(staffId);
  }

  async function confirmAdvisorActivation() {
    if (!clubId || !selectedStaffId || !quote) return;

    if ((coinBalance ?? 0) < quote.coin_price) {
      setAssignError(
        t("staffBriefing.notEnoughCoins", { required: quote.coin_price, balance: coinBalance ?? 0 }),
      );
      return;
    }

    setActivationLoading(true);
    setAssignError(null);

    try {
      const idempotencyKey =
        typeof crypto !== "undefined" && typeof crypto.randomUUID === "function"
          ? crypto.randomUUID()
          : `staff-advisory-${selectedStaffId}-${Date.now()}`;

      const { data, error } = await supabase.functions.invoke(
        "staff-advisory-activate",
        {
          body: {
            clubId,
            staffId: selectedStaffId,
            idempotencyKey,
          },
        },
      );

      if (error) {
        let detailedMessage =
          error.message || t("staffBriefing.activationFailed");

        try {
          const context = (error as { context?: Response }).context;

          if (context && typeof context.clone === "function") {
            const responseBody = await context.clone().json().catch(() => null) as {
              error?: unknown;
              details?: unknown;
              hint?: unknown;
              code?: unknown;
            } | null;

            const parts = [
              responseBody?.error,
              responseBody?.details,
              responseBody?.hint,
              responseBody?.code ? `Code: ${responseBody.code}` : null,
            ]
              .filter(
                (value) =>
                  value !== null &&
                  value !== undefined &&
                  String(value).trim() !== "",
              )
              .map((value) => String(value));

            if (parts.length > 0) {
              detailedMessage = parts.join(" · ");
            }
          }
        } catch (contextError) {
          console.warn(
            "Could not read Staff Advisory Edge Function error body:",
            contextError,
          );
        }

        console.error("Staff Advisory activation failed:", error);
        throw new Error(detailedMessage);
      }

      const responseError =
        data && typeof data === "object" && "error" in data
          ? String((data as { error?: unknown }).error ?? "")
          : "";

      if (responseError) {
        throw new Error(responseError);
      }

      setAssignRole(null);
      setEligibleStaff([]);
      setSelectedStaffId("");
      setQuote(null);
      await loadOverview();
    } catch (err) {
      setAssignError(
        err instanceof Error ? err.message : t("staffBriefing.couldNotActivate"),
      );
    } finally {
      setActivationLoading(false);
    }
  }

  async function openPausedRoleRenewal(role: StaffBriefingRole) {
  if (!clubId) return;

  setPausedRenewalRole(role);
  setPausedRenewalQuote(null);
  setPausedRenewalError(null);
  setPausedRenewalQuoteLoading(true);

  try {
    const { data, error } = await supabase.rpc(
      "staff_advisory_get_role_renewal_quote_v2",
      {
        p_club_id: clubId,
        p_role_type: role.roleType,
      },
    );

    if (error) throw error;

    setPausedRenewalQuote(
      asArray<StaffAdvisoryRoleRenewalQuoteRow>(data)[0] ?? null,
    );
  } catch (err) {
    console.warn("Could not load paused Staff Advisory renewal quote:", err);
    setPausedRenewalError(
      err instanceof Error
        ? err.message
        : t("staffBriefing.couldNotLoadRenewalQuote"),
    );
  } finally {
    setPausedRenewalQuoteLoading(false);
  }
}

async function confirmPausedRoleRenewal() {
  if (!clubId || !pausedRenewalRole || !pausedRenewalQuote) return;

  if ((coinBalance ?? 0) < pausedRenewalQuote.coin_price) {
    setPausedRenewalError(
      t("staffBriefing.notEnoughCoins", {
        required: pausedRenewalQuote.coin_price,
        balance: coinBalance ?? 0,
      }),
    );
    return;
  }

  setPausedRenewalLoading(true);
  setPausedRenewalError(null);

  try {
    const idempotencyKey =
      typeof crypto !== "undefined" && typeof crypto.randomUUID === "function"
        ? crypto.randomUUID()
        : `staff-advisory-role-renewal-${pausedRenewalRole.roleType}-${Date.now()}`;

    const { error } = await supabase.rpc(
      "staff_advisory_renew_my_role_v1",
      {
        p_club_id: clubId,
        p_role_type: pausedRenewalRole.roleType,
        p_idempotency_key: idempotencyKey,
      },
    );

    if (error) throw error;

    setPausedRenewalRole(null);
    setPausedRenewalQuote(null);
    await loadOverview();
  } catch (err) {
    console.warn("Could not renew paused Staff Advisory entitlement:", err);
    setPausedRenewalError(
      err instanceof Error
        ? err.message
        : t("staffBriefing.couldNotRenewPaused"),
    );
  } finally {
    setPausedRenewalLoading(false);
  }
}

  const staffBriefingRoleLabels: Record<StaffBriefingRole["roleType"], string> = {
    head_coach: t("staffBriefing.roles.headCoach"),
    sport_director: t("staffBriefing.roles.sportsDirector"),
    team_doctor: t("staffBriefing.roles.teamDoctor"),
    mechanic: t("staffBriefing.roles.chiefMechanic"),
    scout_analyst: t("staffBriefing.roles.scout"),
  };

  return (
    <Card className="border-slate-200/80 bg-white p-4 shadow-sm">
      <div className="flex flex-col gap-3 lg:flex-row lg:items-start lg:justify-between">
        <div className="min-w-0">
          <div className="relative flex items-center gap-2">
            <h2 className="text-xl font-semibold tracking-tight text-slate-950">
              {t("staffBriefing.title")}
            </h2>

            <button
              type="button"
              aria-label={t("staffBriefing.whatProvidesAria")}
              aria-expanded={advisoryInfoOpen}
              onMouseEnter={openAdvisoryInfoAfterDelay}
              onMouseLeave={cancelAdvisoryInfoDelay}
              onFocus={() => setAdvisoryInfoOpen(true)}
              onBlur={(event) => {
                const nextTarget = event.relatedTarget as Node | null;
                if (!event.currentTarget.parentElement?.contains(nextTarget)) {
                  setAdvisoryInfoOpen(false);
                }
              }}
              onClick={() => {
                cancelAdvisoryInfoDelay();
                setAdvisoryInfoOpen((current) => !current);
              }}
              className="inline-flex h-6 w-6 items-center justify-center rounded-full border border-slate-300 bg-white text-[12px] font-semibold text-slate-600 transition hover:border-slate-400 hover:bg-slate-50"
            >
              i
            </button>

            {refreshing || staffLoading ? (
              <span
                className="inline-flex h-2 w-2 rounded-full bg-sky-500"
                title={t("staffBriefing.refreshing")}
              />
            ) : null}

            {advisoryInfoOpen ? (
              <div
                role="dialog"
                aria-label={t("staffBriefing.infoAria")}
                onMouseEnter={cancelAdvisoryInfoDelay}
                onMouseLeave={() => setAdvisoryInfoOpen(false)}
                className="absolute left-0 top-8 z-[70] w-[min(560px,calc(100vw-2rem))] rounded-2xl border border-slate-200 bg-white p-4 shadow-2xl"
              >
                <div className="flex items-start justify-between gap-3">
                  <div>
                    <div className="text-sm font-semibold text-slate-950">
                      {t("staffBriefing.infoTitle")}
                    </div>
                    <p className="mt-1 text-[11px] leading-5 text-slate-500">
                      {t("staffBriefing.infoIntro")}
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={() => setAdvisoryInfoOpen(false)}
                    className="inline-flex h-7 items-center rounded-lg border border-slate-200 px-2 text-[10px] font-semibold text-slate-600 hover:bg-slate-50"
                  >
                    {t("staffBriefing.close")}
                  </button>
                </div>

                <div className="mt-3 max-h-[360px] overflow-y-auto pr-1">
                  <div className="rounded-xl bg-slate-50 p-3">
                    <div className="text-[11px] font-semibold text-slate-900">
                      {t("staffBriefing.withoutTitle")}
                    </div>
                    <p className="mt-1 text-[10px] leading-5 text-slate-600">
                      {t("staffBriefing.withoutText")}
                    </p>
                  </div>

                  <div className="mt-3 rounded-xl border border-slate-200 p-3">
                    <div className="text-[11px] font-semibold text-slate-900">
                      {t("staffBriefing.withTitle")}
                    </div>
                    <p className="mt-1 text-[10px] leading-5 text-slate-600">
                      {t("staffBriefing.withText")}
                    </p>
                  </div>

                  <div className="mt-3 space-y-2">
                    <div className="rounded-xl border border-slate-200 px-3 py-2.5">
                      <div className="text-[11px] font-semibold text-slate-900">{t("staffBriefing.roles.headCoach")}</div>
                      <div className="mt-1 text-[10px] leading-5 text-slate-600">
                        {t("staffBriefing.roleInfo.headCoach")}
                      </div>
                    </div>

                    <div className="rounded-xl border border-slate-200 px-3 py-2.5">
                      <div className="text-[11px] font-semibold text-slate-900">{t("staffBriefing.roles.sportsDirector")}</div>
                      <div className="mt-1 text-[10px] leading-5 text-slate-600">
                        {t("staffBriefing.roleInfo.sportsDirector")}
                      </div>
                    </div>

                    <div className="rounded-xl border border-slate-200 px-3 py-2.5">
                      <div className="text-[11px] font-semibold text-slate-900">{t("staffBriefing.roles.teamDoctor")}</div>
                      <div className="mt-1 text-[10px] leading-5 text-slate-600">
                        {t("staffBriefing.roleInfo.teamDoctor")}
                      </div>
                    </div>

                    <div className="rounded-xl border border-slate-200 px-3 py-2.5">
                      <div className="text-[11px] font-semibold text-slate-900">{t("staffBriefing.roles.chiefMechanic")}</div>
                      <div className="mt-1 text-[10px] leading-5 text-slate-600">
                        {t("staffBriefing.roleInfo.chiefMechanic")}
                      </div>
                    </div>

                    <div className="rounded-xl border border-slate-200 px-3 py-2.5">
                      <div className="text-[11px] font-semibold text-slate-900">{t("staffBriefing.roles.scout")}</div>
                      <div className="mt-1 text-[10px] leading-5 text-slate-600">
                        {t("staffBriefing.roleInfo.scout")}
                      </div>
                    </div>
                  </div>

                  <div className="mt-3 rounded-xl bg-amber-50 p-3">
                    <div className="text-[11px] font-semibold text-amber-900">
                      {t("staffBriefing.neverLocksTitle")}
                    </div>
                    <p className="mt-1 text-[10px] leading-5 text-amber-800">
                      {t("staffBriefing.neverLocksText")}
                    </p>
                  </div>
                </div>
              </div>
            ) : null}
          </div>
          <p className="mt-1 text-xs leading-5 text-slate-500">
            {t("staffBriefing.subtitle")}
          </p>
        </div>

        <div className="flex shrink-0 flex-wrap items-center gap-2">
          <a
            href="#/dashboard/inbox"
            className="inline-flex h-8 items-center gap-1.5 rounded-full border border-slate-200 bg-white px-3 text-[11px] font-semibold text-slate-700 transition hover:bg-slate-50"
          >
            {t("staffBriefing.inbox")}
            <span className="inline-flex min-w-[20px] items-center justify-center rounded-full bg-slate-100 px-1.5 py-0.5 text-[10px] font-semibold text-slate-700">
              {inboxUnread}
            </span>
          </a>
          <a
            href="#/dashboard/notifications"
            className="inline-flex h-8 items-center gap-1.5 rounded-full border border-slate-200 bg-white px-3 text-[11px] font-semibold text-slate-700 transition hover:bg-slate-50"
          >
            {t("staffBriefing.notifications")}
            <span className="inline-flex min-w-[20px] items-center justify-center rounded-full bg-slate-100 px-1.5 py-0.5 text-[10px] font-semibold text-slate-700">
              {notificationsUnread}
            </span>
          </a>
          <a
            href="#/dashboard/staff"
            className="inline-flex h-8 items-center rounded-full bg-slate-950 px-3.5 text-[11px] font-semibold text-white transition hover:bg-slate-800"
          >
            {t("staffBriefing.manageStaff")}
          </a>
        </div>
      </div>

      {staffError ? (
        <div className="mt-4 rounded-2xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm font-medium text-amber-800">
          {staffError}
        </div>
      ) : null}

      <div className="mt-4 grid grid-cols-1 gap-2.5 md:grid-cols-2 xl:grid-cols-5">
        {STAFF_BRIEFING_ROLES.map((role) => {
          const row = overviewByRole.get(role.roleType);
          const status = row?.advisory_status ?? "no_staff";
          const hasAdvisor =
            Boolean(row?.advisor_staff_id) &&
            (status === "active" || status === "resumed" || status === "expired");
          const isRunningAdvisory = status === "active" || status === "resumed";
          const remainingDays = getAdvisoryGameDaysRemaining(
            row?.remaining_game_seconds,
          );

          const advisorStatMap: Record<StaffBriefingSkillKey, number> = {
            expertise: Number(row?.advisor_expertise ?? 0),
            experience: Number(row?.advisor_experience ?? 0),
            potential: Number(row?.advisor_potential ?? 0),
            leadership: Number(row?.advisor_leadership ?? 0),
            efficiency: Number(row?.advisor_efficiency ?? 0),
            loyalty: Number(row?.advisor_loyalty ?? 0),
          };

          const countryCode =
            row?.advisor_country_code?.trim().toUpperCase() ?? "";

          const advisorNotificationCount = Math.max(
            0,
            Number(row?.advisor_notification_count ?? 0),
          );

          const hasAdvisorNotifications =
            hasAdvisor && advisorNotificationCount > 0;

          return (
            <div
              key={role.key}
              className={`flex min-h-[180px] flex-col rounded-2xl border p-3.5 shadow-sm transition ${
                status === "paused"
                  ? "border-amber-200 bg-amber-50/40"
                  : status === "no_staff"
                    ? "border-slate-200 bg-slate-50 text-slate-400"
                    : "border-slate-200 bg-white hover:border-slate-300"
              }`}
            >
              <div className="flex items-start justify-between gap-3">
                <div>
                  <div
                    className={`text-[13px] font-semibold ${
                      status === "no_staff" ? "text-slate-500" : "text-slate-950"
                    }`}
                  >
                    {staffBriefingRoleLabels[role.roleType]}
                  </div>

                  {hasAdvisor ? (
                    <div className="mt-2 flex min-w-0 items-center gap-2">
                      {countryCode ? (
                        <img
                          src={getCountryFlagUrl(countryCode)}
                          alt={`${countryCode} flag`}
                          title={countryCode}
                          className="h-3.5 w-5 shrink-0 rounded-[2px] object-cover ring-1 ring-slate-200"
                          loading="lazy"
                        />
                      ) : (
                        <div className="h-3.5 w-5 shrink-0 rounded-[2px] bg-slate-100 ring-1 ring-slate-200" />
                      )}

                      <span className="truncate text-[13px] font-medium text-slate-900">
                        {row?.advisor_staff_name ?? "Advisor"}
                      </span>
                    </div>
                  ) : (
                    <div className="mt-2 text-[12px] font-medium text-slate-800">
                      {status === "paused"
                      ? t("staffBriefing.roleVacant")
                      : status === "unassigned"
                        ? t("staffBriefing.noAdvisor")
                        : t("staffBriefing.noStaff")}
                    </div>
                  )}
                </div>

                {hasAdvisor ? (
                  hasAdvisorNotifications ? (
                    <a
                      href={`#/dashboard/notifications?advisor_staff_id=${encodeURIComponent(row?.advisor_staff_id ?? "")}&advisor_role=${encodeURIComponent(role.roleType)}&mode=advisor`}
                      title={`Show advisor notifications from ${row?.advisor_staff_name ?? staffBriefingRoleLabels[role.roleType]}`}
                      aria-label={`Show advisor notifications from ${row?.advisor_staff_name ?? staffBriefingRoleLabels[role.roleType]}`}
                      className="inline-flex h-7 min-w-[30px] items-center justify-center rounded-lg bg-red-500 px-2 text-[11px] font-semibold text-white transition hover:bg-red-600"
                    >
                      {advisorNotificationCount}
                    </a>
                  ) : (
                    <span
                      title="Advisor notifications: 0"
                      aria-label="Advisor notifications: 0"
                      className="inline-flex h-7 min-w-[30px] items-center justify-center rounded-lg bg-slate-100 px-2 text-[11px] font-semibold text-slate-500"
                    >
                      0
                    </span>
                  )
                ) : null}
              </div>

              {staffLoading ? (
                <div className="mt-5 space-y-3">
                  <div className="h-5 w-2/3 animate-pulse rounded-full bg-slate-200" />
                  <div className="h-4 w-full animate-pulse rounded-full bg-slate-100" />
                  <div className="h-4 w-5/6 animate-pulse rounded-full bg-slate-100" />
                </div>
              ) : status === "paused" ? (
              <>
                <div className="mt-3 text-[11px] leading-4.5 text-slate-600">
                  {t("staffBriefing.pausedVacant")}
                </div>

                <div className="mt-3 rounded-xl border border-amber-200 bg-amber-50 px-3 py-2.5">
                  <div className="text-[11px] font-semibold text-amber-800">
                    {t("staffBriefing.paused")}
                  </div>
                  <div className="mt-1 text-sm font-semibold tabular-nums text-slate-950">
                    {t("staffBriefing.paidDaysRemaining", { count: remainingDays })}
                  </div>
                </div>

                <div className="mt-auto flex flex-wrap items-center gap-2 pt-3">
                  <a
                    href="#/dashboard/staff"
                    className="inline-flex h-8 items-center rounded-lg border border-slate-300 bg-white px-3 text-[11px] font-semibold text-slate-700 transition hover:bg-slate-50"
                  >
                    {t("staffBriefing.manageStaff")}
                  </a>
                  <button
                    type="button"
                    onClick={() => void openPausedRoleRenewal(role)}
                    className="inline-flex h-8 items-center rounded-lg bg-slate-950 px-3 text-[11px] font-semibold text-white transition hover:bg-slate-800"
                  >
                    {t("staffBriefing.extendPaidTime")}
                  </button>
                </div>
              </>
            ) : status === "no_staff" ? (
                <>
                  <div className="mt-3 text-[11px] leading-4.5 text-slate-500">
                    {t("staffBriefing.hireRole", {
                      role: staffBriefingRoleLabels[role.roleType].toLowerCase(),
                    })}
                  </div>
                  <div className="mt-auto pt-3 text-[11px] font-medium text-slate-400">
                    {t("staffBriefing.advisoryUnavailable")}
                  </div>
                </>
              ) : status === "unassigned" ? (
                <>
                  <div className="mt-3 text-[11px] leading-4.5 text-slate-500">
                    {row?.eligible_staff_count === 1
                      ? "1 eligible staff member is available for advisory support."
                      : `${row?.eligible_staff_count ?? 0} eligible staff members are available for advisory support.`}
                  </div>

                  <button
                    type="button"
                    onClick={() => void openAssignAdvisor(role)}
                    className="mt-auto inline-flex h-8 self-start items-center rounded-lg bg-slate-950 px-3 text-[11px] font-semibold text-white transition hover:bg-slate-800"
                  >
                    {t("staffBriefing.assignAdvisor")}
                  </button>
                </>
              ) : hasAdvisor ? (
                <>
                  <div className="mt-3 rounded-xl bg-slate-50 px-3 py-2.5">
                    <div className="flex items-center justify-between gap-3">
                      <span className="text-[11px] font-medium text-slate-500">
                        {t("staffBriefing.advisorRating")}
                      </span>
                      <span className="text-lg font-semibold tabular-nums text-slate-950">
                        {Math.round(
                          role.skills.reduce(
                            (total, skill) => total + advisorStatMap[skill.key],
                            0,
                          ) / Math.max(role.skills.length, 1),
                        )}
                      </span>
                    </div>
                  </div>

                  <div className="mt-auto flex items-end justify-between gap-2 pt-3">
                    <div className="text-[10px] font-medium leading-4">
                      <div
                        className={
                          isRunningAdvisory ? "text-emerald-700" : "text-amber-700"
                        }
                      >
                        {status === "resumed"
                          ? t("staffBriefing.resumed")
                          : status === "active"
                            ? t("staffBriefing.active")
                            : t("staffBriefing.expired")}
                      </div>
                      <div className="text-slate-500">
                        {isRunningAdvisory
                          ? t("staffBriefing.daysRemaining", { count: remainingDays })
                          : `${t("staffBriefing.expiredAt")} ${formatAdvisoryGameDate(row?.advisory_expires_at ?? null)}`}
                      </div>
                      {status === "resumed" ? (
                        <div className="mt-1 max-w-[150px] text-[9px] leading-3 text-emerald-700">
                          {t("staffBriefing.resumedForReplacement")}
                        </div>
                      ) : null}
                    </div>

                    <button
                      type="button"
                      onClick={() =>
                        void openAssignAdvisor(role, row?.advisor_staff_id ?? null)
                      }
                      className="inline-flex h-8 shrink-0 items-center rounded-lg border border-slate-300 bg-white px-3 text-[11px] font-semibold text-slate-700 transition hover:bg-slate-50"
                    >
                      {t("staffBriefing.renew")}
                    </button>
                  </div>
                </>
              ) : null}
            </div>
          );
        })}
      </div>

      {assignRole ? (
        <div className="fixed inset-0 z-[80] flex items-center justify-center bg-slate-950/50 p-4">
          <div className="w-full max-w-xl rounded-2xl bg-white p-5 shadow-2xl">
            <div className="flex items-start justify-between gap-4">
              <div>
                <div className="text-xl font-semibold tracking-tight text-slate-950">
                  {quote?.is_renewal
                    ? t("staffBriefing.renewAdvisor")
                    : t("staffBriefing.assignAdvisor")}
                </div>
                <div className="mt-1 text-sm text-slate-500">
                  {staffBriefingRoleLabels[assignRole.roleType]}
                </div>
              </div>

              <button
                type="button"
                onClick={() => {
                  if (activationLoading) return;
                  setAssignRole(null);
                  setQuote(null);
                  setAssignError(null);
                }}
                className="inline-flex h-8 items-center rounded-lg border border-slate-200 bg-white px-3 text-[11px] font-semibold text-slate-600 transition hover:bg-slate-50"
              >
                {t("staffBriefing.close")}
              </button>
            </div>

            {eligibleStaffLoading ? (
              <div className="mt-4 text-sm text-slate-500">{t("staffBriefing.loadingEligible")}</div>
            ) : eligibleStaff.length > 0 ? (
              <div className="mt-5">
                <label className="text-sm font-medium text-slate-800">
                  {t("staffBriefing.staffMember")}
                </label>
                <select
                  value={selectedStaffId}
                  onChange={(event) => void handleAdvisorSelection(event.target.value)}
                  disabled={activationLoading}
                  className="mt-2 h-10 w-full rounded-xl border border-slate-300 bg-white px-3 text-sm text-slate-800 outline-none transition focus:border-slate-500"
                >
                  {eligibleStaff.map((staff) => (
                    <option key={staff.id} value={staff.id}>
                      {staff.staff_name}
                    </option>
                  ))}
                </select>
              </div>
            ) : (
              <div className="mt-4 rounded-xl bg-slate-50 px-3 py-3 text-sm text-slate-500">
                {t("staffBriefing.noEligible")}
              </div>
            )}

            {quoteLoading ? (
              <div className="mt-4 text-sm text-slate-500">{t("staffBriefing.loadingQuote")}</div>
            ) : quote ? (
              <div className="mt-5 rounded-2xl border border-slate-200 bg-slate-50 p-3">
                <div className="space-y-2">
                  {[
                    [t("staffBriefing.price"), t("staffBriefing.coins", { count: quote.coin_price })],
                    [t("staffBriefing.duration"), t("staffBriefing.gameMonths", { count: quote.duration_game_months })],
                    [t("staffBriefing.newExpiry"), formatAdvisoryGameDate(quote.proposed_expires_at)],
                    [t("staffBriefing.automaticRenewal"), t("staffBriefing.no")],
                    [t("staffBriefing.coinBalance"), coinBalanceLoading ? "…" : String(coinBalance ?? 0)],
                  ].map(([label, value]) => (
                    <div
                      key={label}
                      className="flex items-center justify-between gap-4 rounded-xl bg-white px-3 py-2"
                    >
                      <span className="text-sm text-slate-500">{label}</span>
                      <span className="text-sm font-semibold text-slate-950">
                        {value}
                      </span>
                    </div>
                  ))}
                </div>
              </div>
            ) : null}

            {assignError ? (
              <div className="mt-4 rounded-xl border border-red-200 bg-red-50 px-3 py-2 text-xs font-medium text-red-700">
                {assignError}
              </div>
            ) : null}

            <div className="mt-5 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => {
                  if (activationLoading) return;
                  setAssignRole(null);
                  setQuote(null);
                  setAssignError(null);
                }}
                className="inline-flex h-9 items-center rounded-lg border border-slate-300 bg-white px-4 text-[12px] font-semibold text-slate-700 transition hover:bg-slate-50"
              >
                {t("staffBriefing.cancel")}
              </button>
              <button
                type="button"
                onClick={() => void confirmAdvisorActivation()}
                disabled={
                  activationLoading ||
                  quoteLoading ||
                  !quote ||
                  !selectedStaffId ||
                  (coinBalance ?? 0) < (quote?.coin_price ?? Number.POSITIVE_INFINITY)
                }
                className="inline-flex h-9 items-center rounded-lg bg-slate-950 px-4 text-[12px] font-semibold text-white transition hover:bg-slate-800 disabled:cursor-not-allowed disabled:opacity-40"
              >
                {activationLoading
                  ? t("staffBriefing.activating")
                  : quote?.is_renewal
                    ? t("staffBriefing.renewForCoins", { count: quote.coin_price })
                    : quote
                      ? t("staffBriefing.assignForCoins", { count: quote.coin_price })
                      : t("staffBriefing.assign")}
              </button>
            </div>
          </div>
        </div>
      ) : null}

      {pausedRenewalRole ? (
        <div className="fixed inset-0 z-[85] flex items-center justify-center bg-slate-950/50 p-4">
          <div className="w-full max-w-lg rounded-2xl bg-white p-5 shadow-2xl">
            <div className="flex items-start justify-between gap-4">
              <div>
                <div className="text-xl font-semibold tracking-tight text-slate-950">
                  {t("staffBriefing.renewPausedAdvisor")}
                </div>
                <div className="mt-1 text-sm text-slate-500">
                  {staffBriefingRoleLabels[pausedRenewalRole.roleType]}
                </div>
              </div>
              <button
                type="button"
                onClick={() => {
                  if (pausedRenewalLoading) return;
                  setPausedRenewalRole(null);
                  setPausedRenewalQuote(null);
                  setPausedRenewalError(null);
                }}
                className="inline-flex h-8 items-center rounded-lg border border-slate-200 bg-white px-3 text-[11px] font-semibold text-slate-600 transition hover:bg-slate-50"
              >
                {t("staffBriefing.close")}
              </button>
            </div>

            <div className="mt-4 rounded-xl border border-amber-200 bg-amber-50 px-3 py-3 text-sm leading-5 text-amber-900">
              {pausedRenewalQuote
                ? t("staffBriefing.pausedRenewIntro", {
                    months: pausedRenewalQuote.duration_game_months,
                    coins: pausedRenewalQuote.coin_price,
                  })
                : t("staffBriefing.pausedRenewIntroGeneric")}
            </div>

            {pausedRenewalQuoteLoading ? (
              <div className="mt-4 text-sm text-slate-500">
                {t("staffBriefing.loadingQuote")}
              </div>
            ) : pausedRenewalQuote ? (
              <div className="mt-4 rounded-2xl border border-slate-200 bg-slate-50 p-3">
                <div className="space-y-2">
                  {[
                    [t("staffBriefing.price"), t("staffBriefing.coins", { count: pausedRenewalQuote.coin_price })],
                    [
                      t("staffBriefing.remainingPaidTime"),
                      t("staffBriefing.paidDaysRemaining", {
                        count: Math.max(0, Math.ceil(Number(pausedRenewalQuote.remaining_paid_game_seconds) / 86_400)),
                      }),
                    ],
                    [t("staffBriefing.duration"), t("staffBriefing.gameMonths", { count: pausedRenewalQuote.duration_game_months })],
                    [
                      t("staffBriefing.paidTimeAfterRenewal"),
                      t("staffBriefing.paidDaysRemaining", {
                        count: Math.max(
                          0,
                          Math.ceil(
                            Number(pausedRenewalQuote.proposed_remaining_paid_game_seconds) /
                              86_400,
                          ),
                        ),
                      }),
                    ],
                    [t("staffBriefing.automaticRenewal"), t("staffBriefing.no")],
                    [t("staffBriefing.coinBalance"), coinBalanceLoading ? "…" : String(coinBalance ?? 0)],
                  ].map(([label, value]) => (
                    <div
                      key={label}
                      className="flex items-center justify-between gap-4 rounded-xl bg-white px-3 py-2"
                    >
                      <span className="text-sm text-slate-500">{label}</span>
                      <span className="text-right text-sm font-semibold text-slate-950">{value}</span>
                    </div>
                  ))}
                </div>
              </div>
            ) : null}

            {pausedRenewalError ? (
              <div className="mt-4 rounded-xl border border-red-200 bg-red-50 px-3 py-2 text-xs font-medium text-red-700">
                {pausedRenewalError}
              </div>
            ) : null}

            <div className="mt-5 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => {
                  if (pausedRenewalLoading) return;
                  setPausedRenewalRole(null);
                  setPausedRenewalQuote(null);
                  setPausedRenewalError(null);
                }}
                className="inline-flex h-9 items-center rounded-lg border border-slate-300 bg-white px-4 text-[12px] font-semibold text-slate-700 transition hover:bg-slate-50"
              >
                {t("staffBriefing.cancel")}
              </button>
              <button
                type="button"
                onClick={() => void confirmPausedRoleRenewal()}
                disabled={
                  pausedRenewalLoading ||
                  pausedRenewalQuoteLoading ||
                  !pausedRenewalQuote ||
                  (coinBalance ?? 0) <
                    (pausedRenewalQuote?.coin_price ?? Number.POSITIVE_INFINITY)
                }
                className="inline-flex h-9 items-center rounded-lg bg-slate-950 px-4 text-[12px] font-semibold text-white transition hover:bg-slate-800 disabled:cursor-not-allowed disabled:opacity-40"
              >
                {pausedRenewalLoading
                  ? t("staffBriefing.renewing")
                  : pausedRenewalQuote
                    ? t("staffBriefing.confirmPausedRenewal", {
                        months: pausedRenewalQuote.duration_game_months,
                        coins: pausedRenewalQuote.coin_price,
                      })
                    : t("staffBriefing.renew")}
              </button>
            </div>
          </div>
        </div>
      ) : null}
    </Card>
  );
}



function openPremiumPage() {
  window.location.hash = "#/dashboard/pro";
}

function PremiumFeatureGate({
  isPremium,
  loading,
  title,
  description,
  children,
}: {
  isPremium: boolean;
  loading: boolean;
  title: string;
  description: string;
  children: React.ReactNode;
}) {
  if (loading) {
    return (
      <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
        <div className="flex min-h-[80px] animate-pulse items-center gap-3">
          <div className="h-7 w-20 rounded-full bg-slate-100" />
          <div className="min-w-0 flex-1">
            <div className="h-4 w-40 rounded bg-slate-100" />
            <div className="mt-2 h-3 w-64 max-w-full rounded bg-slate-50" />
          </div>
        </div>
      </div>
    );
  }

  if (isPremium) {
    return <>{children}</>;
  }

  return (
    <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="flex min-h-[112px] flex-col justify-center gap-4 px-4 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-5">
        <div className="min-w-0">
          <div className="flex flex-wrap items-center gap-2">
            <span className="inline-flex items-center gap-1 rounded-full border border-amber-200 bg-amber-50 px-2 py-0.5 text-[10px] font-semibold uppercase tracking-[0.12em] text-amber-700">
              <span aria-hidden="true">🔒</span>
              Premium
            </span>
            <h3 className="text-sm font-semibold text-slate-800">{title}</h3>
          </div>

          <p className="mt-2 max-w-2xl text-sm leading-5 text-slate-500">
            {description}
          </p>
        </div>

        <button
          type="button"
          onClick={openPremiumPage}
          className="shrink-0 self-start rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-slate-700 shadow-sm transition hover:border-slate-400 hover:bg-slate-50 sm:self-auto"
        >
          Unlock with Premium
        </button>
      </div>
    </div>
  );
}


/**
 * getFeedAccent
 * Returns Tailwind background classes for a feed item icon.
 */
function getFeedAccent(level: FeedLevel) {
  switch (level) {
    case "finance":
      return "bg-emerald-500";
    case "training":
      return "bg-violet-500";
    case "infrastructure":
      return "bg-cyan-600";
    case "medical":
      return "bg-red-500";
    case "inbox":
      return "bg-rose-500";
    case "sponsor":
      return "bg-yellow-500";
    case "system":
    default:
      return "bg-slate-500";
  }
}

/**
 * getFeedIcon
 * Returns a simple text icon for a feed item.
 */
function getFeedIcon(level: FeedLevel) {
  switch (level) {
    case "finance":
      return "$";
    case "training":
      return "TC";
    case "infrastructure":
      return "IF";
    case "medical":
      return "+";
    case "inbox":
      return "IN";
    case "sponsor":
      return "SP";
    case "system":
    default:
      return "•";
  }
}

/**
 * getRiskTextClass
 * Returns text color class for liquidation risk.
 */
function getRiskTextClass(risk: string) {
  const normalized = risk.trim().toLowerCase();

  if (normalized === "high" || normalized === "critical") return "text-red-600";
  if (normalized === "medium" || normalized === "moderate")
    return "text-yellow-600";
  if (normalized === "low") return "text-emerald-600";

  return "text-slate-900";
}

/**
 * formatNextRepayment
 * Formats next repayment amount and game date.
 */
function formatNextRepayment(debt: EmergencyDebtHealth) {
  const hasAmount = debt.nextRepaymentAmount > 0;
  const hasDate =
    debt.nextRepaymentDateLabel &&
    debt.nextRepaymentDateLabel !== "No repayment scheduled";

  if (hasAmount && hasDate) {
    return `${formatCurrency(debt.nextRepaymentAmount)} on ${debt.nextRepaymentDateLabel}`;
  }

  if (hasAmount) return formatCurrency(debt.nextRepaymentAmount);
  if (hasDate) return debt.nextRepaymentDateLabel;

  return "No repayment scheduled";
}

/**
 * Card
 * Basic rounded card wrapper with border and shadow.
 */
function Card({
  children,
  className,
  ...props
}: React.HTMLAttributes<HTMLDivElement> & {
  children: React.ReactNode;
  className?: string;
}) {
  return (
    <div
      {...props}
      className={cn(
        "ui-modern-card rounded-2xl border border-slate-200 bg-white shadow-sm",
        className,
      )}
    >
      {children}
    </div>
  );
}

/**
 * SectionTitle
 * Standard section title with optional subtitle.
 */
function SectionTitle({
  title,
  subtitle,
}: {
  title: string;
  subtitle?: string;
}) {
  return (
    <div className="ui-modern-section-title flex items-start justify-between gap-4">
      <div>
        <h3 className="text-base font-semibold text-slate-900">{title}</h3>
        {subtitle ? (
          <p className="mt-1 text-sm text-slate-500">{subtitle}</p>
        ) : null}
      </div>
    </div>
  );
}

/**
 * SectionEmptyState
 * Generic empty state panel for a section.
 */
function SectionEmptyState({
  title,
  description,
}: {
  title: string;
  description: string;
}) {
  return (
    <div className="mt-5 rounded-xl border border-dashed border-slate-300 bg-slate-50 p-6">
      <div className="text-sm font-semibold text-slate-700">{title}</div>
      <div className="mt-1 text-sm text-slate-500">{description}</div>
    </div>
  );
}

/**
 * KpiCard
 * Shows a single KPI metric.
 */
function KpiCard({ item }: { item: KpiItem }) {
  return (
    <Card className="p-4">
      <div className="text-xs font-medium uppercase tracking-wide text-slate-500">
        {item.label}
      </div>
      <div className="mt-2 text-2xl font-bold text-slate-900">{item.value}</div>
      <div className="mt-2 text-sm text-slate-500">{item.hint}</div>
      {item.trend ? (
        <div className="mt-3 text-xs font-medium text-slate-700">
          {item.trend}
        </div>
      ) : null}
    </Card>
  );
}

/**
 * ProgressMetric
 * Horizontal progress indicator used for squad metrics.
 */
function ProgressMetric({
  label,
  value,
  colorClass,
}: {
  label: string;
  value: number;
  colorClass: string;
}) {
  return (
    <div>
      <div className="mb-2 flex items-center justify-between text-sm">
        <span className="font-medium text-slate-700">{label}</span>
        <span className="font-semibold text-slate-900">{value}%</span>
      </div>
      <div className="h-2 overflow-hidden rounded-full bg-slate-100">
        <div
          className={cn("h-full rounded-full", colorClass)}
          style={{ width: `${Math.max(0, Math.min(100, value))}%` }}
        />
      </div>
    </div>
  );
}

/**
 * SmallStat
 * Compact statistic row used across cards.
 */
function SmallStat({
  label,
  value,
  valueClassName,
}: {
  label: string;
  value: string | number;
  valueClassName?: string;
}) {
  return (
    <div className="flex items-center justify-between gap-4 rounded-xl border border-slate-200 bg-slate-50 px-3 py-2">
      <span className="text-sm text-slate-600">{label}</span>
      <span
        className={cn(
          "text-right text-sm font-semibold text-slate-900",
          valueClassName,
        )}
      >
        {value}
      </span>
    </div>
  );
}

/**
 * TransactionSummaryRow
 * Compact row for top incomes, costs, and debt movement display.
 */
function TransactionSummaryRow({ item }: { item: TransactionSummaryItem }) {
  return (
    <div className="flex items-center justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50 px-3 py-2">
      <span className="min-w-0 truncate text-sm text-slate-600">
        {item.label}
      </span>
      <span
        className={cn(
          "whitespace-nowrap text-sm font-semibold",
          item.amount >= 0 ? "text-emerald-600" : "text-red-600",
        )}
      >
        {formatSignedCurrency(item.amount)}
      </span>
    </div>
  );
}

/**
 * OperationCard
 * Card for a single active operation.
 */
function OperationCard({ item }: { item: OperationItem }) {
  const hasMetrics = Array.isArray(item.metrics) && item.metrics.length > 0;

  return (
    <Card className="p-4">
      <div className="flex items-start justify-between gap-3">
        <div>
          <div className="text-base font-semibold text-slate-900">
            {item.title}
          </div>
          <div className="mt-1 text-sm text-slate-500">{item.summary}</div>
        </div>
        <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-semibold text-slate-700">
          {item.status}
        </span>
      </div>

      {hasMetrics ? (
        <div className="mt-4 space-y-2">
          {item.metrics.map((metric) => (
            <div
              key={metric.label}
              className="flex items-center justify-between text-sm"
            >
              <span className="text-slate-500">{metric.label}</span>
              <span className="font-medium text-slate-900">{metric.value}</span>
            </div>
          ))}
        </div>
      ) : (
        <div className="mt-4 rounded-xl border border-dashed border-slate-200 bg-slate-50 px-3 py-3 text-sm text-slate-500">
          No detailed metrics available.
        </div>
      )}

      {item.href ? (
        <a
          href={item.href}
          className="mt-4 inline-flex items-center text-sm font-semibold text-slate-900 hover:text-yellow-600"
        >
          Open
        </a>
      ) : null}
    </Card>
  );
}

/**
 * ScheduleRow
 * Row for an upcoming schedule entry.
 */
function ScheduleRow({ item }: { item: ScheduleItem }) {
  const content = (
    <div className="flex items-start gap-4 rounded-xl border border-slate-200 px-4 py-3 transition hover:bg-slate-50">
      <div className="min-w-[72px] rounded-lg bg-slate-100 px-3 py-2 text-center">
        <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
          Date
        </div>
        <div className="mt-1 text-sm font-bold text-slate-900">
          {item.dateLabel}
        </div>
      </div>
      <div className="flex-1">
        <div className="text-sm font-semibold text-slate-900">{item.title}</div>
        <div className="mt-1 text-sm text-slate-500">{item.subtitle}</div>
      </div>
    </div>
  );

  return item.href ? <a href={item.href}>{content}</a> : content;
}

/**
 * DayRaceRow
 * Row for races happening on the current game day.
 */
function DayRaceRow({ item }: { item: DayRaceItem }) {
  const content = (
    <div className="flex items-start justify-between gap-4 rounded-xl border border-slate-200 px-4 py-3 transition hover:bg-slate-50">
      <div className="min-w-0 flex-1">
        <div className="text-sm font-semibold text-slate-900">{item.title}</div>
        <div className="mt-1 text-sm text-slate-500">{item.subtitle}</div>
      </div>
      {item.timeLabel ? (
        <div className="whitespace-nowrap rounded-full bg-slate-100 px-3 py-1.5 text-xs font-semibold text-slate-700">
          {item.timeLabel}
        </div>
      ) : null}
    </div>
  );

  return item.href ? <a href={item.href}>{content}</a> : content;
}

/**
 * NewsRow
 * Row for a single news item.
 */
function NewsRow({ item }: { item: NewsItem }) {
  const content = (
    <div className="rounded-xl border border-slate-200 px-4 py-3 transition hover:bg-slate-50">
      <div className="flex items-start justify-between gap-3">
        <div className="text-sm font-semibold text-slate-900">{item.title}</div>
        <div className="whitespace-nowrap text-xs text-slate-400">
          {item.timeLabel}
        </div>
      </div>
      <div className="mt-1 text-sm text-slate-500">{item.subtitle}</div>
    </div>
  );

  return item.href ? <a href={item.href}>{content}</a> : content;
}

/**
 * FeedRow
 * Row for a single activity feed item.
 */
function FeedRow({ item }: { item: FeedItem }) {
  const content = (
    <div className="flex items-start gap-3 rounded-xl px-2 py-2 transition hover:bg-slate-50">
      <div
        className={cn(
          "flex h-9 w-9 items-center justify-center rounded-full text-xs font-bold text-white",
          getFeedAccent(item.level),
        )}
      >
        {getFeedIcon(item.level)}
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex items-start justify-between gap-3">
          <div className="text-sm font-semibold text-slate-900">
            {item.title}
          </div>
          <div className="whitespace-nowrap text-xs text-slate-400">
            {item.timeLabel}
          </div>
        </div>
        <div className="mt-1 text-sm text-slate-500">{item.subtitle}</div>
      </div>
    </div>
  );

  return item.href ? <a href={item.href}>{content}</a> : content;
}

/**
 * QuickAction
 * Gradient tile linking to a primary management area.
 */
function QuickAction({ item }: { item: QuickActionItem }) {
  return (
    <a
      href={item.href}
      className={cn(
        "group relative min-h-[92px] overflow-hidden rounded-2xl bg-gradient-to-br px-4 py-4 text-white shadow-sm transition hover:-translate-y-0.5",
        item.accent,
      )}
    >
      <div className="text-sm font-semibold">{item.label}</div>
      <div className="mt-1 text-xs text-white/80">Open</div>
      <div className="pointer-events-none absolute -right-4 -top-4 h-16 w-16 rounded-full bg-white/10 transition group-hover:scale-110" />
    </a>
  );
}

/**
 * MainSponsorPanel
 * Visual panel that shows the main sponsor logo or a meaningful empty state.
 * Fixed-height container so the card size does not change, while the logo
 * stretches to use much more of the available space.
 */
function MainSponsorPanel({ sponsor }: { sponsor: MainSponsor }) {
  const [failed, setFailed] = React.useState(false);

  React.useEffect(() => {
    setFailed(false);
  }, [sponsor.logoUrl]);

  const hasLogo = Boolean(sponsor.logoUrl) && !failed;
  const hasSignedSponsor = Boolean(sponsor.isActive || sponsor.logoUrl);
  const initials = (sponsor.name || "MS")
    .split(" ")
    .map((part) => part.trim()[0] ?? "")
    .join("")
    .slice(0, 2)
    .toUpperCase();

  return (
    <div className="h-[220px] rounded-2xl border border-slate-200 bg-white p-3" style={{ background: "#ffffff" }}>
      {hasLogo ? (
        <div className="flex h-full w-full items-center justify-center overflow-hidden rounded-xl bg-white" style={{ background: "#ffffff" }}>
          <img
            src={sponsor.logoUrl}
            alt={sponsor.name || "Main Sponsor"}
            loading="lazy"
            onError={() => setFailed(true)}
            className="h-full w-full object-contain p-1"
          />
        </div>
      ) : hasSignedSponsor ? (
        <div className="flex h-full w-full items-center justify-center rounded-xl bg-white">
          <div className="flex h-24 w-24 items-center justify-center rounded-2xl border border-slate-300 bg-white text-xl font-bold text-slate-700">
            {initials}
          </div>
        </div>
      ) : (
        <div className="flex h-full w-full items-center justify-center rounded-xl bg-white text-center">
          <div>
            <div className="text-base font-semibold text-slate-700">
              No Main Sponsor signed
            </div>
            <div className="mt-1 text-sm text-slate-500">
              Please visit Sponsor Page.
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

/**
 * EmergencyDebtCard
 * Dedicated emergency-loan card so loan disbursement and principal repayment
 * are not mixed into operating income/costs.
 */
function EmergencyDebtCard({
  debt,
  debtMovements,
}: {
  debt: EmergencyDebtHealth;
  debtMovements: TransactionSummaryItem[];
}) {
  const { t } = useTranslation("overview");
  const visibleDebtMovements = buildDebtMovementsFromEmergencyDebt(
    debt,
    debtMovements,
  );

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("finance.emergencyDebt")}
        subtitle={t("finance.emergencyDebtSubtitle")}
      />

      <div className="mt-5 space-y-3">
        <SmallStat
          label={t("finance.rescuesUsed")}
          value={`${debt.rescuesUsed} / ${debt.rescueLimit}`}
          valueClassName={
            debt.rescuesUsed >= debt.rescueLimit ? "text-red-600" : ""
          }
        />
        <SmallStat
          label={t("finance.outstandingPrincipal")}
          value={formatCurrency(debt.outstandingPrincipal)}
          valueClassName={
            debt.outstandingPrincipal > 0 ? "text-red-600" : "text-emerald-600"
          }
        />
        <SmallStat label={t("finance.nextRepayment")} value={formatNextRepayment(debt)} />
        <SmallStat
          label={t("finance.liquidationRisk")}
          value={debt.liquidationRisk}
          valueClassName={getRiskTextClass(debt.liquidationRisk)}
        />
      </div>

      <div className="mt-5 rounded-xl border border-slate-200 bg-white p-4">
        <div className="text-xs font-semibold uppercase tracking-wide text-slate-500">
          {t("finance.debtMovement")}
        </div>

        {visibleDebtMovements.length > 0 ? (
          <div className="mt-3 space-y-2">
            {visibleDebtMovements.map((item) => (
              <TransactionSummaryRow key={item.id} item={item} />
            ))}
          </div>
        ) : (
          <div className="mt-3 rounded-xl border border-dashed border-slate-200 bg-slate-50 px-3 py-3 text-sm text-slate-500">
            {t("finance.noDebtMovement")}
          </div>
        )}
      </div>
    </Card>
  );
}

/**
 * EmptyState
 * Generic centered empty state component.
 */
function EmptyState({ title, subtitle }: { title: string; subtitle: string }) {
  return (
    <div className="rounded-xl border border-dashed border-slate-200 bg-slate-50 px-4 py-6 text-center">
      <div className="text-sm font-semibold text-slate-700">{title}</div>
      <div className="mt-1 text-sm text-slate-500">{subtitle}</div>
    </div>
  );
}

/**
 * safeCountryCode
 * Returns a safe lowercase ISO country code for flag images.
 */
function safeCountryCode(countryCode?: string | null) {
  const code = countryCode?.trim().toLowerCase();

  if (!code || !/^[a-z]{2}$/.test(code)) return null;

  return code;
}

/**
 * getCountryFlagUrl
 * Returns a flag CDN URL for a country code.
 */
function getCountryFlagUrl(countryCode: string) {
  return `https://flagcdn.com/w40/${countryCode.toLowerCase()}.png`;
}

/**
 * CountryFlag
 * Small flag image with graceful placeholder fallback.
 */
function CountryFlag({
  countryCode,
  className = "",
}: {
  countryCode?: string | null;
  className?: string;
}) {
  const safeCode = safeCountryCode(countryCode);
  const [hasError, setHasError] = React.useState(false);

  React.useEffect(() => {
    setHasError(false);
  }, [safeCode]);

  const imageClassName = [
    "h-4 w-6 shrink-0 rounded-sm border border-gray-200 object-cover",
    className,
  ]
    .filter(Boolean)
    .join(" ");

  const placeholderClassName = [
    "inline-block h-4 w-6 shrink-0 rounded-sm border border-gray-200 bg-gray-100",
    className,
  ]
    .filter(Boolean)
    .join(" ");

  if (!safeCode) {
    return (
      <span
        className={placeholderClassName}
        title="Unknown country"
        aria-label="Unknown country"
      />
    );
  }

  if (hasError) {
    const emoji = countryCodeToFlagEmoji(safeCode);

    return (
      <span
        className={cn(
          "inline-flex h-4 w-6 shrink-0 items-center justify-center rounded-sm border border-gray-200 bg-white text-[13px] leading-none",
          className,
        )}
        title={safeCode.toUpperCase()}
        aria-label={safeCode.toUpperCase()}
      >
        {emoji || safeCode.toUpperCase()}
      </span>
    );
  }

  return (
    <img
      src={getCountryFlagUrl(safeCode)}
      alt={safeCode.toUpperCase()}
      title={safeCode.toUpperCase()}
      className={imageClassName}
      loading="lazy"
      onError={() => setHasError(true)}
    />
  );
}

/**
 * RacePreviewStrip
 * Same visual style used on squad pages for last/next race previews.
 */
function RacePreviewStrip({
  raceName,
  raceCountryCode,
  raceCategory,
  stageDate,
  stageLabel,
  routeLabel,
  stageCount,
  emptyLabel = "No race found yet",
  href,
  compactDetails = false,
}: {
  raceName?: string | null;
  raceCountryCode?: string | null;
  raceCategory?: string | null;
  stageDate?: string | null;
  stageLabel?: string | null;
  routeLabel?: string | null;
  stageCount?: number | null;
  emptyLabel?: string;
  href?: string;
  compactDetails?: boolean;
}) {
  if (!raceName) {
    return (
      <div className="mt-2 rounded-lg border border-dashed border-slate-200 bg-slate-50 px-4 py-3 text-sm text-slate-500">
        {emptyLabel}
      </div>
    );
  }

  const resolvedCountryCode =
    raceCountryCode || inferCountryCodeFromRaceTitle(raceName);
  const details = compactDetails
    ? []
    : [
        stageLabel,
        stageCount && stageCount > 1 ? `${stageCount} stages` : null,
        routeLabel,
      ].filter((value): value is string => Boolean(value));

  const content = (
    <div className="mt-2 flex min-w-0 items-center gap-2 rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm shadow-sm transition hover:bg-white">
      <div className="w-[68px] shrink-0 whitespace-nowrap text-xs font-semibold text-slate-900">
        {stageDate ? formatShortOverviewDate(stageDate) : "—"}
      </div>

      {resolvedCountryCode ? (
        <div className="h-7 w-px shrink-0 bg-emerald-400" />
      ) : null}

      <div className="flex min-w-0 flex-1 items-center gap-2 overflow-hidden">
        <CountryFlag countryCode={resolvedCountryCode} />

        <div
          className="min-w-0 flex-1 truncate text-sm font-semibold leading-5 text-slate-900"
          title={raceName ?? undefined}
        >
          {raceName}
        </div>

        {raceCategory ? (
          <span className="shrink-0 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-medium text-emerald-700">
            {raceCategory}
          </span>
        ) : null}

        {details.length > 0 ? (
          <span className="min-w-0 truncate text-xs text-slate-500">
            · {details.join(" · ")}
          </span>
        ) : null}
      </div>
    </div>
  );

  return href ? <a href={href}>{content}</a> : content;
}

/**
 * CompactRaceStrip
 * Backward-compatible wrapper for existing schedule/day-race rows.
 */
function CompactRaceStrip({
  dateLabel,
  countryCode,
  title,
  category,
  details,
  href,
}: {
  dateLabel?: string | null;
  countryCode?: string | null;
  title: string;
  category?: string | null;
  details?: string | null;
  href?: string;
}) {
  const resolvedCountryCode =
    countryCode || inferCountryCodeFromRaceTitle(title);

  const content = (
    <div className="mt-2 flex min-w-0 items-center gap-2 rounded-lg border border-slate-200 bg-slate-50 px-3 py-2 text-sm shadow-sm transition hover:bg-white">
      <div className="w-[68px] shrink-0 whitespace-nowrap text-xs font-semibold text-slate-900">
        {dateLabel || "—"}
      </div>

      {resolvedCountryCode ? (
        <div className="h-7 w-px shrink-0 bg-emerald-400" />
      ) : null}

      <div className="flex min-w-0 flex-1 items-center gap-2 overflow-hidden">
        <CountryFlag countryCode={resolvedCountryCode} />

        <div
          className="min-w-0 flex-1 truncate font-semibold text-slate-900"
          title={title}
        >
          {title}
        </div>

        {category ? (
          <span className="shrink-0 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-medium text-emerald-700">
            {category}
          </span>
        ) : null}

        {details ? (
          <span className="min-w-0 truncate text-xs text-slate-500">
            · {details}
          </span>
        ) : null}
      </div>
    </div>
  );

  return href ? <a href={href}>{content}</a> : content;
}

type OverviewNewsListItem = {
  id: string;
  title: string;
  subtitle: string;
  timeLabel: string;
  href?: string;
  level?: AlertLevel | FeedLevel | "world";
  sourceLabel: "Team" | "World";
  expandedText: string;
  linkLabel?: string;
};

/**
 * getOverviewGameTimeLabel
 * Keeps overview news on in-game time when the RPC only sends real timestamps.
 */
const OVERVIEW_MONTH_MAP: Record<string, string> = {
  january: "Jan",
  february: "Feb",
  march: "Mar",
  april: "Apr",
  may: "May",
  june: "Jun",
  july: "Jul",
  august: "Aug",
  september: "Sep",
  october: "Oct",
  november: "Nov",
  december: "Dec",
};

function getOverviewShortCurrentDateLabel(
  currentGameDateLabel: string,
): string {
  const raw = (currentGameDateLabel ?? "").trim();

  if (!raw || raw.toLowerCase() === "current game date") return "Today";

  const monthMatch =
    /(?:January|February|March|April|May|June|July|August|September|October|November|December)\s+(\d{1,2})/i.exec(
      raw,
    );
  if (!monthMatch) return raw;

  const monthName = monthMatch[0].replace(/\s+\d{1,2}.*/, "");
  const day = monthMatch[1].padStart(2, "0");

  return `${OVERVIEW_MONTH_MAP[monthName.toLowerCase()] ?? monthName.slice(0, 3)} ${day}`;
}

function getOverviewCurrentGameDateTimeLabel(
  currentGameDateLabel: string,
): string {
  // News Board should never display real-world timestamps.
  // Current game-day team items are always labelled with the current in-game day.
  void currentGameDateLabel;
  return "Today";
}

function looksLikeRealTimestampLabel(raw: string): boolean {
  const value = raw.trim();

  if (!value) return true;
  if (/^today$/i.test(value)) return true;
  if (/\b202\d\b/.test(value)) return true;
  if (/^\d{4}-\d{2}-\d{2}/.test(value)) return true;
  if (/^\d{4}-\d{2}-\d{2}t/i.test(value)) return true;
  if (
    /^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+\d{1,2}\s+\d{1,2}:\d{2}$/i.test(
      value,
    )
  )
    return true;
  if (
    /^(January|February|March|April|May|June|July|August|September|October|November|December)\s+\d{1,2},?\s+202\d/i.test(
      value,
    )
  )
    return true;

  return false;
}

function getOverviewGameTimeLabel(
  rawTimeLabel: string | undefined,
  currentGameDateLabel: string,
) {
  const raw = (rawTimeLabel ?? "").trim();
  const currentShort = getOverviewShortCurrentDateLabel(currentGameDateLabel);

  if (!raw || raw.toLowerCase() === "current game date") return "Today";
  if (/season\s+\d+/i.test(raw)) return raw;

  const shortRaw = /^\d{4}-\d{2}-\d{2}/.test(raw)
    ? formatShortOverviewDate(raw)
    : raw;

  // Anything created/published on the current in-game date should read Today.
  // Real-world timestamps from notifications are also converted to Today.
  if (raw.toLowerCase() === "today") return "Today";
  if (
    currentShort !== "Today" &&
    shortRaw.toLowerCase() === currentShort.toLowerCase()
  )
    return "Today";
  if (looksLikeRealTimestampLabel(raw)) return "Today";

  return shortRaw;
}

/**
 * normalizeDashboardHref
 * Keeps overview links inside the game dashboard. World-news rows must not point
 * to external articles; they should point to the related team, rider, or competition page.
 */
function normalizeDashboardHref(value: string | undefined): string | undefined {
  const raw = (value ?? "").trim();
  if (!raw) return undefined;

  if (raw.startsWith("#/dashboard/")) return raw;
  if (raw.startsWith("/dashboard/")) return raw;
  if (raw.startsWith("dashboard/")) return `/${raw}`;

  return undefined;
}

/**
 * getNewsLinkLabel
 * Uses the linked game entity to explain what the button opens.
 */
function getNewsLinkLabel(
  href: string | undefined,
  sourceLabel: "Team" | "World",
) {
  const target = (href ?? "").toLowerCase();

  if (!target) return undefined;
  if (target.includes("/team-profile/")) return "Open team profile";
  if (target.includes("/my-riders/") || target.includes("/external-riders/")) {
    return "Open rider profile";
  }
  if (target.includes("/races/") || target.includes("raceid="))
    return "Open competition page";
  if (target.includes("/team-ranking") || target.includes("/statistics")) {
    return "Open competition page";
  }

  return sourceLabel === "World" ? "Open related page" : "Open related page";
}

/**
 * buildTeamNewsExpandedText
 * Provides richer expanded copy for team-management messages.
 */
function buildTeamNewsExpandedText(title: string, subtitle: string) {
  const normalizedTitle = title.toLowerCase();

  if (normalizedTitle.includes("race plan open")) {
    return `${subtitle} This is a team-management item: the race plan window is active, so it is a good moment to review the race profile, pick the correct riders, attach staff, assign vehicles/assets, and check supplies before the deadline.`;
  }

  if (normalizedTitle.includes("stage plans open")) {
    return `${subtitle} Stage planning is now available. Check each stage separately, because rider roles, tactics, and leader protection can be different from stage to stage.`;
  }

  if (normalizedTitle.includes("stage plan missing")) {
    return `${subtitle} This is an action item. A stage plan is missing or has not been saved yet, so the team could enter the race stage without clear roles or tactics if you do not finish it.`;
  }

  if (
    normalizedTitle.includes("locks soon") ||
    normalizedTitle.includes("deadline")
  ) {
    return `${subtitle} This is a deadline warning. Review the related page now, because after the lock time the game should no longer allow normal edits.`;
  }

  return `${subtitle} This is a team update from your club dashboard. Open the related page if you want to inspect the item and decide whether action is needed.`;
}

function prettifyOverviewRaceType(value: string): string {
  const raw = (value ?? "").trim();
  if (!raw) return "road race";

  return raw
    .replace(/_/g, " ")
    .replace(/\b\w/g, (letter) => letter.toUpperCase());
}

function parseTodayInPelotonSubtitle(subtitle: string) {
  const parts = subtitle
    .split("·")
    .map((part) => part.trim())
    .filter(Boolean);

  return {
    raceClass: parts[0] ?? "",
    stageLabel: parts.find((part) => /^stage\s+\d+/i.test(part)) ?? "",
    raceType:
      parts.find(
        (part) =>
          /road|time|trial|flat|hilly|mountain|race/i.test(part) &&
          !/^stage\s+\d+/i.test(part),
      ) ?? "",
  };
}

function buildWorldNewsSubtitle(item: NewsItem) {
  const title = item.title || "";
  const subtitle = item.subtitle || "";

  if (!title.toLowerCase().includes("today in the peloton")) return subtitle;

  const parsed = parseTodayInPelotonSubtitle(subtitle);
  const lowerSubtitle = subtitle.toLowerCase();
  const oneDayClassMatch = /one[- ]day race:?\s*([0-9][.][0-9a-z]+)/i.exec(
    subtitle,
  );
  const classOnlyMatch =
    /(?:current game-day race:)?\s*([0-9][.][0-9a-z]+)/i.exec(subtitle);
  const raceClass =
    parsed.raceClass || oneDayClassMatch?.[1] || classOnlyMatch?.[1] || "";

  if (lowerSubtitle.includes("one-day") || lowerSubtitle.includes("one day")) {
    return `A one-day${raceClass ? ` ${raceClass}` : ""} race is scheduled on the current game day.`;
  }

  const stageText = parsed.stageLabel || "A stage";
  const classText = raceClass ? ` of this ${raceClass} race` : "";
  const typeText = parsed.raceType
    ? ` Race type: ${prettifyOverviewRaceType(parsed.raceType)}.`
    : "";

  return `${stageText}${classText} is scheduled on the current game day.${typeText}`;
}

/**
 * buildWorldNewsExpandedText
 * Provides richer expanded copy for world peloton headlines.
 */
function buildWorldNewsExpandedText(item: NewsItem) {
  const title = item.title || "World news";
  const subtitle = item.subtitle || "A new world-peloton update is available.";
  const extra = item.expandedText || item.detail;
  const normalizedTitle = title.toLowerCase();

  if (extra) return `${subtitle} ${extra}`;

  if (
    normalizedTitle.includes("stage result") ||
    normalizedTitle.includes("takes the stage")
  ) {
    return `${subtitle} This world-news item is generated from published in-game stage results. It is available for races your team joined and for races your team did not join, and it links only to the related competition page.`;
  }

  if (normalizedTitle.includes("world rider ranking")) {
    return `${subtitle} This world-news item is based on the international-points ranking. It highlights a rider who is currently important in the season standings and links to the rider profile when available.`;
  }

  if (normalizedTitle.includes("team ranking")) {
    return `${subtitle} This world-news item is based on the team ranking table. It highlights a strong team performance and links to the team profile when available.`;
  }

  if (normalizedTitle.includes("today in the peloton")) {
    const readableSubtitle = buildWorldNewsSubtitle(item);
    return `${readableSubtitle} Open the competition page for the route, profile, participating teams, live/replay access, and published results when the stage is completed.`;
  }

  return `${subtitle} This is a world-peloton update generated from in-game race, rider, team, or competition data. It should link only to the related in-game page.`;
}

function localizeOverviewTeamFeedCopy(
  title: string,
  subtitle: string,
  t: (key: string, options?: Record<string, unknown>) => string,
): { title: string; subtitle: string } {
  const cleanTitle = (title ?? "").trim();
  const cleanSubtitle = (subtitle ?? "").trim();

  const sharedCopy = localizeNotificationFeedCopy(cleanTitle, cleanSubtitle);
  if (sharedCopy.title !== cleanTitle || sharedCopy.message !== cleanSubtitle) {
    return { title: sharedCopy.title, subtitle: sharedCopy.message };
  }

  const sponsorOffersMatch = /^Sponsor offers ready for season\s+(\d+)$/i.exec(cleanTitle);
  if (sponsorOffersMatch) {
    return {
      title: t("news.sponsorOffersReady", { season: sponsorOffersMatch[1] }),
      subtitle: t("news.sponsorOffersReadyBody"),
    };
  }

  const staffHiredMatch = /^Staff hired:\s*(.+)$/i.exec(cleanTitle);
  if (staffHiredMatch) {
    const name = staffHiredMatch[1].trim();
    const roleMatch = /has joined your club as\s+(.+?)(?:\.|$)/i.exec(cleanSubtitle);
    const rawRole = roleMatch?.[1]?.trim() ?? "";
    const role = /^scout analyst$/i.test(rawRole)
      ? t("news.staffRoleScoutAnalyst")
      : rawRole;

    return {
      title: t("news.staffHired", { name }),
      subtitle: role
        ? t("news.staffHiredBody", { name, role })
        : t("news.staffHiredBodyGeneric", { name }),
    };
  }

  return { title: cleanTitle, subtitle: cleanSubtitle };
}

/**
 * buildTeamNewsItems
 * Team news = attention items + existing activity feed.
 */
function buildTeamNewsItems(
  alerts: AlertItem[],
  feed: FeedItem[],
  currentGameDateLabel: string,
): OverviewNewsListItem[] {
  const alertItems: OverviewNewsListItem[] = alerts.map((alert) => {
    const href = normalizeDashboardHref(alert.href);

    return {
      id: `alert:${alert.id}`,
      title: alert.label,
      subtitle: "Action may be required from your team management dashboard.",
      timeLabel: getOverviewCurrentGameDateTimeLabel(currentGameDateLabel),
      href,
      level: alert.level,
      sourceLabel: "Team",
      expandedText: buildTeamNewsExpandedText(
        alert.label,
        "Action may be required from your team management dashboard.",
      ),
      linkLabel: getNewsLinkLabel(href, "Team"),
    };
  });

  const feedItems: OverviewNewsListItem[] = feed.map((item) => {
    const href = normalizeDashboardHref(item.href);

    return {
      id: `feed:${item.id}`,
      title: item.title,
      subtitle: buildWorldNewsSubtitle(item),
      timeLabel: getOverviewGameTimeLabel(item.timeLabel, currentGameDateLabel),
      href,
      level: item.level,
      sourceLabel: "Team",
      expandedText: buildTeamNewsExpandedText(item.title, item.subtitle),
      linkLabel: getNewsLinkLabel(href, "Team"),
    };
  });

  return [...alertItems, ...feedItems];
}

/**
 * buildWorldNewsItems
 * World news must come from real race-world/news data, not schedule fallbacks.
 * External links are deliberately ignored; only internal game pages are allowed.
 */
function buildWorldNewsItems(
  news: NewsItem[],
  currentGameDateLabel: string,
): OverviewNewsListItem[] {
  return news.map((item) => {
    const href = normalizeDashboardHref(item.relatedHref || item.href);

    return {
      id: `world:${item.id}`,
      title: item.title,
      subtitle: buildWorldNewsSubtitle(item),
      timeLabel: getOverviewGameTimeLabel(item.timeLabel, currentGameDateLabel),
      href,
      level: "world" as const,
      sourceLabel: "World",
      expandedText: buildWorldNewsExpandedText(item),
      linkLabel: getNewsLinkLabel(href, "World"),
    };
  });
}

type OverviewNewsSortableItem = OverviewNewsListItem & {
  dateSortValue: number;
  sourceOrder: number;
  priorityScore: number;
};

const OVERVIEW_NEWS_MONTH_SORT: Record<string, number> = {
  jan: 1,
  feb: 2,
  mar: 3,
  apr: 4,
  may: 5,
  jun: 6,
  jul: 7,
  aug: 8,
  sep: 9,
  oct: 10,
  nov: 11,
  dec: 12,
};

function getOverviewNewsDateSortValue(
  timeLabel: string | undefined,
  currentGameDateLabel: string,
): number {
  const raw = (timeLabel ?? "").trim();
  const currentShort = getOverviewShortCurrentDateLabel(currentGameDateLabel);

  const normalized = !raw || raw.toLowerCase() === "today" ? currentShort : raw;

  const match =
    /^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{1,2})$/i.exec(
      normalized,
    );

  if (match) {
    const month =
      OVERVIEW_NEWS_MONTH_SORT[match[1].slice(0, 3).toLowerCase()] ?? 0;
    const day = Number(match[2]);

    if (month > 0 && Number.isFinite(day)) {
      return month * 100 + day;
    }
  }

  // Current-day/team news without a parseable label should stay above dated archive items.
  return 9999;
}

function normalizeOverviewNewsKeyText(value: string): string {
  return value
    .toLowerCase()
    .replace(/[#,:;.!?()\[\]]+/g, " ")
    .replace(/\bx\d+\b/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

function extractRaceNameFromOverviewNewsTitle(title: string): string | null {
  const raw = title.trim();

  const raceTodayMatch = /^race today:\s*(.+)$/i.exec(raw);
  if (raceTodayMatch?.[1]) return raceTodayMatch[1].trim();

  const raceResultsMatch = /^race results:\s*(.+)$/i.exec(raw);
  if (raceResultsMatch?.[1]) return raceResultsMatch[1].trim();

  const stageResultMatch = /^stage result:\s*(.+?)\s+stage\s+\d+\b/i.exec(raw);
  if (stageResultMatch?.[1]) return stageResultMatch[1].trim();

  return null;
}

function getOverviewNewsDedupeKey(item: OverviewNewsListItem): string {
  const normalizedTitle = normalizeOverviewNewsKeyText(item.title);
  const normalizedDate = normalizeOverviewNewsKeyText(item.timeLabel);
  const raceName = extractRaceNameFromOverviewNewsTitle(item.title);

  if (raceName) {
    return `race-event:${normalizedDate}:${normalizeOverviewNewsKeyText(raceName)}`;
  }

  if (normalizedTitle.startsWith("asset ordered")) {
    return `asset-ordered:${normalizedDate}:${normalizedTitle}`;
  }

  if (normalizedTitle.startsWith("race plan open")) {
    return `race-plan-open:${normalizedDate}:${normalizedTitle}`;
  }

  return `title:${normalizedDate}:${normalizedTitle}`;
}

function getOverviewNewsPriorityScore(item: OverviewNewsListItem): number {
  const title = item.title.toLowerCase();
  const subtitle = item.subtitle.toLowerCase();

  let score = 0;

  if (title.includes("stage result")) score += 100;
  if (title.includes("race results")) score += 95;
  if (title.includes("asset ordered") || title.includes("asset delivery"))
    score += 85;
  if (title.includes("stage plan missing") || title.includes("locks soon"))
    score += 80;
  if (title.includes("race today")) score += 65;
  if (title.includes("race plan open")) score += 45;
  if (title.includes("ranking")) score += 20;

  // Prefer the real feed/news item over a generic alert fallback when both describe the same thing.
  if (
    subtitle.includes(
      "action may be required from your team management dashboard",
    )
  )
    score -= 80;
  if (
    subtitle.includes("has been ordered") ||
    subtitle.includes("delivery is planned")
  )
    score += 70;
  if (subtitle.includes("results are available")) score += 60;
  if (item.href) score += 5;

  score += Math.min(30, item.subtitle.length / 8);

  return score;
}

function buildSortedDedupedNewsBoardItems(
  teamItems: OverviewNewsListItem[],
  worldItems: OverviewNewsListItem[],
  currentGameDateLabel: string,
  maxItems = 7,
) {
  // The Overview news board is intentionally world-only. Team alerts and
  // club activity stay in Attention/Notifications and are not mixed into this feed.
  void teamItems;
  const candidates: OverviewNewsSortableItem[] = [
    ...worldItems,
  ].map((item, sourceOrder) => ({
    ...item,
    dateSortValue: getOverviewNewsDateSortValue(
      item.timeLabel,
      currentGameDateLabel,
    ),
    sourceOrder,
    priorityScore: getOverviewNewsPriorityScore(item),
  }));

  const byKey = new Map<string, OverviewNewsSortableItem>();

  candidates.forEach((item) => {
    const key = getOverviewNewsDedupeKey(item);
    const existing = byKey.get(key);

    if (!existing) {
      byKey.set(key, item);
      return;
    }

    const itemScore = item.priorityScore + item.subtitle.length * 0.01;
    const existingScore =
      existing.priorityScore + existing.subtitle.length * 0.01;

    if (itemScore > existingScore) {
      byKey.set(key, item);
    }
  });

  return [...byKey.values()]
    .sort((left, right) => {
      if (right.dateSortValue !== left.dateSortValue) {
        return right.dateSortValue - left.dateSortValue;
      }

      if (right.priorityScore !== left.priorityScore) {
        return right.priorityScore - left.priorityScore;
      }

      return left.sourceOrder - right.sourceOrder;
    })
    .slice(0, maxItems);
}

/**
 * NewsCommandCenter
 * World-peloton news panel. Team alerts/activity are deliberately excluded from this board.
 */
function NewsCommandCenter({
  alerts,
  feed,
  news,
  currentGameDateLabel,
  loading = false,
}: {
  alerts: AlertItem[];
  feed: FeedItem[];
  news: NewsItem[];
  currentGameDateLabel: string;
  loading?: boolean;
}) {
  const { t } = useTranslation("overview");
  const [expandedId, setExpandedId] = React.useState<string | null>(null);

  const teamNewsItems = buildTeamNewsItems(alerts, feed, currentGameDateLabel);
  const worldNewsItems = buildWorldNewsItems(news, currentGameDateLabel);
  const combinedItems = buildSortedDedupedNewsBoardItems(
    teamNewsItems,
    worldNewsItems,
    currentGameDateLabel,
    3,
  );

  const displayItems = combinedItems.map((item) => {
    if (item.sourceLabel !== "Team") return item;

    const localizedCopy = localizeOverviewTeamFeedCopy(item.title, item.subtitle, t);
    const copyChanged =
      localizedCopy.title !== item.title || localizedCopy.subtitle !== item.subtitle;
    const isGenericAttention =
      item.subtitle === "Action may be required from your team management dashboard.";

    return {
      ...item,
      title: localizedCopy.title,
      subtitle: isGenericAttention
        ? t("news.actionMayBeRequired")
        : localizedCopy.subtitle,
      expandedText: copyChanged
        ? localizedCopy.subtitle
        : isGenericAttention
          ? t("news.actionMayBeRequired")
          : item.expandedText,
      linkLabel: item.href ? t("news.openRelatedPage") : item.linkLabel,
    };
  });

  return (
    <Card className="overflow-hidden">
      <div className="border-b border-slate-100 bg-gradient-to-r from-slate-50 to-white px-5 py-4">
        <div className="flex items-start justify-between gap-3">
          <SectionTitle
            title={t("news.boardTitle")}
            subtitle={t("news.boardSubtitle")}
          />
          <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-600">
            {displayItems.length}/3
          </span>
        </div>
      </div>

      <div className="p-5">
        {displayItems.length > 0 ? (
          <div className="divide-y divide-slate-100">
            {displayItems.map((item) => {
              const isExpanded = expandedId === item.id;

              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setExpandedId(isExpanded ? null : item.id)}
                  className="block w-full px-1 py-3 text-left transition hover:bg-slate-50"
                >
                  <div className="flex items-start justify-between gap-4">
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="font-semibold text-slate-950">
                          {item.title}
                        </span>
                        {!isExpanded ? (
                          <span
                            className={cn(
                              "rounded-full px-2 py-0.5 text-[10px] font-semibold uppercase tracking-[0.14em]",
                              item.sourceLabel === "World"
                                ? "bg-indigo-50 text-indigo-600"
                                : "bg-emerald-50 text-emerald-600",
                            )}
                          >
                            {item.sourceLabel === "World"
                              ? t("news.world")
                              : t("news.team")}
                          </span>
                        ) : null}
                      </div>
                      <div
                        className={cn(
                          "mt-1 text-sm leading-6 text-slate-500",
                          isExpanded ? "" : "line-clamp-2",
                        )}
                      >
                        {isExpanded ? item.expandedText : item.subtitle}
                      </div>
                      {isExpanded ? (
                        <div className="mt-2 flex flex-wrap items-center gap-2">
                          <span
                            className={cn(
                              "inline-flex rounded-full px-2.5 py-1 text-[11px] font-semibold uppercase tracking-[0.16em]",
                              item.sourceLabel === "World"
                                ? "bg-indigo-50 text-indigo-700"
                                : "bg-emerald-50 text-emerald-700",
                            )}
                          >
                            {item.sourceLabel === "World"
                              ? t("news.worldNews")
                              : t("news.teamNews")}
                          </span>

                          {item.href && item.linkLabel ? (
                            <button
                              type="button"
                              className="inline-flex rounded-full bg-yellow-100 px-3 py-1.5 text-xs font-bold text-yellow-800 transition hover:bg-yellow-200"
                              onClick={(event) => {
                                event.stopPropagation();
                                const href = item.href ?? "";
                                if (!href) return;
                                window.location.hash = href.startsWith("#")
                                  ? href.replace(/^#/, "")
                                  : href.startsWith("/dashboard")
                                    ? href
                                    : href.replace(/^#?\//, "/");
                              }}
                            >
                              {item.linkLabel}
                            </button>
                          ) : null}
                        </div>
                      ) : null}
                    </div>

                    <div className="shrink-0 whitespace-nowrap rounded-md border border-sky-200 bg-sky-50 px-2 py-1 text-xs font-semibold text-sky-700">
                      {item.timeLabel === "Today"
                        ? t("races.today")
                        : item.timeLabel}
                    </div>
                  </div>
                </button>
              );
            })}
          </div>
        ) : loading ? (
          <div className="space-y-3 py-1">
            {Array.from({ length: 3 }).map((_, index) => (
              <div
                key={index}
                className="rounded-xl border border-slate-100 bg-slate-50/70 px-4 py-3"
              >
                <div className="h-3.5 w-2/5 animate-pulse rounded bg-slate-200" />
                <div className="mt-2 h-3 w-4/5 animate-pulse rounded bg-slate-100" />
                <div className="mt-2 h-3 w-3/5 animate-pulse rounded bg-slate-100" />
              </div>
            ))}
          </div>
        ) : (
          <EmptyState
            title={t("news.noNews")}
            subtitle={t("news.noNewsSubtitle")}
          />
        )}
      </div>
    </Card>
  );
}

/**
 * LastTeamRaceCard
 * Shows the latest completed race for either first squad or developing squad.
 */
function LastTeamRaceCard({
  race,
  loading,
}: {
  race: OverviewLastTeamRace | null;
  loading: boolean;
}) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("races.lastTitle")}
        subtitle={t("races.lastSubtitle")}
      />

      {loading && !race?.raceName ? (
        <div className="mt-5 rounded-xl border border-slate-200 bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t("races.loadingLast")}
        </div>
      ) : race?.raceName ? (
        <RacePreviewStrip
          raceName={race.raceName}
          raceCountryCode={race.raceCountryCode}
          raceCategory={race.raceCategory}
          stageDate={race.stageDate}
          stageLabel={race.stageLabel}
          routeLabel={null}
          stageCount={race.stageCount}
          href={race.raceId ? `#/dashboard/races/${race.raceId}` : undefined}
          compactDetails
        />
      ) : (
        <div className="mt-5 rounded-xl border border-dashed border-slate-300 bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t("races.noLast")}
        </div>
      )}
    </Card>
  );
}

/**
 * NextTeamRaceCard
 * Shows the next submitted race plan and selected riders.
 */
function NextTeamRaceCard({
  race,
  loading,
}: {
  race: OverviewNextTeamRace | null;
  loading: boolean;
}) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("races.nextTitle")}
        subtitle={t("races.nextSubtitle")}
      />

      {loading && !race?.raceName ? (
        <div className="mt-5 rounded-xl border border-slate-200 bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t("races.loadingNext")}
        </div>
      ) : race?.raceName ? (
        <RacePreviewStrip
          raceName={race.raceName}
          raceCountryCode={race.raceCountryCode}
          raceCategory={race.raceCategory}
          stageDate={race.stageDate}
          stageLabel={race.stageLabel}
          routeLabel={null}
          stageCount={race.stageCount}
          href={race.raceId ? `#/dashboard/races/${race.raceId}` : undefined}
          compactDetails
        />
      ) : (
        <div className="mt-5 rounded-xl border border-dashed border-slate-300 bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t("races.noNext")}
        </div>
      )}
    </Card>
  );
}

/**
 * UpcomingRaceScheduleCard
 * Shows the next five schedule items in compact race-strip style.
 */
function UpcomingRaceScheduleCard({ schedule }: { schedule: ScheduleItem[] }) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("races.upcomingTitle")}
        subtitle={t("races.upcomingSubtitle")}
      />

      {schedule.length > 0 ? (
        <div className="mt-5 space-y-3">
          {schedule.slice(0, 5).map((item) => (
            <CompactRaceStrip
              key={item.id}
              dateLabel={item.dateLabel}
              countryCode={item.countryCode}
              title={item.title}
              details={item.subtitle}
              href={item.href}
            />
          ))}
        </div>
      ) : (
        <SectionEmptyState
          title={t("races.noUpcoming")}
          description={t("races.noUpcomingSubtitle")}
        />
      )}
    </Card>
  );
}

/**
 * TodayRaceCard
 * Shows all races happening on the current in-game day.
 */
function TodayRaceCard({
  dateLabel,
  races,
}: {
  dateLabel: string;
  races: DayRaceItem[];
}) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("races.todayTitle")}
        subtitle={
          dateLabel
            ? t("races.todayWithDate", { date: dateLabel })
            : t("races.todayCurrent")
        }
      />

      {races.length > 0 ? (
        <div className="mt-5 space-y-3">
          {races.map((item) => (
            <CompactRaceStrip
              key={item.id}
              dateLabel={
                (item.timeLabel || dateLabel) === "Today"
                  ? t("races.today")
                  : item.timeLabel || dateLabel
              }
              countryCode={item.countryCode}
              title={item.title}
              details={item.subtitle}
              href={item.href}
            />
          ))}
        </div>
      ) : (
        <div className="mt-5">
          <EmptyState
            title={t("races.noToday")}
            subtitle={t("races.noTodaySubtitle")}
          />
        </div>
      )}
    </Card>
  );
}

/**
 * CompactSquadPulseCard
 * Right-rail version of squad pulse: fitness focus plus one-row status values.
 */
function CompactSquadPulseCard({ pulse }: { pulse: SquadPulse }) {
  const { t } = useTranslation("overview");
  const rowItems = [
    [t("squad.form"), pulse.form],
    [t("squad.available"), pulse.availableRiders],
    [t("squad.injured"), pulse.injured],
    [t("squad.sick"), pulse.sick],
    [t("squad.notFullyFit"), pulse.notFullyFit],
    [t("squad.contracts"), pulse.expiringContracts],
  ] as Array<[string, React.ReactNode]>;

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("squad.title")}
        subtitle={t("squad.compactSubtitle")}
      />

      <div className="mt-4">
        <ProgressMetric
          label={t("squad.fitness")}
          value={pulse.fitness}
          colorClass="bg-blue-500"
        />
      </div>

      <div className="mt-4 grid grid-cols-2 gap-x-4 gap-y-2 text-sm">
        {rowItems.map(([label, value]) => (
          <div
            key={label}
            className="flex items-center justify-between border-b border-slate-100 py-2 last:border-b-0"
          >
            <span className="text-slate-500">{label}</span>
            <span className="font-bold text-slate-950">{value}</span>
          </div>
        ))}
      </div>
    </Card>
  );
}

/**
 * normalizeExternalCyclingNews
 * Accepts either a direct array or a wrapped RPC payload.
 */
function normalizeExternalCyclingNews(value: unknown): ExternalCyclingNewsItem[] {
  const safe = asObject<Record<string, unknown>>(value, {});
  const rows = Array.isArray(value)
    ? value
    : asArray<Record<string, unknown>>(
        safe.items ?? safe.news ?? safe.rows ?? safe.data,
      );

  return asArray<Record<string, unknown>>(rows)
    .map((row, index) => {
      const title = asString(row.title ?? row.headline, "").trim();
      const articleUrl = asString(
        row.article_url ?? row.articleUrl ?? row.url ?? row.link,
        "",
      ).trim();

      if (!title || !articleUrl) return null;

      return {
        id: asString(row.id ?? row.news_id, `cycling-news:${index}`),
        title,
        sourceName: asString(
          row.source_name ?? row.sourceName ?? row.source,
          "",
        ),
        articleUrl,
        publishedAt: asString(
          row.published_at ?? row.publishedAt ?? row.date,
          "",
        ),
      };
    })
    .filter((item): item is ExternalCyclingNewsItem => Boolean(item))
    .slice(0, 5);
}

async function loadExternalCyclingNews(): Promise<ExternalCyclingNewsItem[]> {
  try {
    const { data, error } = await supabase.rpc(
      "get_overview_external_cycling_news_v1",
      { p_limit: 5 },
    );

    if (error) {
      console.warn("Could not load external cycling news:", error.message);
      return [];
    }

    return normalizeExternalCyclingNews(data);
  } catch (err) {
    console.warn("External cycling news lookup failed:", err);
    return [];
  }
}

function normalizeClubHonours(value: unknown): ClubHonourItem[] {
  const safe = asObject<Record<string, unknown>>(value, {});
  const rows = Array.isArray(value)
    ? value
    : asArray<Record<string, unknown>>(
        safe.items ?? safe.honours ?? safe.rows ?? safe.data,
      );

  return asArray<Record<string, unknown>>(rows)
    .map((row, index) => {
      const raceName = asString(
        row.race_name ?? row.raceName ?? row.title,
        "",
      ).trim();
      const achievementLabel = asString(
        row.achievement_label ??
          row.achievementLabel ??
          row.result_label ??
          row.resultLabel,
        "",
      ).trim();

      if (!raceName || !achievementLabel) return null;

      const seasonYear = asNumber(row.season_year ?? row.seasonYear, 0);
      const seasonLabel =
        asString(row.season_label ?? row.seasonLabel, "") ||
        (seasonYear >= 2000 ? `Season ${seasonYear - 1999}` : "History");

      return {
        id: asString(row.id ?? row.achievement_id, `club-honour:${index}`),
        seasonLabel,
        dateLabel: asString(
          row.date_label ?? row.dateLabel ?? row.result_date ?? row.race_date,
          seasonLabel,
        ),
        raceName,
        raceCountryCode:
          asString(
            row.race_country_code ?? row.raceCountryCode ?? row.country_code,
            "",
          ) || null,
        raceCategory:
          asString(row.race_category ?? row.raceCategory ?? row.category, "") ||
          null,
        achievementLabel,
        riderName:
          asString(row.rider_name ?? row.riderName, "") || null,
        href:
          asString(row.href ?? row.race_href ?? row.raceHref, "") || undefined,
      };
    })
    .filter((item): item is ClubHonourItem => Boolean(item))
    .slice(0, 5);
}

async function loadClubHonours(
  mainClubId: string | null,
): Promise<ClubHonourItem[]> {
  if (!mainClubId) return [];

  try {
    const { data, error } = await supabase.rpc(
      "get_club_top_historical_results_v1",
      {
        p_club_id: mainClubId,
        p_limit: 5,
      },
    );

    if (error) {
      console.warn("Could not load club honours:", error.message);
      return [];
    }

    return normalizeClubHonours(data);
  } catch (err) {
    console.warn("Club honours lookup failed:", err);
    return [];
  }
}

function formatExternalNewsDate(value: string, latestLabel: string): string {
  if (!value) return latestLabel;

  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;

  return new Intl.DateTimeFormat("en", {
    month: "short",
    day: "2-digit",
  }).format(date);
}

function CyclingWorldNewsCard({
  items,
  loading,
}: {
  items: ExternalCyclingNewsItem[];
  loading: boolean;
}) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("news.cyclingWorldTitle")}
        subtitle={t("news.cyclingWorldSubtitle")}
      />

      {loading ? (
        <div className="mt-4 space-y-2">
          {Array.from({ length: 3 }).map((_, index) => (
            <div
              key={index}
              className="h-14 animate-pulse rounded-xl border border-slate-200 bg-slate-50"
            />
          ))}
        </div>
      ) : items.length > 0 ? (
        <div className="mt-4 space-y-2">
          {items.slice(0, 3).map((item) => (
            <a
              key={item.id}
              href={item.articleUrl}
              target="_blank"
              rel="noreferrer noopener"
              className="grid grid-cols-[72px_minmax(0,1fr)] items-center gap-3 rounded-xl border border-slate-200 bg-slate-50/70 px-3 py-2.5 transition hover:border-slate-300 hover:bg-white"
            >
              <div className="text-xs font-semibold text-slate-600">
                {formatExternalNewsDate(item.publishedAt, t("news.latest"))}
              </div>
              <div className="min-w-0">
                <div className="line-clamp-1 text-sm font-bold text-slate-950">
                  {item.title}
                </div>
                <div className="mt-0.5 flex items-center gap-1 text-xs text-slate-500">
                  <span>{item.sourceName || t("news.cyclingNews")}</span>
                  <span aria-hidden="true">↗</span>
                </div>
              </div>
            </a>
          ))}
        </div>
      ) : (
        <div className="mt-4 rounded-xl border border-dashed border-slate-300 bg-slate-50 px-4 py-6 text-sm text-slate-500">
          {t("news.noExternal")}
        </div>
      )}
    </Card>
  );
}

function ClubHonoursCard({
  items,
  loading,
}: {
  items: ClubHonourItem[];
  loading: boolean;
}) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <div className="flex items-start justify-between gap-3">
        <SectionTitle
          title={t("honours.title")}
          subtitle={t("honours.subtitle")}
        />
        <a
          href="#/dashboard/statistics/club-history"
          className="shrink-0 rounded-full border border-slate-200 bg-slate-50 px-3 py-1.5 text-xs font-bold text-slate-700 transition hover:border-slate-300 hover:bg-white"
          aria-label="Open the complete club history"
        >
          {t("honours.viewAll")}
        </a>
      </div>

      {loading ? (
        <div className="mt-3 space-y-2">
          {Array.from({ length: 5 }).map((_, index) => (
            <div
              key={index}
              className="h-10 animate-pulse rounded-lg border border-slate-200 bg-slate-50"
            />
          ))}
        </div>
      ) : items.length > 0 ? (
        <div className="mt-3">
          {items.map((item) => (
            <CompactRaceStrip
              key={item.id}
              dateLabel={
                item.dateLabel === "History" && item.seasonLabel === "History"
                  ? t("honours.history")
                  : item.dateLabel || item.seasonLabel
              }
              countryCode={item.raceCountryCode}
              title={item.raceName}
              category={item.raceCategory}
              details={item.achievementLabel}
              href={item.href}
            />
          ))}
        </div>
      ) : (
        <div className="mt-4 rounded-xl border border-dashed border-slate-300 bg-slate-50 px-4 py-6 text-sm text-slate-500">
          No historical honours are available yet.
        </div>
      )}
    </Card>
  );
}

// Deployment refresh marker: free operational Team Copilot v1.
function getOverviewCopilotDismissStorageKey(
  clubId: string,
  gameDateLabel: string,
) {
  return `ppm:overview-copilot-dismissed:${clubId}:${gameDateLabel}`;
}

function readOverviewCopilotDismissedIds(
  clubId: string,
  gameDateLabel: string,
): Set<string> {
  try {
    const raw = window.localStorage.getItem(
      getOverviewCopilotDismissStorageKey(clubId, gameDateLabel),
    );

    if (!raw) return new Set();

    const parsed = JSON.parse(raw);
    return new Set(
      Array.isArray(parsed)
        ? parsed.filter((value): value is string => typeof value === "string")
        : [],
    );
  } catch {
    return new Set();
  }
}

function writeOverviewCopilotDismissedIds(
  clubId: string,
  gameDateLabel: string,
  ids: Set<string>,
) {
  try {
    window.localStorage.setItem(
      getOverviewCopilotDismissStorageKey(clubId, gameDateLabel),
      JSON.stringify(Array.from(ids)),
    );
  } catch {
    // Local storage is best-effort only; unresolved backend signals still return next game day.
  }
}

function getOverviewCopilotAlertDomain(
  alert: AlertItem,
): OverviewCopilotDomain {
  const haystack = [
    alert.id,
    alert.label,
    alert.href,
    alert.typeCode,
  ]
    .filter(Boolean)
    .join(" ")
    .toLowerCase();

  if (/injur|sick|illness|health|fatigue|fitness|readiness/.test(haystack)) {
    return "medical";
  }

  if (/morale/.test(haystack)) return "morale";
  if (/training|camp/.test(haystack)) return "training";
  if (/equipment|jersey|suppl|mechanic/.test(haystack)) return "equipment";
  if (/scout/.test(haystack)) return "scouting";
  if (/race|calendar|startlist|lineup|stage plan|preparation/.test(haystack)) {
    return "race";
  }

  return "general";
}

function getOverviewCopilotDomainMessage(
  domain: OverviewCopilotDomain,
  t: (key: string, options?: Record<string, unknown>) => string,
) {
  switch (domain) {
    case "medical":
      return t("managerFocus.copilot.medicalBody");
    case "morale":
      return t("managerFocus.copilot.moraleBody");
    case "training":
      return t("managerFocus.copilot.trainingBody");
    case "equipment":
      return t("managerFocus.copilot.equipmentBody");
    case "scouting":
      return t("managerFocus.copilot.scoutingBody");
    case "race":
      return t("managerFocus.copilot.raceBody");
    default:
      return t("managerFocus.copilot.generalBody");
  }
}

function getOverviewCopilotActionLabel(
  domain: OverviewCopilotDomain,
  href: string | undefined,
  t: (key: string, options?: Record<string, unknown>) => string,
) {
  const normalizedHref = (href ?? "").toLowerCase();

  if (normalizedHref.includes("/finance")) {
    return t("managerFocus.copilot.openFinance");
  }
  if (normalizedHref.includes("/infrastructure")) {
    return t("managerFocus.copilot.openInfrastructure");
  }

  switch (domain) {
    case "medical":
    case "morale":
      return t("managerFocus.copilot.openSquad");
    case "training":
      return t("managerFocus.copilot.openTraining");
    case "equipment":
      return t("managerFocus.copilot.openEquipment");
    case "scouting":
      return t("managerFocus.copilot.openScouting");
    case "race":
      return t("managerFocus.copilot.openRace");
    default:
      return t("managerFocus.copilot.review");
  }
}

function buildOverviewCopilotItems({
  dashboard,
  raceWorld,
  healthRows,
  advisorRows,
  t,
}: {
  dashboard: DashboardOverviewData;
  raceWorld: OverviewRaceWorldData;
  healthRows: OverviewCopilotHealthRow[];
  advisorRows: StaffAdvisoryOverviewRow[];
  t: (key: string, options?: Record<string, unknown>) => string;
}): OverviewCopilotItem[] {
  const activeAdvisorRoles = new Set(
    advisorRows
      .filter(
        (row) =>
          row.advisory_status === "active" &&
          Number(row.remaining_game_seconds ?? 0) > 0,
      )
      .map((row) => row.role_type),
  );

  const suppressedDomains = new Set<OverviewCopilotDomain>();
  if (activeAdvisorRoles.has("sport_director")) suppressedDomains.add("race");
  if (activeAdvisorRoles.has("team_doctor")) suppressedDomains.add("medical");
  if (activeAdvisorRoles.has("mechanic")) suppressedDomains.add("equipment");
  if (activeAdvisorRoles.has("head_coach")) {
    suppressedDomains.add("training");
    suppressedDomains.add("morale");
  }
  if (activeAdvisorRoles.has("scout_analyst")) suppressedDomains.add("scouting");

  const items: OverviewCopilotItem[] = [];
  const seen = new Set<string>();

  const pushItem = (item: OverviewCopilotItem) => {
    if (suppressedDomains.has(item.domain)) return;
    if (seen.has(item.id)) return;
    seen.add(item.id);
    items.push(item);
  };

  const uniqueHealthRows = Array.from(
    new Map(
      healthRows
        .filter((row) => row.rider_id)
        .map((row) => [row.rider_id, row] as const),
    ).values(),
  );

  uniqueHealthRows.slice(0, 3).forEach((row, index) => {
    const status = (row.availability_status ?? "").trim().toLowerCase();
    const name = row.display_name?.trim() || t("managerFocus.copilot.riderFallback");

    const title =
      status === "injured"
        ? t("managerFocus.copilot.injuredTitle", { name })
        : status === "sick" || status === "ill" || status === "illness"
          ? t("managerFocus.copilot.sickTitle", { name })
          : t("managerFocus.copilot.unavailableTitle", { name });

    pushItem({
      id: `health:${row.rider_id}`,
      domain: "medical",
      tone: status === "injured" ? "danger" : "warning",
      priority: 10 + index,
      title,
      message: t("managerFocus.copilot.healthBody"),
      href: `#/dashboard/my-riders/${row.rider_id}`,
      actionLabel: t("managerFocus.copilot.viewRider"),
    });
  });

  const hasSpecificHealth = uniqueHealthRows.length > 0;

  dashboard.alerts.forEach((alert, index) => {
    const domain = getOverviewCopilotAlertDomain(alert);

    if (
      hasSpecificHealth &&
      domain === "medical" &&
      /injur|sick|illness|not fully fit/i.test(`${alert.id} ${alert.label}`)
    ) {
      return;
    }

    pushItem({
      id: `alert:${alert.id}`,
      domain,
      tone: alert.level,
      priority:
        alert.level === "danger"
          ? 20 + index
          : alert.level === "warning"
            ? 40 + index
            : alert.level === "info"
              ? 60 + index
              : 80 + index,
      title: alert.label,
      message: getOverviewCopilotDomainMessage(domain, t),
      href: normalizeDashboardHref(alert.href),
      actionLabel: getOverviewCopilotActionLabel(domain, alert.href, t),
    });
  });

  if (
    dashboard.squadPulse.morale > 0 &&
    dashboard.squadPulse.morale < 50
  ) {
    pushItem({
      id: "squad:low-morale",
      domain: "morale",
      tone: "warning",
      priority: 45,
      title: t("managerFocus.copilot.lowMoraleTitle"),
      message: t("managerFocus.copilot.lowMoraleBody"),
      href: "#/dashboard/squad",
      actionLabel: t("managerFocus.copilot.openSquad"),
    });
  }

  if (dashboard.squadPulse.expiringContracts > 0) {
    pushItem({
      id: "squad:contracts",
      domain: "general",
      tone: "warning",
      priority: 48,
      title: t("managerFocus.copilot.contractsTitle", {
        count: dashboard.squadPulse.expiringContracts,
      }),
      message: t("managerFocus.copilot.contractsBody"),
      href: "#/dashboard/squad",
      actionLabel: t("managerFocus.copilot.openSquad"),
    });
  }

  const nextRace = raceWorld.upcomingSchedule[0] ?? null;
  if (nextRace) {
    pushItem({
      id: `race:next:${nextRace.id}`,
      domain: "race",
      tone: "info",
      priority: 70,
      title: t("managerFocus.copilot.nextRaceTitle", {
        race: nextRace.title,
      }),
      message: [nextRace.dateLabel, nextRace.subtitle]
        .filter(Boolean)
        .join(" · "),
      href: nextRace.href ?? "#/dashboard/calendar",
      actionLabel: t("managerFocus.copilot.openRace"),
    });
  }

  return items.sort((a, b) => a.priority - b.priority).slice(0, 6);
}

function ManagerFocusCard({
  upcomingRaceCount,
  todayRaceCount,
  finance,
  operations,
  copilotItems,
  copilotLoading,
  onCopilotItemOpened,
}: {
  upcomingRaceCount: number;
  todayRaceCount: number;
  finance: FinanceHealth;
  operations: OperationItem[];
  copilotItems: OverviewCopilotItem[];
  copilotLoading: boolean;
  onCopilotItemOpened: (item: OverviewCopilotItem) => void;
}) {
  const { t } = useTranslation("overview");
  const [copilotIndex, setCopilotIndex] = React.useState(0);

  React.useEffect(() => {
    setCopilotIndex((current) =>
      copilotItems.length > 0 ? current % copilotItems.length : 0,
    );
  }, [copilotItems.length]);

  React.useEffect(() => {
    if (copilotItems.length <= 1) return undefined;

    const intervalId = window.setInterval(() => {
      setCopilotIndex((current) => (current + 1) % copilotItems.length);
    }, 30_000);

    return () => {
      window.clearInterval(intervalId);
    };
  }, [copilotItems.length]);

  const activeCopilotItem =
    copilotItems.length > 0
      ? copilotItems[copilotIndex % copilotItems.length]
      : null;

  const summaryItems = [
    {
      label: t("races.upcomingTitle"),
      value: String(upcomingRaceCount),
      detail: t("races.upcomingSubtitle"),
      valueClass: "text-sky-700",
    },
    {
      label: t("races.todayTitle"),
      value: String(todayRaceCount),
      detail: t("races.todayCurrent"),
      valueClass: todayRaceCount > 0 ? "text-violet-700" : "text-slate-700",
    },
    {
      label: t("finance.weeklyNet"),
      value: formatSignedCurrency(finance.weeklyNet),
      detail: formatCurrency(finance.balance),
      valueClass: finance.weeklyNet >= 0 ? "text-emerald-700" : "text-red-700",
    },
    {
      label: t("operations.title"),
      value: String(operations.length),
      detail: t("operations.subtitle"),
      valueClass: operations.length > 0 ? "text-emerald-700" : "text-slate-700",
    },
  ];

  const toneClasses: Record<OverviewCopilotTone, string> = {
    danger: "border-red-200 bg-red-50/70",
    warning: "border-amber-200 bg-amber-50/70",
    info: "border-sky-200 bg-sky-50/60",
    success: "border-emerald-200 bg-emerald-50/60",
  };

  const dotClasses: Record<OverviewCopilotTone, string> = {
    danger: "bg-red-500",
    warning: "bg-amber-500",
    info: "bg-sky-500",
    success: "bg-emerald-500",
  };

  return (
    <Card className="overflow-hidden">
      <div className="border-b border-slate-100 bg-gradient-to-r from-slate-50 via-white to-white px-5 py-4">
        <SectionTitle
          title={t("managerFocus.title")}
          subtitle={t("managerFocus.subtitle")}
        />
      </div>

      <div className="p-5">
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          {summaryItems.map((item) => (
            <div
              key={item.label}
              className="rounded-xl border border-slate-200 bg-slate-50/70 px-3.5 py-3"
            >
              <div className="text-[11px] font-medium text-slate-500">{item.label}</div>
              <div className={cn("mt-1 text-lg font-bold tabular-nums", item.valueClass)}>
                {item.value}
              </div>
              <div className="mt-0.5 truncate text-[10px] text-slate-400">
                {item.detail}
              </div>
            </div>
          ))}
        </div>

        <div className="mt-5 border-t border-slate-100 pt-4">
          <div className="flex items-center justify-between gap-3">
            <div className="flex items-center gap-2">
              <div className="text-xs font-semibold uppercase tracking-[0.14em] text-slate-500">
                {t("managerFocus.copilot.title")}
              </div>
              <span className="rounded-full bg-slate-100 px-2 py-0.5 text-[9px] font-semibold uppercase tracking-wide text-slate-500">
                {t("managerFocus.copilot.coreBadge")}
              </span>
            </div>

            {copilotItems.length > 1 ? (
              <div className="text-[10px] font-semibold tabular-nums text-slate-400">
                {copilotIndex + 1} / {copilotItems.length}
              </div>
            ) : null}
          </div>

          {copilotLoading ? (
            <div className="mt-3 h-[112px] animate-pulse rounded-xl border border-slate-200 bg-slate-50" />
          ) : activeCopilotItem ? (
            <div
              className={cn(
                "mt-3 min-h-[112px] rounded-xl border px-4 py-3.5",
                toneClasses[activeCopilotItem.tone],
              )}
            >
              <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                <div className="flex min-w-0 items-start gap-3">
                  <span
                    className={cn(
                      "mt-1.5 h-2.5 w-2.5 shrink-0 rounded-full",
                      dotClasses[activeCopilotItem.tone],
                    )}
                  />

                  <div className="min-w-0">
                    <div className="text-sm font-bold text-slate-950">
                      {activeCopilotItem.title}
                    </div>
                    <div className="mt-1 text-xs leading-5 text-slate-600">
                      {activeCopilotItem.message}
                    </div>
                  </div>
                </div>

                {activeCopilotItem.href ? (
                  <a
                    href={activeCopilotItem.href}
                    onClick={() => onCopilotItemOpened(activeCopilotItem)}
                    className="inline-flex shrink-0 items-center self-start rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-[11px] font-semibold text-slate-700 shadow-sm transition hover:border-sky-300 hover:text-sky-700 sm:self-center"
                  >
                    {activeCopilotItem.actionLabel ??
                      t("managerFocus.copilot.review")}
                    <span className="ml-1.5" aria-hidden="true">→</span>
                  </a>
                ) : null}
              </div>
            </div>
          ) : (
            <div className="mt-3 flex min-h-[112px] flex-col gap-3 rounded-xl border border-emerald-200 bg-emerald-50/60 px-4 py-4 sm:flex-row sm:items-center sm:justify-between">
              <div className="min-w-0">
                <div className="text-sm font-bold text-emerald-900">
                  {t("managerFocus.copilot.allClearTitle")}
                </div>
                <div className="mt-1 text-xs leading-5 text-emerald-800/80">
                  {t("managerFocus.copilot.allClearBody")}
                </div>
              </div>
              <a
                href="#/dashboard/calendar"
                className="inline-flex shrink-0 items-center self-start text-[11px] font-semibold text-emerald-800 hover:text-emerald-950 sm:self-center"
              >
                {t("managerFocus.copilot.openCalendar")}
                <span className="ml-1.5" aria-hidden="true">→</span>
              </a>
            </div>
          )}

        </div>
      </div>
    </Card>
  );
}

function SquadPulseOverviewCard({
  pulse,
  isPremium,
  premiumStatusLoading,
  onUnlock,
}: {
  pulse: SquadPulse;
  isPremium: boolean;
  premiumStatusLoading: boolean;
  onUnlock: () => void;
}) {
  const { t } = useTranslation("overview");

  if (premiumStatusLoading) {
    return <PremiumFeatureLoading />;
  }

  if (!isPremium) {
    return (
      <PremiumFeatureLock
        title={t("squad.title")}
        description={t("premiumCenter:integrations.overview.squadIntelligenceBody")}
      />
    );
  }

  const statusItems = [
    {
      label: t("squad.availableRiders"),
      value: pulse.availableRiders,
      valueClass: "text-emerald-700",
    },
    {
      label: t("squad.injured"),
      value: pulse.injured,
      valueClass: pulse.injured > 0 ? "text-red-700" : "text-slate-900",
    },
    {
      label: t("squad.sick"),
      value: pulse.sick,
      valueClass: pulse.sick > 0 ? "text-red-700" : "text-slate-900",
    },
    {
      label: t("squad.notFullyFit"),
      value: pulse.notFullyFit,
      valueClass: pulse.notFullyFit > 0 ? "text-amber-700" : "text-slate-900",
    },
    {
      label: t("squad.expiringContracts"),
      value: pulse.expiringContracts,
      valueClass: pulse.expiringContracts > 0 ? "text-amber-700" : "text-slate-900",
    },
  ];

  return (
    <Card className="overflow-hidden">
      <div className="border-b border-slate-100 bg-gradient-to-r from-white to-slate-50 px-5 py-4">
        <SectionTitle
          title={t("squad.title")}
          subtitle={t("squad.subtitle")}
        />
      </div>

      <div className="p-5">
        <div className="grid items-center gap-6 lg:grid-cols-[180px_minmax(0,1fr)]">
          <div className="flex justify-center">
            <div
              className="relative h-36 w-36 rounded-full"
              style={{
                background: `conic-gradient(#8b5cf6 0 ${Math.max(
                  0,
                  Math.min(100, pulse.readiness),
                )}%, #eef2f7 ${Math.max(
                  0,
                  Math.min(100, pulse.readiness),
                )}% 100%)`,
              }}
            >
              <div className="absolute inset-[13px] flex items-center justify-center rounded-full border border-slate-100 bg-white shadow-inner">
                <div className="text-center">
                  <div className="text-[10px] font-semibold uppercase tracking-[0.14em] text-slate-400">
                    {t("squad.readiness")}
                  </div>
                  <div className="mt-1 text-3xl font-bold tabular-nums text-slate-950">
                    {Math.round(pulse.readiness)}%
                  </div>
                  <div className="mt-1 text-xs font-semibold text-emerald-600">
                    {pulse.form}
                  </div>
                </div>
              </div>
            </div>
          </div>

          <div className="space-y-5">
            <ProgressMetric
              label={t("squad.fitness")}
              value={pulse.fitness}
              colorClass="bg-sky-500"
            />
            <ProgressMetric
              label={t("squad.morale")}
              value={pulse.morale}
              colorClass="bg-emerald-500"
            />

            <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
              {statusItems.map((item) => (
                <div
                  key={item.label}
                  className="rounded-xl border border-slate-200 bg-slate-50 px-3 py-3 text-center"
                >
                  <div className={cn("text-xl font-bold tabular-nums", item.valueClass)}>
                    {item.value}
                  </div>
                  <div className="mt-1 text-[10px] leading-4 text-slate-500">
                    {item.label}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>
    </Card>
  );
}

/**
 * CompactOperationsCard
 * Right-rail version of active operations without large boxes.
 */
function CompactOperationsCard({
  operations,
}: {
  operations: OperationItem[];
}) {
  const { t } = useTranslation("overview");

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("operations.title")}
        subtitle={t("operations.subtitle")}
      />

      {operations.length > 0 ? (
        <div className="mt-4 divide-y divide-slate-100">
          {operations.slice(0, 6).map((item) => (
            <a
              key={item.id}
              href={item.href ?? "#/dashboard"}
              className="block py-3 transition hover:bg-slate-50"
            >
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <div className="truncate text-sm font-bold text-slate-950">
                    {item.title}
                  </div>
                  <div className="mt-1 line-clamp-2 text-xs text-slate-500">
                    {item.subtitle}
                  </div>
                </div>
                {item.statusLabel ? (
                  <span className="shrink-0 rounded-full bg-slate-100 px-2 py-1 text-[11px] font-bold text-slate-600">
                    {item.statusLabel}
                  </span>
                ) : null}
              </div>
            </a>
          ))}
        </div>
      ) : (
        <div className="mt-4 text-sm text-slate-500">
          {t("operations.nothing")}
        </div>
      )}
    </Card>
  );
}

function SeasonSnapshotCard({ stats }: { stats: OverviewSeasonSnapshot }) {
  const { t } = useTranslation("overview");
  const items = [
    {
      label: t("seasonSnapshot.races"),
      value: stats.races,
      cardClass: "border-sky-100 bg-sky-50/70",
      valueClass: "text-sky-700",
    },
    {
      label: t("seasonSnapshot.stages"),
      value: stats.stages,
      cardClass: "border-indigo-100 bg-indigo-50/70",
      valueClass: "text-indigo-700",
    },
    {
      label: t("seasonSnapshot.internationalPoints"),
      value: stats.internationalPoints,
      cardClass: "border-emerald-100 bg-emerald-50/70",
      valueClass: "text-emerald-700",
    },
    {
      label: t("seasonSnapshot.wins"),
      value: stats.wins,
      cardClass: "border-amber-100 bg-amber-50/70",
      valueClass: "text-amber-700",
    },
    {
      label: t("seasonSnapshot.podiums"),
      value: stats.podiums,
      cardClass: "border-fuchsia-100 bg-fuchsia-50/70",
      valueClass: "text-fuchsia-700",
    },
    {
      label: t("seasonSnapshot.top10"),
      value: stats.top10s,
      cardClass: "border-violet-100 bg-violet-50/70",
      valueClass: "text-violet-700",
    },
    {
      label: t("seasonSnapshot.jerseys"),
      value: stats.jerseys,
      cardClass: "border-rose-100 bg-rose-50/70",
      valueClass: "text-rose-700",
    },
    {
      label: t("seasonSnapshot.bestGc"),
      value: stats.bestGc ? `${stats.bestGc}.` : "—",
      cardClass: "border-cyan-100 bg-cyan-50/70",
      valueClass: "text-cyan-700",
    },
  ];

  return (
    <Card className="p-5">
      <div>
        <h3 className="text-base font-normal text-slate-900">
          {t("seasonSnapshot.title")}
        </h3>
        <p className="mt-1 text-sm font-normal text-slate-500">
          {t("seasonSnapshot.subtitle")}
        </p>
      </div>

      <div className="mt-5 grid grid-cols-2 gap-3 md:grid-cols-4">
        {items.map((item) => (
          <div
            key={item.label}
            className={`rounded-2xl border px-4 py-4 ${item.cardClass}`}
          >
            <div className="text-[10px] font-normal uppercase tracking-[0.16em] text-slate-500">
              {item.label}
            </div>
            <div
              className={`mt-2 text-2xl font-light tabular-nums ${item.valueClass}`}
              style={{ fontWeight: 300 }}
            >
              {item.value}
            </div>
          </div>
        ))}
      </div>
    </Card>
  );
}

type FinancePeriodKey = "weekly" | "monthly" | "season";

function getFinancePeriodValues(
  finance: FinanceHealth,
  period: FinancePeriodKey,
  label: string,
) {
  switch (period) {
    case "weekly":
      return {
        label,
        income: finance.weeklyOperatingIncome,
        expenses: finance.weeklyOperatingExpense,
      };
    case "season":
      return {
        label,
        income: finance.seasonOperatingIncome,
        expenses: finance.seasonOperatingExpense,
      };
    case "monthly":
    default:
      return {
        label,
        income: finance.monthlyOperatingIncome,
        expenses: finance.monthlyOperatingExpense,
      };
  }
}

/**
 * IncomeExpenseCard
 * Replaces the emergency debt card with a simple income/expense pie style view.
 */
function FinanceOverviewCard({ finance }: { finance: FinanceHealth }) {
  const { t } = useTranslation("overview");
  const [period, setPeriod] = React.useState<FinancePeriodKey>("monthly");

  const periodLabel =
    period === "weekly"
      ? t("finance.weekly")
      : period === "season"
        ? t("finance.season")
        : t("finance.monthly");
  const periodConfig = getFinancePeriodValues(finance, period, periodLabel);

  const income = Math.max(0, periodConfig.income);
  const expenses = Math.abs(periodConfig.expenses);
  const total = Math.max(1, income + expenses);
  const incomePct = Math.round((income / total) * 100);
  const expensePct = 100 - incomePct;
  const net = income - expenses;

  const compactMetrics = [
    {
      label: t("finance.sponsorIncome"),
      value: formatCurrency(finance.sponsorIncome),
      valueClass: "text-emerald-700",
    },
    {
      label: t("finance.recurringPolicyCost"),
      value: formatCurrency(finance.recurringPolicyCost),
      valueClass: finance.recurringPolicyCost > 0 ? "text-red-700" : "text-slate-900",
    },
    {
      label: t("finance.nextTripForecast"),
      value: formatCurrency(finance.nextTripForecast),
      valueClass: finance.nextTripForecast > 0 ? "text-red-700" : "text-slate-900",
    },
    {
      label: t("finance.latestMajorTransaction"),
      value: formatSignedCurrency(finance.latestTransactionAmount),
      valueClass:
        finance.latestTransactionAmount >= 0 ? "text-emerald-700" : "text-red-700",
      hint: finance.latestTransactionLabel,
    },
  ];

  return (
    <Card className="overflow-hidden">
      <div className="border-b border-slate-100 bg-gradient-to-br from-white via-white to-slate-50 px-5 py-5">
        <SectionTitle
          title={t("finance.healthTitle")}
          subtitle={t("finance.healthSubtitle")}
        />
      </div>

      <div className="p-5">
        <div className="grid grid-cols-2 gap-3">
          <div className="rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-3">
            <div className="text-xs text-slate-500">{t("finance.balance")}</div>
            <div className="mt-1 text-base font-bold tabular-nums text-slate-950">
              {formatCurrency(finance.balance)}
            </div>
          </div>
          <div className="rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-3">
            <div className="text-xs text-slate-500">{t("finance.weeklyNet")}</div>
            <div
              className={cn(
                "mt-1 text-base font-bold tabular-nums",
                finance.weeklyNet >= 0 ? "text-emerald-700" : "text-red-700",
              )}
            >
              {formatSignedCurrency(finance.weeklyNet)}
            </div>
          </div>
        </div>

        <div className="mt-5 border-t border-slate-100 pt-5">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <div className="text-sm font-semibold text-slate-950">
                {t("finance.incomeExpensesTitle")}
              </div>
              <div className="mt-0.5 text-xs text-slate-500">
                {t("finance.operatingBalance", { period: periodConfig.label })}
              </div>
            </div>

            <div className="grid grid-cols-3 rounded-lg bg-slate-100 p-1">
              {(["weekly", "monthly", "season"] as const).map((option) => (
                <button
                  key={option}
                  type="button"
                  onClick={() => setPeriod(option)}
                  className={cn(
                    "rounded-md px-2.5 py-1.5 text-[10px] font-bold transition",
                    period === option
                      ? "bg-white text-slate-950 shadow-sm"
                      : "text-slate-500 hover:text-slate-800",
                  )}
                >
                  {option === "weekly"
                    ? t("finance.week")
                    : option === "monthly"
                      ? t("finance.month")
                      : t("finance.season")}
                </button>
              ))}
            </div>
          </div>

          <div className="mt-4 grid items-center gap-3 sm:grid-cols-2">
            <div className="flex min-w-0 items-center justify-center">
              <div
                className="relative h-32 w-32 rounded-full"
                style={{
                  background: `conic-gradient(#10b981 0 ${incomePct}%, #ef4444 ${incomePct}% 100%)`,
                }}
              >
                <div className="absolute inset-[12px] flex items-center justify-center rounded-full bg-white">
                  <div className="px-1 text-center">
                    <div className="text-[9px] font-semibold uppercase tracking-[0.12em] text-slate-400">
                      {t("finance.net")}
                    </div>
                    <div
                      className={cn(
                        "mt-0.5 text-[12px] font-bold tabular-nums",
                        net >= 0 ? "text-emerald-700" : "text-red-700",
                      )}
                    >
                      {formatSignedCurrency(net)}
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div className="flex min-w-0 items-center justify-center">
              <div className="w-full max-w-[190px] space-y-2">
                <div className="flex items-center justify-between gap-3 rounded-lg border border-emerald-100 bg-emerald-50/60 px-2.5 py-2">
                  <div className="flex min-w-0 items-center gap-2">
                    <span className="h-2 w-2 shrink-0 rounded-full bg-emerald-500" />
                    <span className="truncate text-xs font-medium text-slate-700">
                      {t("finance.incomePercent", { percent: incomePct })}
                    </span>
                  </div>
                  <span className="shrink-0 text-xs font-bold tabular-nums text-emerald-700">
                    {formatCurrency(income)}
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 rounded-lg border border-red-100 bg-red-50/60 px-2.5 py-2">
                  <div className="flex min-w-0 items-center gap-2">
                    <span className="h-2 w-2 shrink-0 rounded-full bg-red-500" />
                    <span className="truncate text-xs font-medium text-slate-700">
                      {t("finance.expensesPercent", { percent: expensePct })}
                    </span>
                  </div>
                  <span className="shrink-0 text-xs font-bold tabular-nums text-red-700">
                    {formatCurrency(expenses)}
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 rounded-lg border border-slate-200 bg-white px-2.5 py-2">
                  <span className="text-xs font-semibold text-slate-700">
                    {t("finance.finalBalance")}
                  </span>
                  <span
                    className={cn(
                      "shrink-0 text-xs font-bold tabular-nums",
                      net >= 0 ? "text-emerald-700" : "text-red-700",
                    )}
                  >
                    {formatSignedCurrency(net)}
                  </span>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div className="mt-5 grid grid-cols-1 gap-2 border-t border-slate-100 pt-5 sm:grid-cols-2">
          {compactMetrics.map((metric) => (
            <div
              key={metric.label}
              className="min-w-0 rounded-lg border border-slate-200 bg-slate-50 px-2.5 py-2"
            >
              <div className="truncate text-[11px] text-slate-500">{metric.label}</div>
              <div className={cn("mt-0.5 truncate text-sm font-bold tabular-nums", metric.valueClass)}>
                {metric.value}
              </div>
              {"hint" in metric && metric.hint ? (
                <div className="mt-0.5 truncate text-[10px] text-slate-400">
                  {metric.hint}
                </div>
              ) : null}
            </div>
          ))}
        </div>
      </div>
    </Card>
  );
}

/**
 * KpiSection
 * Moved lower on the page so it no longer dominates the top of the overview.
 */
function KpiSection({ items }: { items: KpiItem[] }) {
  const { t } = useTranslation("overview");

  if (items.length === 0) return null;

  return (
    <Card className="p-5">
      <SectionTitle
        title={t("clubSnapshot.title")}
        subtitle={t("clubSnapshot.subtitle")}
      />
      <div className="mt-5 grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-3">
        {items.map((item) => (
          <KpiCard key={item.label} item={item} />
        ))}
      </div>
    </Card>
  );
}

/**
 * DashboardSkeleton
 * Skeleton layout while the overview data is loading.
 */
function DashboardSkeleton() {
  return (
    <div className="w-full space-y-6">
      <div className="h-20 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-6">
        {Array.from({ length: 6 }).map((_, i) => (
          <div
            key={i}
            className="h-28 animate-pulse rounded-2xl border border-slate-200 bg-slate-100"
          />
        ))}
      </div>
      <div className="grid grid-cols-12 gap-6">
        <div className="col-span-12 space-y-6 xl:col-span-8">
          <div className="h-72 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-72 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-64 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-56 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-64 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
        </div>
        <div className="col-span-12 space-y-6 xl:col-span-4">
          <div className="h-72 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-80 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-72 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
          <div className="h-72 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
        </div>
      </div>
      <div className="h-40 animate-pulse rounded-2xl border border-slate-200 bg-slate-100" />
    </div>
  );
}

/**
 * OverviewPage
 * Top-level dashboard overview page component.
 */
export default function OverviewPage() {
  const { t } = useTranslation("overview");
  const [data, setData] = React.useState<DashboardOverviewData | null>(null);
  const [raceHub, setRaceHub] = React.useState<OverviewTeamRaceHub>({
    lastTeamRace: null,
    nextTeamRace: null,
  });
  const [raceWorld, setRaceWorld] = React.useState<OverviewRaceWorldData>(
    EMPTY_RACE_WORLD_DATA,
  );
  const [raceWorldLoading, setRaceWorldLoading] = React.useState(true);
  const [copilotHealthRows, setCopilotHealthRows] = React.useState<
    OverviewCopilotHealthRow[]
  >([]);
  const [copilotAdvisorRows, setCopilotAdvisorRows] = React.useState<
    StaffAdvisoryOverviewRow[]
  >([]);
  const [copilotContextLoading, setCopilotContextLoading] =
    React.useState(true);
  const [dismissedCopilotIds, setDismissedCopilotIds] = React.useState<
    Set<string>
  >(() => new Set());
  const [attentionAlerts, setAttentionAlerts] = React.useState<AlertItem[]>([]);
  const [priorityActionAlerts, setPriorityActionAlerts] = React.useState<AlertItem[]>([]);
  const [openedAttentionKeys, setOpenedAttentionKeys] = React.useState<Set<string>>(
    () => readOpenedAttentionKeys(),
  );
  const [squadPulseOverride, setSquadPulseOverride] =
    React.useState<SquadPulse | null>(null);
  const [seasonSnapshot, setSeasonSnapshot] =
    React.useState<OverviewSeasonSnapshot | null>(null);
  const [seasonSnapshotLoadState, setSeasonSnapshotLoadState] =
    React.useState<"loading" | "ready" | "unavailable">("loading");
  const [externalCyclingNews, setExternalCyclingNews] = React.useState<
    ExternalCyclingNewsItem[]
  >([]);
  const [clubHonours, setClubHonours] = React.useState<ClubHonourItem[]>([]);
  const [externalCyclingNewsLoading, setExternalCyclingNewsLoading] =
    React.useState(true);
  const [clubHonoursLoading, setClubHonoursLoading] = React.useState(true);
  const [raceHubLoading, setRaceHubLoading] = React.useState(false);
  const [premiumStatus, setPremiumStatus] =
    React.useState<PremiumStatusRow | null>(null);
  const [premiumStatusLoading, setPremiumStatusLoading] = React.useState(true);
  const [coinBalance, setCoinBalance] = React.useState<number | null>(null);
  const [coinBalanceLoading, setCoinBalanceLoading] = React.useState(true);
  const [loading, setLoading] = React.useState(true);
  const [refreshing, setRefreshing] = React.useState(false);
  const [error, setError] = React.useState<string | null>(null);
  const [tutorialLoading, setTutorialLoading] = React.useState(true);
  const [tutorialMode, setTutorialMode] = React.useState<
    "closed" | "invite" | "steps"
  >("closed");
  const [tutorialStepIndex, setTutorialStepIndex] = React.useState(0);
  const [menuTutorialLoading, setMenuTutorialLoading] = React.useState(true);
  const [menuTutorialMode, setMenuTutorialMode] = React.useState<
    "closed" | "invite" | "steps"
  >("closed");
  const [menuTutorialStepIndex, setMenuTutorialStepIndex] = React.useState(0);

  const dataRef = React.useRef<DashboardOverviewData | null>(null);

  React.useEffect(() => {
    dataRef.current = data;
  }, [data]);

  React.useEffect(() => {
    let alive = true;

    const merged = mergeOverviewAlerts(
      data?.alerts ?? [],
      attentionAlerts,
    ).filter((item) => !isAttentionItemDismissed(item, openedAttentionKeys));

    void filterOverviewPriorityActions(merged)
      .then((filtered) => {
        if (alive) setPriorityActionAlerts(filtered);
      })
      .catch((err) => {
        console.warn("Priority action filtering failed:", err);
        if (alive) {
          setPriorityActionAlerts(
            merged.filter((item) => shouldShowPriorityActionItem(item)),
          );
        }
      });

    return () => {
      alive = false;
    };
  }, [data?.alerts, attentionAlerts, openedAttentionKeys]);

  React.useEffect(() => {
    const refreshOpenedAttentionKeys = () => {
      setOpenedAttentionKeys(readOpenedAttentionKeys());
    };

    window.addEventListener("storage", refreshOpenedAttentionKeys);
    window.addEventListener("focus", refreshOpenedAttentionKeys);
    window.addEventListener(
      OVERVIEW_ATTENTION_DISMISSED_EVENT,
      refreshOpenedAttentionKeys,
    );

    return () => {
      window.removeEventListener("storage", refreshOpenedAttentionKeys);
      window.removeEventListener("focus", refreshOpenedAttentionKeys);
      window.removeEventListener(
        OVERVIEW_ATTENTION_DISMISSED_EVENT,
        refreshOpenedAttentionKeys,
      );
    };
  }, []);

  React.useEffect(() => {
    let alive = true;
    const clubId = data?.club.id?.trim() || null;

    if (!clubId) {
      setCopilotHealthRows([]);
      setCopilotAdvisorRows([]);
      setCopilotContextLoading(false);
      return () => {
        alive = false;
      };
    }

    async function loadCopilotContext(showLoading = false) {
      if (showLoading) setCopilotContextLoading(true);

      const [healthResult, advisorResult] = await Promise.all([
        supabase.rpc("get_club_health_overview", { p_club_id: clubId }),
        supabase.rpc("staff_advisory_get_overview_v2", {
          p_club_id: clubId,
        }),
      ]);

      if (!alive) return;

      if (healthResult.error) {
        console.warn(
          "Could not load Team Copilot health context:",
          healthResult.error.message,
        );
        setCopilotHealthRows([]);
      } else {
        setCopilotHealthRows(
          asArray<OverviewCopilotHealthRow>(healthResult.data),
        );
      }

      if (advisorResult.error) {
        console.warn(
          "Could not load Team Copilot advisor ownership:",
          advisorResult.error.message,
        );
        setCopilotAdvisorRows([]);
      } else {
        setCopilotAdvisorRows(
          asArray<StaffAdvisoryOverviewRow>(advisorResult.data),
        );
      }

      setCopilotContextLoading(false);
    }

    void loadCopilotContext(true);

    const handleFocus = () => {
      void loadCopilotContext(false);
    };

    window.addEventListener("focus", handleFocus);

    return () => {
      alive = false;
      window.removeEventListener("focus", handleFocus);
    };
  }, [data?.club.id]);

  React.useEffect(() => {
    const clubId = data?.club.id?.trim() || null;
    const gameDateLabel = data?.club.dateLabel?.trim() || "";

    if (!clubId || !gameDateLabel) {
      setDismissedCopilotIds(new Set());
      return;
    }

    setDismissedCopilotIds(
      readOverviewCopilotDismissedIds(clubId, gameDateLabel),
    );
  }, [data?.club.id, data?.club.dateLabel]);

  React.useEffect(() => {
    let alive = true;

    async function loadOverviewMonetizationStatus() {
      setPremiumStatusLoading(true);
      setCoinBalanceLoading(true);

      const [premiumResult, coinResult] = await Promise.all([
        supabase.rpc("get_my_premium_status"),
        supabase.rpc("get_my_coin_status"),
      ]);

      if (!alive) return;

      if (premiumResult.error) {
        console.warn(
          "Could not load Overview Premium status:",
          premiumResult.error.message,
        );
        setPremiumStatus(null);
      } else {
        const premiumRows = Array.isArray(premiumResult.data)
          ? (premiumResult.data as PremiumStatusRow[])
          : premiumResult.data
            ? [premiumResult.data as PremiumStatusRow]
            : [];

        setPremiumStatus(premiumRows[0] ?? null);
      }

      if (coinResult.error) {
        console.warn(
          "Could not load Overview coin balance:",
          coinResult.error.message,
        );
        setCoinBalance(null);
      } else {
        const coinRows = Array.isArray(coinResult.data)
          ? (coinResult.data as CoinStatusRow[])
          : coinResult.data
            ? [coinResult.data as CoinStatusRow]
            : [];

        const nextBalance = Number(coinRows[0]?.balance ?? Number.NaN);
        setCoinBalance(
          Number.isFinite(nextBalance) ? Math.max(0, nextBalance) : null,
        );
      }

      setPremiumStatusLoading(false);
      setCoinBalanceLoading(false);
    }

    void loadOverviewMonetizationStatus();

    const handleFocus = () => {
      void loadOverviewMonetizationStatus();
    };

    window.addEventListener("focus", handleFocus);

    return () => {
      alive = false;
      window.removeEventListener("focus", handleFocus);
    };
  }, []);

  React.useEffect(() => {
    let alive = true;

    async function loadOverviewTutorialProgress() {
      setTutorialLoading(true);

      const autoStartMenuTutorial =
        window.sessionStorage.getItem("ppm:auto-start-tutorial") === "menu";

      if (autoStartMenuTutorial) {
        if (!alive) return;

        setTutorialMode("closed");
        setTutorialLoading(false);
        return;
      }

      const progress = await getTutorialProgress("overview");

      if (!alive) return;

      if (!progress || progress.status === "not_started") {
        // Manual starts are saved as "started" and handled below. Suppress
        // automatic onboarding for managers who explicitly turned off prompts.
        const { data: currentAuth } = await supabase.auth.getUser();
        const userId = currentAuth.user?.id;
        if (!userId) {
          setTutorialMode("closed");
          setTutorialLoading(false);
          return;
        }
        {
          const { data: preferences, error: prefError } = await supabase
            .from("user_tutorial_preferences")
            .select("auto_tutorials_disabled")
            .eq("user_id", userId)
            .maybeSingle();
          if (!alive) return;
          if (prefError || preferences?.auto_tutorials_disabled === true) {
            if (prefError) console.warn("Could not verify tutorial auto-prompt preference:", prefError.message);
            setTutorialMode("closed");
            setTutorialLoading(false);
            return;
          }
        }
        // New managers start the core tutorial automatically during their
        // first game session, matching the Tennis Legacy onboarding model.
        // Existing accounts are backfilled to skipped by the accompanying
        // migration so they are not unexpectedly forced through onboarding.
        const firstStep = overviewTutorialSteps[0];
        await saveTutorialProgress(
          "overview",
          "started",
          firstStep?.key ?? null,
        );

        if (!alive) return;

        setTutorialStepIndex(0);
        setTutorialMode("steps");
      } else if (progress.status === "started") {
        const savedStepIndex = overviewTutorialSteps.findIndex(
          (step) => step.key === progress.last_step_key,
        );

        setTutorialStepIndex(savedStepIndex >= 0 ? savedStepIndex : 0);
        setTutorialMode("steps");
      } else {
        setTutorialMode("closed");
      }

      setTutorialLoading(false);
    }

    loadOverviewTutorialProgress();

    return () => {
      alive = false;
    };
  }, []);

  React.useEffect(() => {
    let alive = true;

    async function loadMenuTutorialProgress() {
      setMenuTutorialLoading(true);

      const autoStartTutorial =
        window.sessionStorage.getItem("ppm:auto-start-tutorial") === "menu";

      if (autoStartTutorial) {
        // Complete a manually requested tutorial chain even when automatic
        // prompts are globally disabled; otherwise respect the stored choice.
        const manualChain = window.sessionStorage.getItem("ppm:manual-tutorial-chain") === "1";
        const { data: currentAuth } = await supabase.auth.getUser();
        const userId = currentAuth.user?.id;
        if (!userId && !manualChain) {
          window.sessionStorage.removeItem("ppm:auto-start-tutorial");
          setMenuTutorialMode("closed");
          setMenuTutorialLoading(false);
          return;
        }
        if (userId && !manualChain) {
          const { data: preferences, error: prefError } = await supabase
            .from("user_tutorial_preferences")
            .select("auto_tutorials_disabled")
            .eq("user_id", userId)
            .maybeSingle();
          if (!alive) return;
          if (prefError || preferences?.auto_tutorials_disabled === true) {
            window.sessionStorage.removeItem("ppm:auto-start-tutorial");
            setMenuTutorialMode("closed");
            setMenuTutorialLoading(false);
            return;
          }
        }
        window.sessionStorage.removeItem("ppm:auto-start-tutorial");

        const firstStep = menuTutorialSteps[0];

        await saveTutorialProgress("menu", "started", firstStep?.key ?? null);

        if (!alive) return;

        setMenuTutorialStepIndex(0);
        setMenuTutorialMode("steps");
        setMenuTutorialLoading(false);
        return;
      }

      const progress = await getTutorialProgress("menu");

      if (!alive) return;

      if (progress?.status === "started") {
        const savedStepIndex = menuTutorialSteps.findIndex(
          (step) => step.key === progress.last_step_key,
        );

        setMenuTutorialStepIndex(savedStepIndex >= 0 ? savedStepIndex : 0);
        setMenuTutorialMode("steps");
      } else {
        setMenuTutorialMode("closed");
      }

      setMenuTutorialLoading(false);
    }

    void loadMenuTutorialProgress();

    return () => {
      alive = false;
    };
  }, []);

  React.useEffect(() => {
    let alive = true;
    let inFlight = false;
    let lastFastWidgetKey: string | null = null;
    let lastFastScheduleClubId: string | null = null;

    async function loadBootstrapMainClubId(): Promise<string | null> {
      try {
        const cachedRaw = window.localStorage.getItem("ppm-main-club");

        if (cachedRaw) {
          try {
            const cached = JSON.parse(cachedRaw) as Record<string, unknown>;
            const cachedClubId = asString(cached.id, "");
            const cachedClubType = asString(cached.club_type, "main").toLowerCase();

            if (cachedClubId && cachedClubType === "main") {
              return cachedClubId;
            }
          } catch (cacheError) {
            console.warn("Overview cached main-club lookup failed:", cacheError);
          }
        }

        const { data: authData, error: authError } = await supabase.auth.getUser();

        if (authError) {
          console.warn("Overview bootstrap auth lookup failed:", authError.message);
          return null;
        }

        const userId = authData.user?.id ?? null;
        if (!userId) return null;

        const { data: club, error: clubError } = await supabase
          .from("clubs")
          .select("id")
          .eq("owner_user_id", userId)
          .eq("club_type", "main")
          .is("deleted_at", null)
          .order("created_at", { ascending: true })
          .limit(1)
          .maybeSingle();

        if (clubError) {
          console.warn("Overview bootstrap club lookup failed:", clubError.message);
          return null;
        }

        return asString((club as Record<string, unknown> | null)?.id, "") || null;
      } catch (err) {
        console.warn("Overview bootstrap club lookup failed:", err);
        return null;
      }
    }

    function startFastRaceSchedule(mainClubId: string | null): void {
      if (!mainClubId || lastFastScheduleClubId === mainClubId) return;
      lastFastScheduleClubId = mainClubId;

      void loadOverviewRaceScheduleData(mainClubId)
        .then((loadedSchedule) => {
          if (!alive) return;

          setRaceWorld((current) => ({
            ...current,
            upcomingSchedule: loadedSchedule.upcomingSchedule,
            todayRaces: loadedSchedule.todayRaces,
          }));
        })
        .catch((err) => {
          console.warn("Fast overview schedule load failed:", err);
        });
    }

    function startFastOverviewWidgets(
      mainClubId: string | null,
      seasonYear: number,
    ): void {
      if (!mainClubId) return;

      startFastRaceSchedule(mainClubId);

      const key = `${mainClubId}:${seasonYear}`;
      if (lastFastWidgetKey === key) return;
      lastFastWidgetKey = key;

      void loadOverviewAttentionItems(mainClubId).then((loadedAttentionAlerts) => {
        if (alive) {
          setAttentionAlerts(loadedAttentionAlerts);
        }
      }).catch((err) => {
        console.warn("Fast overview attention load failed:", err);
      });

      setRaceHubLoading(true);
      void loadOverviewTeamRaceHub(mainClubId, seasonYear).then((loadedRaceHub) => {
        if (alive) {
          setRaceHub(loadedRaceHub);
        }
      }).catch((err) => {
        console.warn("Fast overview team race hub load failed:", err);
      }).finally(() => {
        if (alive) {
          setRaceHubLoading(false);
        }
      });

      setRaceWorldLoading(true);
      void loadOverviewRaceWorldData(mainClubId, seasonYear)
        .then((loadedRaceWorld) => {
          if (!alive) return;

          setRaceWorld((current) => ({
            upcomingSchedule:
              current.upcomingSchedule.length > 0
                ? current.upcomingSchedule
                : loadedRaceWorld.upcomingSchedule,
            todayRaces:
              current.todayRaces.length > 0
                ? current.todayRaces
                : loadedRaceWorld.todayRaces,
            worldNews:
              loadedRaceWorld.worldNews.length > 0
                ? loadedRaceWorld.worldNews
                : current.worldNews,
          }));
        })
        .catch((err) => {
          console.warn("Background overview race world load failed:", err);
        })
        .finally(() => {
          if (alive) setRaceWorldLoading(false);
        });

      void loadOverviewSquadPulse(mainClubId).then((loadedSquadPulse) => {
        if (alive) {
          setSquadPulseOverride(loadedSquadPulse);
        }
      }).catch((err) => {
        console.warn("Fast overview squad pulse load failed:", err);
      });

      setSeasonSnapshot(null);
      setSeasonSnapshotLoadState("loading");
      void loadOverviewSeasonSnapshot(mainClubId, seasonYear).then((loadedSeasonSnapshot) => {
        if (alive && lastFastWidgetKey === key) {
          setSeasonSnapshot(loadedSeasonSnapshot);
          setSeasonSnapshotLoadState(loadedSeasonSnapshot ? "ready" : "unavailable");
        }
      }).catch((err) => {
        console.warn("Fast overview season snapshot load failed:", err);
        if (alive && lastFastWidgetKey === key) {
          setSeasonSnapshot(null);
          setSeasonSnapshotLoadState("unavailable");
        }
      });


      setExternalCyclingNewsLoading(true);
      void loadExternalCyclingNews()
        .then((loadedNews) => {
          if (alive) setExternalCyclingNews(loadedNews);
        })
        .catch((err) => {
          console.warn("Fast external cycling news load failed:", err);
        })
        .finally(() => {
          if (alive) setExternalCyclingNewsLoading(false);
        });

      setClubHonoursLoading(true);
      void loadClubHonours(mainClubId)
        .then((loadedHonours) => {
          if (alive) setClubHonours(loadedHonours);
        })
        .catch((err) => {
          console.warn("Fast club honours load failed:", err);
        })
        .finally(() => {
          if (alive) setClubHonoursLoading(false);
        });
    }

    async function enrichOverviewPayload(normalizedInput: DashboardOverviewData): Promise<void> {
      let normalized = normalizedInput;

      try {
        const clubId =
          normalized.club.id && normalized.club.id.trim().length > 0
            ? normalized.club.id
            : null;

        const { data: sponsorData, error: sponsorError } = await supabase.rpc(
          "sponsor_get_dashboard",
          {
            p_club_id: clubId,
          },
        );

        if (sponsorError) {
          console.error("Sponsor dashboard RPC error", sponsorError);
        } else if (sponsorData) {
          const dashboard = sponsorData as SponsorDashboardForOverview;
          const sponsorClubId = asString(dashboard.club_id);

          if (sponsorClubId && !normalized.club.id) {
            normalized = {
              ...normalized,
              club: {
                ...normalized.club,
                id: sponsorClubId,
              },
            };
          }

          const signedMain = Array.isArray(dashboard.signed_sponsors)
            ? dashboard.signed_sponsors.find(
                (s) =>
                  (s.sponsor_kind ?? "").toString().toLowerCase() === "main",
              )
            : undefined;

          if (signedMain) {
            const logoUrl = resolveMainSponsorLogoUrlFromDashboard(signedMain);
            const signedStatus = (signedMain.status ?? "")
              .toString()
              .toLowerCase();
            const isSignedByStatus =
              signedStatus === "signed" ||
              signedStatus === "active" ||
              signedStatus === "running" ||
              signedStatus === "current";

            normalized = {
              ...normalized,
              mainSponsor: {
                ...normalized.mainSponsor,
                name: signedMain.name || normalized.mainSponsor.name,
                logoUrl: logoUrl || normalized.mainSponsor.logoUrl,
                isActive: Boolean(logoUrl) || isSignedByStatus || true,
                subtitle:
                  normalized.mainSponsor.subtitle &&
                  normalized.mainSponsor.subtitle !==
                    "No main sponsor deal signed yet."
                    ? normalized.mainSponsor.subtitle
                    : "Signed main sponsor deal",
              },
            };
          }
        }
      } catch (sponsorErr) {
        console.error("Sponsor dashboard enrichment failed", sponsorErr);
      }

      try {
        const mainClubIdForOperations =
          normalized.club.id && normalized.club.id.trim().length > 0
            ? normalized.club.id
            : null;
        const loadedOperations = await loadOverviewActiveOperations(
          mainClubIdForOperations,
        );

        if (loadedOperations.length > 0) {
          normalized = {
            ...normalized,
            operations: mergeOverviewOperations(
              normalized.operations,
              loadedOperations,
            ),
          };
        }
      } catch (operationErr) {
        console.error("Active operations enrichment failed", operationErr);
      }

      try {
        const mainClubIdForFinance =
          normalized.club.id && normalized.club.id.trim().length > 0
            ? normalized.club.id
            : null;
        const seasonYearForFinance = getSeasonYearFromOverview(normalized);
        const loadedFinancePeriods =
          (await loadOverviewFinanceStatementPeriodSummary(
            mainClubIdForFinance,
            seasonYearForFinance,
          )) ??
          (await loadOverviewFinancePeriodSummary(
            mainClubIdForFinance,
            seasonYearForFinance,
          ));

        if (loadedFinancePeriods) {
          normalized = {
            ...normalized,
            finance: mergeFinancePeriodSummary(
              normalized.finance,
              loadedFinancePeriods,
            ),
          };
        }
      } catch (financeErr) {
        console.error("Finance period enrichment failed", financeErr);
      }

      const nextSerialized = stableStringify(normalized);
      const currentSerialized = stableStringify(dataRef.current);

      if (alive && nextSerialized !== currentSerialized) {
        setData(normalized);
      }
    }

    /**
     * loadDashboard
     * Fast-loads the overview in three phases:
     * 1. Header/club shell.
     * 2. Attention + next/last race widgets immediately after club id is known.
     * 3. Full dashboard payload and non-critical enrichments in the background.
     */
    async function loadDashboard(options?: { silent?: boolean }) {
      if (inFlight) return;
      inFlight = true;

      const silent = options?.silent === true;
      const hasVisibleData = !!dataRef.current;
      let bootstrappedVisibleData = hasVisibleData;

      try {
        if (!silent && !hasVisibleData) {
          setLoading(true);
        } else if (silent) {
          setRefreshing(true);
        }

        if (!silent && !hasVisibleData) {
          setError(null);
        }

        const dashboardOverviewPromise = supabase.rpc("get_dashboard_overview");
        const bootstrapClubIdPromise = loadBootstrapMainClubId();
        const dashboardHeaderPromise =
          !silent && !hasVisibleData
            ? supabase.rpc("get_dashboard_header")
            : null;

        let fastClubId: string | null = null;

        if (!silent && !hasVisibleData) {
          try {
            fastClubId = await bootstrapClubIdPromise;

            if (fastClubId) {
              startFastRaceSchedule(fastClubId);

              // Do not keep the entire Overview behind the header RPC. A cached
              // main-club id is enough to render the dashboard shell immediately
              // while schedule/day-race and other lightweight widgets load.
              if (alive && !dataRef.current) {
                const instantShellData = normalizeDashboardPayload({
                  club: { id: fastClubId },
                  alerts: [],
                  kpis: [],
                  operations: [],
                  schedule: [],
                  dayRaces: [],
                  news: [],
                  feed: [],
                  quickActions: [],
                });

                setData(instantShellData);
                setLoading(false);
                setError(null);
                bootstrappedVisibleData = true;

                startFastOverviewWidgets(
                  fastClubId,
                  getSeasonYearFromOverview(instantShellData),
                );
              }
            }

            const { data: headerData, error: headerError } =
              await dashboardHeaderPromise!;

            const bootstrapClubId = fastClubId;

            if (!headerError && headerData && alive) {
              const shellData = normalizeDashboardPayload({
                club: {
                  ...(headerData as Record<string, unknown>),
                  id:
                    asString((headerData as Record<string, unknown>).id, "") ||
                    bootstrapClubId ||
                    "",
                },
                alerts: [],
                kpis: [],
                operations: [],
                schedule: [],
                dayRaces: [],
                news: [],
                feed: [],
                quickActions: [],
              });

              setData(shellData);
              setLoading(false);
              setError(null);
              bootstrappedVisibleData = true;

              const shellClubId =
                shellData.club.id && shellData.club.id.trim().length > 0
                  ? shellData.club.id
                  : bootstrapClubId;

              startFastOverviewWidgets(
                shellClubId,
                getSeasonYearFromOverview(shellData),
              );
            } else if (headerError) {
              console.warn("Dashboard header fast-load failed:", headerError.message);

              if (bootstrapClubId) {
                const fallbackShellData = normalizeDashboardPayload({
                  club: { id: bootstrapClubId },
                  alerts: [],
                  kpis: [],
                  operations: [],
                  schedule: [],
                  dayRaces: [],
                  news: [],
                  feed: [],
                  quickActions: [],
                });

                setData(fallbackShellData);
                setLoading(false);
                setError(null);
                bootstrappedVisibleData = true;
                startFastOverviewWidgets(
                  bootstrapClubId,
                  getSeasonYearFromOverview(fallbackShellData),
                );
              }
            }
          } catch (headerErr) {
            console.warn("Dashboard header fast-load failed:", headerErr);
          }
        } else {
          fastClubId = await bootstrapClubIdPromise;
          if (fastClubId && dataRef.current) {
            startFastOverviewWidgets(
              fastClubId,
              getSeasonYearFromOverview(dataRef.current),
            );
          }
        }

        const { data: rpcData, error: rpcError } = await dashboardOverviewPromise;

        if (rpcError) {
          console.error("Dashboard RPC error", rpcError);
          throw new Error(
            [
              rpcError.message,
              rpcError.details,
              rpcError.hint,
              rpcError.code ? `code=${rpcError.code}` : null,
            ]
              .filter(Boolean)
              .join(" | "),
          );
        }

        if (!rpcData) {
          throw new Error("Dashboard payload is empty.");
        }

        const normalized = normalizeDashboardPayload(rpcData);
        const normalizedClubId =
          normalized.club.id && normalized.club.id.trim().length > 0
            ? normalized.club.id
            : fastClubId;

        if (normalizedClubId && !normalized.club.id) {
          normalized.club.id = normalizedClubId;
        }

        if (alive) {
          setData(normalized);
          setError(null);
          setLoading(false);
          bootstrappedVisibleData = true;
        }

        startFastOverviewWidgets(
          normalizedClubId,
          getSeasonYearFromOverview(normalized),
        );

        void enrichOverviewPayload(normalized);
      } catch (err) {
        console.error("Dashboard load failed", err);

        if (alive && !bootstrappedVisibleData) {
          setError(
            err instanceof Error ? err.message : "Failed to load dashboard.",
          );
        }
      } finally {
        if (alive) {
          setLoading(false);
          setRefreshing(false);
        }
        inFlight = false;
      }
    }

    void loadDashboard();

    const interval = window.setInterval(() => {
      void loadDashboard({ silent: true });
    }, 120000);

    return () => {
      alive = false;
      window.clearInterval(interval);
    };
  }, []);

  async function handleStartOverviewTutorial() {
    const firstStep = overviewTutorialSteps[0];

    await saveTutorialProgress("overview", "started", firstStep?.key ?? null);

    setTutorialStepIndex(0);
    setTutorialMode("steps");
  }

  async function handleSkipOverviewTutorial() {
    const tutorialKeys = [
      "overview",
      "squad",
      "training",
      "equipment",
      "facilities",
      "calendar",
      "race-detail",
      "race-preparation",
      "team-ranking",
      "statistics",
      "transfers",
      "finance",
      "national-championships",
      "national-association",
      "youth-academy",
      "menu",
    ] as const;

    await Promise.all(
      tutorialKeys.map((tutorialKey) =>
        saveTutorialProgress(tutorialKey, "skipped", null),
      ),
    );

    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    setTutorialMode("closed");
  }

  async function handleNextOverviewTutorialStep() {
    const currentStep = overviewTutorialSteps[tutorialStepIndex];
    const isLastStep = tutorialStepIndex >= overviewTutorialSteps.length - 1;

    if (!isLastStep) {
      const nextIndex = tutorialStepIndex + 1;
      const nextStep = overviewTutorialSteps[nextIndex];

      await saveTutorialProgress("overview", "started", nextStep.key);

      setTutorialStepIndex(nextIndex);
      return;
    }

    await saveTutorialProgress(
      "overview",
      "completed",
      currentStep?.key ?? null,
    );

    window.sessionStorage.setItem("ppm:auto-start-tutorial", "squad");
    window.location.hash = "#/dashboard/squad";
  }

  async function handleFinishOverviewTutorialForNow() {
    const currentStep = overviewTutorialSteps[tutorialStepIndex];

    await saveTutorialProgress(
      "overview",
      "completed",
      currentStep?.key ?? null,
    );

    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    setTutorialMode("closed");
  }

  async function handleFinishMainTutorial() {
    const currentStep = overviewTutorialSteps[tutorialStepIndex];
    const remainingTutorialKeys = [
      "squad",
      "training",
      "equipment",
      "facilities",
      "calendar",
      "race-detail",
      "race-preparation",
      "team-ranking",
      "statistics",
      "transfers",
      "finance",
      "national-championships",
      "national-association",
      "youth-academy",
      "menu",
    ] as const;

    await saveTutorialProgress(
      "overview",
      "completed",
      currentStep?.key ?? null,
    );

    await Promise.all(
      remainingTutorialKeys.map((tutorialKey) =>
        saveTutorialProgress(tutorialKey, "skipped", null),
      ),
    );

    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    setTutorialMode("closed");
  }

  async function handleCloseOverviewTutorial() {
    // A closed active tutorial is dismissed persistently rather than saved
    // as an unfinished flow that can surprise the player on another page.
    await saveTutorialProgress("overview", "skipped", null);
    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    setTutorialMode("closed");
  }

  async function handleStartMenuTutorial() {
    const firstStep = menuTutorialSteps[0];

    await saveTutorialProgress("menu", "started", firstStep?.key ?? null);

    setMenuTutorialStepIndex(0);
    setMenuTutorialMode("steps");
  }

  async function handleSkipMenuTutorial() {
    await saveTutorialProgress("menu", "skipped", null);
    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    setMenuTutorialMode("closed");
  }

  async function handleNextMenuTutorialStep() {
    const currentStep = menuTutorialSteps[menuTutorialStepIndex];
    const isLastStep = menuTutorialStepIndex >= menuTutorialSteps.length - 1;

    if (!isLastStep) {
      const nextIndex = menuTutorialStepIndex + 1;
      const nextStep = menuTutorialSteps[nextIndex];

      await saveTutorialProgress("menu", "started", nextStep.key);

      setMenuTutorialStepIndex(nextIndex);
      return;
    }

    await saveTutorialProgress("menu", "completed", currentStep?.key ?? null);
    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    setMenuTutorialMode("closed");
  }

  async function handleCloseMenuTutorial() {
    await saveTutorialProgress("menu", "skipped", null);
    window.sessionStorage.removeItem("ppm:auto-start-tutorial");
    window.sessionStorage.removeItem("ppm:manual-tutorial-chain");
    setMenuTutorialMode("closed");
  }

  const handleOpenAttentionItem = React.useCallback(
    (alert: AlertItem) => {
      const key = getAttentionItemKey(alert);
      const clubId =
        data?.club.id && data.club.id.trim().length > 0 ? data.club.id : null;

      const dismissalKeys = new Set(getAttentionDismissalKeysFromAlert(alert));
      dismissalKeys.add(key);

      setOpenedAttentionKeys((current) => {
        const next = new Set(current);
        dismissalKeys.forEach((dismissalKey) => next.add(dismissalKey));
        persistOpenedAttentionKeys(next);
        return next;
      });

      setAttentionAlerts((current) =>
        current.filter((item) => !doAttentionDismissalKeysOverlap(item, dismissalKeys)),
      );

      setData((current) => {
        if (!current) return current;

        return {
          ...current,
          alerts: current.alerts.filter(
            (item) => !doAttentionDismissalKeysOverlap(item, dismissalKeys),
          ),
        };
      });

      void markOverviewAttentionItemOpened(alert, clubId);
      void markMatchingUnreadNotificationsReadForAttention(alert).then((markedCount) => {
        if (markedCount <= 0) return;

        setData((current) => {
          if (!current) return current;

          return {
            ...current,
            club: {
              ...current.club,
              notificationsUnread: Math.max(
                0,
                current.club.notificationsUnread - markedCount,
              ),
            },
          };
        });
      });
    },
    [data?.club.id],
  );

  const copilotItems = React.useMemo(() => {
    if (!data) return [];

    return buildOverviewCopilotItems({
      dashboard: data,
      raceWorld,
      healthRows: copilotHealthRows,
      advisorRows: copilotAdvisorRows,
      t,
    }).filter((item) => !dismissedCopilotIds.has(item.id));
  }, [
    data,
    raceWorld,
    copilotHealthRows,
    copilotAdvisorRows,
    dismissedCopilotIds,
    t,
  ]);

  const handleCopilotItemOpened = React.useCallback(
    (item: OverviewCopilotItem) => {
      const clubId = data?.club.id?.trim() || null;
      const gameDateLabel = data?.club.dateLabel?.trim() || "";

      if (!clubId || !gameDateLabel) return;

      setDismissedCopilotIds((current) => {
        const next = new Set(current);
        next.add(item.id);
        writeOverviewCopilotDismissedIds(clubId, gameDateLabel, next);
        return next;
      });
    },
    [data?.club.id, data?.club.dateLabel],
  );

  if (loading && !data) {
    return <DashboardSkeleton />;
  }

  if (error || !data) {
    return (
      <div className="w-full space-y-6">
        <div className="rounded-2xl border border-red-200 bg-red-50 p-6 shadow-sm">
          <div className="text-sm font-medium text-red-700">
            Failed to load dashboard
          </div>
          <div className="mt-1 text-sm text-red-600">
            {error ?? "Unknown error"}
          </div>
        </div>
      </div>
    );
  }

  const attentionItems = priorityActionAlerts;
  const visibleSquadPulse = squadPulseOverride ?? data.squadPulse;
  const isPremium = premiumStatus?.is_premium === true;
  const steps = overviewTutorialSteps;
  const currentIndex = tutorialStepIndex;
  const activeStep =
    tutorialMode === "steps" ? (steps[currentIndex] ?? null) : null;
  const isTutorialOpen =
    !tutorialLoading && tutorialMode === "steps" && Boolean(activeStep);
  const handleNext = handleNextOverviewTutorialStep;
  const handleSecondary =
    currentIndex === steps.length - 1
      ? handleFinishOverviewTutorialForNow
      : handleSkipOverviewTutorial;
  const handleClose = handleCloseOverviewTutorial;

  return (
    <div className="w-full space-y-6">
      {/* Mobile Overview sections apply their saved state on first paint. */}
      <div data-tutorial-target="overview-attention">
        <MobileOverviewSection
          sectionId="staff-briefing"
          title={t("staffBriefing.title")}
          defaultCollapsed
        >
          <StaffBriefingCentre
            clubId={data.club.id?.trim() || null}
            inboxUnread={data.club.inboxUnread}
            notificationsUnread={data.club.notificationsUnread}
            coinBalance={coinBalance}
            coinBalanceLoading={coinBalanceLoading}
            refreshing={refreshing}
          />
        </MobileOverviewSection>
      </div>

      <div className="space-y-6">
        <div className="grid grid-cols-12 gap-6">
          <div className="col-span-12 space-y-6 xl:col-span-8">
            <div data-tutorial-target="overview-manager-focus">
              <MobileOverviewSection sectionId="manager-focus" title={t("managerFocus.title")}>
              <ManagerFocusCard
                upcomingRaceCount={raceWorld.upcomingSchedule.length}
                todayRaceCount={raceWorld.todayRaces.length}
                finance={data.finance}
                operations={data.operations}
                copilotItems={copilotItems}
                copilotLoading={copilotContextLoading}
                onCopilotItemOpened={handleCopilotItemOpened}
              />
              </MobileOverviewSection>
            </div>

            <MobileOverviewSection sectionId="squad-pulse" title={t("squad.title")}>
            <SquadPulseOverviewCard
              pulse={visibleSquadPulse}
              isPremium={isPremium}
              premiumStatusLoading={premiumStatusLoading}
              onUnlock={openPremiumPage}
            />
            </MobileOverviewSection>

            <MobileOverviewSection sectionId="upcoming-races" title={t("races.upcomingTitle")}>
            <UpcomingRaceScheduleCard schedule={raceWorld.upcomingSchedule} />
            </MobileOverviewSection>

            <MobileOverviewSection sectionId="today-races" title={t("races.todayTitle")}>
            <TodayRaceCard
              dateLabel={data.club.dateLabel}
              races={raceWorld.todayRaces}
            />
            </MobileOverviewSection>

            <MobileOverviewSection sectionId="world-news" title={t("news.boardTitle")}>
            <NewsCommandCenter
              alerts={attentionItems}
              feed={data.feed}
              news={
                raceWorld.worldNews.length > 0 ? raceWorld.worldNews : data.news
              }
              currentGameDateLabel={data.club.dateLabel}
              loading={
                raceWorldLoading &&
                raceWorld.worldNews.length === 0 &&
                data.news.length === 0
              }
            />
            </MobileOverviewSection>

            <MobileOverviewSection sectionId="cycling-news" title={t("news.cyclingWorldTitle")}>
            <CyclingWorldNewsCard
              items={externalCyclingNews}
              loading={externalCyclingNewsLoading}
            />
            </MobileOverviewSection>
          </div>

          <div className="col-span-12 space-y-6 xl:col-span-4">
            {/* Main right-side replacement for Activity Feed */}
            <div data-tutorial-target="overview-next-team-race">
              <MobileOverviewSection sectionId="next-race" title={t("races.nextTitle")}>
              <NextTeamRaceCard
                race={raceHub.nextTeamRace}
                loading={raceHubLoading}
              />
              </MobileOverviewSection>
            </div>
            <div data-tutorial-target="overview-last-team-race">
              <MobileOverviewSection sectionId="last-race" title={t("races.lastTitle")}>
              <LastTeamRaceCard
                race={raceHub.lastTeamRace}
                loading={raceHubLoading}
              />
              </MobileOverviewSection>
            </div>

            <div data-tutorial-target="overview-main-sponsor">
              <MobileOverviewSection sectionId="main-sponsor" title={t("sponsor.title")}>
                <Card className="p-5" style={{ background: "#ffffff" }}>
                <SectionTitle
                  title={t("sponsor.title")}
                  subtitle={t("sponsor.subtitle")}
                />
                <div className="mt-5">
                  <MainSponsorPanel sponsor={data.mainSponsor} />
                </div>
                </Card>
              </MobileOverviewSection>
            </div>

            <MobileOverviewSection sectionId="finance" title={t("finance.healthTitle")}>
            <FinanceOverviewCard finance={data.finance} />
            </MobileOverviewSection>

            <MobileOverviewSection sectionId="operations" title={t("operations.title")}>
            <CompactOperationsCard operations={data.operations} />
            </MobileOverviewSection>

            <MobileOverviewSection sectionId="honours" title={t("honours.title")}>
            <ClubHonoursCard
              items={clubHonours}
              loading={clubHonoursLoading}
            />
            </MobileOverviewSection>
          </div>
        </div>

        <MobileOverviewSection sectionId="season-snapshot" title={t("seasonSnapshot.title")}>
        {premiumStatusLoading || seasonSnapshotLoadState === "loading" ? (
          <div className="h-32 animate-pulse rounded-2xl border border-slate-200 bg-white shadow-sm" />
        ) : seasonSnapshotLoadState === "unavailable" || !seasonSnapshot ? (
          <Card className="p-5">
            <h3 className="text-base font-semibold text-slate-900">{t("seasonSnapshot.title")}</h3>
            <p role="status" className="mt-2 text-sm text-amber-800">
              {t("seasonSnapshot.unavailable")}
            </p>
            <button
              type="button"
              onClick={() => {
                const clubId = data.club.id;
                if (!clubId) return;
                setSeasonSnapshotLoadState("loading");
                void loadOverviewSeasonSnapshot(clubId, getSeasonYearFromOverview(data))
                  .then((snapshot) => {
                    setSeasonSnapshot(snapshot);
                    setSeasonSnapshotLoadState(snapshot ? "ready" : "unavailable");
                  })
                  .catch(() => {
                    setSeasonSnapshot(null);
                    setSeasonSnapshotLoadState("unavailable");
                  });
              }}
              className="mt-3 min-h-[44px] rounded-md border border-amber-300 bg-white px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-amber-50"
            >
              {t("seasonSnapshot.retry")}
            </button>
          </Card>
        ) : isPremium ? (
          <SeasonSnapshotCard stats={seasonSnapshot} />
        ) : (
          <Card className="p-5">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <h3 className="text-base font-semibold text-slate-900">{t("seasonSnapshot.title")}</h3>
                <p className="mt-1 text-sm text-slate-500">
                  {t("premiumCenter:integrations.overview.seasonCoreBody")}
                </p>
              </div>
              <span className="rounded-full border border-slate-200 bg-slate-50 px-2.5 py-1 text-[10px] font-semibold uppercase tracking-wide text-slate-600">
                {t("premiumCenter:integrations.overview.freeCoreView")}
              </span>
            </div>
            <div className="mt-5 grid grid-cols-1 gap-3 sm:grid-cols-3">
              <SmallStat label={t("seasonSnapshot.wins")} value={seasonSnapshot.wins} />
              <SmallStat label={t("seasonSnapshot.podiums")} value={seasonSnapshot.podiums} />
              <SmallStat label={t("seasonSnapshot.top10")} value={seasonSnapshot.top10s} />
            </div>
            <button type="button" onClick={openPremiumPage} className="mt-4 rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-slate-700 hover:bg-slate-50">
              {t("premiumCenter:integrations.overview.seasonAnalytics")}
            </button>
          </Card>
        )}
        </MobileOverviewSection>
      </div>

      {!tutorialLoading && tutorialMode === "invite" ? (
        <TutorialOverlay
          open
          variant="invite"
          title={overviewWelcomeTutorial.title}
          body={overviewWelcomeTutorial.body}
          primaryAction={overviewWelcomeTutorial.primaryAction}
          secondaryAction={overviewWelcomeTutorial.secondaryAction}
          onPrimary={handleStartOverviewTutorial}
          onSecondary={handleSkipOverviewTutorial}
          onClose={handleCloseOverviewTutorial}
          onDismiss={() => void handleCloseOverviewTutorial()}
          dismissLabel={t("help:tutorialControl.dismiss")}
        />
      ) : null}

      {isTutorialOpen && activeStep ? (
        <>
          <TutorialTargetFrame
            target={
              activeStep?.target ??
              (activeStep?.key.startsWith("overview-")
                ? "dashboard-page-body"
                : null)
            }
          />

          <TutorialOverlay
            open={isTutorialOpen}
            title={activeStep.title}
            body={activeStep.body}
            accessNote={activeStep.accessNote}
            tip={activeStep.tip}
            stepLabel={`${currentIndex + 1} / ${steps.length}`}
            primaryAction={activeStep.primaryAction}
            secondaryAction={activeStep.secondaryAction}
            finishAction={
              currentIndex === steps.length - 1 ? "Finish tutorial" : undefined
            }
            onPrimary={handleNext}
            onSecondary={handleSecondary}
            onFinish={
              currentIndex === steps.length - 1
                ? () => void handleFinishMainTutorial()
                : undefined
            }
            onClose={handleClose}
            onDismiss={() => void handleCloseOverviewTutorial()}
            dismissLabel={t("help:tutorialControl.dismiss")}
            compact={activeStep.compact}
          />
        </>
      ) : null}

      {!menuTutorialLoading && menuTutorialMode === "invite" ? (
        <TutorialOverlay
          open
          variant="invite"
          title={menuWelcomeTutorial.title}
          body={menuWelcomeTutorial.body}
          primaryAction={menuWelcomeTutorial.primaryAction}
          secondaryAction={menuWelcomeTutorial.secondaryAction}
          onPrimary={handleStartMenuTutorial}
          onSecondary={handleSkipMenuTutorial}
          onClose={handleSkipMenuTutorial}
          onDismiss={() => void handleSkipMenuTutorial()}
          dismissLabel={t("help:tutorialControl.dismiss")}
        />
      ) : null}

      {!menuTutorialLoading && menuTutorialMode === "steps" ? (
        <>
          <TutorialTargetFrame
            target={menuTutorialSteps[menuTutorialStepIndex].target ?? null}
          />

          <TutorialOverlay
            open
            variant="panel"
            title={menuTutorialSteps[menuTutorialStepIndex].title}
            body={menuTutorialSteps[menuTutorialStepIndex].body}
            accessNote={menuTutorialSteps[menuTutorialStepIndex].accessNote}
            tip={menuTutorialSteps[menuTutorialStepIndex].tip}
            stepLabel={`${menuTutorialStepIndex + 1}/${menuTutorialSteps.length}`}
            primaryAction={
              menuTutorialSteps[menuTutorialStepIndex].primaryAction ?? "Next"
            }
            onPrimary={handleNextMenuTutorialStep}
            onClose={handleCloseMenuTutorial}
            onDismiss={() => void handleSkipMenuTutorial()}
            dismissLabel={t("help:tutorialControl.dismiss")}
            compact={menuTutorialSteps[menuTutorialStepIndex].compact}
          />
        </>
      ) : null}
    </div>
  );
}
