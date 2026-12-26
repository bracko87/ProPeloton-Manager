import React from 'react'
import { Link, Navigate, useLocation, useNavigate } from 'react-router'
import { CalendarClock, Clock3, LockKeyhole, ShieldCheck } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../lib/supabase'
import { CyclingAdminInspection, type CyclingMigrationInspectionReport } from './CyclingAdminInspection'

type Phase = 'off' | 'migration' | 'delayed' | 'preparation' | 'reset_maintenance'
export type CyclingSeasonWindow = {
  phase: Phase
  locked: boolean
  restart_locked: boolean
  delayed: boolean
  preparation_active: boolean
  game_clock_paused: boolean
  source_season: number | null
  target_season: number | null
  migration_started_at: string | null
  migration_reopen_at: string | null
  preparation_started_at: string | null
  resume_at: string | null
  checked_at: string
}

const WindowContext = React.createContext<CyclingSeasonWindow | null>(null)
export function useCyclingSeasonWindow() { return React.useContext(WindowContext) }

const copy = {
  en: {
    restartTag: 'SEASON 1 RESTART',
    restartTitle: 'A fresh Season 1 is being prepared',
    restartBody: 'ProPeloton Manager is temporarily closed while we restart the game from Season 1, Day 1. Existing accounts and purchased entitlements are preserved. Race results, rankings and other season progress will start fresh. No gameplay is available during the reset.',
    restartReopen: 'The game will reopen only after the new Season 1 passes verification. An opening date has not yet been confirmed.',
    migrationTag: 'SEASON MIGRATION',
    migrationTitle: 'Season {season} migration in progress',
    migrationBody: 'ProPeloton Manager is temporarily offline while we move to the new season, protect race results and verify your team, riders, rankings and finances. Sign-in and gameplay are unavailable during this window.',
    migrationReopen: 'Expected game reopening',
    delayedTitle: 'Migration is taking longer than planned',
    delayedBody: 'The game stays locked until the season change and its checks are completed. A new reopening time will be published when confirmed.',
    preparingTag: '24-HOUR SEASON PREPARATION',
    preparingTitle: 'Welcome to Season {season}!',
    preparingBody: 'The migration is complete. Game time is frozen at January 1, 00:00 for a full 24 real-world hours. You can sign in, register for January races and prepare your team.',
    resumes: 'Game time resumes automatically at 2×',
    timeZone: 'Time shown in your local time zone',
    calendar: 'View January race calendar',
    continue: 'Continue to game',
    paused: 'Season {season} preparations · game time paused until',
    checking: 'Checking game availability…',
    unknown: 'Game availability cannot be verified. Retrying automatically.',
    preserved: 'Your career and existing progress will remain protected during the transition.',
  },
  de: {
    restartTag: 'NEUSTART SAISON 1',
    restartTitle: 'Eine neue Saison 1 wird vorbereitet',
    restartBody: 'ProPeloton Manager ist vorübergehend geschlossen, während das Spiel auf Saison 1, Tag 1 zurückgesetzt wird. Bestehende Konten und gekaufte Leistungen bleiben erhalten. Rennergebnisse, Ranglisten und der Saisonfortschritt beginnen von vorn. Während des Neustarts kann nicht gespielt werden.',
    restartReopen: 'Das Spiel wird erst nach erfolgreicher Prüfung der neuen Saison 1 wieder geöffnet. Ein Öffnungstermin steht noch nicht fest.',
    migrationTag: 'SAISONWECHSEL',
    migrationTitle: 'Migration zu Saison {season}',
    migrationBody: 'ProPeloton Manager ist während des Saisonwechsels vorübergehend offline. Rennergebnisse, Teams, Fahrer, Ranglisten und Finanzen werden überprüft. Die Anmeldung und das Spiel sind währenddessen gesperrt.',
    migrationReopen: 'Voraussichtliche Wiedereröffnung',
    delayedTitle: 'Der Saisonwechsel dauert länger als geplant',
    delayedBody: 'Das Spiel bleibt gesperrt, bis der Saisonwechsel und die Kontrollen abgeschlossen sind. Eine neue Uhrzeit wird veröffentlicht, sobald sie bestätigt ist.',
    preparingTag: '24 STUNDEN SAISONVORBEREITUNG',
    preparingTitle: 'Willkommen in Saison {season}!',
    preparingBody: 'Die Migration ist abgeschlossen. Die Spielzeit ist am 1. Januar um 00:00 Uhr für 24 echte Stunden angehalten. Du kannst dich anmelden, für Januar-Rennen registrieren und dein Team vorbereiten.',
    resumes: 'Die Spielzeit läuft automatisch mit 2× weiter am',
    timeZone: 'Uhrzeit in deiner lokalen Zeitzone',
    calendar: 'Rennkalender für Januar ansehen',
    continue: 'Zum Spiel',
    paused: 'Saison {season}: Vorbereitung · Spielzeit pausiert bis',
    checking: 'Verfügbarkeit wird geprüft…',
    unknown: 'Die Verfügbarkeit kann nicht geprüft werden. Erneuter Versuch läuft.',
    preserved: 'Deine Karriere und dein Spielfortschritt bleiben beim Saisonwechsel erhalten.',
  },
}

function formatForViewer(iso: string | null) {
  if (!iso) return null
  const date = new Date(iso)
  if (!Number.isFinite(date.getTime())) return null
  const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC'
  const str = new Intl.DateTimeFormat(undefined, {
    weekday: 'long', day: 'numeric', month: 'long', year: 'numeric',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    timeZone: tz, timeZoneName: 'short',
  }).format(date)
  return str + ' (' + tz + ')'
}

export function CyclingSeasonWindowBoundary({ children }: { children: React.ReactNode }): JSX.Element {
  const { i18n } = useTranslation()
  const navigate = useNavigate()
  const location = useLocation()
  const t = (i18n.resolvedLanguage ?? i18n.language).toLowerCase().startsWith('de') ? copy.de : copy.en
  const [windowStatus, setWindowStatus] = React.useState<CyclingSeasonWindow | null>(null)
  const [fetchFailed, setFetchFailed] = React.useState(false)
  const [dismissed, setDismissed] = React.useState<string | null>(null)
  const [inspectorReport, setInspectorReport] = React.useState<CyclingMigrationInspectionReport | null>(null)
  const [inspectorLoginOpen, setInspectorLoginOpen] = React.useState(false)
  const [inspectorDetailsOpen, setInspectorDetailsOpen] = React.useState(false)
  const [inspectorEmail, setInspectorEmail] = React.useState('')
  const [inspectorPassword, setInspectorPassword] = React.useState('')
  const [inspectorError, setInspectorError] = React.useState<string | null>(null)
  const [inspectorBusy, setInspectorBusy] = React.useState(false)
  const gameContentRef = React.useRef<HTMLDivElement>(null)
  const recoveryOverlayRef = React.useRef<HTMLDialogElement>(null)
  // Keep the mounted race/replay intact, but never permit interaction while
  // availability is unknown. A real lock still renders the existing lock screen.
  const canRetainView = !!windowStatus && !windowStatus.locked && !windowStatus.restart_locked
  React.useLayoutEffect(() => {
    const node = gameContentRef.current
    if (!node) return
    const overlay = recoveryOverlayRef.current
    node.inert = fetchFailed
    // A native modal also blocks any previously opened top-layer dialog.
    if (fetchFailed && overlay && !overlay.open) overlay.showModal()
    return () => {
      if (overlay?.open) overlay.close()
      node.inert = false
    }
  }, [fetchFailed, canRetainView])

  React.useEffect(() => {
    let live = true
    let inFlight = false
    let timer: number | null = null
    let failures = 0
    let activeRequest: AbortController | null = null
    function schedule(delay: number) {
      if (!live) return
      if (timer !== null) window.clearTimeout(timer)
      timer = window.setTimeout(() => { timer = null; void refresh() }, delay)
    }
    async function refresh() {
      if (!live || inFlight) return
      if (timer !== null) window.clearTimeout(timer)
      timer = null
      inFlight = true
      const controller = new AbortController()
      activeRequest = controller
      let deadline: number | undefined
      try {
        const request = supabase.rpc('get_cycling_public_season_window_v1').abortSignal(controller.signal)
        const timeout = new Promise<never>((_, reject) => {
          deadline = window.setTimeout(() => {
            reject(new Error('Availability request timed out'))
            controller.abort()
          }, 8000)
        })
        const { data, error } = await Promise.race([request, timeout])
        if (!live) return
        if (error || !data || typeof data.locked !== 'boolean' || typeof data.restart_locked !== 'boolean') {
          throw new Error('Availability not verified')
        }
        failures = 0
        setWindowStatus(data as CyclingSeasonWindow)
        setFetchFailed(false)
      } catch {
        if (!live) return
        failures += 1
        setFetchFailed(true)
      } finally {
        if (deadline !== undefined) window.clearTimeout(deadline)
        if (activeRequest === controller) activeRequest = null
        inFlight = false
        if (live) schedule(failures ? Math.min(30000, 2000 * 2 ** Math.min(failures - 1, 4)) : 15000)
      }
    }
    void refresh()
    const focus = () => { if (!inFlight) void refresh() }
    window.addEventListener('focus', focus)
    window.addEventListener('online', focus)
    return () => {
      live = false
      activeRequest?.abort()
      if (timer !== null) window.clearTimeout(timer)
      window.removeEventListener('focus', focus)
      window.removeEventListener('online', focus)
    }
  }, [])

  React.useEffect(() => {
    // Existing player sessions must never bypass the migration lock.
    // Only an authenticated account approved by the server may see the
    // approved game dashboard while the public migration lock remains active.
    if (!windowStatus?.locked) {
      setInspectorReport(null)
      return
    }
    let active = true
    async function checkExistingSession() {
      const { data: { user } } = await supabase.auth.getUser()
      if (!active || !user) return
      const { data, error } = await supabase.rpc('get_cycling_admin_migration_inspection_v1')
      if (!active) return
      if (error || !data || data.authorized !== true) {
        setInspectorReport(null)
        await supabase.auth.signOut({ scope: 'local' })
      } else {
        setInspectorReport(data as CyclingMigrationInspectionReport)
      }
    }
    void checkExistingSession()
    return () => { active = false }
  }, [windowStatus?.locked])

  async function signInForInspection(event: React.FormEvent<HTMLFormElement>): Promise<void> {
    event.preventDefault()
    if (!inspectorEmail.trim() || !inspectorPassword) {
      setInspectorError('Enter the email and password of your authorized inspection account.')
      return
    }
    setInspectorBusy(true)
    setInspectorError(null)
    try {
      const { data, error } = await supabase.auth.signInWithPassword({
        email: inspectorEmail.trim(), password: inspectorPassword,
      })
      setInspectorPassword('')
      if (error || !data?.session) {
        setInspectorError(error?.message || 'This account cannot sign in during the migration.')
        return
      }
      const inspection = await supabase.rpc('get_cycling_admin_migration_inspection_v1')
      if (inspection.error || !inspection.data || inspection.data.authorized !== true) {
        await supabase.auth.signOut({ scope: 'local' })
        setInspectorError('This account has no migration inspection permission.')
        return
      }
      setInspectorReport(inspection.data as CyclingMigrationInspectionReport)
      setInspectorDetailsOpen(false)
      setInspectorEmail('')
      navigate('/dashboard/overview', { replace: true })
    } catch {
      setInspectorError('Unable to verify inspection access. Please try again.')
    } finally {
      setInspectorBusy(false)
    }
  }

  async function refreshInspection(): Promise<void> {
    setInspectorBusy(true)
    setInspectorError(null)
    const { data, error } = await supabase.rpc('get_cycling_admin_migration_inspection_v1')
    if (error || !data || data.authorized !== true) {
      setInspectorReport(null)
      setInspectorError('Inspection access could not be verified. Please sign in again.')
      await supabase.auth.signOut({ scope: 'local' })
    } else {
      setInspectorReport(data as CyclingMigrationInspectionReport)
    }
    setInspectorBusy(false)
  }

  async function signOutInspection(): Promise<void> {
    setInspectorBusy(true)
    await supabase.auth.signOut({ scope: 'local' })
    setInspectorReport(null)
    setInspectorBusy(false)
    setInspectorLoginOpen(false)
    setInspectorDetailsOpen(false)
    setInspectorError(null)
    navigate('/', { replace: true })
  }

  if (!windowStatus || (fetchFailed && (!canRetainView || typeof HTMLElement === 'undefined' || !('inert' in HTMLElement.prototype) || typeof HTMLDialogElement === 'undefined' || typeof HTMLDialogElement.prototype.showModal !== 'function'))) {
    return (
      <main role="status" className="min-h-screen bg-[#081224] grid place-items-center px-5 text-white">
        <p className="text-center text-sm text-slate-200">{fetchFailed ? t.unknown : t.checking}</p>
      </main>
    )
  }

  if (windowStatus.restart_locked) {
    // A full world restart is NOT an ordinary season migration.
    // Never display game routes or the inspector dashboard during destructive maintenance.
    return (
      <main role="status" className="min-h-screen bg-[#081224] px-5 py-12 text-white grid place-items-center">
        <section className="w-full max-w-2xl rounded-2xl border border-white/10 bg-slate-900 p-7 shadow-2xl md:p-10">
          <div className="mb-5 inline-flex rounded-lg bg-yellow-400/10 p-3 text-yellow-300">
            <LockKeyhole size={25} aria-hidden="true" />
          </div>
          <div className="text-xs font-bold tracking-widest text-yellow-300">{t.restartTag}</div>
          <h1 className="mt-3 text-3xl font-bold">{t.restartTitle}</h1>
          <p className="mt-5 text-sm leading-7 text-slate-200">{t.restartBody}</p>
          <div className="mt-6 flex gap-3 rounded-xl border border-white/10 bg-slate-950/40 p-4">
            <ShieldCheck size={20} className="mt-1 shrink-0 text-yellow-300" aria-hidden="true" />
            <p className="text-sm leading-6 text-slate-200">{t.restartReopen}</p>
          </div>
        </section>
      </main>
    )
  }

  if (windowStatus.locked) {
    if (inspectorReport?.authorized && inspectorReport.read_only) {
      // This account has passed the server-side allowlist. It can now inspect
      // the REAL protected game dashboard instead of a standalone report.
      // Do not lift the global migration lock or start the game clock.
      return (
        <WindowContext.Provider value={windowStatus}>
          <div role="status" className="sticky top-0 z-[2100] flex flex-wrap items-center justify-between gap-3 border-b border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-950">
            <span className="flex items-center gap-2 font-semibold">
              <ShieldCheck size={18} aria-hidden="true" />
              Authorized migration inspection — game remains paused and closed to players.
              Review game data without making changes.
            </span>
            <span className="flex flex-wrap items-center gap-2">
              <button type="button" onClick={() => setInspectorDetailsOpen(value => !value)}
                className="rounded-lg border border-amber-700/40 bg-white px-3 py-1.5 text-xs font-semibold">
                {inspectorDetailsOpen ? 'Back to game dashboard' : 'Migration verification'}
              </button>
              <button type="button" onClick={() => void signOutInspection()} disabled={inspectorBusy}
                className="rounded-lg bg-slate-900 px-3 py-1.5 text-xs font-semibold text-white disabled:opacity-50">
                Sign out
              </button>
            </span>
          </div>
          {inspectorDetailsOpen ? (
            <CyclingAdminInspection
              report={inspectorReport}
              onRefresh={() => void refreshInspection()}
              onSignOut={() => void signOutInspection()}
              busy={inspectorBusy}
              error={inspectorError}
            />
          ) : location.pathname === '/dashboard' || location.pathname.startsWith('/dashboard/') ? (
            children
          ) : (
            <Navigate to="/dashboard/overview" replace />
          )}
        </WindowContext.Provider>
      )
    }
    const delayed = windowStatus.delayed ||
      (windowStatus.migration_reopen_at !== null &&
       Date.now() > Date.parse(windowStatus.migration_reopen_at))
    return (
      <div className="min-h-screen bg-[#081224] px-5 py-12 text-white grid place-items-center">
        <main className="w-full max-w-2xl rounded-2xl border border-white/10 bg-slate-900 p-7 shadow-2xl md:p-10">
          <div className="mb-5 inline-flex rounded-lg bg-yellow-400/10 p-3 text-yellow-300">
            <LockKeyhole size={25} aria-hidden="true" />
          </div>
          <div className="text-xs font-bold tracking-widest text-yellow-300">{t.migrationTag}</div>
          <h1 className="mt-3 text-3xl font-bold">
            {t.migrationTitle.replace('{season}', String(windowStatus.target_season ?? 2))}
          </h1>
          <p className="mt-5 text-sm leading-7 text-slate-200">{t.migrationBody}</p>
          <div className="mt-6 flex gap-3 rounded-xl border border-white/10 bg-slate-950/40 p-4">
            <Clock3 size={20} className="mt-1 shrink-0 text-yellow-300" aria-hidden="true" />
            <div className="min-w-0">
              <div className="text-sm text-slate-300">{delayed ? t.delayedTitle : t.migrationReopen}</div>
              {delayed
                ? <p className="mt-2 text-sm text-yellow-200">{t.delayedBody}</p>
                : <strong className="mt-2 block text-base">{formatForViewer(windowStatus.migration_reopen_at)}</strong>}
              {!delayed && <small className="mt-1 block text-xs text-slate-400">{t.timeZone}</small>}
            </div>
          </div>
          <p className="mt-6 flex gap-2 text-xs leading-6 text-slate-300">
            <ShieldCheck size={17} className="shrink-0 text-yellow-300" aria-hidden="true" />
            {t.preserved}
          </p>
          <div className="mt-6 border-t border-white/10 pt-5">
            <button type="button" onClick={() => { setInspectorLoginOpen(v => !v); setInspectorError(null) }}
              className="text-sm font-semibold text-slate-200 underline underline-offset-4 hover:text-white">
              Administrator inspection sign-in
            </button>
            {inspectorLoginOpen && (
              <form onSubmit={e => void signInForInspection(e)} className="mt-4 grid gap-3" aria-label="Authorized migration inspection sign-in">
                <p className="text-xs leading-5 text-slate-300">
                  Only existing accounts specifically authorized for inspection can sign in.
                  The game stays closed to other players. You can inspect your normal
                  game dashboard while the clock remains paused; do not save changes.
                </p>
                <label htmlFor="cycling-inspector-email" className="text-xs font-semibold text-slate-200">Account email</label>
                <input id="cycling-inspector-email" type="email" autoComplete="username" required
                  value={inspectorEmail} onChange={e => setInspectorEmail(e.target.value)}
                  disabled={inspectorBusy} className="rounded-lg bg-white px-3 py-2 text-sm text-slate-900" />
                <label htmlFor="cycling-inspector-password" className="text-xs font-semibold text-slate-200">Password</label>
                <input id="cycling-inspector-password" type="password" autoComplete="current-password" required
                  value={inspectorPassword} onChange={e => setInspectorPassword(e.target.value)}
                  disabled={inspectorBusy} className="rounded-lg bg-white px-3 py-2 text-sm text-slate-900" />
                {inspectorError && <p role="alert" className="text-sm text-amber-200">{inspectorError}</p>}
                <button type="submit" disabled={inspectorBusy}
                  className="rounded-lg bg-yellow-400 px-4 py-2 text-sm font-bold text-slate-950 disabled:opacity-50">
                  {inspectorBusy ? 'Verifying access…' : 'Open game dashboard'}
                </button>
              </form>
            )}
          </div>
        </main>
      </div>
    )
  }

  const modalKey = windowStatus.phase === 'preparation'
    ? [windowStatus.target_season,windowStatus.resume_at].join(':') : null
  const showPreparation = Boolean(modalKey && dismissed !== modalKey)
  const resumeFormatted = formatForViewer(windowStatus.resume_at)

  return (
    <WindowContext.Provider value={windowStatus}>
      <div ref={gameContentRef} className={fetchFailed ? 'contents pointer-events-none' : 'contents'} aria-hidden={fetchFailed || undefined}>
      {windowStatus.preparation_active && (
        <div role="status" className="flex flex-wrap items-center justify-center gap-2 border-b border-amber-300 bg-amber-50 px-4 py-2 text-center text-xs font-semibold text-amber-950">
          <CalendarClock size={16} aria-hidden="true" />
          {t.paused.replace('{season}', String(windowStatus.target_season ?? 2))}
          <span>{resumeFormatted}</span>
        </div>
      )}
      {children}
      {showPreparation && (
        <div className="fixed inset-0 z-[2000] grid place-items-center overflow-y-auto bg-slate-950/75 p-4">
          <section role="dialog" aria-modal="true" aria-labelledby="cycling-preseason-title"
            className="w-full max-w-xl rounded-2xl border border-slate-200 bg-white p-6 text-slate-900 shadow-2xl md:p-9">
            <CalendarClock size={30} className="text-blue-700" aria-hidden="true" />
            <p className="mt-4 text-xs font-bold tracking-widest text-blue-700">{t.preparingTag}</p>
            <h2 id="cycling-preseason-title" className="mt-2 text-2xl font-bold">
              {t.preparingTitle.replace('{season}',String(windowStatus.target_season ?? 2))}
            </h2>
            <p className="mt-4 text-sm leading-7 text-slate-700">{t.preparingBody}</p>
            <div className="mt-5 flex gap-3 border-l-4 border-blue-600 bg-slate-50 p-4">
              <Clock3 size={20} className="shrink-0 text-blue-700" aria-hidden="true" />
              <div>
                <p className="text-sm font-semibold">{t.resumes}</p>
                <p className="mt-1 text-sm">{resumeFormatted}</p>
                <small className="text-xs text-slate-500">{t.timeZone}</small>
              </div>
            </div>
            <div className="mt-7 flex flex-col gap-3 sm:flex-row">
              <Link to="/dashboard/calendar" onClick={() => setDismissed(modalKey)}
                className="rounded-lg bg-blue-700 px-4 py-3 text-center text-sm font-bold text-white hover:bg-blue-800">
                {t.calendar}
              </Link>
              <button type="button" onClick={() => setDismissed(modalKey)}
                className="rounded-lg border border-slate-300 px-4 py-3 text-sm font-bold text-slate-800 hover:bg-slate-100">
                {t.continue}
              </button>
            </div>
          </section>
        </div>
      )}
      </div>
      {fetchFailed && (
        <dialog ref={recoveryOverlayRef} onCancel={event => event.preventDefault()} aria-label={t.unknown} className="fixed inset-0 m-0 h-dvh max-h-none w-screen max-w-none border-0 bg-transparent p-4 outline-none backdrop:bg-slate-950/25">
          <div role="status" aria-live="polite" className="mx-auto mt-4 flex max-w-lg items-center gap-3 rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm font-medium text-amber-950 shadow-lg">
            <span className="h-4 w-4 shrink-0 animate-spin rounded-full border-2 border-amber-700/30 border-t-amber-700" aria-hidden="true" />
            {t.unknown}
          </div>
        </dialog>
      )}
    </WindowContext.Provider>
  )
}
