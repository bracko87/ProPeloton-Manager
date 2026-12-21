/**
 * Production ordinary login remains memory-only. Loopback development builds
 * retain authenticated sessions in tab-scoped storage across reloads.
 * OAuth PKCE has to survive a full-page redirect; persist ONLY the
 * short-lived code verifier in tab-scoped sessionStorage, never the session,
 * access token or refresh token. Guests use their separate protected storage.
 */
const pending = new Map<string, string>()

function verifierKey(key: string): boolean {
  // Supabase may suffix the verifier key with a per-flow ID.
  return key.includes('-code-verifier')
}

function shouldPersist(key: string): boolean {
  return verifierKey(key) || (import.meta.env.DEV === true && typeof window !== 'undefined' && ['localhost', '127.0.0.1'].includes(window.location.hostname))
}

function verifierStorage(): Storage | null {
  try { return typeof window === 'undefined' ? null : window.sessionStorage } catch { return null }
}

export const regularAuthStorage = {
  getItem(key: string): string | null {
    if (shouldPersist(key)) {
      try { return verifierStorage()?.getItem(key) ?? pending.get(key) ?? null } catch { /* use memory */ }
    }
    return pending.get(key) ?? null
  },
  setItem(key: string, value: string): void {
    pending.set(key, value)
    if (shouldPersist(key)) {
      try { verifierStorage()?.setItem(key, value) } catch { /* still memory-only */ }
    }
  },
  removeItem(key: string): void {
    pending.delete(key)
    if (shouldPersist(key)) {
      try { verifierStorage()?.removeItem(key) } catch { /* no persistent verifier */ }
    }
  },
}
