import { supabase } from './supabase'

// Shared resolver for default, uploaded and customized club logos.
export function resolveClubLogoDisplayUrl(logoPath?: string | null): string | null {
  const value = typeof logoPath === 'string' ? logoPath.trim() : ''
  if (!value) return null

  if (
    value.startsWith('http://') ||
    value.startsWith('https://') ||
    value.startsWith('data:') ||
    value.startsWith('blob:')
  ) {
    return value
  }

  if (value.startsWith('//')) {
    return `https:${value}`
  }

  const publicStorageMatch = value.match(
    /\/storage\/v1\/object\/public\/([^/?#]+)\/([^?#]+)/i
  )

  if (publicStorageMatch) {
    const bucket = decodeURIComponent(publicStorageMatch[1])
    const path = decodeURIComponent(publicStorageMatch[2])
    const { data } = supabase.storage.from(bucket).getPublicUrl(path)
    return data?.publicUrl ?? null
  }

  const cleanValue = value
    .replace(/^public\//i, '')
    .replace(/^\/+/, '')

  // Create Club / Customize Team persist normal uploaded/generated logos
  // as paths inside the club-logos bucket.
  const { data } = supabase.storage.from('club-logos').getPublicUrl(cleanValue)
  return data?.publicUrl ?? null
}

