import React, { useEffect, useRef } from 'react'
import { ThumbsUp } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { PPM_FACEBOOK_URL, facebookLabel } from '../../lib/facebookCommunity'

const sites = [
  ['Vote4Us', 'https://browsergames.cc/vote/246?code=bg-YbZyQDnn'],
  ['WebGameJp', 'https://webgame.jp?voted=4011'],
  ['BrowserGamesTop', 'https://browsergamestop.com/vote/propeloton-manager'],
  ['Web Game Charts', 'https://webgamecharts.com/vote/propeloton-manager'],
  ['BrowserMMORPG', 'https://browsermmorpg.com/game-propeloton-manager--2040'],
  ['Arena Top100', 'https://www.arena-top100.com/index.php?a=in&u=Nextquest'],
  ['Browser Game Radar', 'https://www.browsergameradar.com/vote/propeloton-manager'],
] as const

const labels: Record<string, [string,string,string,string]> = {
  en: ['Vote for us','Support ProPeloton Manager','Vote rewards are not active yet.','Close'],
  de: ['Stimme für uns ab','Unterstütze ProPeloton Manager','Abstimmungsbelohnungen sind noch nicht aktiv.','Schließen'],
  sr: ['Glasaj za nas','Podrži ProPeloton Manager','Nagrade za glasanje još nisu aktivne.','Zatvori'],
  hr: ['Glasaj za nas','Podrži ProPeloton Manager','Nagrade za glasanje još nisu aktivne.','Zatvori'],
  es: ['Vota por nosotros','Apoya a ProPeloton Manager','Las recompensas por votar aún no están activas.','Cerrar'],
  it: ['Vota per noi','Sostieni ProPeloton Manager','Le ricompense per i voti non sono ancora attive.','Chiudi'],
  fr: ['Votez pour nous','Soutenez ProPeloton Manager','Les récompenses de vote ne sont pas encore actives.','Fermer'],
  ru: ['Голосуйте за нас','Поддержите ProPeloton Manager','Награды за голосование пока не активны.','Закрыть'],
}

export default function CommunityVoteButton() {
  const { i18n } = useTranslation()
  const lang = (i18n.resolvedLanguage || i18n.language || 'en').toLowerCase().split('-')[0]
  const [title, subtitle, note, close] = labels[lang] || labels.en
  const dialog = useRef<HTMLDialogElement>(null)
  const trigger = useRef<HTMLButtonElement>(null)
  useEffect(() => {
    const node = dialog.current
    return () => { if (node?.open) node.close() }
  }, [])
  return <>
    <button ref={trigger} type="button" onClick={() => dialog.current?.showModal()} aria-haspopup="dialog" aria-label={title} title={title} className="inline-flex items-center gap-1.5 rounded-md border border-black/25 bg-slate-900 px-2 py-1.5 text-sm font-semibold text-white hover:bg-slate-700">
      <ThumbsUp size={15} aria-hidden="true" /><span className="hidden lg:inline">{title}</span>
    </button>
    <dialog ref={dialog} onClose={() => trigger.current?.focus()} aria-labelledby="community-vote-title" className="m-auto max-h-[85dvh] w-[min(94vw,36rem)] overflow-auto rounded-xl bg-white p-5 text-slate-900 shadow-xl backdrop:bg-black/60">
      <div className="flex items-center justify-between gap-3">
        <h2 id="community-vote-title" className="text-xl font-bold">{title}</h2>
        <button type="button" onClick={() => dialog.current?.close()} className="rounded border px-3 py-1">{close}</button>
      </div>
      <p className="mt-2 text-sm text-slate-600">{subtitle}</p>
      <a href={PPM_FACEBOOK_URL} target="_blank" rel="noopener noreferrer" className="mt-4 block rounded-lg border p-3 font-semibold text-blue-700">{facebookLabel(lang)} ↗</a>
      <p className="mt-4 text-sm text-slate-600">{note}</p>
      <div className="mt-2 space-y-2">
        {sites.map(([name,url]) => <a key={name} href={url} target="_blank" rel="noopener noreferrer" className="block rounded-lg border p-3 font-semibold hover:bg-slate-50">{name} ↗</a>)}
      </div>
    </dialog>
  </>
}
