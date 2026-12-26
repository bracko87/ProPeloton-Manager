// App.tsx

/**
 * App.tsx
 * Main application router and route registration for ProPeloton Manager.
 *
 * Purpose:
 * - Wrap the app with AuthProvider to keep Supabase auth state in memory.
 * - Add route guards for /create-club and /dashboard/* that rely on Supabase auth.
 * - Keep /create-club outside the dashboard route so the liquidation guard cannot block it.
 * - Keep password reset routes public so users can recover access before login.
 *
 * UPDATE: Public information pages
 * - Adds public /about, /how-to-play, /privacy-policy, /terms, /contact, and /support routes.
 * - Reuses the existing ContactUsPage for both /contact and /dashboard/contact-us.
 */

/**
 * Import lightweight process shim early to avoid "process is not defined"
 * runtime errors coming from some dependencies or build outputs.
 */
import './lib/processShim'
import './styles/hideQuote.css'

import React, {
  useEffect,
  useState,
} from 'react'
import {
  HashRouter,
  Navigate,
  Route,
  Routes,
} from 'react-router'

import { SATURN_GUEST_AUTH_MODE, openRegularAuth } from './lib/guestSession'
import HomePage from './pages/Home'
import TestAccountExpiry, { RequireUnexpiredTestAccount } from './components/trial/TestAccountExpiry'
import LoginPage from './pages/Login'
import SignupEmailCallbackRouting from './components/auth/SignupEmailCallbackRouting'
import RegisterPage from './pages/Register'
import TestTeamSignupPage from './pages/TestTeamSignup'
import TestAccountRegisterPage from './pages/TestAccountRegister'
import PermanentRegistrationGate from './components/trial/PermanentRegistrationGate'
import ForgotPasswordPage from './pages/ForgotPassword'
import ResetPasswordPage from './pages/ResetPassword'
import CreateClubPage from './pages/CreateClub'

/* Public information pages */
import AboutPage from './pages/About'
import FeatureDetailPage from './pages/FeatureDetail'
import HowToPlayPage from './pages/HowToPlay'
import PublicGameGuidePage from './pages/PublicGameGuide'
import PrivacyPolicyPage from './pages/PrivacyPolicy'
import TermsPage from './pages/Terms'
import RefundPolicyPage from './pages/RefundPolicy'
import SupportPage from './pages/Support'

import ClubDashboard from './pages/dashboard/ClubDashboard'
import OverviewPage from './pages/dashboard/Overview'
import ManualPage from './pages/dashboard/Manual'
import SquadPage from './pages/dashboard/Squad'
import DevelopingTeamPage from './pages/dashboard/DevelopingTeam'
import YouthAcademyPage from './pages/dashboard/YouthAcademy'
import YouthRaceDetailPage from './pages/dashboard/YouthRaceDetailPage'
import YouthRiderProfilePage from './pages/dashboard/riders/YouthRiderProfilePage'
import YouthAcademyTeamProfilePage from './pages/dashboard/YouthAcademyTeamProfilePage'
import StaffPage from './pages/dashboard/Staff'
import CalendarPage from './pages/dashboard/CalendarPage'
import RaceDetailPage from './pages/dashboard/RaceDetailPage'
import RacePreparationPage from './pages/dashboard/RacePreparation'
import TeamRankingPage from './pages/dashboard/TeamRanking'
import NationalRankingPage from './pages/dashboard/NationalRanking'
import NationalChampionshipRacePage from './pages/dashboard/NationalChampionshipRacePage'
import NationalAssociationPage from './pages/dashboard/NationalAssociation'
import NationalAssociationSquadPage from './pages/dashboard/NationalAssociationSquad'
import NationalAssociationElectionsPage from './pages/dashboard/NationalAssociationElections'
import NationalAssociationTeamChatPage from './pages/dashboard/NationalAssociationTeamChat'
import NationalAssociationHistoryPage from './pages/dashboard/NationalAssociationHistory'
import NationalTeamPackagePage from './pages/dashboard/NationalTeamPackage'
import WorldNationsPage from './pages/dashboard/WorldNations'
import WorldNationsEventPage from './pages/dashboard/WorldNationsEventPage'
import TeamProfilePage from './pages/dashboard/TeamProfilePage'
import ClubIdentityPage from './pages/dashboard/ClubIdentityPage'
import SeasonResetPreviewPage from './pages/dashboard/SeasonResetPreview'
import AdminAnalyticsPage from './pages/dashboard/AdminAnalyticsPage'
import AdminRaceOperationsPage from './pages/dashboard/AdminRaceOperationsPage'
import AdminNationsOperationsPage from './pages/dashboard/AdminNationsOperationsPage'
import AdminSystemHealthPage from './pages/dashboard/AdminSystemHealthPage'
import AdminMigrationProcessPage from './pages/dashboard/AdminMigrationProcessPage'
import AdminBugReportsPage from './pages/dashboard/AdminBugReportsPage'
import AdminPlayerReviewsPage from './pages/dashboard/AdminPlayerReviewsPage'
import AdminContactMessagesPage from './pages/dashboard/AdminContactMessagesPage'
import TrainingPage from './pages/dashboard/Training'
import CurrentTrainingCampPage from './pages/dashboard/training/CurrentTrainingCampPage'
import EquipmentPage from './pages/dashboard/Equipment'
import InfrastructurePage from './pages/dashboard/Infrastructure'
import FinancePage from './pages/dashboard/Finance'
import TransfersPage from './pages/dashboard/Transfers'
import NotificationsPage from './pages/dashboard/NotificationsPage'
import ScoutingPage from './pages/dashboard/ScoutingPage'
import RiderTransferNegotiationPage from './pages/dashboard/transfers/RiderTransferNegotiationPage'
import RiderFreeAgentNegotiationPage from './pages/dashboard/transfers/RiderFreeAgentNegotiationPage'
import StatisticsPage from './pages/dashboard/Statistics'
import ClubHistoryPage from './pages/dashboard/ClubHistory'
import RiderProfilePublicPage from './pages/dashboard/riders/RiderProfilePublicPage'
import RiderProfileOwnPage from './pages/dashboard/riders/RiderProfileOwnPage'
import CompareRidersPage from './pages/dashboard/CompareRiders'
import ExternalRiderProfilePage from './features/squad/components/ExternalRiderProfilePage'

/* Additional pages for profile/menu */
import InboxPage from './pages/Inbox'
import MyProfilePage from './pages/MyProfile'
import CustomizeTeamPage from './pages/CustomizeTeam'
import ForumPage from './pages/Forum'
import BlogPage from './pages/Blog'
import RoadmapPage from './pages/Roadmap'
import PreferencesPage from './pages/Preferences'
import HelpPage from './pages/Help'
import ContactUsPage from './pages/ContactUs'
import ProPackagesPage from './pages/ProPackages'
import PremiumCommandCenter from './pages/dashboard/PremiumCommandCenter'
import InviteFriendsPage from './pages/InviteFriends'
import ReferralCapturePage from './pages/ReferralCapture'

import {
  AuthProvider,
  useAuth,
} from './context/AuthProvider'
import SiteAnalyticsTracker from './components/analytics/SiteAnalyticsTracker'
import { CyclingSeasonWindowBoundary } from './components/season/CyclingSeasonWindowBoundary'
import FeatureTutorialHost from './components/tutorial/FeatureTutorialHost'
import LocaleDateFormattingBridge from './components/i18n/LocaleDateFormattingBridge'
import { useAppAdmin } from './hooks/useAppAdmin'
import {
  validateTeamRankingConfig,
} from './constants/teamRanking.validation'
import {
  supabase,
} from './lib/supabase'


/**
 * Validate team ranking configuration at startup to catch config mistakes early.
 * Any thrown error will be logged so developers can fix the constants.
 */
try {
  validateTeamRankingConfig()
} catch (error) {
  // eslint-disable-next-line no-console
  console.error(
    'Team ranking configuration validation failed:',
    error,
  )
}

/**
 * GuardProps
 * Props for guard components.
 */
interface GuardProps {
  children: JSX.Element
}

/**
 * LoadingScreenProps
 * Props for the simple loading screen used by guards.
 */
interface LoadingScreenProps {
  label?: string
}

/**
 * ErrorScreenProps
 * Props for the simple error screen used by guards.
 */
interface ErrorScreenProps {
  message: string
}

/**
 * LoadingScreen
 * Minimal full-screen loading indicator used in route guards.
 */
function LoadingScreen({
  label = 'Loading...',
}: LoadingScreenProps): JSX.Element {
  return (
    <div className="min-h-screen flex items-center justify-center bg-slate-950 text-slate-100">
      <div className="flex flex-col items-center gap-2">
        <div
          className="h-8 w-8 rounded-full border-2 border-slate-500 border-t-transparent animate-spin"
          aria-hidden="true"
        />

        <p className="text-sm text-slate-300">
          {label}
        </p>
      </div>
    </div>
  )
}

/**
 * GuardErrorScreen
 * Minimal full-screen error message used when guards hit RPC errors.
 */
function GuardErrorScreen({
  message,
}: ErrorScreenProps): JSX.Element {
  return (
    <div className="min-h-screen flex items-center justify-center bg-slate-950 text-slate-100">
      <div className="max-w-md text-center space-y-2 px-6">
        <h1 className="text-lg font-semibold">
          Something went wrong
        </h1>

        <p className="text-sm text-slate-300">
          {message}
        </p>
      </div>
    </div>
  )
}

/**
 * RequireAuth
 * Ensures a user is authenticated; otherwise redirects to /login.
 */
function RegularAuthPage({ children }: GuardProps): JSX.Element {
  useEffect(() => { if (SATURN_GUEST_AUTH_MODE) openRegularAuth() }, [])
  return SATURN_GUEST_AUTH_MODE ? <LoadingScreen label="Opening regular sign in..." /> : children
}

function RequireAuth({
  children,
}: GuardProps): JSX.Element | null {
  const {
    user,
    loading,
  } = useAuth()

  if (loading) {
    return (
      <LoadingScreen label="Checking your session..." />
    )
  }

  if (!user) {
    return (
      <Navigate
        to="/login"
        replace
      />
    )
  }

  return children
}

/**
 * RequireAppAdmin
 * Client-side route guard backed by the server-side is_app_admin_v1() RPC.
 * The analytics RPC also verifies admin status independently.
 */
function RequireAppAdmin({
  children,
}: GuardProps): JSX.Element | null {
  const { isAdmin, loading } = useAppAdmin()

  if (loading) {
    return (
      <LoadingScreen label="Checking administrator access..." />
    )
  }

  if (!isAdmin) {
    return (
      <Navigate
        to="/dashboard/overview"
        replace
      />
    )
  }

  return children
}

/**
 * RequireClub
 * For /dashboard/*:
 * - Allows access only if the authenticated user has a club.
 * - If not, redirect to /create-club.
 * - If RPC fails, show an error state instead of misrouting.
 *
 * Important:
 * - Liquidated clubs may still return from get_my_club_id().
 * - That is okay here because ClubDashboard handles the liquidation screen.
 * - /create-club is outside ClubDashboard and is not blocked by the liquidation guard.
 */
function RequireClub({
  children,
}: GuardProps): JSX.Element | null {
  const {
    user,
    loading,
  } = useAuth()

  const [
    checking,
    setChecking,
  ] = useState(true)

  const [
    hasClub,
    setHasClub,
  ] = useState<boolean | null>(null)

  const [
    error,
    setError,
  ] = useState<string | null>(null)

  useEffect(() => {
    let mounted = true

    const checkClub = async (): Promise<void> => {
      if (!user) {
        if (mounted) {
          setChecking(false)
        }

        return
      }

      const {
        data,
        error: rpcError,
      } = await supabase.rpc(
        'get_my_club_id',
      )

      if (!mounted) {
        return
      }

      if (rpcError) {
        setError(
          'Unable to load your club at the moment. Please try again shortly.',
        )
        setChecking(false)
        return
      }

      setHasClub(Boolean(data))
      setChecking(false)
    }

    void checkClub()

    return () => {
      mounted = false
    }
  }, [user])

  if (loading || checking) {
    return (
      <LoadingScreen label="Loading your club..." />
    )
  }

  if (error) {
    return (
      <GuardErrorScreen message={error} />
    )
  }

  if (!hasClub) {
    return (
      <Navigate
        to={user?.is_anonymous === true ? "/test-the-game" : "/create-club"}
        replace
      />
    )
  }

  return children
}

/**
 * App
 * Application router with auth and club-based route protection.
 *
 * Important create-club rule:
 * - /create-club must stay outside /dashboard.
 * - Do not wrap /create-club in ClubDashboard.
 * - Do not block /create-club with a get_my_club_id() "already has club" guard,
 *   because a liquidated club can still be returned by that RPC and would redirect
 *   the user back into the blocked dashboard.
 *
 * Password reset routes:
 * - /forgot-password
 * - /reset-password
 *
 * These must remain public because users need them before login.
 */
export default function App(): JSX.Element {
  return (
    <AuthProvider>
      <HashRouter>
        <CyclingSeasonWindowBoundary>
        <SignupEmailCallbackRouting />
        <SiteAnalyticsTracker />
        <LocaleDateFormattingBridge />
        <FeatureTutorialHost />
        <Routes>
          {/* Public / account routes */}
          <Route
            path="/"
            element={<HomePage />}
          />

          <Route
            path="/login"
            element={<RegularAuthPage><LoginPage /></RegularAuthPage>}
          />

          <Route
            path="/register"
            element={<RegularAuthPage><RegisterPage /></RegularAuthPage>}
          />

          <Route path="/test-the-game" element={<TestTeamSignupPage />} />
          <Route path="/test-account-register" element={<RequireUnexpiredTestAccount><TestAccountRegisterPage /></RequireUnexpiredTestAccount>} />
          <Route path="/test-account-expired" element={<TestAccountExpiry />} />

          <Route
            path="/forgot-password"
            element={<RegularAuthPage><ForgotPasswordPage /></RegularAuthPage>}
          />

          <Route
            path="/reset-password"
            element={<RegularAuthPage><ResetPasswordPage /></RegularAuthPage>}
          />

          <Route
            path="/referral/:code"
            element={<ReferralCapturePage />}
          />

          {/* Local-only roadmap preview; never enabled on deployed hosts. */}
          {['localhost','127.0.0.1'].includes(window.location.hostname) && <Route path="/roadmap-preview" element={<main className="mx-auto max-w-screen-2xl p-6"><RoadmapPage preview /></main>} />}
          {/* Public information pages */}
          <Route
            path="/about"
            element={<AboutPage />}
          />
          <Route
            path="/features/:featureKey"
            element={<FeatureDetailPage />}
          />

          <Route
            path="/how-to-play"
            element={<HowToPlayPage />}
          />
          <Route
            path="/game-guide"
            element={<PublicGameGuidePage />}
          />

          <Route
            path="/privacy-policy"
            element={<PrivacyPolicyPage />}
          />

          <Route
            path="/terms"
            element={<TermsPage />}
          />

          <Route
            path="/refund-policy"
            element={<RefundPolicyPage />}
          />

          <Route
            path="/contact"
            element={<ContactUsPage />}
          />

          <Route
            path="/support"
            element={<SupportPage />}
          />

          {/*
           * Create club route.
           *
           * This route is intentionally outside /dashboard and does not use the
           * old RequireNoClub guard. That old guard checked get_my_club_id(),
           * which can still return a liquidated club and redirect the user back
           * to dashboard.
           */}
          <Route
            path="/create-club"
            element={
              <RequireAuth>
                <CreateClubPage />
              </RequireAuth>
            }
          />

          {/* Protected game routes */}
          <Route
            path="/dashboard"
            element={
              <RequireAuth>
                <RequireUnexpiredTestAccount><RequireClub>
                  <ClubDashboard />
                </RequireClub></RequireUnexpiredTestAccount>
              </RequireAuth>
            }
          >
            <Route
              index
              element={<OverviewPage />}
            />

            <Route
              path="overview"
              element={<OverviewPage />}
            />

            <Route
              path="manual"
              element={<ManualPage />}
            />

            <Route
              path="squad"
              element={<SquadPage />}
            />

            <Route
              path="developing-team"
              element={<PermanentRegistrationGate><DevelopingTeamPage /></PermanentRegistrationGate>}
            />

            <Route
              path="youth-academy"
              element={<PermanentRegistrationGate><YouthAcademyPage /></PermanentRegistrationGate>}
            />

            <Route
              path="youth-academy/races/:raceId"
              element={<PermanentRegistrationGate><YouthRaceDetailPage /></PermanentRegistrationGate>}
            />

            <Route
              path="youth-academy/teams/:academyId"
              element={<PermanentRegistrationGate><YouthAcademyTeamProfilePage /></PermanentRegistrationGate>}
            />
            <Route
              path="youth-academy/riders/:riderId"
              element={<PermanentRegistrationGate><YouthRiderProfilePage /></PermanentRegistrationGate>}
            />

            <Route
              path="staff"
              element={<StaffPage />}
            />

            {/* Calendar must stay separate from RaceDetailPage */}
            <Route
              path="calendar"
              element={<CalendarPage />}
            />

            {/* Reserve races are internal only; old bookmarks return to Overview. */}
            <Route
              path="hidden-races"
              element={<Navigate to="/dashboard/overview" replace />}
            />

            {/* Real race detail route */}
            <Route
              path="races/:raceId"
              element={<RaceDetailPage />}
            />

            {/* Race preparation */}
            <Route
              path="race-preparation"
              element={<RacePreparationPage />}
            />

            <Route
              path="team-schedule"
              element={<RacePreparationPage />}
            />

            <Route
              path="team-ranking"
              element={<TeamRankingPage />}
            />

            <Route
              path="national-ranking"
              element={<NationalRankingPage />}
            />

            <Route
              path="national-association"
              element={<NationalAssociationPage />}
            />

            <Route
              path="national-association/squad"
              element={<NationalAssociationSquadPage />}
            />

            <Route
              path="national-association/team-package"
              element={<NationalTeamPackagePage />}
            />

            <Route
              path="national-association/world-nations"
              element={<WorldNationsPage />}
            />

            <Route
              path="national-association/world-nations/events/:eventId"
              element={<WorldNationsEventPage />}
            />

            <Route
              path="national-association/elections"
              element={<NationalAssociationElectionsPage />}
            />

            <Route
              path="national-association/team-chat"
              element={<NationalAssociationTeamChatPage />}
            />

            <Route
              path="national-association/history"
              element={<NationalAssociationHistoryPage />}
            />

            <Route
              path="world-nations"
              element={
                <Navigate
                  to="/dashboard/national-association/world-nations"
                  replace
                />
              }
            />

            <Route
              path="nations-competition"
              element={
                <Navigate
                  to="/dashboard/national-association/world-nations"
                  replace
                />
              }
            />

            <Route
              path="national-championships/:editionId/final"
              element={<NationalChampionshipRacePage />}
            />

            <Route
              path="national-championships/:editionId/qualification/:heatNumber"
              element={<NationalChampionshipRacePage />}
            />

            <Route
              path="teams/:clubId"
              element={<TeamProfilePage />}
            />

            <Route
              path="club-identity"
              element={<ClubIdentityPage />}
            />

            <Route
              path="season-reset-preview"
              element={<SeasonResetPreviewPage />}
            />

            <Route
              path="admin/analytics"
              element={
                <RequireAppAdmin>
                  <AdminAnalyticsPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/system-health"
              element={
                <RequireAppAdmin>
                  <AdminSystemHealthPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/race-operations"
              element={
                <RequireAppAdmin>
                  <AdminRaceOperationsPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/nations-operations"
              element={
                <RequireAppAdmin>
                  <AdminNationsOperationsPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/migration-process"
              element={
                <RequireAppAdmin>
                  <AdminMigrationProcessPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/bug-reports"
              element={
                <RequireAppAdmin>
                  <AdminBugReportsPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/player-reviews"
              element={
                <RequireAppAdmin>
                  <AdminPlayerReviewsPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="admin/contact-messages"
              element={
                <RequireAppAdmin>
                  <AdminContactMessagesPage />
                </RequireAppAdmin>
              }
            />

            <Route
              path="training"
              element={<TrainingPage />}
            />

            <Route
              path="training/current-camp"
              element={<CurrentTrainingCampPage />}
            />

            <Route
              path="training/current-camp/:campId"
              element={<CurrentTrainingCampPage />}
            />

            <Route
              path="equipment"
              element={<EquipmentPage />}
            />

            <Route
              path="infrastructure"
              element={<InfrastructurePage />}
            />

            <Route
              path="finance"
              element={<FinancePage />}
            />

            <Route
              path="transfers"
              element={<TransfersPage />}
            />

            <Route
              path="notifications"
              element={<NotificationsPage />}
            />

            <Route
              path="scouting"
              element={<ScoutingPage />}
            />

            <Route
              path="transfers/negotiations/:negotiationId"
              element={<RiderTransferNegotiationPage />}
            />

            <Route
              path="transfers/free-agent-negotiations/new"
              element={<RiderFreeAgentNegotiationPage />}
            />

            <Route
              path="transfers/free-agent-negotiations/:negotiationId"
              element={<RiderFreeAgentNegotiationPage />}
            />

            <Route
              path="statistics"
              element={<StatisticsPage />}
            />

            <Route
              path="statistics/club-history"
              element={<ClubHistoryPage />}
            />

            <Route
              path="riders/:riderId"
              element={<RiderProfilePublicPage />}
            />

            <Route
              path="my-riders/:riderId"
              element={<RiderProfileOwnPage />}
            />

            <Route
              path="external-riders/:riderId"
              element={<ExternalRiderProfilePage />}
            />

            <Route
              path="compare-riders"
              element={<CompareRidersPage />}
            />

            <Route
              path="inbox"
              element={<InboxPage />}
            />

            <Route
              path="my-profile"
              element={<MyProfilePage />}
            />

            <Route
              path="customize-team"
              element={<CustomizeTeamPage />}
            />

            <Route
              path="forum"
              element={<ForumPage />}
            />

            <Route path="blog" element={<BlogPage />} />
            <Route path="roadmap" element={<RoadmapPage preview={['localhost','127.0.0.1'].includes(window.location.hostname)} />} />

            <Route
              path="preferences"
              element={<PreferencesPage />}
            />

            <Route
              path="help"
              element={<HelpPage />}
            />

            <Route
              path="contact-us"
              element={<ContactUsPage />}
            />

            <Route
              path="premium-center"
              element={<PremiumCommandCenter />}
            />

            <Route
              path="pro"
              element={<ProPackagesPage />}
            />

            <Route
              path="pro-packages"
              element={<ProPackagesPage />}
            />

            <Route
              path="invite-friends"
              element={<PermanentRegistrationGate><InviteFriendsPage /></PermanentRegistrationGate>}
            />
          </Route>

          <Route
            path="*"
            element={
              <Navigate
                to="/"
                replace
              />
            }
          />
        </Routes>
        </CyclingSeasonWindowBoundary>
      </HashRouter>
    </AuthProvider>
  )
}
