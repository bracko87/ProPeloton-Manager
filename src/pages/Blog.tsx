import React, { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useAuth } from '../context/AuthProvider'
import { supabase } from '../lib/supabase'
import { versionForUpdateCount } from '../lib/releaseLedger'

export type Entry = { update_number: number; published_at: string; title: string; body: string; translations?: Record<string, { title: string; body: string }> }
function linkedText(line: string) {
  return line.split(/(https?:\/\/[^\s]+)/g).map((part, i) => /^https?:\/\//.test(part) ? <a key={i} href={part} target="_blank" rel="noopener noreferrer" className="text-blue-700 underline break-all">{part}</a> : <React.Fragment key={i}>{part}</React.Fragment>)
}
function BlogBody({ body }: { body: string }) {
  const blocks: { kind: 'heading'|'paragraph'|'list'; lines: string[] }[] = []
  let separated = true
  for (const raw of body.split(/\r?\n/)) {
    const line = raw.trim()
    if (!line) { separated = true; continue }
    const heading = /^#{1,3}\s+/.test(line) || /^\*\*.+\*\*$/.test(line)
    const kind = heading ? 'heading' : /^[-•]\s+/.test(line) ? 'list' : 'paragraph'
    const value = heading ? line.replace(/^#{1,3}\s+/, '').replace(/^\*\*|\*\*$/g, '') : line.replace(/^[-•]\s+/, '')
    const last = blocks[blocks.length - 1]
    if (!separated && kind !== 'heading' && last?.kind === kind) last.lines.push(value)
    else blocks.push({ kind, lines: [value] })
    separated = false
  }
  return <div className="mt-3 space-y-3 text-sm leading-relaxed text-slate-700">{blocks.map((block, i) => block.kind === 'heading' ? <h3 key={i} className="pt-3 text-base font-semibold text-slate-900">{block.lines[0]}</h3> : block.kind === 'list' ? <ul key={i} className="list-disc space-y-1 pl-5">{block.lines.map((line, j) => <li key={j}>{linkedText(line)}</li>)}</ul> : <p key={i}>{linkedText(block.lines.join(' '))}</p>)}</div>
}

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
  const [expanded, setExpanded] = useState<Record<number, boolean>>({})
  const toggleLabels: Record<string, string[]> = {en:['Read full changelog','Show less'],de:['Alle Änderungen lesen','Weniger anzeigen'],fr:['Lire toutes les modifications','Afficher moins'],es:['Leer todos los cambios','Mostrar menos'],it:['Leggi tutte le modifiche','Mostra meno'],ru:['Все изменения','Свернуть'],hr:['Pročitaj sve promjene','Prikaži manje'],sr:['Pročitaj sve promene','Prikaži manje']}
  const [more, less] = toggleLabels[i18n.language.split('-')[0]] ?? toggleLabels.en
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
  return <section className="space-y-4">
    <header className="flex items-center justify-between gap-3">
      <h1 className="text-xl font-semibold text-slate-900">{title}</h1>
    </header>
    {status === 'loading' && <p role="status">{loading}</p>}
    {(status === 'error' || readError) && <div role="alert" className="rounded border border-red-200 p-3 text-sm text-red-700">{status === 'error' ? failure : readFailure} <button className="underline" onClick={() => setRetry(n => n+1)}>{retryLabel}</button></div>}
    {status === 'ready' && !entries.length && <p>{empty}</p>}
    {entries.map(entry => {
      const localized = entry.translations?.[i18n.language.split('-')[0]]
      const lines = (localized?.body ?? entry.body).split(/\r?\n/).map(line => line.replace(/^\s*[-•]\s*/, '').trim()).filter(Boolean)
      const open = !!expanded[entry.update_number]
      return <article key={entry.update_number} className="rounded-lg border border-slate-200 bg-white p-4">
        <div className="flex flex-wrap items-center gap-3 text-xs text-slate-500">
          <span className="font-semibold">{version} {versionForUpdateCount(entry.update_number)}</span>
          <time dateTime={entry.published_at}>{date.format(new Date(entry.published_at))}</time>
        </div>
        <h2 className="mt-2 text-base font-semibold text-slate-900">{localized?.title ?? entry.title}</h2>
        {!open && <p className="mt-2 text-sm text-slate-700">{lines[0]}</p>}
        <div id={`blog-details-${entry.update_number}`} hidden={!open}>
          <BlogBody body={localized?.body ?? entry.body} />
        </div>
        <button type="button" aria-expanded={open} aria-controls={`blog-details-${entry.update_number}`} onClick={() => setExpanded(prev => ({...prev, [entry.update_number]: !open}))} className="mt-3 inline-flex items-center gap-2 rounded border border-slate-300 px-3 py-1.5 text-sm font-medium text-slate-800 hover:bg-slate-100">
          {open ? less : more}<span aria-hidden="true">{open ? '▴' : '▾'}</span>
        </button>
      </article>
    })}
  </section>
}
