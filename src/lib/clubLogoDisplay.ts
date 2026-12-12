import { supabase } from './supabase'

// Shared resolver for default, uploaded and customized club logos.
const KNOWN_BUCKETS = new Set(['club-logos', 'club-assets', 'Admin Staff'])

function decoded(value: string): string {
  try { return decodeURIComponent(value) } catch { return value }
}

export function resolveClubLogoDisplayUrl(logoPath?: string | null): string | null {
  const value = typeof logoPath === 'string' ? logoPath.trim() : ''
  if (!value) return null
  if (/^http:\/\//i.test(value)) return 'https://' + value.slice(7)
  if (/^(https:\/\/|data:image\/|blob:)/i.test(value)) return value
  if (value.startsWith('//')) return 'https:' + value

  const storageMatch = value.match(/\/storage\/v1\/object\/public\/([^/?#]+)\/([^?#]+)/i)
  if (storageMatch) {
    return supabase.storage.from(decoded(storageMatch[1])).getPublicUrl(decoded(storageMatch[2])).data?.publicUrl ?? null
  }

  const cleanValue = value.replace(/^public\//i, '').replace(/^\/+/, '')
  const [first, ...rest] = cleanValue.split('/')
  const bucket = decoded(first)
  if (KNOWN_BUCKETS.has(bucket) && rest.length) {
    return supabase.storage.from(bucket).getPublicUrl(decoded(rest.join('/'))).data?.publicUrl ?? null
  }
  return supabase.storage.from('club-logos').getPublicUrl(cleanValue).data?.publicUrl ?? null
}
