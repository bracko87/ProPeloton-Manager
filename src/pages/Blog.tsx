import React, { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useAuth } from '../context/AuthProvider'
import { supabase } from '../lib/supabase'
import { versionForUpdateCount, HISTORICAL_VERSION } from '../lib/releaseLedger'

export type Entry = { update_number: number; published_at: string; title: string; body: string; translations?: Record<string, { title: string; body: string }> }
export default function BlogPage({ previewEntries }: { previewEntries?: Entry[] } = {}): JSX.Element {
  const { i18n } = useTranslation()
  const { user } = useAuth()
  const [entries, setEntries] = useState<Entry[]>([])
  const [status, setStatus] = useState<'loading'|'ready'|'error'>('loading')
  const [retry, setRetry] = useState(0)
  const [readError, setReadError] = useState(false)
  const labels: Record<string, string[]> = {
    en: ['Blog','Version','Loading news…','Unable to load news.','Retry','No news yet.','Unable to save read status.'],
    de: ['Blog','Version','Nachrichten werden geladen…','Nachrichten konnten nicht geladen werden.','Erneut versuchen','Noch keine Nachrichten.','Lesestatus konnte nicht gespeichert werden.'],
    fr: ['Blog','Version','Chargement des actualités…','Impossible de charger les actualités.','Réessayer','Aucune actualité.','Impossible d’enregistrer la lecture.'],
    es: ['Blog','Versión','Cargando noticias…','No se pudieron cargar las noticias.','Reintentar','Todavía no hay noticias.','No se pudo guardar el estado de lectura.'],
    it: ['Blog','Versione','Caricamento notizie…','Impossibile caricare le notizie.','Riprova','Nessuna notizia.','Impossibile salvare lo stato di lettura.'],
    ru: ['Блог','Версия','Загрузка новостей…','Не удалось загрузить новости.','Повторить','Новостей пока нет.','Не удалось сохранить статус прочтения.'],
    hr: ['Blog','Verzija','Učitavanje vijesti…','Nije moguće učitati vijesti.','Pokušaj ponovno','Još nema vijesti.','Nije moguće spremiti status čitanja.'],
    sr: ['Blog','Verzija','Učitavanje vesti…','Nije moguće učitati vesti.','Pokušaj ponovo','Još nema vesti.','Nije moguće sačuvati status čitanja.']
  }
  const [title, version, loading, failure, retryLabel, empty, readFailure] = labels[i18n.language.split('-')[0]] ?? labels.en
  const date = new Intl.DateTimeFormat(i18n.language, { dateStyle: 'long', timeZone: 'UTC' })
  useEffect(() => {
    let alive = true
    setEntries([])
    setStatus('loading')
    setReadError(false)
    if (previewEntries) { setEntries(previewEntries); setStatus('ready'); return }
    if (!user?.id) return
    async function load() {
      try {
        const { data, error } = await supabase.from('ppm_blog_entries').select('update_number,published_at,title,body,translations').order('update_number', { ascending: false })
        if (!alive) return
        if (error) { setStatus('error'); return }
        const rows = (data ?? []) as Entry[]
        setEntries(rows)
        setStatus('ready')
      } catch { if (alive) setStatus('error') }
    }
    void load()
    return () => { alive = false }
  }, [user?.id, retry, previewEntries])
  useEffect(() => {
    if (previewEntries || !user?.id || status !== 'ready' || !entries.length) return
    let alive = true
    async function mark() {
      try {
        const { error } = await supabase.rpc('ppm_blog_mark_read_v1', { p_updates: entries.map(e => e.update_number) })
        if (!alive) return
        if (error) { setReadError(true); return }
        window.dispatchEvent(new Event('ppm-blog-read'))
      } catch { if (alive) setReadError(true) }
    }
    void mark()
    return () => { alive = false }
  }, [entries, status, user?.id, previewEntries])
  return <section className="mx-auto max-w-5xl space-y-5">
    <header className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <h1 className="text-2xl font-bold text-slate-900">{title}</h1>
      <span className="rounded-full bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-700">{version} {entries.length && entries[0].update_number >= 63 ? versionForUpdateCount(entries[0].update_number) : HISTORICAL_VERSION}</span>
    </header>
    {status === 'loading' && <p role="status">{loading}</p>}
    {(status === 'error' || readError) && <div role="alert" className="rounded border border-red-200 p-3 text-sm text-red-700">{status === 'error' ? failure : readFailure} <button className="underline" onClick={() => setRetry(n => n+1)}>{retryLabel}</button></div>}
    {status === 'ready' && !entries.length && <p>{empty}</p>}
    {entries.map(entry => <article key={entry.update_number} className="rounded-xl border border-slate-200 border-l-4 border-l-slate-400 bg-white p-5 shadow-sm sm:p-6">
      <div className="flex flex-wrap items-center gap-3 text-xs text-slate-500">
        <span className="rounded-md bg-slate-100 px-3 py-1 font-bold text-slate-800">{version} {versionForUpdateCount(entry.update_number)}</span>
        <time dateTime={entry.published_at}>{date.format(new Date(entry.published_at))}</time>
      </div>
      <h2 className="mt-4 text-lg font-bold text-slate-900">{entry.translations?.[i18n.language.split('-')[0]]?.title ?? entry.title}</h2>
      <ul className="mt-3 list-disc space-y-2 pl-5 text-sm leading-relaxed text-slate-700">
        {(entry.translations?.[i18n.language.split('-')[0]]?.body ?? entry.body).split(/\r?\n/).map(line => line.replace(/^\s*[-•]\s*/, '').trim()).filter(Boolean).map((line, index) => <li key={index}>{line}</li>)}
      </ul>
    </article>)}
  </section>
}
