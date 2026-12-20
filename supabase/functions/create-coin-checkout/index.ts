// supabase/functions/create-coin-checkout/index.ts
import { serve } from "https://deno.land/std@0.224.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import Stripe from "https://esm.sh/stripe@14.25.0?target=deno"

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, {
  apiVersion: "2024-06-20",
})

const SITE_URL = Deno.env.get("SITE_URL") || "http://localhost:5173"

function corsHeaders(origin: string | null) {
  // You can restrict this later to your domain instead of "*"
  return {
    "Access-Control-Allow-Origin": origin ?? "*",
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  }
}

function json(obj: unknown, status = 200, origin: string | null = null) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { ...corsHeaders(origin), "Content-Type": "application/json" },
  })
}

serve(async (req) => {
  const origin = req.headers.get("origin")

  try {
    // CORS preflight
    if (req.method === "OPTIONS") {
      return new Response("ok", { headers: corsHeaders(origin) })
    }

    if (req.method !== "POST") {
      return new Response("Method Not Allowed", { status: 405, headers: corsHeaders(origin) })
    }

    const authHeader = req.headers.get("Authorization")
    if (!authHeader?.startsWith("Bearer ")) {
      return json({ error: "Missing Authorization Bearer token" }, 401, origin)
    }

    const token = authHeader.replace("Bearer ", "").trim()

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!

    // Validate the user using the token
    const supabaseUser = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: `Bearer ${token}` } },
    })

    const { data: userRes, error: userErr } = await supabaseUser.auth.getUser()
    if (userErr || !userRes?.user) {
      return json({ error: "Invalid session token" }, 401, origin)
    }

    // SATURN: a linked identity is not permanent until conversion is finalized.
    if (userRes.user.is_anonymous !== false) return json({ error: "Complete registration first" }, 403, origin)
    const { data: trial, error: trialError } = await supabaseUser
      .from("saturn_test_accounts_v1").select("converted_at").eq("user_id", userRes.user.id).maybeSingle()
    if (trialError || (trial && !trial.converted_at)) {
      return json({ error: "Complete registration before paid services" }, 403, origin)
    }

    const userId = userRes.user.id

    const body = await req.json().catch(() => ({}))
    const packageCode = String(body.package_code || "")
    if (!packageCode) return json({ error: "package_code is required" }, 400, origin)

    // Source of truth: package from DB
    const { data: pkg, error: pkgErr } = await supabaseUser
      .from("coin_packages")
      .select("code, coins, price_cents, currency, provider_price_id, active")
      .eq("code", packageCode)
      .eq("active", true)
      .single()

    if (pkgErr || !pkg) return json({ error: "Package not found" }, 404, origin)

    const admin = createClient(supabaseUrl, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!)
    const now = new Date()
    const { data: campaign, error: campaignError } = await admin
      .from("studio_promotional_campaigns").select("campaign_key,ends_at,coin_discount_percent")
      .eq("campaign_key", "winter-nations-2026").eq("enabled", true)
      .lte("starts_at", now.toISOString()).gt("ends_at", now.toISOString()).maybeSingle()
    if (campaignError) return json({ error: "Campaign configuration unavailable" }, 503, origin)
    let discountedAmount: number | null = null
    let expiresAt: number | undefined
    if (campaign) {
      const { data: offer, error: offerError } = await admin
        .from("studio_campaign_payment_offers").select("discount_percent,enabled")
        .eq("campaign_key", campaign.campaign_key).eq("offer_code", "coin_packs").single()
      if (offerError || !offer?.enabled || offer.discount_percent !== 20 ||
          campaign.coin_discount_percent !== 20 ||
          Deno.env.get("WINTER_COIN_FULFILLMENT_READY") !== "true") {
        return json({ error: "Promotional checkout not ready" }, 503, origin)
      }
      const regular = Number(pkg.price_cents)
      if (!Number.isSafeInteger(regular) || regular <= 0 || String(pkg.currency).toUpperCase() !== "EUR")
        return json({ error: "Invalid package price" }, 503, origin)
      discountedAmount = Math.round(regular * 0.8)
      const nowSeconds = Math.floor(now.getTime() / 1000)
      expiresAt = Math.min(Math.floor(Date.parse(campaign.ends_at) / 1000), nowSeconds + 3600)
      if (expiresAt - nowSeconds < 1860)
        return json({ error: "Promotion checkout closing" }, 409, origin)
    }

    const lineItem = pkg.provider_price_id && discountedAmount === null
      ? { price: pkg.provider_price_id, quantity: 1 }
      : {
          price_data: {
            currency: String(pkg.currency || "EUR").toLowerCase(),
            unit_amount: discountedAmount ?? Number(pkg.price_cents),
            product_data: {
              name: `◎ ${pkg.coins} Coins`,
              metadata: {
                package_code: pkg.code,
                coins: String(pkg.coins),
              },
            },
          },
          quantity: 1,
        }

    const successUrl = `${SITE_URL}/#/dashboard/overview?purchase=success`
    const cancelUrl = `${SITE_URL}/#/dashboard/pro?purchase=cancel`

    const session = await stripe.checkout.sessions.create({
      mode: "payment",
      ...(expiresAt ? { expires_at: expiresAt } : {}),
      line_items: [lineItem],
      success_url: successUrl,
      cancel_url: cancelUrl,
      client_reference_id: userId,
      metadata: {
        ...(discountedAmount !== null ? { campaign_key: "winter-nations-2026", authorized_amount_cents: String(discountedAmount), regular_amount_cents: String(pkg.price_cents) } : {}),
        user_id: userId,
        package_code: pkg.code,
        coins: String(pkg.coins),
      },
    })

    if (discountedAmount !== null && (session.amount_total !== discountedAmount || session.currency !== "eur" || !session.url)) {
      if (session.status === "open") await stripe.checkout.sessions.expire(session.id)
      return json({ error: "Promotional amount mismatch" }, 503, origin)
    }
    if (discountedAmount !== null) {
      const { error: authorizationError } = await admin
        .from("studio_coin_checkout_authorizations")
        .insert({
          stripe_checkout_session_id: session.id,
          user_id: userId,
          campaign_key: "winter-nations-2026",
          package_code: pkg.code,
          coins: Number(pkg.coins),
          regular_amount_cents: Number(pkg.price_cents),
          authorized_amount_cents: discountedAmount,
          currency: "EUR",
          expires_at: new Date(session.expires_at * 1000).toISOString(),
        })
      if (authorizationError) {
        if (session.status === "open") await stripe.checkout.sessions.expire(session.id)
        return json({ error: "Promotional authorization unavailable" }, 503, origin)
      }
    }
    return json({ url: session.url }, 200, origin)
  } catch (e) {
    console.error(e)
    return json({ error: "Server error" }, 500, origin)
  }
})