import { serve } from 'https://deno.land/std@0.224.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

type EmailQueueRow = {
  id: string
  user_id: string
  club_id: string | null
  email_type: string
  recipient_email: string
  recipient_name: string | null
  subject: string
  body_text: string
  body_html: string | null
  status: string
  attempts: number
}

type SendEmailResult = {
  ok: boolean
  providerId?: string
  error?: string
}

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-inactivity-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body, null, 2), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json',
    },
  })
}

function getBearerToken(authorizationHeader: string): string {
  const trimmed = authorizationHeader.trim()

  if (!trimmed.toLowerCase().startsWith('bearer ')) {
    return ''
  }

  return trimmed.slice(7).trim()
}

function decodeJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const parts = token.split('.')
    if (parts.length < 2) return null

    const base64Url = parts[1]
    const base64 = base64Url.replace(/-/g, '+').replace(/_/g, '/')
    const padded = base64.padEnd(base64.length + ((4 - (base64.length % 4)) % 4), '=')

    return JSON.parse(atob(padded)) as Record<string, unknown>
  } catch {
    return null
  }
}

function isRequestAuthorized(req: Request): {
  authorized: boolean
  debug: Record<string, unknown>
} {
  const cronSecret = Deno.env.get('INACTIVITY_CRON_SECRET')?.trim() ?? ''

  const inactivitySecretHeader = req.headers.get('x-inactivity-secret')?.trim() ?? ''
  const authorizationHeader = req.headers.get('Authorization')?.trim() ?? ''
  const bearerToken = getBearerToken(authorizationHeader)

  const bearerPayload = decodeJwtPayload(bearerToken)
  const bearerRole = typeof bearerPayload?.role === 'string' ? bearerPayload.role : null

  const authorizedByCustomSecret =
    cronSecret.length > 0 &&
    (inactivitySecretHeader === cronSecret || bearerToken === cronSecret)

  // This allows the Supabase Dashboard "Test function" panel to work.
  // The Dashboard call often arrives with a verified Supabase service_role JWT in Authorization.
  const authorizedBySupabaseServiceRole = bearerRole === 'service_role'

  const authorized = authorizedByCustomSecret || authorizedBySupabaseServiceRole

  return {
    authorized,
    debug: {
      cronSecretConfigured: cronSecret.length > 0,
      xInactivitySecretReceived: inactivitySecretHeader.length > 0,
      authorizationBearerReceived: bearerToken.length > 0,
      authorizationBearerLooksLikeJwt: bearerToken.split('.').length === 3,
      authorizationBearerRole: bearerRole,
      xInactivitySecretLength: inactivitySecretHeader.length,
      authorizationBearerLength: bearerToken.length,
      cronSecretLength: cronSecret.length,
      authorizedByCustomSecret,
      authorizedBySupabaseServiceRole,
    },
  }
}

async function sendWithResend(row: EmailQueueRow): Promise<SendEmailResult> {
  const resendApiKey = Deno.env.get('RESEND_API_KEY')?.trim()
  const emailFrom =
    Deno.env.get('EMAIL_FROM')?.trim() ??
    'ProPeloton Manager <no-reply@propelotonmanager.com>'

  if (!resendApiKey) {
    return {
      ok: false,
      error: 'Missing RESEND_API_KEY',
    }
  }

  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${resendApiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      from: emailFrom,
      to: [row.recipient_email],
      subject: row.subject,
      text: row.body_text,
      html: row.body_html ?? undefined,
      tags: [
        {
          name: 'source',
          value: 'team-inactivity',
        },
        {
          name: 'email_type',
          value: row.email_type,
        },
      ],
    }),
  })

  const payload = await response.json().catch(() => null)

  if (!response.ok) {
    return {
      ok: false,
      error:
        typeof payload?.message === 'string'
          ? payload.message
          : `Resend failed with HTTP ${response.status}`,
    }
  }

  return {
    ok: true,
    providerId: typeof payload?.id === 'string' ? payload.id : undefined,
  }
}

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  if (req.method !== 'POST') {
    return jsonResponse({ ok: false, error: 'Method not allowed' }, 405)
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse(
      {
        ok: false,
        error: 'Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY',
      },
      500,
    )
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  })

  // JWT verification remains enabled at the gateway. A scoped Vault credential
  // is validated through a service-role-only RPC; the old environment secret
  // and verified service-role calls remain compatible during migration.
  const authCheck = isRequestAuthorized(req)
  let authorized = authCheck.authorized
  const cronCredential = req.headers.get('x-inactivity-secret')?.trim() ?? ''
  if (!authorized && cronCredential.length === 64) {
    const { data: valid, error } = await supabase.rpc(
      'ppm_validate_inactivity_cron_secret_v2', { p_secret: cronCredential },
    )
    if (error) {
      console.error('Inactivity credential validation failed', error.code)
      return jsonResponse({ ok: false, error: 'Authorization service unavailable' }, 503)
    }
    authorized = valid === true
  }
  if (!authorized) {
    console.warn('process-team-inactivity unauthorized request')
    return jsonResponse({ ok: false, error: 'Unauthorized' }, 401)
  }

  const summary = {
    inactivityProcessedRows: 0,
    queuedRows: 0,
    pendingEmailsFound: 0,
    sentEmails: 0,
    failedEmails: 0,
    errors: [] as string[],
  }

  try {
    const { data: processedRows, error: processError } = await supabase.rpc(
      'process_user_team_inactivity_v1',
      {
        p_dry_run: false,
      },
    )

    if (processError) {
      throw new Error(`process_user_team_inactivity_v1 failed: ${processError.message}`)
    }

    summary.inactivityProcessedRows = Array.isArray(processedRows) ? processedRows.length : 0

    const { data: queuedRows, error: queueError } = await supabase.rpc(
      'queue_team_inactivity_emails_v1',
    )

    if (queueError) {
      throw new Error(`queue_team_inactivity_emails_v1 failed: ${queueError.message}`)
    }

    summary.queuedRows = Array.isArray(queuedRows) ? queuedRows.length : 0

    const { data: pendingEmails, error: pendingError } = await supabase
      .from('game_email_queue')
      .select(
        'id, user_id, club_id, email_type, recipient_email, recipient_name, subject, body_text, body_html, status, attempts',
      )
      .eq('status', 'pending')
      .in('email_type', [
        'team_inactivity_warning_25_days',
        'team_inactive_30_days',
        'team_season_end_removal_pending_90_days',
      ])
      .lt('attempts', 5)
      .order('queued_at', { ascending: true })
      .limit(50)

    if (pendingError) {
      throw new Error(`Loading pending emails failed: ${pendingError.message}`)
    }

    const emails = (pendingEmails ?? []) as EmailQueueRow[]
    summary.pendingEmailsFound = emails.length

    for (const email of emails) {
      const { error: markSendingError } = await supabase
        .from('game_email_queue')
        .update({
          status: 'sending',
          attempts: email.attempts + 1,
          last_error: null,
        })
        .eq('id', email.id)
        .eq('status', 'pending')

      if (markSendingError) {
        summary.failedEmails += 1
        summary.errors.push(
          `Could not mark email ${email.id} as sending: ${markSendingError.message}`,
        )
        continue
      }

      const sendResult = await sendWithResend(email)

      if (sendResult.ok) {
        const sentAt = new Date().toISOString()

        const { error: sentUpdateError } = await supabase
          .from('game_email_queue')
          .update({
            status: 'sent',
            sent_at: sentAt,
            last_error: null,
            metadata: {
              provider: 'resend',
              provider_id: sendResult.providerId ?? null,
              sent_by: 'process-team-inactivity',
              sent_at: sentAt,
            },
          })
          .eq('id', email.id)

        if (sentUpdateError) {
          summary.failedEmails += 1
          summary.errors.push(
            `Email ${email.id} sent but DB update failed: ${sentUpdateError.message}`,
          )
        } else {
          summary.sentEmails += 1
        }
      } else {
        const nextStatus = email.attempts + 1 >= 5 ? 'failed' : 'pending'

        const { error: failedUpdateError } = await supabase
          .from('game_email_queue')
          .update({
            status: nextStatus,
            last_error: sendResult.error ?? 'Unknown email send error',
          })
          .eq('id', email.id)

        if (failedUpdateError) {
          summary.errors.push(
            `Could not update failed email ${email.id}: ${failedUpdateError.message}`,
          )
        }

        summary.failedEmails += 1
      }
    }

    return jsonResponse({
      ok: true,
      status: 'completed',
      summary,
    })
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error)

    return jsonResponse(
      {
        ok: false,
        status: 'failed',
        error: message,
        summary,
      },
      500,
    )
  }
})