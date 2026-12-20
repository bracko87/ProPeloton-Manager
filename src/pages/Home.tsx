import { PPM_FACEBOOK_URL } from '../lib/facebookCommunity'
/**
 * Home.tsx
 * Extended landing page composed from small reusable sections.
 *
 * Purpose:
 * - Act as the public marketing/landing page.
 * - After auth email confirmation, detect authenticated users and route them
 *   to the correct next step based on get_my_club_id().
 * - Show lightweight loading/error banners without changing the main layout.
 * - Load live public homepage data from get_public_homepage_snapshot_v1().
 * - Keep public homepage copy and formatting synchronized with the selected UI locale.
 */

import React, { useCallback, useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate } from 'react-router'
import Hero from '../components/home/Hero'
import PreReleasePopup from '../components/home/PreReleasePopup'
import { PROPELOTON_OFFICIAL_LAUNCH_AT_UTC } from '../components/PreReleaseNotice'
import HomeVideoShowcase from '../components/home/HomeVideoShowcase'
import HomeDesktopDownloads from '../components/home/HomeDesktopDownloads'
import WhyProPeloton from '../components/home/WhyProPeloton'
import HomeDiscord from '../components/home/HomeDiscord'
import HomepageRaceDays, {
  type HomepageRaceDaysData,
} from '../components/home/HomepageRaceDays'
import FeatureCard from '../components/home/FeatureCard'
import ScreenshotGallery from '../components/home/ScreenshotGallery'
import CTA from '../components/home/CTA'
import { useAuth } from '../context/AuthProvider'
import { supabase } from '../lib/supabase'
import { SATURN_GUEST_AUTH_MODE, hasSavedGuestSession } from '../lib/guestSession'

type HomeSnapshot = {
  game_time_label: string
  active_managers: number
  online_users: number
  total_player_accounts: number
  total_teams: number
  total_races: number
  total_stages: number
}

type RawHomeSnapshot = {
  game_time_label?: unknown
  active_managers?: unknown
  online_users?: unknown
  total_player_accounts?: unknown
  total_teams?: unknown
  total_races?: unknown
  total_stages?: unknown
}

type GameTimeRow = {
  season_number: number
  month_number: number
  month_name: string
  day_number: number
  hour_24: number
  minute_2: number
  display_text: string
}

type PublicHomepageReview = {
  id: string
  reviewer_name: string
  rating: number
  review_text: string
  approved_at: string | null
  created_at: string
}

type ReviewFormErrors = {
  name?: string
  email?: string
  rating?: string
  message?: string
}

const CONTACT_EMAIL = 'contact@propelotonmanager.com'
const NEXT_QUEST_STUDIO_NAME = 'Next Quest Studio'
const NEXT_QUEST_STUDIO_URL = 'https://www.nextqueststudio.net/'
const TENNIS_LEGACY_URL = 'https://tennislegacygame.com/?source=propeloton_manager'
const DISCORD_INVITE_URL = 'https://discord.gg/BpgqTXsjAW'

const SOCIAL_LINKS = {
  facebook: PPM_FACEBOOK_URL,
  discord: DISCORD_INVITE_URL,
  email: `mailto:${CONTACT_EMAIL}`,
}

const FOOTER_GAME_LINKS = [
  { labelKey: 'footer.about', to: '/about' },
  { labelKey: 'footer.howToPlay', to: '/how-to-play' },
  { labelKey: 'footer.gameGuide', to: '/game-guide' },
  { labelKey: 'footer.contact', to: '/contact' },
]

const FOOTER_LEGAL_LINKS = [
  { labelKey: 'footer.privacyPolicy', to: '/privacy-policy' },
  { labelKey: 'footer.terms', to: '/terms' },
]

const HOMEPAGE_GUIDE_CARDS = [
  { titleKey: 'guide.whatTitle', textKey: 'guide.whatText' },
  { titleKey: 'guide.howTitle', textKey: 'guide.howText' },
  { titleKey: 'guide.preparationTitle', textKey: 'guide.preparationText' },
]

function renderTextWithNextQuestStudioLink(value: string): React.ReactNode {
  const parts = value.split(NEXT_QUEST_STUDIO_NAME)

  if (parts.length === 1) return value

  return parts.map((part, index) => (
    <React.Fragment key={`${index}-${part}`}>
      {part}
      {index < parts.length - 1 ? (
        <a
          href={NEXT_QUEST_STUDIO_URL}
          target="_blank"
          rel="noopener noreferrer"
          className="font-medium text-white/80 underline decoration-white/30 underline-offset-2 hover:text-yellow-400"
        >
          {NEXT_QUEST_STUDIO_NAME}
        </a>
      ) : null}
    </React.Fragment>
  ))
}

function toNumber(value: unknown): number {
  const parsedValue = Number(value)
  return Number.isFinite(parsedValue) ? parsedValue : 0
}

function getUiLocale(language?: string): string {
  const normalized = String(language ?? 'en').toLowerCase()

  if (normalized.startsWith('sr')) return 'sr-Latn-RS'
  if (normalized.startsWith('de')) return 'de-DE'
  if (normalized.startsWith('hr')) return 'hr-HR'
  if (normalized.startsWith('es')) return 'es-ES'
  if (normalized.startsWith('it')) return 'it-IT'
  if (normalized.startsWith('fr')) return 'fr-FR'
  if (normalized.startsWith('ru')) return 'ru-RU'
  return 'en-GB'
}

function formatTime(hour24: number, minute2: number): string {
  const hour = String(hour24).padStart(2, '0')
  const minute = String(minute2).padStart(2, '0')
  return `${hour}:${minute}`
}

function formatGameTime(
  row: GameTimeRow,
  locale: string,
  seasonLabel: string,
): string {
  const monthIndex = Number(row.month_number) - 1
  const year = 1999 + Number(row.season_number)
  const dayNumber = Number(row.day_number)
  const date = new Date(Date.UTC(year, monthIndex, dayNumber))
  const timeText = formatTime(row.hour_24, row.minute_2)
  const seasonText = `${seasonLabel} ${row.season_number}`

  if (
    !Number.isFinite(monthIndex) ||
    monthIndex < 0 ||
    monthIndex > 11 ||
    !Number.isInteger(dayNumber) ||
    Number.isNaN(date.getTime())
  ) {
    return `${seasonText} · ${row.month_name} ${row.day_number} · ${timeText}`
  }

  const weekdayText = new Intl.DateTimeFormat(locale, {
    weekday: 'long',
    timeZone: 'UTC',
  }).format(date)
  const dateText = new Intl.DateTimeFormat(locale, {
    month: 'long',
    day: 'numeric',
    timeZone: 'UTC',
  }).format(date)

  return `${seasonText} · ${weekdayText} · ${dateText} · ${timeText}`
}

function formatNumber(value: unknown, locale: string): string {
  return new Intl.NumberFormat(locale).format(toNumber(value))
}

function normalizeHomeSnapshot(
  data: unknown,
  loadingGameTimeLabel: string,
): HomeSnapshot | null {
  if (!data || typeof data !== 'object') return null

  const row = data as RawHomeSnapshot

  return {
    game_time_label:
      typeof row.game_time_label === 'string' && row.game_time_label.trim().length > 0
        ? row.game_time_label
        : loadingGameTimeLabel,
    active_managers: toNumber(row.active_managers),
    online_users: toNumber(row.online_users),
    total_player_accounts: toNumber(row.total_player_accounts),
    total_teams: toNumber(row.total_teams),
    total_races: toNumber(row.total_races),
    total_stages: toNumber(row.total_stages),
  }
}

function isProbablyValidEmail(value: string): boolean {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.trim())
}

function formatReviewDate(
  value: string | null,
  locale: string,
  recentlyLabel: string,
): string {
  if (!value) return recentlyLabel

  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return recentlyLabel

  return new Intl.DateTimeFormat(locale, {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
  }).format(date)
}

function normalizeRating(value: unknown): number {
  const parsedValue = Number(value)
  if (!Number.isFinite(parsedValue)) return 5
  return Math.max(1, Math.min(5, Math.round(parsedValue)))
}

export default function HomePage(): JSX.Element {
  const { t, i18n } = useTranslation('home')
  const navigate = useNavigate()
  const { user, loading } = useAuth()
  const locale = getUiLocale(i18n.resolvedLanguage || i18n.language)

  const [checkingClub, setCheckingClub] = useState(false)
  const [clubError, setClubError] = useState<string | null>(null)
  const [homeSnapshot, setHomeSnapshot] = useState<HomeSnapshot | null>(null)
  const [homeSnapshotError, setHomeSnapshotError] = useState<string | null>(null)
  const [gameTimeText, setGameTimeText] = useState(() => t('status.loadingGameTime'))
  const [raceDays, setRaceDays] = useState<HomepageRaceDaysData | null>(null)
  const [raceDaysLoading, setRaceDaysLoading] = useState(false)

  const [reviews, setReviews] = useState<PublicHomepageReview[]>([])
  const [reviewsLoading, setReviewsLoading] = useState(false)
  const [reviewsError, setReviewsError] = useState<string | null>(null)
  const [activeReviewIndex, setActiveReviewIndex] = useState(0)

  const [isReviewFormOpen, setIsReviewFormOpen] = useState(false)
  const [reviewName, setReviewName] = useState('')
  const [reviewEmail, setReviewEmail] = useState('')
  const [reviewRating, setReviewRating] = useState(5)
  const [reviewMessage, setReviewMessage] = useState('')
  const [reviewErrors, setReviewErrors] = useState<ReviewFormErrors>({})
  const [reviewSubmitMessage, setReviewSubmitMessage] = useState<string | null>(null)
  const [reviewSubmitTone, setReviewSubmitTone] = useState<'success' | 'error' | null>(null)
  const [submittingReview, setSubmittingReview] = useState(false)

  function recordCrossGameClick(): void {
    void supabase.rpc('record_cross_game_referral_event_v1', {
      p_event_type: 'outgoing_click',
      p_source_game: 'propeloton_manager',
      p_destination_game: 'tennis_legacy',
      p_surface: 'public_home_footer',
    })
  }

  useEffect(() => {
    const source = new URLSearchParams(window.location.search).get('source')
    if (source !== 'tennis_legacy') return

    window.localStorage.setItem('ppm-cross-game-source', source)
    void supabase.rpc('record_cross_game_referral_event_v1', {
      p_event_type: 'landing',
      p_source_game: 'tennis_legacy',
      p_destination_game: 'propeloton_manager',
      p_surface: 'public_home',
    })
  }, [])

  const loadHomepageReviews = useCallback(async (): Promise<void> => {
    setReviewsLoading(true)
    setReviewsError(null)

    const { data, error } = await supabase.rpc('get_public_homepage_reviews_v1', {
      p_limit: 20,
    })

    if (error) {
      console.warn('Could not load homepage reviews:', error.message)
      setReviews([])
      setReviewsError(t('reviews.unavailable'))
      setReviewsLoading(false)
      return
    }

    const rows = Array.isArray(data) ? (data as PublicHomepageReview[]) : []
    setReviews(rows)
    setActiveReviewIndex(0)
    setReviewsLoading(false)
  }, [t])

  useEffect(() => {
    void loadHomepageReviews()

    const channel = supabase
      .channel('public-homepage-reviews')
      .on(
        'postgres_changes',
        {
          event: '*',
          schema: 'public',
          table: 'homepage_player_reviews',
        },
        () => {
          void loadHomepageReviews()
        },
      )
      .subscribe()

    // Realtime is the fast path. The interval is a small fallback so an
    // already-open homepage also picks up newly approved reviews even if a
    // browser temporarily loses its realtime connection.
    const intervalId = window.setInterval(() => {
      void loadHomepageReviews()
    }, 60_000)

    const handleFocus = (): void => {
      void loadHomepageReviews()
    }

    window.addEventListener('focus', handleFocus)

    return () => {
      window.clearInterval(intervalId)
      window.removeEventListener('focus', handleFocus)
      void supabase.removeChannel(channel)
    }
  }, [loadHomepageReviews])

  useEffect(() => {
    if (reviews.length === 0) {
      setActiveReviewIndex(0)
      return
    }

    if (activeReviewIndex > reviews.length - 1) {
      setActiveReviewIndex(reviews.length - 1)
    }
  }, [activeReviewIndex, reviews.length])

  useEffect(() => {
    let isMounted = true

    async function loadGameTime(): Promise<void> {
      const { data, error } = await supabase.rpc('get_authoritative_game_time')
      if (!isMounted) return

      if (error) {
        console.warn('Could not load authoritative game time:', error.message)
        setGameTimeText(t('status.gameTimeUnavailable'))
        return
      }

      const rows = data as GameTimeRow[] | null
      const nextRow = rows?.[0]

      setGameTimeText(
        nextRow
          ? formatGameTime(nextRow, locale, t('hero.season'))
          : t('status.gameTimeUnavailable'),
      )
    }

    void loadGameTime()
    const intervalId = window.setInterval(() => void loadGameTime(), 30_000)

    return () => {
      isMounted = false
      window.clearInterval(intervalId)
    }
  // Language changes are reflected by locale; avoid restarting this
  // pending RPC on unrelated translation-function identity changes.
  }, [locale])

  useEffect(() => {
    let isMounted = true

    async function loadHomeSnapshot() {
      const { data, error } = await supabase.rpc('get_public_homepage_snapshot_v1')
      if (!isMounted) return

      if (error) {
        console.warn('Could not load homepage snapshot:', error.message)
        setHomeSnapshotError(t('status.homepageDataUnavailable'))
        return
      }

      const normalizedSnapshot = normalizeHomeSnapshot(
        data,
        t('status.loadingGameTime'),
      )

      if (!normalizedSnapshot) {
        setHomeSnapshotError(t('status.homepageDataUnexpected'))
        return
      }

      setHomeSnapshot(normalizedSnapshot)
      setHomeSnapshotError(null)
    }

    void loadHomeSnapshot()
    const intervalId = window.setInterval(() => void loadHomeSnapshot(), 60_000)

    return () => {
      isMounted = false
      window.clearInterval(intervalId)
    }
  // The homepage snapshot is public; do not discard successful reads
  // on unrelated React rerenders or translation-function churn.
  }, [locale])

  useEffect(() => {
    let isMounted = true

    async function loadRaceDays() {
      setRaceDaysLoading(true)

      const { data, error } = await supabase.rpc('get_public_homepage_race_days_v1')
      if (!isMounted) return

      if (error) {
        console.warn('Could not load homepage race days:', error.message)
        setRaceDaysLoading(false)
        return
      }

      setRaceDays({
        yesterdayRaces: Array.isArray(data?.yesterdayRaces) ? data.yesterdayRaces : [],
        todayRaces: Array.isArray(data?.todayRaces) ? data.todayRaces : [],
        tomorrowRaces: Array.isArray(data?.tomorrowRaces) ? data.tomorrowRaces : [],
      })
      setRaceDaysLoading(false)
    }

    void loadRaceDays()
    const intervalId = window.setInterval(() => void loadRaceDays(), 60_000)

    return () => {
      isMounted = false
      window.clearInterval(intervalId)
    }
  }, [])

  useEffect(() => {
    let isMounted = true

    if (loading) return

    // Email confirmation can return to the site root when the auth provider
    // consumes the hash or falls back to Site URL. Only the original browser
    // identity may resume conversion; never send unrelated players there.
    if (SATURN_GUEST_AUTH_MODE && user?.id && hasSavedGuestSession()) {
      let originalId: string | null = null
      try { originalId = window.localStorage.getItem('saturn-fullgame-conversion-uuid') } catch {}
      if (originalId === user.id && (user.is_anonymous === false || new URLSearchParams(window.location.search).has('saturn_email_link'))) {
        navigate('/test-account-register', { replace: true })
        return
      }
    }

    // Guests stay on the homepage after Leave Test Game. Anonymous identities
    // without a completed club must never enter the regular onboarding gate.
    if (!user || user.is_anonymous === true ||
      (SATURN_GUEST_AUTH_MODE && hasSavedGuestSession())) {
      setCheckingClub(false)
      setClubError(null)
      return
    }

    setCheckingClub(true)
    setClubError(null)

    void (async () => {
      const { data, error } = await supabase.rpc('get_my_club_id')
      if (!isMounted) return

      if (error) {
        setClubError(t('status.clubStatusError'))
        setCheckingClub(false)
        return
      }

      if (!data) {
        const { data: canCreateClub, error: exceptionError } = await supabase.rpc(
          'is_current_user_club_creation_allowed_v1',
        )

        if (!isMounted) return

        if (exceptionError) {
          setClubError(t('status.clubStatusError'))
          setCheckingClub(false)
          return
        }

        if (canCreateClub === true) {
          navigate('/create-club', { replace: true })
          return
        }

        setClubError(t('status.clubCreationDisabled'))
        setCheckingClub(false)
      } else {
        navigate('/dashboard/overview', { replace: true })
      }
    })()

    return () => {
      isMounted = false
    }
  }, [user, loading, navigate, t])

  function clearReviewError(field: keyof ReviewFormErrors): void {
    setReviewErrors(current => {
      if (!current[field]) return current
      const nextErrors = { ...current }
      delete nextErrors[field]
      return nextErrors
    })
  }

  function validateReviewForm(): boolean {
    const nextErrors: ReviewFormErrors = {}

    if (!reviewName.trim()) {
      nextErrors.name = t('reviews.nameRequired')
    } else if (reviewName.trim().length < 2) {
      nextErrors.name = t('reviews.nameMin')
    }

    if (!reviewEmail.trim()) {
      nextErrors.email = t('reviews.emailRequired')
    } else if (!isProbablyValidEmail(reviewEmail)) {
      nextErrors.email = t('reviews.emailInvalid')
    }

    if (!Number.isFinite(reviewRating) || reviewRating < 1 || reviewRating > 5) {
      nextErrors.rating = t('reviews.ratingInvalid')
    }

    if (!reviewMessage.trim()) {
      nextErrors.message = t('reviews.messageRequired')
    } else if (reviewMessage.trim().length < 20) {
      nextErrors.message = t('reviews.messageMin')
    } else if (reviewMessage.trim().length > 1200) {
      nextErrors.message = t('reviews.messageMax')
    }

    setReviewErrors(nextErrors)
    return Object.keys(nextErrors).length === 0
  }

  async function handleSubmitReview(event: React.FormEvent): Promise<void> {
    event.preventDefault()
    if (!validateReviewForm()) return

    setSubmittingReview(true)
    setReviewSubmitMessage(null)
    setReviewSubmitTone(null)

    const { error } = await supabase.rpc('submit_homepage_player_review_v1', {
      p_reviewer_name: reviewName.trim(),
      p_reviewer_email: reviewEmail.trim(),
      p_rating: reviewRating,
      p_review_text: reviewMessage.trim(),
      p_metadata: { source: 'homepage_form' },
    })

    if (error) {
      console.warn('Could not submit homepage review:', error.message)
      setReviewSubmitTone('error')
      setReviewSubmitMessage(t('reviews.submitFailed'))
      setSubmittingReview(false)
      return
    }

    setReviewSubmitTone('success')
    setReviewSubmitMessage(t('reviews.submitSuccess'))
    setReviewName('')
    setReviewEmail('')
    setReviewRating(5)
    setReviewMessage('')
    setReviewErrors({})
    setIsReviewFormOpen(false)
    setSubmittingReview(false)

    void loadHomepageReviews()
  }

  function showPreviousReview(): void {
    if (reviews.length <= 1) return
    setActiveReviewIndex(current =>
      current === 0 ? reviews.length - 1 : current - 1,
    )
  }

  function showNextReview(): void {
    if (reviews.length <= 1) return
    setActiveReviewIndex(current =>
      current === reviews.length - 1 ? 0 : current + 1,
    )
  }

  const activeReview = reviews[activeReviewIndex]
  const activeRating = normalizeRating(activeReview?.rating)

  return (
    <div
      id="public-homepage"
      className="min-h-screen bg-[#081224] text-white"
    >
      {Date.now() < Date.parse(PROPELOTON_OFFICIAL_LAUNCH_AT_UTC) ? <PreReleasePopup /> : null}

      <header className="relative border-b border-yellow-400/35 bg-[#061426] shadow-[0_1px_0_rgba(250,204,21,.18)]">
        <div className="mx-auto flex max-w-[1510px] flex-col gap-2 px-6 py-3 sm:flex-row sm:items-center sm:justify-between sm:gap-4 sm:px-10 sm:py-2 lg:px-12">
          <div className="flex min-h-16 min-w-0 items-center gap-3 sm:min-h-20 sm:gap-4 lg:min-h-24">
            <img
              src="https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/Others/PPM%20Santa%20logo.png"
              alt="ProPeloton Manager"
              className="h-12 w-auto shrink-0 object-contain sm:h-14 lg:h-16"
            />
            <div className="min-w-0 break-words border-l border-yellow-400/50 pl-4 text-base font-semibold tracking-tight sm:text-xl">ProPeloton Manager</div>
          </div>

          <nav className="grid w-full grid-cols-2 gap-2 sm:flex sm:w-auto sm:shrink-0 sm:items-center sm:justify-end sm:gap-4" aria-label={t('footer.gameAria')}>
            <a
              href="#/login"
              className="flex min-h-[44px] min-w-0 items-center justify-center rounded-md border border-white/20 px-2 py-2 text-center text-sm font-semibold text-white/90 hover:border-yellow-400 hover:text-yellow-400 sm:px-4"
            >
              {t('header.signIn')}
            </a>
            <a
              href="#/register"
              className="flex min-h-[44px] min-w-0 items-center justify-center rounded-md bg-yellow-400 px-2 py-2 text-center text-sm font-bold text-black hover:bg-yellow-300 sm:px-4"
            >
              {t('header.startPlaying')}
            </a>
          </nav>
        </div>
        <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 top-0 h-5 overflow-hidden">
          <svg className="absolute inset-0 h-full w-full" viewBox="0 0 1200 20" preserveAspectRatio="none">
            <path d="M0 1 Q50 17 100 1 T200 1 T300 1 T400 1 T500 1 T600 1 T700 1 T800 1 T900 1 T1000 1 T1100 1 T1200 1" fill="none" stroke="#64745b" strokeWidth="1" />
          </svg>
          {Array.from({ length: 25 }, (_, i) => (
            <span key={i} className="absolute rounded-full" style={{ left: `${i * 4}%`, top: i % 2 ? 9 : 3, width: 4, height: 6, background: '#ffe6a0', boxShadow: '0 0 5px 2px #eebc5666' }} />
          ))}
        </div>
        {['left', 'right'].map((side) => (
          <svg key={side} aria-hidden="true" className={`pointer-events-none absolute bottom-2 z-10 h-10 w-16 sm:h-12 sm:w-24 ${side === 'left' ? 'left-0' : 'right-0'}`} style={{ transform: side === 'right' ? 'scaleX(-1)' : undefined }} viewBox="0 0 100 50">
            <path d="M0 47 Q25 27 91 5 M0 47 Q24 18 49 1 M0 47 Q35 40 95 35" fill="none" stroke="#65503a" strokeWidth="2" />
            {[0,1,2].map((branch) => (
              <g key={branch} transform={`translate(0 46) rotate(${[-42,-65,-9][branch]})`}>
                {Array.from({length: 12}, (_, j) => (
                  <g key={j} transform={`translate(${j * 5 + 3} 0)`}>
                    <path d="M0 0 L-9 -9 M0 0 L-11 7 M2 0 L-4 -12 M2 0 L-5 11" stroke={j % 2 ? '#43846b' : '#245d47'} strokeWidth="1.5" strokeLinecap="round" />
                    <path d="M-8 -8 L-5 -6 M-4 -11 L-2 -8" stroke="#e1edf0" strokeOpacity=".8" strokeWidth="1.2" strokeLinecap="round" />
                  </g>
                ))}
              </g>
            ))}
            <g fill="#bc303e" stroke="#f08a85" strokeWidth=".5"><circle cx="18" cy="33" r="3.5"/><circle cx="24" cy="36" r="3"/><circle cx="25" cy="29" r="3.2"/></g>
          </svg>
        ))}
        <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-px z-10 h-3">
          <svg className="absolute inset-x-0 bottom-0 h-3 w-full" viewBox="0 0 1200 12" preserveAspectRatio="none">
            <defs>
              <linearGradient id="holiday-snow-edge" x2="0%" y2="100%">
                <stop stopColor="#ffffff" />
                <stop offset=".55" stopColor="#eef7fc" />
                <stop offset="1" stopColor="#a9c8da" />
              </linearGradient>
            </defs>
            <path d="M0 8 Q15 5 30 7 T60 6 T90 8 T120 5 T150 7 T180 4 T210 7 T240 6 T270 8 T300 5 T330 7 T360 6 T390 8 T420 4 T450 6 T480 7 T510 5 T540 8 T570 6 T600 5 T630 7 T660 4 T690 7 T720 6 T750 8 T780 5 T810 7 T840 4 T870 6 T900 8 T930 5 T960 7 T990 6 T1020 8 T1050 5 T1080 7 T1110 4 T1140 7 T1170 5 T1200 7 V12 H0Z" fill="url(#holiday-snow-edge)" />
          </svg>
          {[{left: '0%', width: 48, height: 53}, {left: '3%', width: 34, height: 39}, {left: '7%', width: 22, height: 26}, {left: '26%', width: 13, height: 18}, {left: '71%', width: 13, height: 17}, {left: 'calc(93% - 10px)', width: 22, height: 26}, {left: 'calc(97% - 24px)', width: 34, height: 39}, {left: 'calc(100% - 48px)', width: 48, height: 53}].map((ice, i) => (
            <svg key={ice.left} className="absolute" style={{ top: 'calc(100% + 2px)', left: ice.left, width: ice.width, height: ice.height, transform: i % 2 ? 'scaleX(-1)' : undefined }} viewBox="0 0 36 48" preserveAspectRatio="none">
              <defs>
                <linearGradient id={`holiday-ice-${i}`} x1="0%" y1="0%" x2="100%" y2="30%">
                  <stop stopColor="#719bb7" stopOpacity=".65" />
                  <stop offset=".23" stopColor="#e9faff" stopOpacity=".96" />
                  <stop offset=".43" stopColor="#b6dce9" stopOpacity=".65" />
                  <stop offset=".68" stopColor="#f4fdff" stopOpacity=".91" />
                  <stop offset="1" stopColor="#6b9db9" stopOpacity=".48" />
                </linearGradient>
              </defs>
              <path d="M0 0 Q4 5 5 13 Q6 20 8 25 Q10 18 11 11 Q13 7 15 13 C18 23 16 32 19 47 C22 42 23 28 25 19 Q27 10 29 13 L32 26 Q34 17 36 0Z" fill={`url(#holiday-ice-${i})`} stroke="#d8effa" strokeOpacity=".4" strokeWidth=".55" />
              <path d="M15 3 Q19 12 19 22 T19 43 M5 3 Q7 11 8 20 M28 3 L32 21" fill="none" stroke="#fff" strokeOpacity=".68" strokeWidth="1.1" strokeLinecap="round" />
              <path d="M22 8 Q24 17 21 32 M11 4 L10 12" fill="none" stroke="#77a9c4" strokeOpacity=".5" strokeWidth=".8" />
            </svg>
          ))}
        </div>
      </header>


      {checkingClub && (
        <div className="border-b border-blue-700 bg-blue-950 py-2 text-center text-sm text-blue-100">
          {t('status.preparingAccount')}
        </div>
      )}

      {clubError && (
        <div className="border-b border-red-500 bg-red-900/80 py-2 text-center text-sm text-red-50">
          {clubError}
        </div>
      )}

      <main>
        <Hero gameTimeLabel={homeSnapshot?.game_time_label || gameTimeText} />
        <WhyProPeloton />
        <HomepageRaceDays data={raceDays} loading={raceDaysLoading} />

        <section className="relative w-full overflow-hidden border-y border-yellow-400/15 bg-[#071426] py-16">
          <div className="pointer-events-none absolute inset-0" aria-hidden="true">
            <img
              src="https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/Brend%20images/ChatGPT%20Image%20Mar%201,%202026,%2008_28_06%20PM.png"
              alt=""
              className="h-full w-full object-cover"
              style={{
                opacity: 0.18,
                WebkitMaskImage:
                  'linear-gradient(to bottom, rgba(0,0,0,1) 0%, rgba(0,0,0,0.85) 55%, rgba(0,0,0,0.45) 100%)',
                maskImage:
                  'linear-gradient(to bottom, rgba(0,0,0,1) 0%, rgba(0,0,0,0.85) 55%, rgba(0,0,0,0.45) 100%)',
              }}
            />
            <div className="absolute inset-0 bg-gradient-to-b from-[#071426]/70 via-[#071426]/95 to-[#071426]" />
          </div>

          <div className="relative z-10 mx-auto max-w-[1510px] px-6 sm:px-10 lg:px-12">
            <section>
              <h3 className="text-3xl font-semibold tracking-tight text-white sm:text-4xl">{t('stats.title')}</h3>
              <p className="mt-2 text-sm text-white/70">{t('stats.subtitle')}</p>

              {homeSnapshotError && (
                <div className="mt-4 rounded-md border border-yellow-400/30 bg-yellow-400/10 px-4 py-3 text-sm text-yellow-100">
                  {homeSnapshotError}
                </div>
              )}

              <div className="mt-6 grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
                {[
                  [t('stats.totalPlayerAccounts'), homeSnapshot ? homeSnapshot.total_player_accounts + 27 : undefined],
                  [t('stats.totalTeams'), homeSnapshot?.total_teams],
                  [t('stats.totalRacesTours'), homeSnapshot?.total_races],
                  [t('stats.totalStages'), homeSnapshot?.total_stages],
                ].map(([label, value]) => (
                  <div key={String(label)} className="group relative overflow-hidden rounded-2xl border border-yellow-400/20 bg-[linear-gradient(130deg,rgba(25,47,78,.89),rgba(8,25,47,.90))] p-6 shadow-[0_15px_35px_rgba(0,0,0,.24)] backdrop-blur-lg transition duration-300 hover:-translate-y-1 hover:border-yellow-400/70 hover:shadow-[0_9px_28px_rgba(250,204,21,.13)]">
                    <div className="text-xs font-bold uppercase tracking-wider text-yellow-300">{label}</div>
                    <div className="mt-3 text-4xl font-bold tabular-nums text-white">
                      {formatNumber(value, locale)}
                    </div>
                  </div>
                ))}
              </div>
            </section>
          </div>
        </section>

        <HomeDiscord inviteUrl={DISCORD_INVITE_URL} />

        <section className="w-full bg-[#071426] py-16">
          <div className="mx-auto max-w-[1510px] px-6 sm:px-10 lg:px-12">
            <section>
              <h3 className="text-3xl font-semibold tracking-tight text-white sm:text-4xl">{t('features.title')}</h3>
              <p className="mt-2 text-sm text-white/70">{t('features.subtitle')}</p>

              <div className="mt-6 grid grid-cols-1 gap-6 sm:grid-cols-2 lg:grid-cols-3">
                <FeatureCard
                  icon={<svg className="h-6 w-6" viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M12 2l3 7h7l-5.5 4 2 7L12 17l-6.5 3 2-7L2 9h7z" /></svg>}
                  title={t('features.squadTitle')}
                  description={t('features.squadDescription')}
                />
                <FeatureCard
                  icon={<svg className="h-6 w-6" viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M3 3h18v4H3zM5 11h14v10H5z" /></svg>}
                  title={t('features.racesTitle')}
                  description={t('features.racesDescription')}
                />
                <FeatureCard
                  icon={<svg className="h-6 w-6" viewBox="0 0 24 24" fill="none" stroke="currentColor"><path d="M12 1v22" /></svg>}
                  title={t('features.marketTitle')}
                  description={t('features.marketDescription')}
                />
              </div>
            </section>
          </div>
        </section>

        <HomeVideoShowcase />
        <HomeDesktopDownloads />

        <section className="border-y border-slate-200 bg-slate-50 py-16 text-slate-900">
          <div className="mx-auto max-w-7xl px-6">
            <div className="max-w-3xl">
              <p className="text-sm font-semibold uppercase tracking-[0.22em] text-amber-700">
                {t('guide.eyebrow')}
              </p>
              <h2 className="mt-3 text-3xl font-semibold tracking-tight text-slate-950 md:text-4xl">
                {t('guide.headline')}
              </h2>
              <p className="mt-4 text-base leading-8 text-slate-600">
                {t('guide.intro')}
              </p>
            </div>

            <div className="mt-8 grid gap-5 lg:grid-cols-3">
              {HOMEPAGE_GUIDE_CARDS.map(card => (
                <article key={card.titleKey} className="rounded-2xl border border-slate-200 bg-white p-7 shadow-sm transition duration-300 hover:-translate-y-1 hover:border-amber-400 hover:shadow-lg">
                  <h3 className="text-xl font-semibold text-slate-900">{t(card.titleKey)}</h3>
                  <p className="mt-3 text-sm leading-7 text-slate-600">{t(card.textKey)}</p>
                </article>
              ))}
            </div>
          </div>
        </section>

        <ScreenshotGallery />

        <section className="border-y border-yellow-400/15 bg-[#071426] py-14">
          <div className="mx-auto max-w-7xl px-6">
            <div className="flex flex-col gap-4 md:flex-row md:items-end md:justify-between">
              <div>
                <h3 className="text-3xl font-semibold tracking-tight text-white sm:text-4xl">{t('reviews.title')}</h3>
                <p className="mt-2 text-sm text-white/70">{t('reviews.subtitle')}</p>
              </div>

              <button
                type="button"
                onClick={() => {
                  setIsReviewFormOpen(current => !current)
                  setReviewSubmitMessage(null)
                  setReviewSubmitTone(null)
                }}
                className="self-start rounded-md bg-yellow-400 px-4 py-2 text-sm font-bold text-black hover:bg-yellow-300 md:self-auto"
              >
                {isReviewFormOpen ? t('reviews.closeForm') : t('reviews.addReview')}
              </button>
            </div>

            {reviewSubmitMessage && (
              <div
                className={[
                  'mt-5 rounded-xl border px-4 py-3 text-sm',
                  reviewSubmitTone === 'success'
                    ? 'border-green-400/30 bg-green-500/10 text-green-100'
                    : 'border-red-400/30 bg-red-500/10 text-red-100',
                ].join(' ')}
              >
                {reviewSubmitMessage}
              </div>
            )}

            {isReviewFormOpen && (
              <form onSubmit={handleSubmitReview} className="mt-6 rounded-2xl border border-yellow-400/25 bg-[#14263f]/75 p-6 shadow-xl backdrop-blur-xl">
                <div className="grid gap-4 md:grid-cols-[1fr_1fr_160px]">
                  <label className="block">
                    <span className="text-sm font-semibold text-white">{t('reviews.name')}</span>
                    <input
                      value={reviewName}
                      onChange={event => {
                        setReviewName(event.target.value)
                        clearReviewError('name')
                      }}
                      className="mt-1 w-full rounded-md border border-white/15 bg-[#101b31] px-3 py-2 text-white placeholder:text-white/35 focus:border-yellow-400 focus:outline-none focus:ring-2 focus:ring-yellow-400/30"
                      placeholder={t('reviews.yourName')}
                    />
                    {reviewErrors.name && <div className="mt-1 text-sm text-red-300">{reviewErrors.name}</div>}
                  </label>

                  <label className="block">
                    <span className="text-sm font-semibold text-white">{t('reviews.email')}</span>
                    <input
                      type="email"
                      value={reviewEmail}
                      onChange={event => {
                        setReviewEmail(event.target.value)
                        clearReviewError('email')
                      }}
                      className="mt-1 w-full rounded-md border border-white/15 bg-[#101b31] px-3 py-2 text-white placeholder:text-white/35 focus:border-yellow-400 focus:outline-none focus:ring-2 focus:ring-yellow-400/30"
                      placeholder={t('reviews.emailPlaceholder')}
                    />
                    {reviewErrors.email && <div className="mt-1 text-sm text-red-300">{reviewErrors.email}</div>}
                  </label>

                  <label className="block">
                    <span className="text-sm font-semibold text-white">{t('reviews.rating')}</span>
                    <select
                      value={reviewRating}
                      onChange={event => {
                        setReviewRating(Number(event.target.value))
                        clearReviewError('rating')
                      }}
                      className="mt-1 w-full rounded-md border border-white/15 bg-[#101b31] px-3 py-2 text-white focus:border-yellow-400 focus:outline-none focus:ring-2 focus:ring-yellow-400/30"
                    >
                      <option value={5}>{t('reviews.fiveStars')}</option>
                      <option value={4}>{t('reviews.fourStars')}</option>
                      <option value={3}>{t('reviews.threeStars')}</option>
                      <option value={2}>{t('reviews.twoStars')}</option>
                      <option value={1}>{t('reviews.oneStar')}</option>
                    </select>
                    {reviewErrors.rating && <div className="mt-1 text-sm text-red-300">{reviewErrors.rating}</div>}
                  </label>
                </div>

                <label className="mt-4 block">
                  <span className="text-sm font-semibold text-white">{t('reviews.review')}</span>
                  <textarea
                    value={reviewMessage}
                    onChange={event => {
                      setReviewMessage(event.target.value)
                      clearReviewError('message')
                    }}
                    className="mt-1 min-h-[120px] w-full rounded-md border border-white/15 bg-[#101b31] px-3 py-2 text-white placeholder:text-white/35 focus:border-yellow-400 focus:outline-none focus:ring-2 focus:ring-yellow-400/30"
                    placeholder={t('reviews.reviewPlaceholder')}
                  />
                  {reviewErrors.message && <div className="mt-1 text-sm text-red-300">{reviewErrors.message}</div>}
                </label>

                <p className="mt-3 text-xs leading-5 text-white/55">{t('reviews.privacyNote')}</p>

                <button
                  type="submit"
                  disabled={submittingReview}
                  className="mt-4 rounded-md bg-yellow-400 px-5 py-2 text-sm font-bold text-black hover:bg-yellow-300 disabled:cursor-not-allowed disabled:opacity-60"
                >
                  {submittingReview ? t('reviews.submitting') : t('reviews.submit')}
                </button>
              </form>
            )}

            {reviewsLoading && (
              <div className="mt-6 rounded-xl border border-white/10 bg-white/5 px-6 py-8 text-center text-sm text-white/65">
                {t('reviews.loading')}
              </div>
            )}

            {!reviewsLoading && reviewsError && (
              <div className="mt-6 rounded-xl border border-yellow-400/25 bg-yellow-400/10 px-6 py-8 text-center text-sm text-yellow-100">
                {reviewsError}
              </div>
            )}

            {!reviewsLoading && !reviewsError && activeReview && (
              <div className="mt-6 rounded-2xl border border-yellow-400/25 bg-[#14263f]/75 px-6 py-8 shadow-xl backdrop-blur-xl">
                <div className="flex items-center justify-between gap-4">
                  <button
                    type="button"
                    onClick={showPreviousReview}
                    disabled={reviews.length <= 1}
                    className="flex h-10 w-10 items-center justify-center rounded-full border border-white/15 text-xl text-white/80 hover:border-yellow-400 hover:text-yellow-400 disabled:cursor-not-allowed disabled:opacity-35"
                    aria-label={t('reviews.previous')}
                  >
                    ‹
                  </button>

                  <article className="max-w-3xl text-center">
                    <div className="text-lg font-semibold text-yellow-300">
                      {'★'.repeat(activeRating)}
                      {'☆'.repeat(5 - activeRating)}
                    </div>
                    <p className="mt-4 text-base leading-7 text-white/85">“{activeReview.review_text}”</p>
                    <div className="mt-4 text-sm font-semibold text-white">{activeReview.reviewer_name}</div>
                    <div className="mt-1 text-xs text-white/50">
                      {formatReviewDate(
                        activeReview.approved_at || activeReview.created_at,
                        locale,
                        t('reviews.recently'),
                      )}
                    </div>
                    {reviews.length > 1 && (
                      <div className="mt-3 text-xs text-white/45">
                        {t('reviews.reviewPosition', {
                          current: activeReviewIndex + 1,
                          total: reviews.length,
                        })}
                      </div>
                    )}
                  </article>

                  <button
                    type="button"
                    onClick={showNextReview}
                    disabled={reviews.length <= 1}
                    className="flex h-10 w-10 items-center justify-center rounded-full border border-white/15 text-xl text-white/80 hover:border-yellow-400 hover:text-yellow-400 disabled:cursor-not-allowed disabled:opacity-35"
                    aria-label={t('reviews.next')}
                  >
                    ›
                  </button>
                </div>
              </div>
            )}

            {!reviewsLoading && !reviewsError && !activeReview && (
              <div className="mt-6 rounded-xl border border-white/10 bg-white/5 px-6 py-8 text-center">
                <button
                  type="button"
                  onClick={() => setIsReviewFormOpen(true)}
                  className="rounded-md bg-yellow-400 px-5 py-3 text-sm font-bold text-black hover:bg-yellow-300"
                >
                  {t('reviews.addFirst')}
                </button>
              </div>
            )}
          </div>
        </section>

        <section className="border-t border-slate-200 bg-slate-50 py-12 sm:py-14 text-slate-900">
          <CTA />
        </section>
      </main>

      <footer className="relative border-t border-yellow-400/20 bg-[#050f1d] py-12">
        <div className="mx-auto grid max-w-7xl gap-8 px-4 sm:px-6 lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1.25fr)_minmax(0,1fr)] lg:gap-x-10">
          <div>
            <div className="text-lg font-semibold">ProPeloton Manager</div>
            <div className="mt-2 max-w-md text-sm leading-6 text-white/70">
              {renderTextWithNextQuestStudioLink(t('footer.description'))}
            </div>
            <div className="mt-4 text-xs text-white/50">
              {renderTextWithNextQuestStudioLink(t('footer.copyright'))}
            </div>

            <div className="mt-4 text-sm text-white/60">
              Also from our studio:{' '}
              <a
                href={TENNIS_LEGACY_URL}
                target="_blank"
                rel="noreferrer"
                onClick={recordCrossGameClick}
                className="font-semibold text-yellow-300 hover:text-yellow-200"
              >
                Tennis Legacy: Rise to Glory ↗
              </a>
            </div>
            <div className="mt-3 flex flex-col gap-2">
              <div className="flex flex-wrap items-center gap-1.5">
                <a
                  href="https://browsergames.cc/vote/246?code=bg-YbZyQDnn"
                  title="Browsergame Links"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  Vote4Us
                </a>
                <a
                  href="https://www.onlinesportmanagers.com/game-profile/cycling-238-propeloton-manager/"
                  target="_blank"
                  rel="sponsored noopener noreferrer"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  OnlineSportManagers
                </a>
                <a
                  href="https://slowden.com/games/propeloton-manager/"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  SlowDen
                </a>
                <a
                  href="https://webgame.jp?voted=4011"
                  target="_blank"
                  rel="noopener"
                  title="Vote for ProPeloton Manager on WebGameJp"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  WebGameJp
                </a>
              </div>
              <div className="flex flex-wrap items-center gap-1.5">
                <a
                  href="https://browsergamestop.com/vote/propeloton-manager"
                  target="_blank"
                  rel="noopener noreferrer"
                  title="Vote for ProPeloton Manager on BrowserGamesTop"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  BrowserGamesTop
                </a>
                <a
                  href="https://webgamecharts.com/vote/propeloton-manager"
                  target="_blank"
                  rel="noopener noreferrer"
                  title="Vote for ProPeloton Manager on Web Game Charts"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  Web Game Charts
                </a>
                <a
                  href="https://browsermmorpg.com/game-propeloton-manager--2040"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  BrowserMMORPG
                </a>
                <a
                  href="https://www.arena-top100.com/index.php?a=in&amp;u=Nextquest"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  Arena Top100
                </a>
                <a
                  href="https://www.browsergameradar.com/vote/propeloton-manager"
                  target="_blank"
                  rel="noopener noreferrer"
                  title="Vote for ProPeloton Manager on Browser Game Radar"
                  className="inline-flex shrink-0 items-center justify-center whitespace-nowrap rounded border border-yellow-400/40 px-1.5 py-1 text-[11px] font-semibold text-yellow-300 hover:text-yellow-200"
                >
                  Browser Game Radar
                </a>
              </div>
            </div>
          </div>

          <div className="grid min-w-0 grid-cols-2 items-stretch" data-mobile-footer-links>
          <nav aria-label={t('footer.gameAria')} className="min-w-0 pr-3 sm:pr-6">
            <div className="break-words text-sm font-semibold text-white">{t('footer.game')}</div>
            <div className="mt-3 flex flex-col">
              {FOOTER_GAME_LINKS.map(link => (
                <Link key={link.to} to={link.to} className="flex min-h-[44px] items-center break-words text-sm text-white/70 hover:text-yellow-400">
                  {t(link.labelKey)}
                </Link>
              ))}
              <Link to="/login" className="flex min-h-[44px] items-center break-words text-sm text-white/70 hover:text-yellow-400">{t('header.signIn')}</Link>
              <Link to="/register" className="flex min-h-[44px] items-center break-words text-sm text-white/70 hover:text-yellow-400">
                {t('header.startPlaying')}
              </Link>
            </div>
          </nav>

          <nav aria-label={t('footer.legalAria')} className="min-w-0 border-l border-white/20 pl-3 sm:pl-6">
            <div className="break-words text-sm font-semibold text-white">{t('footer.legal')}</div>
            <div className="mt-3 flex flex-col">
              {FOOTER_LEGAL_LINKS.map(link => (
                <Link key={link.to} to={link.to} className="flex min-h-[44px] items-center break-words text-sm text-white/70 hover:text-yellow-400">
                  {t(link.labelKey)}
                </Link>
              ))}
              <Link to="/support" className="flex min-h-[44px] items-center break-words text-sm text-white/70 hover:text-yellow-400">{t('footer.support')}</Link>
            </div>
          </nav>
          </div>

          <div>
            <div className="text-sm font-semibold text-white">{t('footer.connect')}</div>
            <div className="mt-3 text-sm leading-6 text-white/70">{t('footer.connectText')}</div>
            <div className="mt-4 flex items-center gap-3 text-white/70">
              <a
                href={SOCIAL_LINKS.facebook}
                aria-label={t('footer.facebook')}
                className="hover:text-yellow-400"
                target="_blank"
                rel="noreferrer"
              >
                <svg className="h-5 w-5" viewBox="0 0 24 24" fill="currentColor">
                  <path d="M13.5 22v-8h2.7l.4-3h-3.1V9.1c0-.9.3-1.5 1.6-1.5h1.7V4.9c-.8-.1-1.6-.2-2.5-.2-2.5 0-4.2 1.5-4.2 4.2V11H7.4v3h2.7v8h3.4z" />
                </svg>
              </a>
              <a
                href={SOCIAL_LINKS.discord}
                aria-label={t('footer.discord')}
                className="hover:text-yellow-400"
                target="_blank"
                rel="noreferrer"
              >
                <svg className="h-5 w-5" viewBox="0 0 24 24" fill="currentColor">
                  <path d="M19.5 5.2A16.3 16.3 0 0 0 15.4 4l-.2.4c1.5.4 2.2 1 2.2 1s-1.4-.8-4.1-1c-2.7-.2-4.8.6-4.8.6s.8-.7 2.4-1L10.7 4a16.5 16.5 0 0 0-4.1 1.2C4 9.1 3.3 13 3.5 16.8A16.7 16.7 0 0 0 8.6 19l.6-.9c-1.1-.4-1.7-1-1.7-1s.2.1.5.3c2 .9 4.1 1.1 6 1 1.5-.1 3-.4 4.3-1 .2-.1.4-.2.4-.2s-.6.7-1.8 1.1l.6.9a16.5 16.5 0 0 0 5.1-2.2c.3-4.4-.7-8.2-3.1-11.8zM9.3 14.5c-.8 0-1.5-.7-1.5-1.6s.7-1.6 1.5-1.6 1.5.7 1.5 1.6-.7 1.6-1.5 1.6zm5.4 0c-.8 0-1.5-.7-1.5-1.6s.7-1.6 1.5-1.6 1.5.7 1.5 1.6-.7 1.6-1.5 1.6z" />
                </svg>
              </a>
              <a href={SOCIAL_LINKS.email} aria-label={t('footer.email')} className="hover:text-yellow-400">
                <svg className="h-5 w-5" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
                  <path d="M4 6h16v12H4z" />
                  <path d="m4 7 8 6 8-6" />
                </svg>
              </a>
            </div>
          </div>
        </div>
        <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-0 h-5">
          <svg className="h-full w-full" viewBox="0 0 240 20" preserveAspectRatio="none">
            <path d="M0 11 Q10 2 20 9 T40 8 T60 12 T80 5 T100 10 T120 6 T140 11 T160 7 T180 12 T200 5 T220 9 T240 8 V20 H0Z" fill="#dbeaf5" />
            <path d="M0 14 Q12 8 24 13 T48 12 T72 15 T96 10 T120 13 T144 11 T168 14 T192 10 T216 13 T240 12 V20 H0Z" fill="#f8fcff" />
          </svg>
        </div>
      </footer>
    </div>
  )
}
