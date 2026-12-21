import { useAuth } from '../../context/AuthProvider'
import { useCurrentClubNames } from '@/components/shared/CurrentClubName'
/**
 * ClubDashboard.tsx
 * Dashboard top-level wrapper that applies MainLayout for all in-game pages.
 *
 * This file also blocks dashboard access for liquidated clubs.
 */

import React from 'react'
import { Outlet, useLocation } from 'react-router'
import { readManualLesson } from '../../lib/manualLessonSession.mjs'
import { useTranslation } from 'react-i18next'
import MainLayout from '../../components/layout/MainLayout'
import TestAccountNotice from '../../components/trial/TestAccountNotice'
import PostConversionProfileReminder from '../../components/trial/PostConversionProfileReminder'
import SeasonRolloverGate from '../../components/season/SeasonRolloverGate'
import RestartTeamModal from '../../components/team/RestartTeamModal'
import LocaleDateFormattingBridge from '../../components/i18n/LocaleDateFormattingBridge'
import { supabase } from '../../lib/supabase'
import { getMyClubContext } from '../../lib/clubContext'

type ClubAccessStatus = {
  ok?: boolean
  code?: string
  club_id?: string
  club_name?: string
  can_play?: boolean
  is_liquidated?: boolean
  insolvency_status?: string
  emergency_rescue_count?: number
  liquidated_at?: string | null
  liquidation_reason?: string | null
  message?: string
}

function clearCachedClubContext(): void {
  try {
    sessionStorage.removeItem('clubId')
    sessionStorage.removeItem('selectedClubId')
    localStorage.removeItem('clubId')
    localStorage.removeItem('selectedClubId')
    localStorage.removeItem('ppm-active-club')
  } catch {
    // Ignore storage cleanup errors
  }
}

function navigateToHashRoute(path: string): void {
  const normalizedPath = path.startsWith('/') ? path : `/${path}`
  const targetUrl = `${window.location.origin}${window.location.pathname}${window.location.search}#${normalizedPath}`

  if (window.location.href === targetUrl) {
    window.location.reload()
    return
  }

  window.location.replace(targetUrl)
}

function RestartWelcomeModal({
  onClose,
}: {
  onClose: () => void
}): JSX.Element {
  const { t } = useTranslation('club')

  return (
    <div
      className="fixed inset-0 z-[100] flex items-center justify-center p-4"
      role="dialog"
      aria-modal="true"
      aria-labelledby="restart-welcome-title"
    >
      <button
        type="button"
        aria-label={t('dashboardAccess.restartWelcomeCloseAria')}
        className="absolute inset-0 bg-black/40 backdrop-blur-[2px]"
        onClick={onClose}
      />

      <div
        className="relative z-[101] w-full max-w-lg overflow-hidden rounded-2xl border border-emerald-200 bg-white shadow-2xl"
        onClick={event => event.stopPropagation()}
      >
        <div className="border-b border-emerald-100 bg-emerald-50 px-6 py-5">
          <h3
            id="restart-welcome-title"
            className="text-lg font-semibold text-emerald-800"
          >
            {t('dashboardAccess.welcomeTitle')}
          </h3>

          <p className="mt-1 text-sm text-emerald-700">
            {t('dashboardAccess.welcomeSubtitle')}
          </p>
        </div>

        <div className="px-6 py-5 text-sm leading-6 text-gray-700">
          <p>{t('dashboardAccess.welcomeBodyOne')}</p>

          <p className="mt-3">{t('dashboardAccess.welcomeBodyTwo')}</p>

          <div className="mt-4 rounded-lg border border-yellow-200 bg-yellow-50 p-4 text-yellow-900">
            {t('dashboardAccess.welcomeGoodLuck')}
          </div>
        </div>

        <div className="flex justify-end border-t border-gray-100 bg-gray-50 px-6 py-4">
          <button
            type="button"
            onClick={onClose}
            className="rounded-md bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700"
          >
            {t('dashboardAccess.continueDashboard')}
          </button>
        </div>
      </div>
    </div>
  )
}

function ClubLiquidatedScreen({
  status,
}: {
  status: ClubAccessStatus
}): JSX.Element {
  const { t } = useTranslation('club')
  const resolveCurrentName = useCurrentClubNames()
  const [isRestartModalOpen, setIsRestartModalOpen] = React.useState(false)

  return (
    <>
      <div className="w-full p-6">
        <div className="mx-auto max-w-3xl rounded-xl border border-red-200 bg-white p-6 shadow-sm">
          <div className="text-sm font-semibold uppercase tracking-wide text-red-600">
            {t('dashboardAccess.liquidatedLabel')}
          </div>

          <h1 className="mt-2 text-2xl font-bold text-gray-900">
            {t('dashboardAccess.liquidatedTitle', {
              club: resolveCurrentName(undefined, status.club_name) ?? t('dashboardAccess.yourClub'),
            })}
          </h1>

          <p className="mt-3 text-sm leading-6 text-gray-600">
            {t('dashboardAccess.liquidatedDescription')}
          </p>

          <div className="mt-4 rounded-lg bg-red-50 p-4 text-sm text-red-800">
            <div>
              <strong>{t('dashboardAccess.rescuesUsed')}</strong>{' '}
              {status.emergency_rescue_count ?? 3} / 3
            </div>

            {status.liquidation_reason && (
              <div className="mt-1">
                <strong>{t('dashboardAccess.reason')}</strong>{' '}
                {status.liquidation_reason}
              </div>
            )}

            {status.liquidated_at && (
              <div className="mt-1">
                <strong>{t('dashboardAccess.closedAt')}</strong>{' '}
                {status.liquidated_at}
              </div>
            )}
          </div>

          <div className="mt-6 rounded-lg border border-yellow-200 bg-yellow-50 p-4 text-sm leading-6 text-yellow-900">
            {t('dashboardAccess.liquidatedAccountNote')}
          </div>

          <div className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm leading-6 text-amber-900">
            <div className="font-semibold">
              {t('dashboardAccess.restartKeepsIdentity')}
            </div>

            <div className="mt-1">
              {t('dashboardAccess.restartKeepsIdentityDescription')}
            </div>
          </div>

          <div className="mt-6 flex flex-wrap gap-3">
            <button
              type="button"
              onClick={() => {
                clearCachedClubContext()
                navigateToHashRoute('/create-club')
              }}
              className="rounded-md bg-yellow-400 px-4 py-2 text-sm font-semibold text-black hover:bg-yellow-300"
            >
              {t('dashboardAccess.createNewClub')}
            </button>

            <button
              type="button"
              onClick={() => setIsRestartModalOpen(true)}
              className="rounded-md border border-red-200 bg-red-50 px-4 py-2 text-sm font-semibold text-red-700 hover:bg-red-100"
            >
              {t('dashboardAccess.restartTeam')}
            </button>
          </div>
        </div>
      </div>

      <RestartTeamModal
        isOpen={isRestartModalOpen}
        onClose={() => setIsRestartModalOpen(false)}
        redirectTo="/dashboard/overview"
      />
    </>
  )
}

function ClubAccessFailedScreen({
  message,
}: {
  message: string
}): JSX.Element {
  const { t } = useTranslation('club')

  return (
    <div className="w-full p-6">
      <div className="mx-auto max-w-3xl rounded-xl border border-red-200 bg-white p-6 shadow-sm">
        <div className="text-sm font-semibold text-red-600">
          {t('dashboardAccess.accessCheckFailed')}
        </div>

        <p className="mt-2 text-sm text-gray-600">{message}</p>
      </div>
    </div>
  )
}

/**
 * ClubDashboard
 * Wraps child dashboard routes inside MainLayout and blocks liquidated clubs.
 */
export default function ClubDashboard(): JSX.Element {
  const { t } = useTranslation('club')
  const location = useLocation()
  // Previous within an isolated lesson remounts just the page to re-read the
  // selected step, not the dashboard shell or the normal onboarding chain.
  const lessonRevision = import.meta.env.DEV && readManualLesson(window.sessionStorage)
    ? new URLSearchParams(location.search).get('manualLessonRevision') ?? '0'
    : '0'
  const [accessStatus, setAccessStatus] =
    React.useState<ClubAccessStatus | null>(null)

  const [loadingAccess, setLoadingAccess] = React.useState(true)
  const [showRestartWelcome, setShowRestartWelcome] = React.useState(false)

  React.useEffect(() => {
    try {
      const raw = window.sessionStorage.getItem('ppm-team-restart-success')
      if (!raw) return

      window.sessionStorage.removeItem('ppm-team-restart-success')
      setShowRestartWelcome(true)
    } catch {
      // Ignore session storage errors
    }
  }, [])

  React.useEffect(() => {
    let alive = true

    async function loadAccessStatus() {
      try {
        setLoadingAccess(true)

        const { mainClub } = await getMyClubContext()
        const clubId = mainClub?.id ?? null

        if (!clubId) {
          if (!alive) return

          setAccessStatus({
            ok: false,
            code: 'NO_CLUB',
            can_play: false,
            message: t('dashboardAccess.noActiveClub'),
          })

          return
        }

        const { data, error } = await supabase.rpc('get_club_access_status', {
          p_club_id: clubId,
        })

        if (error) {
          throw new Error(error.message)
        }

        if (!alive) return

        setAccessStatus(data as ClubAccessStatus)
      } catch (err) {
        if (!alive) return

        setAccessStatus({
          ok: false,
          code: 'ACCESS_CHECK_FAILED',
          can_play: false,
          message:
            err instanceof Error
              ? err.message
              : t('dashboardAccess.accessStatusFailed'),
        })
      } finally {
        if (alive) {
          setLoadingAccess(false)
        }
      }
    }

    void loadAccessStatus()

    return () => {
      alive = false
    }
  }, [t])

  let content: React.ReactNode

  if (loadingAccess) {
    content = (
      <div className="w-full p-6">
        <div className="rounded-lg border border-gray-100 bg-white p-6 text-sm text-gray-500 shadow-sm">
          {t('dashboardAccess.checkingStatus')}
        </div>
      </div>
    )
  } else if (
    accessStatus?.is_liquidated ||
    accessStatus?.insolvency_status === 'liquidated'
  ) {
    content = <ClubLiquidatedScreen status={accessStatus} />
  } else if (accessStatus?.can_play === false) {
    content = (
      <ClubAccessFailedScreen
        message={accessStatus.message ?? t('dashboardAccess.cannotPlay')}
      />
    )
  } else {
    content = <Outlet key={lessonRevision} />
  }

  return (
    <SeasonRolloverGate>
      <LocaleDateFormattingBridge />
      <MainLayout>
        <TestAccountNotice />
        <PostConversionProfileReminder />
        {content}
        <WinterCampaign />

        {showRestartWelcome && (
          <RestartWelcomeModal onClose={() => setShowRestartWelcome(false)} />
        )}
      </MainLayout>
    </SeasonRolloverGate>
  )
}


const winterImage = 'https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/Others/ProPeloton%20Manager%20main%20promotion.png'
const winterClaims = new Map<string, Promise<any>>()
function WinterCampaign() {
  const { user } = useAuth()
  const preview = import.meta.env.DEV && ['localhost','127.0.0.1'].includes(window.location.hostname) && (new URLSearchParams(window.location.search).get('winterPreview') === '1' || new URLSearchParams(window.location.hash.split('?')[1] || '').get('winterPreview') === '1')
  const [active, setActive] = React.useState(false)
  const [popup, setPopup] = React.useState(false)
  const userId = user?.id
  React.useEffect(() => {
    if (!userId) return
    let alive = true
    let busy = false
    const key = 'ppm-winter-preview-2026:' + userId
    async function refresh() {
      if (busy) return
      busy = true
      try {
        if (preview) {
          if (!alive) return
          setActive(true)
          if (!sessionStorage.getItem(key)) { sessionStorage.setItem(key,'1'); setPopup(true) }
          return
        }
        const { data, error } = await supabase.rpc('get_winter_promotion_v1', { p_claim_popup: false })
        if (!alive) return
        const enabled = !error && data?.active === true
        setActive(enabled)
        if (!enabled) { setPopup(false); return }
        let claim = winterClaims.get(userId!)
        if (!claim) {
          claim = Promise.resolve(supabase.rpc('get_winter_promotion_v1', { p_claim_popup: true }))
          winterClaims.set(userId!, claim)
        }
        const result = await claim
        if (result.error) { winterClaims.delete(userId!); return }
        if (alive && result.data?.show_popup === true && winterClaims.get(userId!) === claim) {
          winterClaims.set(userId!, Promise.resolve({data:{show_popup:false}}))
          setPopup(true)
        }
      } catch { winterClaims.delete(userId!) } finally { busy = false }
    }
    void refresh()
    const timer = window.setInterval(refresh, 60000)
    return () => { alive = false; window.clearInterval(timer) }
  }, [userId, preview])
  if (!active || !userId) return null
  const href = '#/dashboard/pro-packages' + (preview ? '?winterPreview=1' : '')
  return <>
    <style>{`
      @keyframes tlWinterNudge { 0%, 94%, 100% { transform: translateY(0) scale(1); } 96% { transform: translateY(-4px) scale(1.05); } 98% { transform: translateY(0) scale(1.02); } }
      .tl-winter-dialog-grid { display:grid; grid-template-columns:minmax(0, 1.15fr) minmax(0, 1fr); gap:16px 24px; align-items:start; }
      @media (max-width: 760px) { .tl-winter-dialog-grid { grid-template-columns:1fr; gap:16px; } }
      .tl-winter-shortcut { animation: tlWinterNudge 30s ease-in-out infinite; }
      @media (prefers-reduced-motion: reduce) { .tl-winter-shortcut { animation: none; } }
    `}</style>
    <a className="tl-winter-shortcut" href={href} aria-label="Christmas and New Year offers" title="Christmas and New Year offers" style={{position:'fixed',right:12,top:96,zIndex:100,width:'clamp(56px, 5vw, 88px)',display:'block',textDecoration:'none'}}>
      <img src="https://okuravitxocyevkexfgi.supabase.co/storage/v1/object/public/Admin%20Staff/Others/ProPeloton%20Manager%20dashboard%20icon.png" alt="Christmas offers" style={{width:'100%',height:'auto',display:'block'}} />
    </a>
    {popup && <div role="dialog" aria-modal="true" aria-label="Christmas and New Year offers" style={{position:'fixed',inset:0,zIndex:10000,background:'#0009',display:'flex',alignItems:'center',justifyContent:'center',padding:16}} onKeyDown={e=>{if(e.key==='Escape')setPopup(false)}}>
      <div style={{background:'white',borderRadius:14,width:'min(1080px, 96vw)',maxHeight:'90vh',display:'flex',flexDirection:'column',overflow:'hidden',fontFamily:'inherit',fontSize:14,color:'#123',boxShadow:'0 12px 48px #0005'}}>
        <header style={{display:'flex',alignItems:'center',justifyContent:'space-between',padding:'12px 24px',borderBottom:'1px solid #dce5eb',gap:12}}>
          <strong style={{fontSize:17}}>Christmas &amp; New Year Special</strong>
          <button autoFocus onClick={()=>setPopup(false)} aria-label="Close promotion" style={{width:36,height:36,border:'1px solid #dce5eb',borderRadius:8,background:'#f3f6f8',color:'#123',fontSize:24,cursor:'pointer'}}>×</button>
        </header>
        <div className="tl-winter-dialog-grid" style={{overflowY:'auto',minHeight:0,padding:'18px 24px',lineHeight:1.55}}>
          <img src={winterImage} alt="Christmas and New Year offers" style={{width:'100%',height:'auto',display:'block',borderRadius:8}} />
          <div>
          <h2 style={{fontSize:18,margin:'0 0 8px'}}>Celebrate the holidays with ProPeloton Manager!</h2>
          <p>From December 24, 2026 through January 2, 2027, enjoy ten days of special offers for your cycling team.</p>
          <h3 style={{fontSize:15,marginTop:18}}>Premium membership — save up to 30%</h3>
          <ul style={{paddingLeft:22}}>
            <li><strong>3 months:</strong> <del style={{color:'#64748b'}}>€9.49</del> <strong style={{color:'#167044'}}>€7.59</strong> <strong style={{color:'#b42318'}}>−20%</strong> · 90 coins included.</li>
            <li><strong>6 months:</strong> <del style={{color:'#64748b'}}>€18.49</del> <strong style={{color:'#167044'}}>€13.87</strong> <strong style={{color:'#b42318'}}>−25%</strong> · 180 coins included.</li>
            <li><strong>12 months:</strong> <del style={{color:'#64748b'}}>€33.49</del> <strong style={{color:'#167044'}}>€23.44</strong> <strong style={{color:'#b42318'}}>−30%</strong> · 360 coins included.</li>
          </ul>
          <p>Discounts apply to the first billing period only. Regular renewal prices apply afterwards. The monthly Premium plan is not discounted.</p>
          </div>
          <div style={{gridColumn:'1 / -1',borderTop:'1px solid #dce5eb',paddingTop:12}}>
          <h3 style={{fontSize:15,marginTop:0,color:'#167044'}}>20% off all coin packages</h3>
          <p>Every coin package is discounted by 20% during the campaign. Purchased coins remain in your wallet until spent.</p>
          <h3 style={{fontSize:15,marginTop:18,color:'#167044'}}>Free national association activation</h3>
          <p>Eligible permanent-account players can activate a national association without the usual 30-coin fee during the campaign. Only one eligible founder is required. After the campaign the regular fee returns, but the one-founder rule remains.</p>
          <p>Guest accounts must register a permanent account before purchasing or founding an association.</p>
          <p>This announcement is shown only once per account during the campaign. You can return to the offers anytime using the Christmas shortcut.</p>
          </div>
        </div>
        <footer style={{padding:'12px 24px',borderTop:'1px solid #dce5eb',textAlign:'center',flexShrink:0}}>
          {preview && <p style={{margin:'0 0 8px'}}>LOCAL PREVIEW — payments disabled</p>}
          <a href={href} style={{display:'inline-block',background:'#12558a',color:'white',padding:'12px 32px',borderRadius:8,textDecoration:'none',fontFamily:'inherit',fontSize:14,fontWeight:600}}>View offers</a>
        </footer>
      </div>
    </div>}
  </>
}
