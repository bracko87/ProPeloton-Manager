import FacebookLink from './FacebookLink'
/**
 * Footer.tsx
 * Global footer showing authoritative live game time and important public links.
 */

import React, { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../lib/supabase'

const TENNIS_LEGACY_URL = 'https://tennislegacygame.com/?source=propeloton_manager'
interface GameTimeRow {
  season_number: number
  month_number: number
  month_name: string
  day_number: number
  hour_24: number
  minute_2: number
  display_text: string
}

interface GameTimeProps {
  refreshIntervalMs?: number
  persistent?: boolean
}

const MONTH_INDEX_BY_NAME: Record<string, number> = {
  January: 0,
  February: 1,
  March: 2,
  April: 3,
  May: 4,
  June: 5,
  July: 6,
  August: 7,
  September: 8,
  October: 9,
  November: 10,
  December: 11,
}

const WEEKDAY_NAMES = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
]

function getWeekdayName(
  seasonNumber: number,
  monthName: string,
  dayNumber: number,
): string | null {
  const monthIndex = MONTH_INDEX_BY_NAME[monthName]

  if (monthIndex === undefined || !Number.isInteger(dayNumber)) {
    return null
  }

  const year = 1999 + seasonNumber
  const date = new Date(Date.UTC(year, monthIndex, dayNumber))

  if (Number.isNaN(date.getTime())) {
    return null
  }

  return WEEKDAY_NAMES[date.getUTCDay()] ?? null
}

function formatTime(hour24: number, minute2: number): string {
  const hour = String(hour24).padStart(2, '0')
  const minute = String(minute2).padStart(2, '0')
  return `${hour}:${minute}`
}

export default function Footer({
  refreshIntervalMs = 30000,
  persistent = false,
}: GameTimeProps): JSX.Element {
  const { t, i18n } = useTranslation(['navigation', 'calendar'])
  const [gameTime, setGameTime] = useState<GameTimeRow | null>(null)
  const [gameTimeUnavailable, setGameTimeUnavailable] = useState(false)
  const [menuOpen, setMenuOpen] = useState(false)
  const navigationId = React.useId()

  function recordCrossGameClick(): void {
    void supabase.rpc('record_cross_game_referral_event_v1', {
      p_event_type: 'outgoing_click',
      p_source_game: 'propeloton_manager',
      p_destination_game: 'tennis_legacy',
      p_surface: 'game_footer',
    })
  }

  useEffect(() => {
    let cancelled = false

    async function loadGameTime(): Promise<void> {
      const { data, error } = await supabase.rpc('get_authoritative_game_time')

      if (cancelled) return

      if (error) {
        setGameTimeUnavailable(true)
        return
      }

      const rows = data as GameTimeRow[] | null
      const nextRow = rows?.[0] ?? null

      if (nextRow) {
        setGameTime(nextRow)
        setGameTimeUnavailable(false)
      } else {
        setGameTimeUnavailable(true)
      }
    }

    void loadGameTime()

    const interval = window.setInterval(() => {
      void loadGameTime()
    }, refreshIntervalMs)

    return () => {
      cancelled = true
      window.clearInterval(interval)
    }
  }, [refreshIntervalMs])

  const gameTimeText = useMemo(() => {
    if (!gameTime) {
      return gameTimeUnavailable
        ? t('navigation:footer.gameTimeUnavailable')
        : t('navigation:footer.loadingGameTime')
    }

    const weekdayName = getWeekdayName(
      gameTime.season_number,
      gameTime.month_name,
      gameTime.day_number,
    )

    const localizedMonthRaw = t(
      `calendar:months.${gameTime.month_name}`,
      { defaultValue: gameTime.month_name },
    )
    const localizedMonth = localizedMonthRaw
      ? `${localizedMonthRaw.charAt(0).toLocaleUpperCase()}${localizedMonthRaw.slice(1)}`
      : localizedMonthRaw

    const localizedDate = t('calendar:date', {
      month: localizedMonth,
      day: gameTime.day_number,
    })

    const time = formatTime(gameTime.hour_24, gameTime.minute_2)
    const season = t('navigation:footer.season')

    if (weekdayName) {
      const localizedWeekday = t(
        `calendar:weekdays.${weekdayName}`,
        { defaultValue: weekdayName },
      )

      return t('calendar:gameTimeWithWeekday', {
        season,
        seasonNumber: gameTime.season_number,
        weekday: localizedWeekday,
        date: localizedDate,
        time,
      })
    }

    return t('calendar:gameTimeWithoutWeekday', {
      season,
      seasonNumber: gameTime.season_number,
      date: localizedDate,
      time,
    })
  }, [gameTime, gameTimeUnavailable, t])

  const footerInfo = (
    <div>
      <div className="mt-1 text-xs text-black/70">
        {t('navigation:footer.description')}
      </div>

      <div className="mt-2 text-xs text-black/70">
        Also from our studio:{' '}
        <a
          href={TENNIS_LEGACY_URL}
          target="_blank"
          rel="noreferrer"
          onClick={recordCrossGameClick}
          className="font-bold text-black underline decoration-black/30 underline-offset-2 hover:opacity-70"
        >
          Tennis Legacy: Rise to Glory ↗
        </a>
      </div>
    </div>
  )

  const navigation = (
    <nav
      aria-label={t('navigation:footer.navigation')}
      id={navigationId}
      onClick={event => {
        if ((event.target as Element).closest('a')) setMenuOpen(false)
      }}
      className={persistent
        ? `${menuOpen ? 'flex' : 'hidden'} absolute inset-x-0 bottom-full max-h-[50dvh] flex-wrap items-center gap-x-4 gap-y-3 overflow-y-auto border-t border-yellow-500 bg-yellow-400 p-4 shadow-lg xl:static xl:flex xl:max-h-none xl:justify-end xl:gap-y-1 xl:overflow-visible xl:border-0 xl:p-0 xl:shadow-none`
        : 'flex flex-wrap items-center gap-x-4 gap-y-2'}
    >
      <FacebookLink compact className="text-sm font-semibold text-black hover:opacity-80" />
      <Link to="/about" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.about')}
      </Link>
      <Link to="/how-to-play" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.howToPlay')}
      </Link>
      <Link to="/privacy-policy" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.privacyPolicy')}
      </Link>
      <Link to="/terms" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.terms')}
      </Link>
      <Link to="/refund-policy" className="text-sm font-semibold text-black hover:opacity-80">
        {(i18n.resolvedLanguage ?? i18n.language).toLowerCase().startsWith('de') ? 'Erstattungen' : 'Refund policy'}
      </Link>
      <Link to="/support" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.support')}
      </Link>
      <Link to="/contact" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.contact')}
      </Link>
      <Link to="/dashboard/overview" className="text-sm font-semibold text-black hover:opacity-80">
        {t('navigation:footer.dashboard')}
      </Link>
    </nav>
  )

  if (persistent) {
    // The clock/navigation row comes BEFORE the supplementary information in
    // normal document flow. Bottom-sticky positioning keeps it visible while
    // scrolling, then lets it rise naturally as the remaining footer enters
    // the viewport beneath it. Only the top edge has a border; both sections
    // share the same background and padding, without an internal shadow/seam.
    return (
      <>
        <footer
          className="sticky bottom-0 z-30 flex min-h-11 shrink-0 items-center justify-between gap-3 border-t border-yellow-500 bg-yellow-400 px-3 pt-2 pb-[max(0.5rem,env(safe-area-inset-bottom))] sm:px-6 xl:flex-wrap"
          onKeyDown={event => {
            if (event.key === 'Escape') setMenuOpen(false)
          }}
        >
          <div className="min-w-0 text-sm font-bold tabular-nums text-black xl:shrink-0">
            {gameTimeText}
          </div>
          <button
            type="button"
            className="shrink-0 rounded border border-black/25 px-2 py-1 text-sm font-semibold text-black xl:hidden"
            aria-label={t('navigation:footer.navigation')}
            aria-expanded={menuOpen}
            aria-controls={navigationId}
            onClick={() => setMenuOpen(value => !value)}
          >
            <span aria-hidden="true">{menuOpen ? '×' : '☰'}</span>
          </button>
          {navigation}
        </footer>
        <div className="shrink-0 bg-yellow-400 px-3 pb-[max(1rem,env(safe-area-inset-bottom))] sm:px-6">
          {footerInfo}
        </div>
      </>
    )
  }

  return (
    <footer className="border-t border-yellow-500 bg-yellow-400 px-6 py-4">
      <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        <div>
          <div className="text-sm font-semibold text-black">{gameTimeText}</div>
          {footerInfo}
        </div>
        {navigation}
      </div>
    </footer>
  )
}
