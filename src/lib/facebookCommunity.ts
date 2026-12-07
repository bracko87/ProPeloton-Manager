export const PPM_FACEBOOK_URL = 'https://www.facebook.com/ProPelotonManager'
export const facebookLabels: Record<string,string> = {
  "en": "Follow us on Facebook",
  "de": "Folge uns auf Facebook",
  "sr-Latn": "Prati nas na Facebooku",
  "hr": "Pratite nas na Facebooku",
  "es": "Síguenos en Facebook",
  "it": "Seguici su Facebook",
  "fr": "Suivez-nous sur Facebook",
  "ru": "Следите за нами в Facebook"
}
export function facebookLabel(locale?: string): string {
  const normalized = (locale || 'en').toLowerCase().split('-')[0]
  return facebookLabels[normalized === 'sr' ? 'sr-Latn' : normalized] || facebookLabels.en
}
