import { createClient } from 'npm:@supabase/supabase-js@2.95.0'
import { corsHeaders as sdkCorsHeaders } from 'npm:@supabase/supabase-js@2.95.0/cors'

const corsHeaders = { ...sdkCorsHeaders, 'Access-Control-Allow-Methods': 'POST, OPTIONS' }
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const isUuid = (v: unknown): v is string => typeof v === 'string' && uuid.test(v)

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { status: 200, headers: corsHeaders })
  if (req.method !== 'POST') return json({ ok: false, error: 'Method not allowed' }, 405)
  try {
    const auth = req.headers.get('Authorization') ?? ''
    if (!/^Bearer\s+\S+$/i.test(auth)) return json({ ok: false, error: 'Not authenticated' }, 401)
    const url = Deno.env.get('SUPABASE_URL')
    const key = Deno.env.get('SUPABASE_ANON_KEY')
    if (!url || !key) return json({ ok: false, error: 'Equipment service not configured' }, 500)
    const supabase = createClient(url, key, {
      global: { headers: { Authorization: auth } },
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const { data: userData, error: userError } = await supabase.auth.getUser(auth.replace(/^Bearer\s+/i, ''))
    if (userError || !userData.user) return json({ ok: false, error: 'Not authenticated' }, 401)
    let body: Record<string, unknown>
    try {
      body = await req.json()
      if (!body || typeof body !== 'object' || Array.isArray(body)) throw new Error('Invalid body')
    } catch {
      return json({ ok: false, error: 'Invalid JSON body' }, 400)
    }
    const clubId = body.clubId ?? body.club_id ?? body.p_club_id
    if (!isUuid(clubId)) return json({ ok: false, error: 'Valid clubId is required' }, 400)
    const args: Record<string, string | null> = { p_club_id: clubId }
    for (const slot of ['frame', 'wheelset', 'tires', 'groupset', 'helmet', 'shoes']) {
      const value = body[slot + 'ItemId'] ?? body[slot + '_item_id'] ?? body['p_' + slot + '_item_id'] ?? null
      if (value !== null && !isUuid(value)) return json({ ok: false, error: 'Invalid equipment ID: ' + slot }, 400)
      args['p_' + slot + '_item_id'] = value
    }
    const { data, error } = await supabase.rpc('equipment_save_default_setup', args)
    if (error) {
      const denied = error.code === '42501' || /club access denied|not authenticated|not authorized/i.test(error.message)
      return json({ ok: false, error: error.message }, denied ? 403 : 400)
    }
    if (!data || data.ok !== true) return json({ ok: false, error: 'Equipment action was not confirmed' }, 500)
    return json(data)
  } catch (error) {
    console.error('equipment-save-default-setup failed', error)
    return json({ ok: false, error: 'Unexpected equipment service error' }, 500)
  }
})
