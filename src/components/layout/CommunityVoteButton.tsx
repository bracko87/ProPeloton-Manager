import React, { useEffect, useRef, useState } from 'react'
import { ThumbsUp, Coins, Clock, ExternalLink, Heart, X, Check, Trophy } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../lib/supabase'
import { PPM_FACEBOOK_URL, facebookLabel } from '../../lib/facebookCommunity'

import { initialSimulation, startSimulation, claimSimulation, reconcileSimulation, PROVIDERS } from '../../lib/communityVoteSimulation.mjs'

const sites = [
  ['Vote4Us', 'https://browsergames.cc/vote/246?code=bg-YbZyQDnn'],
  ['OnlineSportManagers', 'https://www.onlinesportmanagers.com/game-profile/cycling-238-propeloton-manager/'],
  ['WebGameJp', 'https://webgame.jp/en/ranking?q=propeloton'],
  ['BrowserGamesTop', 'https://browsergamestop.com/vote/propeloton-manager'],
  ['Web Game Charts', 'https://webgamecharts.com/vote/propeloton-manager'],
  ['BrowserMMORPG', 'https://browsermmorpg.com/game-propeloton-manager--2040'],
  ['Arena Top100', 'https://www.arena-top100.com/index.php?a=in&u=Nextquest'],
  ['Browser Game Radar', 'https://www.browsergameradar.com/vote/propeloton-manager'],
] as const

// Link navigation is a voluntary player action, never a proof of vote.
const votingMode: Record<string, 'direct'|'external'|'listing'> = {
 OnlineSportManagers:'listing', Vote4Us:'direct', WebGameJp:'listing', BrowserGamesTop:'external',
 'Web Game Charts':'external', BrowserMMORPG:'listing',
 'Arena Top100':'external', 'Browser Game Radar':'external',
}
const providerIds: Record<string,string> = {'Vote4Us':'vote4us','OnlineSportManagers':'onlinesportmanagers','WebGameJp':'webgamejp','BrowserGamesTop':'browsergamestop','Web Game Charts':'webgamecharts','BrowserMMORPG':'browsermmorpg','Arena Top100':'arena_top100','Browser Game Radar':'browsergameradar'}
const selfConfirmation:Record<string,string> = {
 en:'Self-confirmed in game, not verified by the website.',
 de:'Im Spiel selbst bestätigt, nicht durch die Website verifiziert.',
 sr:'Samostalno potvrđeno u igri, bez provere sajta.',
 hr:'Samostalno potvrđeno u igri, bez provjere stranice.',
 es:'Confirmación propia en el juego, no verificada por el sitio.',
 it:'Autoconferma nel gioco, non verificata dal sito.',
 fr:'Autodéclaration dans le jeu, non vérifiée par le site.',
 ru:'Самоподтверждение в игре, без проверки сайтом.'
}
const challengeCopy = {
  "en": {
    "heading": "Voting Challenge",
    "rules": "Complete each eligible website before 00:00 UTC. Confirm only votes you actually completed and follow each website’s rules. Missing a day resets both streaks and cancels pending Coins. Secured rewards remain unless abuse is confirmed.",
    "consent": "Accept the rules once to activate your challenge.",
    "accept": "I accept — activate challenge",
    "accepted": "Participation rules accepted · Challenge active",
    "suspended": "Participation suspended.",
    "retry": "Unable to activate. Please try again.",
    "pending": "Pending",
    "secured": "Secured this month",
    "daily": "Completed today",
    "day": "Day",
    "weekly": "10 Coins secured after seven completed days. Pending rewards are cancelled if a day is missed.",
    "monthly": "30-day challenge",
    "days": "days",
    "total": "45 Coins total + 10 days of limited Premium after 30 consecutive days.",
    "confirm": "Confirm completed vote",
    "completed": "Completed today",
    "start": "Start vote",
    "error": "Unable to process confirmation. Please try again.",
    "dailyLimit": "One completion per UTC day",
    "cooldown": "Follow the website’s voting interval"
  },
  "de": {
    "heading": "Abstimmungs-Challenge",
    "rules": "Schließe jede berechtigte Website vor 00:00 UTC ab. Bestätige nur tatsächlich abgegebene Stimmen und beachte die Regeln der Websites. Ein verpasster Tag setzt beide Serien zurück und löscht vorgemerkte Coins. Gesicherte Belohnungen bleiben außer bei nachgewiesenem Missbrauch erhalten.",
    "consent": "Akzeptiere einmalig die Regeln, um die Challenge zu aktivieren.",
    "accept": "Ich akzeptiere — Challenge aktivieren",
    "accepted": "Teilnahmeregeln akzeptiert · Challenge aktiv",
    "suspended": "Teilnahme gesperrt.",
    "retry": "Aktivierung fehlgeschlagen. Bitte erneut versuchen.",
    "pending": "Vorgemerkt",
    "secured": "Diesen Monat gesichert",
    "daily": "Heute abgeschlossen",
    "day": "Tag",
    "weekly": "10 Coins nach sieben abgeschlossenen Tagen gesichert. Bei einem verpassten Tag verfallen vorgemerkte Coins.",
    "monthly": "30-Tage-Challenge",
    "days": "Tage",
    "total": "45 Coins insgesamt + 10 Tage eingeschränktes Premium nach 30 aufeinanderfolgenden Tagen.",
    "confirm": "Abgegebene Stimme bestätigen",
    "completed": "Heute abgeschlossen",
    "start": "Abstimmung starten",
    "error": "Bestätigung fehlgeschlagen. Bitte erneut versuchen.",
    "dailyLimit": "Ein Abschluss pro UTC-Tag",
    "cooldown": "Beachte das Abstimmungsintervall der Website"
  },
  "sr": {
    "heading": "Izazov glasanja",
    "rules": "Završi glasanje na svakom prihvatljivom sajtu pre 00:00 UTC. Potvrdi samo stvarno date glasove i poštuj pravila sajtova. Propušten dan poništava oba niza i Coins na čekanju. Osigurane nagrade ostaju osim kod potvrđene zloupotrebe.",
    "consent": "Prihvati pravila jednom da aktiviraš izazov.",
    "accept": "Prihvatam — aktiviraj izazov",
    "accepted": "Pravila prihvaćena · Izazov aktivan",
    "suspended": "Učešće je suspendovano.",
    "retry": "Aktivacija nije uspela. Pokušaj ponovo.",
    "pending": "Na čekanju",
    "secured": "Osigurano ovog meseca",
    "daily": "Završeno danas",
    "day": "Dan",
    "weekly": "10 Coins je osigurano nakon sedam završenih dana. Propušten dan poništava Coins na čekanju.",
    "monthly": "30-dnevni izazov",
    "days": "dana",
    "total": "Ukupno 45 Coins + 10 dana ograničenog Premiuma nakon 30 uzastopnih dana.",
    "confirm": "Potvrdi završeno glasanje",
    "completed": "Završeno danas",
    "start": "Započni glasanje",
    "error": "Potvrda nije uspela. Pokušaj ponovo.",
    "dailyLimit": "Jednom po UTC danu",
    "cooldown": "Poštuj interval glasanja sajta"
  },
  "hr": {
    "heading": "Izazov glasanja",
    "rules": "Završi glasanje na svakoj prihvatljivoj stranici prije 00:00 UTC. Potvrdi samo stvarno dane glasove i poštuj pravila stranica. Propušten dan poništava oba niza i Coins na čekanju. Osigurane nagrade ostaju osim kod potvrđene zlouporabe.",
    "consent": "Prihvati pravila jednom za aktivaciju izazova.",
    "accept": "Prihvaćam — aktiviraj izazov",
    "accepted": "Pravila prihvaćena · Izazov aktivan",
    "suspended": "Sudjelovanje je obustavljeno.",
    "retry": "Aktivacija nije uspjela. Pokušaj ponovno.",
    "pending": "Na čekanju",
    "secured": "Osigurano ovaj mjesec",
    "daily": "Završeno danas",
    "day": "Dan",
    "weekly": "10 Coins osigurano je nakon sedam završenih dana. Propušten dan poništava Coins na čekanju.",
    "monthly": "30-dnevni izazov",
    "days": "dana",
    "total": "Ukupno 45 Coins + 10 dana ograničenog Premiuma nakon 30 uzastopnih dana.",
    "confirm": "Potvrdi završeno glasanje",
    "completed": "Završeno danas",
    "start": "Započni glasanje",
    "error": "Potvrda nije uspjela. Pokušaj ponovno.",
    "dailyLimit": "Jednom po UTC danu",
    "cooldown": "Poštuj interval glasanja stranice"
  },
  "es": {
    "heading": "Desafío de votación",
    "rules": "Completa cada sitio elegible antes de las 00:00 UTC. Confirma únicamente los votos que realmente emitiste y respeta las reglas de cada sitio. Omitir un día reinicia ambas rachas y cancela las Coins pendientes. Las recompensas aseguradas se conservan salvo abuso confirmado.",
    "consent": "Acepta las reglas una vez para activar el desafío.",
    "accept": "Acepto — activar desafío",
    "accepted": "Reglas aceptadas · Desafío activo",
    "suspended": "Participación suspendida.",
    "retry": "No se pudo activar. Inténtalo de nuevo.",
    "pending": "Pendientes",
    "secured": "Aseguradas este mes",
    "daily": "Completado hoy",
    "day": "Día",
    "weekly": "10 Coins aseguradas tras siete días completados. Si omites un día, se cancelan las Coins pendientes.",
    "monthly": "Desafío de 30 días",
    "days": "días",
    "total": "45 Coins en total + 10 días de Premium limitado tras 30 días consecutivos.",
    "confirm": "Confirmar voto emitido",
    "completed": "Completado hoy",
    "start": "Iniciar voto",
    "error": "No se pudo confirmar. Inténtalo de nuevo.",
    "dailyLimit": "Una confirmación por día UTC",
    "cooldown": "Respeta el intervalo de votación del sitio"
  },
  "it": {
    "heading": "Sfida di voto",
    "rules": "Completa ogni sito idoneo prima delle 00:00 UTC. Conferma solo i voti effettivamente espressi e rispetta le regole dei siti. Saltare un giorno azzera entrambe le serie e annulla i Coins in sospeso. I premi acquisiti restano salvo abuso accertato.",
    "consent": "Accetta le regole una volta per attivare la sfida.",
    "accept": "Accetto — attiva sfida",
    "accepted": "Regole accettate · Sfida attiva",
    "suspended": "Partecipazione sospesa.",
    "retry": "Attivazione non riuscita. Riprova.",
    "pending": "In sospeso",
    "secured": "Acquisiti questo mese",
    "daily": "Completato oggi",
    "day": "Giorno",
    "weekly": "10 Coins acquisiti dopo sette giorni completati. Saltare un giorno annulla i Coins in sospeso.",
    "monthly": "Sfida di 30 giorni",
    "days": "giorni",
    "total": "45 Coins totali + 10 giorni di Premium limitato dopo 30 giorni consecutivi.",
    "confirm": "Conferma voto espresso",
    "completed": "Completato oggi",
    "start": "Avvia voto",
    "error": "Conferma non riuscita. Riprova.",
    "dailyLimit": "Una conferma per giorno UTC",
    "cooldown": "Rispetta l’intervallo di voto del sito"
  },
  "fr": {
    "heading": "Défi de vote",
    "rules": "Termine chaque site éligible avant 00 h 00 UTC. Confirme uniquement les votes réellement effectués et respecte les règles des sites. Un jour manqué réinitialise les deux séries et annule les Coins en attente. Les récompenses acquises sont conservées sauf abus confirmé.",
    "consent": "Accepte les règles une fois pour activer le défi.",
    "accept": "J’accepte — activer le défi",
    "accepted": "Règles acceptées · Défi actif",
    "suspended": "Participation suspendue.",
    "retry": "Activation impossible. Réessaie.",
    "pending": "En attente",
    "secured": "Acquis ce mois-ci",
    "daily": "Terminé aujourd’hui",
    "day": "Jour",
    "weekly": "10 Coins acquis après sept jours terminés. Un jour manqué annule les Coins en attente.",
    "monthly": "Défi de 30 jours",
    "days": "jours",
    "total": "45 Coins au total + 10 jours de Premium limité après 30 jours consécutifs.",
    "confirm": "Confirmer le vote effectué",
    "completed": "Terminé aujourd’hui",
    "start": "Commencer le vote",
    "error": "Confirmation impossible. Réessaie.",
    "dailyLimit": "Une confirmation par jour UTC",
    "cooldown": "Respecte l’intervalle de vote du site"
  },
  "ru": {
    "heading": "Испытание голосования",
    "rules": "Завершайте голосование на каждом подходящем сайте до 00:00 UTC. Подтверждайте только действительно отданные голоса и соблюдайте правила сайтов. Пропущенный день обнуляет обе серии и отменяет ожидающие Coins. Полученные награды сохраняются, кроме случаев подтверждённых нарушений.",
    "consent": "Примите правила один раз для активации испытания.",
    "accept": "Принимаю — активировать испытание",
    "accepted": "Правила приняты · Испытание активно",
    "suspended": "Участие приостановлено.",
    "retry": "Не удалось активировать. Повторите попытку.",
    "pending": "Ожидают",
    "secured": "Получено за месяц",
    "daily": "Сегодня завершено",
    "day": "День",
    "weekly": "10 Coins начисляются после семи завершённых дней. Пропуск дня отменяет ожидающие Coins.",
    "monthly": "Испытание на 30 дней",
    "days": "дней",
    "total": "Всего 45 Coins + 10 дней ограниченного Premium после 30 дней подряд.",
    "confirm": "Подтвердить отданный голос",
    "completed": "Сегодня завершено",
    "start": "Начать голосование",
    "error": "Не удалось подтвердить. Повторите попытку.",
    "dailyLimit": "Одно подтверждение в день UTC",
    "cooldown": "Соблюдайте интервал голосования сайта"
  }
} as Record<string,Record<string,string>>
const achievementCopy: Record<string,string[]> = {
  "en": [
    "Achievement unlocked!",
    "Coins credited to your wallet.",
    "Missing a day resets both streaks. Received rewards remain unless abuse is confirmed.",
    "3 Coins on Day 2, 3 on Day 4 and 4 on Day 7. Coins are credited immediately.",
    "Received in this streak",
    "10-day limited Premium voucher earned.",
    "Continue",
    "Test Coins — no real wallet credit."
  ],
  "de": [
    "Erfolg freigeschaltet!",
    "Coins wurden deinem Konto gutgeschrieben.",
    "Ein verpasster Tag setzt beide Serien zurück. Erhaltene Belohnungen bleiben außer bei nachgewiesenem Missbrauch erhalten.",
    "3 Coins an Tag 2, 3 an Tag 4 und 4 an Tag 7. Coins werden sofort gutgeschrieben.",
    "In dieser Serie erhalten",
    "Gutschein für 10 Tage eingeschränktes Premium verdient.",
    "Weiter",
    "Test-Coins — keine echte Gutschrift."
  ],
  "sr": [
    "Dostignuće otključano!",
    "Coins su uplaćeni na tvoj nalog.",
    "Propušten dan poništava oba niza. Primljene nagrade ostaju osim kod potvrđene zloupotrebe.",
    "3 Coins drugog dana, 3 četvrtog i 4 sedmog. Coins se odmah uplaćuju.",
    "Primljeno u ovom nizu",
    "Osvojen vaučer za 10 dana ograničenog Premiuma.",
    "Nastavi",
    "Test Coins — bez stvarne uplate."
  ],
  "hr": [
    "Postignuće otključano!",
    "Coins su uplaćeni na tvoj račun.",
    "Propušten dan poništava oba niza. Primljene nagrade ostaju osim kod potvrđene zlouporabe.",
    "3 Coins drugog dana, 3 četvrtog i 4 sedmog. Coins se odmah uplaćuju.",
    "Primljeno u ovom nizu",
    "Osvojen vaučer za 10 dana ograničenog Premiuma.",
    "Nastavi",
    "Test Coins — bez stvarne uplate."
  ],
  "es": [
    "¡Logro desbloqueado!",
    "Coins abonadas a tu monedero.",
    "Omitir un día reinicia ambas rachas. Conservas las recompensas recibidas salvo abuso confirmado.",
    "3 Coins el día 2, 3 el día 4 y 4 el día 7. Se abonan de inmediato.",
    "Recibidas en esta racha",
    "Vale de 10 días de Premium limitado conseguido.",
    "Continuar",
    "Coins de prueba — sin abono real."
  ],
  "it": [
    "Obiettivo sbloccato!",
    "Coins accreditati sul tuo portafoglio.",
    "Saltare un giorno azzera entrambe le serie. I premi ricevuti restano salvo abuso accertato.",
    "3 Coins il giorno 2, 3 il giorno 4 e 4 il giorno 7. Accredito immediato.",
    "Ricevuti in questa serie",
    "Buono per 10 giorni di Premium limitato ottenuto.",
    "Continua",
    "Coins di prova — nessun accredito reale."
  ],
  "fr": [
    "Succès débloqué !",
    "Coins crédités sur ton portefeuille.",
    "Un jour manqué réinitialise les deux séries. Les récompenses reçues restent acquises sauf abus confirmé.",
    "3 Coins au jour 2, 3 au jour 4 et 4 au jour 7. Crédit immédiat.",
    "Reçus dans cette série",
    "Bon de 10 jours de Premium limité obtenu.",
    "Continuer",
    "Coins de test — aucun crédit réel."
  ],
  "ru": [
    "Достижение получено!",
    "Coins зачислены на ваш кошелёк.",
    "Пропущенный день обнуляет обе серии. Полученные награды сохраняются, кроме случаев подтверждённых нарушений.",
    "3 Coins на 2-й день, 3 на 4-й и 4 на 7-й. Начисление сразу.",
    "Получено за эту серию",
    "Получен ваучер на 10 дней ограниченного Premium.",
    "Продолжить",
    "Тестовые Coins — без реального начисления."
  ]
}
type Achievement = { id:string; coins:number; milestone:number; test?:boolean }
const unavailableSites = new Set(['Web Game Charts'])
const publicationCopy: Record<string,[string,string,string,string]> = {
 en:['Not yet published','Listing not confirmed','Unavailable','Rate game · no reward'],
 de:['Noch nicht veröffentlicht','Eintrag nicht bestätigt','Nicht verfügbar','Spiel bewerten · keine Belohnung'],
 sr:['Još nije objavljeno','Objava nije potvrđena','Nedostupno','Oceni igru · bez nagrade'],
 hr:['Još nije objavljeno','Objava nije potvrđena','Nedostupno','Ocijeni igru · bez nagrade'],
 es:['Aún no publicado','Ficha sin confirmar','No disponible','Valora el juego · sin recompensa'],
 it:['Non ancora pubblicato','Scheda non confermata','Non disponibile','Valuta il gioco · nessuna ricompensa'],
 fr:['Pas encore publié','Fiche non confirmée','Indisponible','Noter le jeu · sans récompense'],
 ru:['Ещё не опубликовано','Публикация не подтверждена','Недоступно','Оценить игру · без награды'],
}
const votingInstructions: Record<string,[string,string,string]> = {
 en:['Direct voting link · check result','Complete voting on the website','Open listing and select vote'],
 de:['Direkter Abstimmungslink · Ergebnis prüfen','Stimme auf der Website abgeben','Eintrag öffnen und abstimmen'],
 sr:['Direktan link · proveri rezultat','Završi glasanje na sajtu','Otvori stranicu i glasaj'],
 hr:['Izravna poveznica · provjeri rezultat','Dovrši glasanje na stranici','Otvori stranicu i glasaj'],
 es:['Enlace directo · comprueba el resultado','Completa el voto en el sitio','Abre la ficha y vota'],
 it:['Link diretto · controlla il risultato','Completa il voto sul sito','Apri la scheda e vota'],
 fr:['Lien direct · vérifier le résultat','Terminer le vote sur le site','Ouvrir la fiche et voter'],
 ru:['Прямая ссылка · проверьте результат','Завершите голосование на сайте','Откройте страницу игры и проголосуйте'],
}

const mobileVoteLabels: Record<string, string> = {
  en: 'Vote', de: 'Abstimmen', sr: 'Glasaj', hr: 'Glasaj',
  es: 'Vota', it: 'Vota', fr: 'Voter', ru: 'Голосовать',
}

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

// Display-only proposed rates; never authorize a wallet credit from this catalog.
const hours: Record<string, number> = {'Vote4Us':24,'WebGameJp':24,'BrowserMMORPG':24,'BrowserGamesTop':24,'Web Game Charts':12,'Arena Top100':12,'Browser Game Radar':24}
const weeklyCopy: Record<string,[string,string,string]> = {
 en:['Weekly reward limit','Verified votes across all sites','Resets Monday at 00:00 UTC'],
 de:['Wöchentliches Belohnungslimit','Bestätigte Stimmen auf allen Seiten','Reset montags um 00:00 UTC'],
 sr:['Nedeljni limit nagrada','Potvrđeni glasovi na svim sajtovima','Reset ponedeljkom u 00:00 UTC'],
 hr:['Tjedni limit nagrada','Potvrđeni glasovi na svim stranicama','Reset ponedjeljkom u 00:00 UTC'],
 es:['Límite semanal de recompensas','Votos verificados en todos los sitios','Reinicio el lunes a las 00:00 UTC'],
 it:['Limite settimanale delle ricompense','Voti verificati su tutti i siti','Reset lunedì alle 00:00 UTC'],
 fr:['Limite hebdomadaire des récompenses','Votes vérifiés sur tous les sites','Réinitialisation lundi à 00:00 UTC'],
 ru:['Недельный лимит наград','Подтверждённые голоса на всех сайтах','Сброс в понедельник в 00:00 UTC'],
}
const details: Record<string, string[]> = {
 en:['Proposed reward','Frequency unconfirmed','Every {{n}} hours','{{n}} times per day','Verification not connected','Vote now','Coins earned','Not available','Community support · no reward','Refresh status','All sites','Known intervals','Rewards require a verified vote. No Coins are awarded for opening a link.'],
 de:['Geplante Belohnung','Intervall unbestätigt','Alle {{n}} Stunden','{{n}} Mal pro Tag','Bestätigung nicht verbunden','Jetzt abstimmen','Verdiente Coins','Nicht verfügbar','Community unterstützen · keine Belohnung','Status aktualisieren','Alle Seiten','Bekannte Intervalle','Coins gibt es nur für bestätigte Stimmen, nicht für das Öffnen eines Links.'],
 sr:['Planirana nagrada','Interval nije potvrđen','Svakih {{n}} sati','{{n}} puta dnevno','Verifikacija nije povezana','Glasaj sada','Zarađeni Coins','Nedostupno','Podrška zajednici · bez nagrade','Osveži status','Svi sajtovi','Poznati intervali','Coins se dodeljuju samo za potvrđene glasove, ne za otvaranje linka.'],
 hr:['Planirana nagrada','Interval nije potvrđen','Svakih {{n}} sati','{{n}} puta dnevno','Provjera nije povezana','Glasaj sada','Zarađeni Coins','Nedostupno','Podrška zajednici · bez nagrade','Osvježi status','Sve stranice','Poznati intervali','Coins se dodjeljuju samo za potvrđene glasove, ne za otvaranje poveznice.'],
 es:['Recompensa prevista','Intervalo sin confirmar','Cada {{n}} horas','{{n}} veces al día','Verificación no conectada','Votar ahora','Coins ganadas','No disponible','Apoyo a la comunidad · sin recompensa','Actualizar estado','Todos los sitios','Intervalos conocidos','Solo los votos verificados dan Coins, no abrir un enlace.'],
 it:['Ricompensa prevista','Intervallo non confermato','Ogni {{n}} ore','{{n}} volte al giorno','Verifica non collegata','Vota ora','Coins guadagnati','Non disponibile','Supporto alla comunità · nessuna ricompensa','Aggiorna stato','Tutti i siti','Intervalli noti','Solo i voti verificati danno Coins, non l’apertura di un link.'],
 fr:['Récompense prévue','Intervalle non confirmé','Toutes les {{n}} heures','{{n}} fois par jour','Vérification non connectée','Voter maintenant','Coins gagnés','Indisponible','Soutien à la communauté · sans récompense','Actualiser le statut','Tous les sites','Intervalles connus','Seuls les votes vérifiés donnent des Coins, pas l’ouverture d’un lien.'],
 ru:['Планируемая награда','Интервал не подтверждён','Каждые {{n}} ч','{{n}} раз в день','Проверка не подключена','Голосовать','Заработано Coins','Недоступно','Поддержка сообщества · без награды','Обновить статус','Все сайты','Известные интервалы','Coins начисляются только за подтверждённые голоса, а не за открытие ссылки.'],
}
function CustomSiteLogo({name}:{name:string}) {
  const frame = 'flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-slate-200'
  if (name === 'Vote4Us') return <span className={frame+' bg-[#17325c]'}><svg width="28" height="28" viewBox="0 0 32 32" aria-hidden="true"><path d="M16 3 19.8 11 28.5 12 22 18 23.8 27 16 22.5 8.2 27 10 18 3.5 12 12.2 11Z" fill="#facc15"/><path d="m11 16 3.5 3.5 7-8" fill="none" stroke="#17325c" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round"/></svg></span>
  if (name === 'WebGameJp') return <span className={frame+' bg-white'}><svg width="28" height="28" viewBox="0 0 32 32" aria-hidden="true"><circle cx="16" cy="10" r="7" fill="#dc2626"/><path d="M9 15h14c3 0 5 4 6 9 .5 3-2.5 4.5-4.5 2.5L20 23h-8l-4.5 3.5C5.5 28.5 2.5 27 3 24c1-5 3-9 6-9Z" fill="#172338"/><path d="M8 20h6m-3-3v6" stroke="#fff" strokeWidth="1.7" strokeLinecap="round"/><circle cx="23" cy="19" r="1.5" fill="#fff"/><circle cx="26" cy="22" r="1.5" fill="#fff"/></svg></span>
  if (name === 'Browser Game Radar') return <span className={frame+' bg-[#0f172a]'}><svg width="28" height="28" viewBox="0 0 32 32" aria-hidden="true"><circle cx="16" cy="16" r="12" stroke="#22c55e" strokeWidth="1.5" fill="none"/><circle cx="16" cy="16" r="7.5" stroke="#22c55e" strokeWidth="1.2" fill="none" opacity=".65"/><path d="M16 4v24M4 16h24" stroke="#22c55e" strokeWidth=".8" opacity=".45"/><path d="M16 16 26 9A12 12 0 0 1 28 16Z" fill="#22c55e" opacity=".35"/><path d="m16 16 10-7" stroke="#86efac" strokeWidth="1.8" strokeLinecap="round"/><circle cx="16" cy="16" r="2" fill="#86efac"/><circle cx="11" cy="10" r="1.7" fill="#22c55e"/></svg></span>
  if (name === 'OnlineSportManagers') return <span className={frame+' bg-emerald-800'}><svg width="28" height="28" viewBox="0 0 32 32" aria-hidden="true"><path d="M5 25h5V15H5zm9 0h5V9h-5zm9 0h5V4h-5z" fill="#fff"/><path d="M4 28h25" stroke="#facc15" strokeWidth="2"/></svg></span>
  return null
}
function SiteIcon({url,name}:{url:string;name:string}) {
 const [failed,setFailed]=useState(false)
 if (['Vote4Us','WebGameJp','Browser Game Radar','OnlineSportManagers'].includes(name)) return <CustomSiteLogo name={name}/>
 // First-party favicon URL; generic icon if unavailable. No third-party favicon proxy.
 return <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-slate-200 bg-white text-slate-600">
 {failed ? <span className="text-xs font-extrabold text-slate-700" aria-hidden="true">{({Vote4Us:'V4',WebGameJp:'WJ',BrowserGamesTop:'BT','Web Game Charts':'WC',BrowserMMORPG:'BM','Arena Top100':'A100','Browser Game Radar':'BR'} as Record<string,string>)[name]}</span> : <img alt="" title={name} width={24} height={24} loading="lazy" referrerPolicy="no-referrer" src={new URL('/favicon.ico',url).href} onError={()=>setFailed(true)}/>}
 </span>
}
type VoteIntent = {token:string;claim_after:string;expires_at:string}
type OptionalRating = {status:'available'|'started'|'completed';confirmed_at?:string|null;next_at?:string;token?:string;claim_after?:string;expires_at?:string}
const ratingCopy:Record<string,[string,string]> = {
 en:['Rating confirmed','Last confirmation'],
 de:['Bewertung bestätigt','Letzte Bestätigung'],
 sr:['Ocena potvrđena','Poslednja potvrda'],
 hr:['Ocjena potvrđena','Posljednja potvrda'],
 es:['Valoración confirmada','Última confirmación'],
 it:['Valutazione confermata','Ultima conferma'],
 fr:['Évaluation confirmée','Dernière confirmation'],
 ru:['Оценка подтверждена','Последнее подтверждение']
}
const completionCopy:Record<string,[string,string,string]> = {
 en:['Thank you for voting!','Come back tomorrow to vote again.','Next in-game confirmation:'],
 de:['Danke für deine Stimme!','Komm morgen wieder und stimme erneut ab.','Nächste Bestätigung im Spiel:'],
 sr:['Hvala na glasanju!','Vrati se sutra i glasaj ponovo.','Sledeća potvrda u igri:'],
 hr:['Hvala na glasanju!','Vrati se sutra i glasaj ponovno.','Sljedeća potvrda u igri:'],
 es:['¡Gracias por votar!','Vuelve mañana para votar de nuevo.','Próxima confirmación en el juego:'],
 it:['Grazie per aver votato!','Torna domani per votare di nuovo.','Prossima conferma nel gioco:'],
 fr:['Merci pour votre vote !','Revenez demain pour voter à nouveau.','Prochaine confirmation dans le jeu :'],
 ru:['Спасибо за ваш голос!','Возвращайтесь завтра, чтобы проголосовать снова.','Следующее подтверждение в игре:']
}
function VoteCompleted({label,thanks,next}:{label:string;thanks:string;next:string}) {
  return <div role="status" aria-label={label} className="col-start-3 row-start-1 flex min-w-0 flex-col items-center gap-1.5 text-center sm:col-start-4 sm:col-span-2 sm:flex-row sm:justify-end sm:gap-3 sm:text-left">
    <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-green-600 text-white shadow-sm" aria-hidden="true"><Check size={26} strokeWidth={3}/></span>
    <div className="max-w-[13rem] text-xs leading-snug text-slate-600"><div className="font-semibold text-green-700">{thanks}</div><div className="mt-0.5">{next}</div></div>
  </div>
}
export default function CommunityVoteButton() {
  const { i18n } = useTranslation()
  const lang = (i18n.resolvedLanguage || i18n.language || 'en').toLowerCase().split('-')[0]
  const [title, subtitle, note, close] = labels[lang] || labels.en
  const d=details[lang] || details.en
  const c=challengeCopy[lang] || challengeCopy.en
  const rc=ratingCopy[lang] || ratingCopy.en
  const cc=completionCopy[lang] || completionCopy.en
  const ac=achievementCopy[lang] || achievementCopy.en
  
  const publication=publicationCopy[lang] || publicationCopy.en
  const localTest = typeof window !== 'undefined' && ['localhost','127.0.0.1','[::1]'].includes(window.location.hostname)
  const simulationOnly = localTest && new URLSearchParams(window.location.search).get('voteTest')==='1'
  const [sim,setSim]=useState(()=>{if(localTest){try{const saved=localStorage.getItem('ppm-vote-challenge-v3') || sessionStorage.getItem('ppm-vote-challenge-v3');if(saved)return JSON.parse(saved)}catch{}}return initialSimulation()})
  useEffect(()=>{if(localTest){try{localStorage.setItem('ppm-vote-challenge-v3',JSON.stringify(sim))}catch{}}},[localTest,sim])
  const [now,setNow]=useState(Date.now)
  useEffect(()=>{if(!localTest)return;const tick=()=>{const time=Date.now();setNow(time);setSim(prev=>reconcileSimulation(prev,time))};const id=window.setInterval(tick,500);window.addEventListener('focus',tick);document.addEventListener('visibilitychange',tick);return ()=>{window.clearInterval(id);window.removeEventListener('focus',tick);document.removeEventListener('visibilitychange',tick)}},[localTest])
  const [localRating,setLocalRating]=useState<OptionalRating>(()=>{if(localTest){try{const saved=localStorage.getItem('ppm-optional-rating-v1');if(saved)return JSON.parse(saved)}catch{}}return {status:'available'}})
  useEffect(()=>{if(localTest){try{localStorage.setItem('ppm-optional-rating-v1',JSON.stringify(localRating))}catch{}}},[localTest,localRating])
  const [remote,setRemote]=useState<{optionalRating?:OptionalRating;pendingIntents?:(VoteIntent&{provider:string})[];enrolled:boolean;suspended:boolean;cycle:number;streak:number;pendingCoins:number;monthlyPaid:number;completed:{provider:string;confirmation_method:string}[];providers:{provider:string;enabled:boolean;self_claim_allowed:boolean}[]}|null>(null)
  const [achievements,setAchievements]=useState<Achievement[]>([])
  const rewardDialog=useRef<HTMLDialogElement>(null)
  const queued=useRef(new Set<string>())
  const achievement=achievements[0]
  useEffect(()=>{
    if(!achievement)return
    const node=rewardDialog.current
    if(!node?.open)node?.showModal()
    if(!achievement.test){try{localStorage.setItem(achievement.id,'1')}catch{}}
  },[achievement])
  const readAchievements=async()=>{
    const {data:{session}}=await supabase.auth.getSession()
    if(!session)return
    const {data,error}=await supabase.from('user_coin_ledger').select('id,delta,payload_json').eq('user_id',session.user.id).eq('reason','community_vote_reward').order('created_at',{ascending:false}).limit(30)
    if(error)return
    const next:Achievement[]=[]
    for(const row of (data??[]).slice().reverse()){
      const milestone=Number(row.payload_json?.milestone),coins=Number(row.delta)
      if(![2,4,7,30].includes(milestone)||!Number.isInteger(coins)||coins<=0)continue
      const id='ppm-vote-achievement:'+session.user.id+':'+row.id
      if(queued.current.has(id))continue
      try{if(localStorage.getItem(id))continue}catch{}
      queued.current.add(id)
      next.push({id,coins,milestone})
    }
    if(next.length){setAchievements(prev=>[...prev,...next]);window.dispatchEvent(new Event('coin-balance-changed'))}
  }
  const claimLocal=(name:string)=>{
    const next=claimSimulation(sim,name,Date.now())
    setSim(next)
    const coins=next.wallet-sim.wallet
    if(coins>0){const milestone=next.limitedPremiumDays>sim.limitedPremiumDays?30:next.cycle===0?7:next.cycle
      setAchievements(prev=>[...prev,{id:'test:'+next.lastCompleted+':'+milestone,coins,milestone,test:true}])}
  }
  const [remoteBusy,setRemoteBusy]=useState(false)
  const [remoteError,setRemoteError]=useState(false)
  const refreshRemote=async()=>{if(localTest)return;setRemoteError(false);try{
    const {data,error}=await supabase.functions.invoke('community-vote-claim',{body:{action:'status'}})
    if(error||data?.status!=='ok'){setRemoteError(true);return}
    const pending:Record<string,VoteIntent>={}
    for(const entry of (data.pendingIntents??[]) as (VoteIntent&{provider:string})[]){
      const name=Object.keys(providerIds).find(key=>providerIds[key]===entry.provider)
      if(name&&!pending[name])pending[name]=entry
    }
    setIntents(pending);setRemote(data)
    await readAchievements()
  }catch{setRemoteError(true)}}
  const enrollRemote=async()=>{if(localTest||remoteBusy)return;setRemoteBusy(true);setRemoteError(false);try{const {data,error}=await supabase.functions.invoke('community-vote-claim',{body:{action:'enroll',accepted:true}});if(error||data?.status!=='enrolled'){setRemoteError(true);return}await refreshRemote()}catch{setRemoteError(true)}finally{setRemoteBusy(false)}}
  const [intents,setIntents]=useState<Record<string,VoteIntent>>({})
  const [voteError,setVoteError]=useState('')
  useEffect(()=>{if(localTest)return;const id=window.setInterval(()=>setNow(Date.now()),1000);return ()=>window.clearInterval(id)},[localTest])
  const startRemote=async(name:string)=>{
    if(remoteBusy||!remote?.enrolled||remote.suspended)return
    setRemoteBusy(true);setVoteError('')
    try{
      const {data,error}=await supabase.functions.invoke('community-vote-claim',{body:{action:'start',provider:providerIds[name]}})
      if(error||data?.status!=='started')throw Error('start')
      setNow(Date.now());setIntents(prev=>({...prev,[name]:data}))
    }catch{setVoteError(c.error)}finally{setRemoteBusy(false)}
  }
  const claimRemote=async(name:string)=>{
    const intent=intents[name];if(!intent||remoteBusy)return
    setRemoteBusy(true);setVoteError('')
    try{
      const {data,error}=await supabase.functions.invoke('community-vote-claim',{body:{action:'claim',provider:providerIds[name],token:intent.token,confirmed:true}})
      if(error||!['self_confirmed','duplicate','daily_limit'].includes(data?.status))throw Error('claim')
      setIntents(prev=>{const next={...prev};delete next[name];return next})
      if(Number(data?.coin_delta)>0)window.dispatchEvent(new Event('coin-balance-changed'))
      await refreshRemote()
    }catch{setVoteError(c.error)}finally{setRemoteBusy(false)}
  }
  const optional=localTest?localRating:remote?.optionalRating
  const optionalDone=optional?.status==='completed'&&Date.parse(optional.next_at??'')>now
  const optionalPending=optional?.status==='started'&&Date.parse(optional.expires_at??'')>now
  const startOptional=async(url:string)=>{
    if(remoteBusy||optionalDone||optionalPending||(!localTest&&!remote))return
    if(!simulationOnly)window.open(url,'_blank','noopener,noreferrer')
    setNow(Date.now());setVoteError('')
    if(localTest){const time=Date.now();setLocalRating(prev=>({...prev,status:'started',token:'local',claim_after:new Date(time+30000).toISOString(),expires_at:new Date(time+1800000).toISOString()}));return}
    setRemoteBusy(true)
    try{
      const {data,error}=await supabase.functions.invoke('community-vote-claim',{body:{action:'start',provider:'onlinesportmanagers'}})
      if(error||!['started','completed'].includes(data?.status))throw Error('start')
      setRemote(prev=>prev?{...prev,optionalRating:data}:prev)
    }catch{setVoteError(c.error)}finally{setRemoteBusy(false)}
  }
  const confirmOptional=async()=>{
    if(remoteBusy||!optionalPending||!optional?.token||now<Date.parse(optional.claim_after??''))return
    setVoteError('')
    if(localTest){const time=Date.now();setLocalRating({status:'completed',confirmed_at:new Date(time).toISOString(),next_at:new Date(time+432000000).toISOString()});return}
    setRemoteBusy(true)
    try{
      const {data,error}=await supabase.functions.invoke('community-vote-claim',{body:{action:'claim',provider:'onlinesportmanagers',token:optional.token,confirmed:true}})
      if(error||data?.status!=='completed')throw Error('claim')
      setRemote(prev=>prev?{...prev,optionalRating:data}:prev)
      await refreshRemote()
    }catch{setVoteError(c.error)}finally{setRemoteBusy(false)}
  }
  const ready=!!remote&&remote.providers?.length===6
  const [knownOnly,setKnownOnly]=useState(false)
  const dialog = useRef<HTMLDialogElement>(null)
  const trigger = useRef<HTMLButtonElement>(null)
  useEffect(() => {
    const node = dialog.current
    return () => { if (node?.open) node.close() }
  }, [])
  return <>
    <button ref={trigger} data-tutorial-target="header-vote-for-us" type="button" onClick={() => {dialog.current?.showModal();void refreshRemote()}} aria-haspopup="dialog" aria-label={title} title={title} className="inline-flex items-center gap-1.5 rounded-md border border-black/25 bg-slate-900 px-2 py-1.5 text-sm font-semibold text-white hover:bg-slate-700">
      <ThumbsUp size={15} aria-hidden="true" /><span className="hidden lg:inline">{title}</span><span className="hidden" data-ppm-mobile-vote-label="true">{mobileVoteLabels[lang] || mobileVoteLabels.en}</span>
    </button>
    <dialog ref={dialog} onClose={() => trigger.current?.focus()} aria-labelledby="community-vote-title" className="m-auto max-h-[92dvh] w-[min(96vw,64rem)] overflow-auto rounded-2xl bg-slate-50 p-0 text-slate-900 shadow-2xl backdrop:bg-black/65">
      <div className="sticky top-0 z-10 flex items-center justify-between gap-3 border-b border-slate-200 bg-white px-5 py-4 sm:px-7">
        <div className="flex items-center gap-3"><span className="rounded-xl bg-yellow-400 p-3 text-slate-950"><ThumbsUp size={23}/></span><div><h2 id="community-vote-title" className="text-xl font-semibold sm:text-2xl">{title}</h2><p className="text-sm text-slate-600">{subtitle}</p></div></div>
        <button type="button" aria-label={close} title={close} onClick={() => dialog.current?.close()} className="rounded-lg border bg-white p-2 hover:bg-slate-100"><X size={20}/></button>
      </div>
      <div className="space-y-4 p-4 sm:p-7">
        <section className="rounded-xl border bg-white p-4">
          <h3 className="font-semibold">{c.heading}</h3>
          <p className="mt-1 text-sm text-slate-600">{c.rules.split(/(?<=[.!?])\s+/).slice(0,2).join(' ')} {ac[2]}</p>
          {localTest?<><p className="mt-2 text-xs text-amber-800">Local simulation only — no real Coins or Premium. OnlineSportManagers is an optional rating.</p>
          {!sim.accepted?<div className="mt-4 rounded-xl border-2 border-yellow-400 bg-yellow-50 p-4"><p className="text-sm text-slate-800">{c.consent}</p><button type="button" onClick={()=>setSim(prev=>({...prev,accepted:true}))} className="mt-3 flex min-h-12 w-full items-center justify-center gap-2 rounded-lg bg-yellow-400 px-5 py-3 text-base font-semibold text-slate-950 hover:bg-yellow-300 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900 sm:w-auto"><ThumbsUp size={19} aria-hidden="true"/>{c.accept}</button></div>:<p className="mt-3 text-sm text-green-700" role="status">{c.accepted}</p>}
          <div className="mt-3 grid grid-cols-2 gap-3 sm:grid-cols-4 text-sm">
          <div>Test wallet<div className="font-semibold">{sim.wallet} Coins</div></div><div>Pending<div className="font-semibold">{sim.pendingCoins} Coins</div></div><div>Daily progress<div className="font-semibold">{sim.events.filter(e=>e.day===new Date(now).toISOString().slice(0,10)).length} / {PROVIDERS.length}</div></div><div>Limited Premium<div className="font-semibold">{sim.limitedPremiumDays} days</div></div></div></>:remote&&ready?<div className="mt-3 space-y-2">{remote.suspended?<p role="status" className="text-sm text-amber-800">{c.suspended}</p>:remote.enrolled?<p role="status" className="text-sm text-green-700">{c.accepted}</p>:<div className="rounded-xl border-2 border-yellow-400 bg-yellow-50 p-4"><p className="text-sm">{c.consent}</p><button type="button" disabled={remoteBusy} onClick={()=>void enrollRemote()} className="mt-3 min-h-12 w-full rounded-lg bg-yellow-400 px-5 py-3 text-base font-semibold disabled:opacity-50 sm:w-auto">{c.accept}</button></div>}{remoteError&&<p role="alert" className="text-sm text-red-700">{c.retry}</p>}<div className="text-sm">{ac[4]}: {remote.monthlyPaid} Coins · {c.daily}: {remote.completed.length} / 6</div></div>:<p className="mt-2 text-sm text-amber-800">{note}</p>}
          <div className="mt-4 grid grid-cols-7 gap-1">{[1,2,3,4,5,6,7].map(day=><div key={day} className={`rounded-lg border p-2 text-center text-xs ${(localTest?sim.cycle:remote?.cycle??0)>=day?'bg-green-100 border-green-300':'bg-slate-50'}`}>{c.day} {day}<div className="mt-1">{day===2||day===4?'+3':day===7?'+4':'—'}</div></div>)}</div>
          <p className="mt-2 text-xs text-slate-600">{ac[3]}</p>
          <div className="mt-4 text-sm">{c.monthly}: {localTest?sim.streak:remote?.streak??0} / 30 {c.days}</div>
          <div className="mt-1 h-2 rounded-full bg-slate-200"><div className="h-full rounded-full bg-yellow-500" style={{width:`${(localTest?sim.streak:remote?.streak??0)/30*100}%`}}/></div>
          <p className="mt-2 text-sm">{c.total}</p>
          {localTest&&<button type="button" className="mt-2 text-xs underline" onClick={()=>{setSim(prev=>({...initialSimulation(),accepted:prev.accepted}));setLocalRating({status:'available'})}}>Reset local test progress</button>}
        </section>
        <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-blue-100 bg-white p-4">
          <div className="flex items-center gap-3"><span className="flex h-11 w-11 items-center justify-center rounded-xl bg-blue-700 text-2xl font-semibold text-white" aria-hidden="true">f</span><div><div className="font-semibold">{facebookLabel(lang)}</div><p className="text-sm text-slate-600">{d[8]}</p></div></div>
          <a href={PPM_FACEBOOK_URL} target="_blank" rel="noopener noreferrer" aria-label={facebookLabel(lang)} className="inline-flex items-center gap-2 rounded-lg bg-blue-700 px-4 py-2 text-sm font-semibold text-white hover:bg-blue-800"><Heart size={16}/><ExternalLink size={16}/></a>
        </div>
        {localTest&&<div role="status" className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950"><strong>Test rewards only.</strong> Actual game wallet remains unchanged.</div>}
        <div className="flex flex-wrap gap-2" role="group" aria-label={d[10]}>
          {[false,true].map(value=><button key={String(value)} type="button" aria-pressed={knownOnly===value} onClick={()=>setKnownOnly(value)} className={`rounded-lg border px-3 py-2 text-sm font-semibold ${knownOnly===value?'bg-slate-900 text-white':'bg-white text-slate-700'}`}>{value?d[11]:d[10]}</button>)}
        </div>
        {voteError&&<p role="alert" className="text-sm text-red-700">{voteError}</p>}
        {!localTest&&<button type="button" disabled={remoteBusy} onClick={()=>void refreshRemote()} className="rounded-lg border bg-white px-3 py-2 text-sm disabled:opacity-50">{d[9]}</button>}
        <div className="space-y-2">
          {sites.filter(([name])=>!knownOnly||hours[name]).map(([name,url])=>{
            
            const unavailable=unavailableSites.has(name)
            const provider=remote?.providers?.find(p=>p.provider===providerIds[name])
            const active=ready&&remote?.enrolled&&!remote.suspended&&!!provider&&provider.self_claim_allowed
            const completed=remote?.completed.some(e=>e.provider===providerIds[name])
            const intent=intents[name]
            const validIntent=intent&&Date.parse(intent.expires_at)>now
            const ratingOnly=name==='OnlineSportManagers'
            const rowCompleted=!unavailable&&(ratingOnly?optionalDone:localTest?sim.events.some(e=>e.provider===name&&e.day===new Date(now).toISOString().slice(0,10)):!!completed)
            const completionNext=ratingOnly&&optional?.next_at?cc[2]+' '+new Date(optional.next_at).toLocaleDateString(i18n.language,{day:'numeric',month:'short',year:'numeric'}):cc[1]
            return <article key={name} className={`grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-x-3 gap-y-2 rounded-xl border border-slate-200 px-4 py-3 shadow-sm sm:grid-cols-[auto_minmax(0,1fr)_minmax(120px,1fr)_minmax(95px,auto)_auto] ${unavailable?"bg-slate-100 opacity-60 grayscale":"bg-white"}`}>
              <SiteIcon url={url} name={name}/>
              <div className="min-w-0"><h3 className="font-semibold break-words">{name}</h3><div className="text-xs text-slate-600">{(votingInstructions[lang] || votingInstructions.en)[votingMode[name]==='direct'?0:votingMode[name]==='listing'?2:1]}</div><div className="text-xs text-slate-500">{unavailable?(name==='Web Game Charts'?publication[0]:publication[1]):ratingOnly?<>{publication[3]} · {selfConfirmation[lang]||selfConfirmation.en}{optional?.confirmed_at&&<div>{rc[1]}: {new Date(optional.confirmed_at).toLocaleDateString(i18n.language)}</div>}</>:localTest ? "Local test · one completion per UTC day" : provider?.self_claim_allowed ? (selfConfirmation[lang]||selfConfirmation.en) : d[4]}</div></div>
              {rowCompleted?<VoteCompleted label={ratingOnly?rc[0]:c.completed} thanks={cc[0]} next={completionNext}/>:unavailable?<button type="button" disabled className="col-start-3 row-start-1 rounded-lg bg-slate-200 px-3 py-2 text-sm text-slate-500 sm:col-start-5">{publication[2]}</button>:ratingOnly?<div className="col-start-3 row-start-1 sm:col-start-4 sm:col-span-2 sm:justify-self-end">{optionalPending?<button type="button" disabled={remoteBusy||now<Date.parse(optional?.claim_after??'')} onClick={()=>void confirmOptional()} className={`rounded-lg px-3 py-2 text-sm font-medium disabled:opacity-50 ${now<Date.parse(optional?.claim_after??'')?'bg-yellow-400 text-slate-950':'bg-green-600 text-white hover:bg-green-700'}`}>{now<Date.parse(optional?.claim_after??'')?Math.ceil((Date.parse(optional?.claim_after??'')-now)/1000)+'s':<span className="inline-flex items-center gap-1.5"><Check size={17}/>{c.confirm}</span>}</button>:<button type="button" disabled={remoteBusy||(!localTest&&!remote)} onClick={()=>void startOptional(url)} className="rounded-lg bg-yellow-400 px-3 py-2 text-sm text-slate-950 hover:bg-yellow-300 disabled:opacity-50">{c.start}</button>}</div>:localTest ? <div className="col-start-3 row-start-1 sm:col-start-5">{sim.pending[name]!==undefined&&now-sim.pending[name]<1800000?<button type="button" disabled={now-sim.pending[name]<30000} onClick={()=>claimLocal(name)} className={`rounded-lg px-3 py-2 text-sm font-semibold disabled:opacity-50 ${now-sim.pending[name]<30000?'bg-yellow-400 text-slate-950':'bg-green-600 text-white hover:bg-green-700'}`}>{now-sim.pending[name]<30000?Math.ceil((30000-now+sim.pending[name])/1000)+'s':<span className="inline-flex items-center gap-1.5"><Check size={17}/>{c.confirm}</span>}</button>:simulationOnly?<button type="button" disabled={!sim.accepted} onClick={()=>setSim(prev=>startSimulation(prev,name,Date.now()))} className="rounded-lg bg-yellow-400 px-3 py-2 text-sm font-semibold">Simulate vote</button>:<a href={url} target="_blank" rel="noopener" onClick={e=>{if(!sim.accepted){e.preventDefault();return}const time=Date.now();setNow(time);setSim(prev=>startSimulation(prev,name,time))}} className="inline-flex items-center gap-2 rounded-lg bg-yellow-400 px-3 py-2 text-sm font-semibold">{d[5]}<ExternalLink size={15}/></a>}</div> : active?<div className="col-start-3 row-start-1 space-y-1 sm:col-start-5">{validIntent?<button type="button" disabled={remoteBusy||now<Date.parse(intent.claim_after)} onClick={()=>void claimRemote(name)} className={`rounded-lg px-3 py-2 text-sm font-medium disabled:opacity-50 ${now<Date.parse(intent.claim_after)?'bg-yellow-400 text-slate-950':'bg-green-600 text-white hover:bg-green-700'}`}>{now<Date.parse(intent.claim_after)?Math.ceil((Date.parse(intent.claim_after)-now)/1000)+'s':<span className="inline-flex items-center gap-1.5"><Check size={17}/>{c.confirm}</span>}</button>:<button type="button" disabled={remoteBusy} onClick={()=>{window.open(url,'_blank','noopener,noreferrer');void startRemote(name)}} className="rounded-lg bg-yellow-400 px-3 py-2 text-sm disabled:opacity-50">{c.start}</button>}</div> : <a href={url} target="_blank" rel="noopener" className="col-start-3 row-start-1 flex items-center justify-center gap-2 rounded-lg bg-yellow-400 px-3 py-2 text-sm font-semibold text-slate-950 hover:bg-yellow-300 sm:col-start-5"><span>{d[5]}</span><ExternalLink size={15}/></a>}
              <div className="col-start-2 text-xs text-slate-600 sm:col-start-3 sm:row-start-1"><span className="inline-flex items-center gap-1"><Clock size={14}/>{!unavailable&&!ratingOnly?c.dailyLimit:ratingOnly?c.cooldown:d[1]}</span>{!unavailable&&!ratingOnly?<div className="mt-1">{c.cooldown}</div>:null}</div>
              {!ratingOnly&&!rowCompleted&&<div className="col-start-3 text-right sm:col-start-4 sm:row-start-1"><div className="text-xs text-slate-600">{d[0]}</div><div className="text-sm font-semibold text-amber-800">{unavailable?'—':'Challenge'}</div></div>}
            </article>
          })}
        </div>
        {localTest&&<section className="rounded-xl border bg-white p-4"><h3 className="font-semibold">Simulated challenge history</h3>{sim.history.slice().reverse().map((e,i)=><p key={i} className="border-t py-2 text-sm">{e.day} · {e.message}</p>)}{sim.events.slice().reverse().map(e=><div key={e.provider+e.day} className="flex justify-between border-t py-2 text-sm"><span>{e.provider} · {e.day}</span><span>Self-confirmed test</span></div>)}</section>}
      </div>
    </dialog>
    <dialog ref={rewardDialog} onClose={()=>setAchievements(prev=>prev.slice(1))} aria-labelledby="vote-achievement-title" className="m-auto w-[min(92vw,28rem)] rounded-2xl bg-white p-6 text-center text-slate-900 shadow-2xl backdrop:bg-black/65">
      {achievement&&<div className="space-y-4"><div className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-yellow-100 text-amber-700"><Trophy size={34} aria-hidden="true"/></div><h2 id="vote-achievement-title" className="text-2xl font-semibold">{ac[0]}</h2><p className="text-sm text-slate-600">{c.heading} · {c.day} {achievement.milestone}</p><p className="text-3xl font-semibold text-amber-700">+{achievement.coins} Coins</p><p>{achievement.test?ac[7]:ac[1]}</p>{achievement.milestone===30&&<p className="text-sm font-medium">{ac[5]}</p>}<button autoFocus type="button" className="w-full rounded-lg bg-slate-900 px-4 py-3 font-semibold text-white" onClick={()=>rewardDialog.current?.close()}>{ac[6]}</button></div>}
    </dialog>
  </>
}
