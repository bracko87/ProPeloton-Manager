import type { ManualSection } from './Manual'
import { revisedManualSections } from './manualEnglishRevision'
import de from '../../i18n/locales/de/manualRevision.json'
import es from '../../i18n/locales/es/manualRevision.json'
import fr from '../../i18n/locales/fr/manualRevision.json'
import it from '../../i18n/locales/it/manualRevision.json'
import hr from '../../i18n/locales/hr/manualRevision.json'
import sr from '../../i18n/locales/sr-Latn/manualRevision.json'
import ru from '../../i18n/locales/ru/manualRevision.json'

const sourceCommit = '05d3c571834129147077695ec3900ac0b226d92a'
const revisions = { de, es, fr, it, hr, 'sr-Latn': sr, ru }
type RevisionLanguage = 'en' | keyof typeof revisions

export const MANUAL_PREVIEW_LABELS: Record<RevisionLanguage, string> = {
  en: 'English manual — full-width reading preview v3',
  de: 'Handbuch — lokale Übersetzungsvorschau',
  es: 'Manual — vista previa local de la traducción',
  fr: 'Manuel — aperçu local de la traduction',
  it: 'Manuale — anteprima locale della traduzione',
  hr: 'Priručnik — lokalni pregled prijevoda',
  'sr-Latn': 'Priručnik — lokalni pregled prevoda',
  ru: 'Руководство — локальный предварительный просмотр перевода',
}

export function normalizeManualRevisionLanguage(language: string | undefined): RevisionLanguage {
  const base = (language ?? 'en').toLowerCase().split('-')[0]
  if (base === 'sr') return 'sr-Latn'
  if (base === 'en' || base === 'de' || base === 'es' || base === 'fr' || base === 'it' || base === 'hr' || base === 'ru') return base
  return 'en'
}

export function getLocalizedManualRevision(language: RevisionLanguage): ManualSection[] | undefined {
  if (language === 'en') return revisedManualSections
  const revision = revisions[language]
  if (revision.sourceCommit !== sourceCommit || revision.sections.length !== revisedManualSections.length) return undefined
  const sections: ManualSection[] = revision.sections
  for (let i = 0; i < sections.length; i++) {
    const source = revisedManualSections[i], section = sections[i]
    if (section.id !== source.id ||
      section.details.length !== source.details.length ||
      (section.facts?.length ?? 0) !== (source.facts?.length ?? 0) ||
      (section.tips?.length ?? 0) !== (source.tips?.length ?? 0) ||
      (section.relatedLinks?.length ?? 0) !== (source.relatedLinks?.length ?? 0) ||
      section.relatedLinks?.some((link, j) => link.to !== source.relatedLinks?.[j]?.to)) return undefined
  }
  // The canonical category ID drives filtering in every language; the page
  // translates its visible label using the existing categories namespace.
  return sections.map((section, i) => ({ ...section, category: revisedManualSections[i].category }))
}
