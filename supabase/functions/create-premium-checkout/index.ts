// supabase/functions/create-premium-checkout/index.ts

import { serve } from "https://deno.land/std@0.224.0/http/server.ts"
import { createClient } from "npm:@supabase/supabase-js@2"
import Stripe from "npm:stripe@22"

function requireEnv(name: string): string {
  const value = Deno.env.get(name)

  if (!value) {
    throw new Error(`Missing required env var: ${name}`)
  }

  return value
}

const stripe = new Stripe(requireEnv("STRIPE_SECRET_KEY"))

const SITE_URL = (
  Deno.env.get("SITE_URL") || "http://localhost:5173"
).replace(/\/+$/, "")

function corsHeaders(origin: string | null): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": origin ?? "*",
    "Access-Control-Allow-Headers":
      "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  }
}

function json(
  body: unknown,
  status = 200,
  origin: string | null = null,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders(origin),
      "Content-Type": "application/json; charset=utf-8",
    },
  })
}

function blocksNewSubscription(status: string | null): boolean {
  return [
    "trialing",
    "active",
    "past_due",
    "unpaid",
    "incomplete",
    "paused",
  ].includes(status ?? "")
}

serve(async req => {
  const origin = req.headers.get("origin")

  try {
    if (req.method === "OPTIONS") {
      return new Response("ok", {
        headers: corsHeaders(origin),
      })
    }

    if (req.method !== "POST") {
      return json(
        { error: "Method Not Allowed" },
        405,
        origin,
      )
    }

    const authHeader = req.headers.get("Authorization")

    if (!authHeader?.startsWith("Bearer ")) {
      return json(
        { error: "Missing Authorization Bearer token" },
        401,
        origin,
      )
    }

    const token = authHeader
      .replace("Bearer ", "")
      .trim()

    const supabaseUser = createClient(
      requireEnv("SUPABASE_URL"),
      requireEnv("SUPABASE_ANON_KEY"),
      {
        global: {
          headers: {
            Authorization: `Bearer ${token}`,
          },
        },
      },
    )

    const {
      data: { user },
      error: userError,
    } = await supabaseUser.auth.getUser(token)

    if (userError || !user) {
      console.error(
        "Failed authenticating Premium checkout user:",
        userError,
      )

      return json(
        { error: "Invalid session token" },
        401,
        origin,
      )
    }

    const body = await req
      .json()
      .catch(() => ({}))

    const planCode = String(
      body.plan_code || "premium_monthly",
    ).trim()

    if (!["premium_monthly", "premium_quarterly", "premium_half_yearly", "premium_yearly"].includes(planCode)) {
      return json(
        { error: "Unsupported Premium plan" },
        400,
        origin,
      )
    }

    // SATURN: a linked identity is not permanent until conversion is finalized.
    if (user.is_anonymous !== false) return json({ error: "Complete registration first" }, 403, origin)
    const { data: trial, error: trialError } = await supabaseUser
      .from("saturn_test_accounts_v1").select("converted_at").eq("user_id", user.id).maybeSingle()
    if (trialError || (trial && !trial.converted_at)) {
      return json({ error: "Complete registration before paid services" }, 403, origin)
    }

    const {
      data: plan,
      error: planError,
    } = await supabaseUser
      .from("premium_plans")
      .select(
        [
          "code",
          "name",
          "price_cents",
          "currency",
          "interval_unit",
          "interval_count",
          "coins_per_paid_invoice",
          "provider_product_id",
          "provider_price_id",
          "active",
        ].join(","),
      )
      .eq("code", planCode)
      .eq("active", true)
      .maybeSingle()

    if (planError) {
      console.error(
        "Failed loading Premium plan:",
        planError,
      )

      return json(
        { error: "Could not load Premium plan" },
        500,
        origin,
      )
    }

    if (!plan) {
      return json(
        { error: "Premium plan is not available" },
        404,
        origin,
      )
    }

    const priceId = String(
      plan.provider_price_id || "",
    ).trim()

    const productId = String(
      plan.provider_product_id || "",
    ).trim()

    if (
      !priceId.startsWith("price_") ||
      priceId.includes("REPLACE_ME") ||
      !productId.startsWith("prod_") ||
      productId.includes("REPLACE_ME")
    ) {
      return json(
        {
          error:
            "Premium checkout is temporarily unavailable because Stripe configuration is incomplete.",
        },
        503,
        origin,
      )
    }

    const stripePrice = await stripe.prices.retrieve(
      priceId,
    )

    const stripeProductId =
      typeof stripePrice.product === "string"
        ? stripePrice.product
        : stripePrice.product.id

    const priceMatchesPlan =
      stripePrice.active &&
      stripePrice.type === "recurring" &&
      stripePrice.unit_amount ===
        Number(plan.price_cents) &&
      stripePrice.currency.toLowerCase() ===
        String(plan.currency).toLowerCase() &&
      stripePrice.recurring?.interval ===
        plan.interval_unit &&
      stripePrice.recurring?.interval_count ===
        Number(plan.interval_count) &&
      stripeProductId === productId

    if (!priceMatchesPlan) {
      console.error(
        "Stripe Premium Price mismatch",
        {
          plan,
          stripePrice: {
            id: stripePrice.id,
            active: stripePrice.active,
            type: stripePrice.type,
            unit_amount: stripePrice.unit_amount,
            currency: stripePrice.currency,
            recurring: stripePrice.recurring,
            product: stripeProductId,
          },
        },
      )

      return json(
        {
          error:
            "Premium checkout is temporarily unavailable because the Stripe Price does not match the configured plan.",
        },
        503,
        origin,
      )
    }

    const {
      data: existingSubscription,
      error: subscriptionError,
    } = await supabaseUser
      .from("user_premium_subscriptions")
      .select(
        [
          "stripe_customer_id",
          "stripe_subscription_id",
          "stripe_status",
          "access_until",
          "cancel_at_period_end",
        ].join(","),
      )
      .eq("user_id", user.id)
      .maybeSingle()

    if (subscriptionError) {
      console.error(
        "Failed checking existing Premium subscription:",
        subscriptionError,
      )

      return json(
        { error: "Could not verify Premium status" },
        500,
        origin,
      )
    }

    const accessUntilMs =
      existingSubscription?.access_until
        ? Date.parse(
            existingSubscription.access_until,
          )
        : Number.NaN

    const hasPaidAccess =
      Number.isFinite(accessUntilMs) &&
      accessUntilMs > Date.now()

    if (
      hasPaidAccess ||
      blocksNewSubscription(
        existingSubscription?.stripe_status ?? null,
      )
    ) {
      return json(
        {
          error:
            "A Premium subscription already exists for this account.",
          code:
            "PREMIUM_SUBSCRIPTION_ALREADY_EXISTS",
          stripe_status:
            existingSubscription?.stripe_status ??
            null,
          access_until:
            existingSubscription?.access_until ??
            null,
          cancel_at_period_end:
            existingSubscription
              ?.cancel_at_period_end ?? false,
        },
        409,
        origin,
      )
    }

    const coinDistribution = planCode === "premium_monthly"
      ? "monthly"
      : String(body.coin_distribution ?? "monthly")
    if (!["monthly", "upfront"].includes(coinDistribution)) {
      return json({ error: "Invalid Premium coin delivery choice" }, 400, origin)
    }
    const { error: coinPreferenceError } = await supabaseUser.rpc(
      "set_my_premium_coin_distribution_v1",
      { p_mode: coinDistribution },
    )
    if (coinPreferenceError) {
      console.error("Premium coin preference error:", coinPreferenceError)
      return json({ error: "Could not save Premium coin delivery choice" }, 500, origin)
    }

    const metadata: Record<string, string> = {
      purchase_kind:
        "premium_subscription",
      user_id: user.id,
      plan_code: plan.code,
      coin_distribution: coinDistribution,
    }

    const params:
      Stripe.Checkout.SessionCreateParams = {
        mode: "subscription",

        line_items: [
          {
            price: priceId,
            quantity: 1,
          },
        ],

        success_url:
          `${SITE_URL}/#/dashboard/pro` +
          "?premium=success" +
          "&session_id={CHECKOUT_SESSION_ID}",

        cancel_url:
          `${SITE_URL}/#/dashboard/pro` +
          "?premium=cancel",

        client_reference_id: user.id,

        metadata,

        subscription_data: {
          metadata,
        },

        submit_type: "subscribe",

        billing_address_collection: "auto",
      }

    // Winter Nations: server-owned offer selection; never accept coupon IDs from clients.
    const fiveMinuteBucket = Math.floor(Date.now() / 300000)
    let campaignCoupon = ""
    let authorizedAmount: number | null = null
    if (planCode !== "premium_monthly") {
      const campaignAdmin = createClient(
        requireEnv("SUPABASE_URL"),
        requireEnv("SUPABASE_SERVICE_ROLE_KEY"),
        { auth: { persistSession: false, autoRefreshToken: false } },
      )
      const now = new Date().toISOString()
      const { data: campaign, error: campaignError } = await campaignAdmin
        .from("studio_promotional_campaigns")
        .select("campaign_key,ends_at")
        .eq("campaign_key", "winter-nations-2026")
        .eq("enabled", true)
        .lte("starts_at", now)
        .gt("ends_at", now)
        .maybeSingle()
      if (campaignError) throw new Error("Could not verify promotional pricing")
      if (campaign) {
        const { data: offer, error: offerError } = await campaignAdmin
          .from("studio_campaign_payment_offers")
          .select("stripe_coupon_id,discount_percent,first_payment_only")
          .eq("campaign_key", campaign.campaign_key)
          .eq("offer_code", planCode)
          .eq("enabled", true)
          .maybeSingle()
        if (offerError || !offer) throw new Error("Promotional checkout is not ready")
        const expected: Record<string, number> = {
          premium_quarterly: 20, premium_half_yearly: 25, premium_yearly: 30,
        }
        const pct = expected[planCode]
        if (!offer.first_payment_only || offer.discount_percent !== pct ||
            offer.stripe_coupon_id !== `winter_nations_2026_premium_${pct}`) {
          throw new Error("Invalid promotional offer configuration")
        }
        const coupon = await stripe.coupons.retrieve(offer.stripe_coupon_id)
        if (!coupon.valid || coupon.duration !== "once" || coupon.percent_off !== pct) {
          throw new Error("Stripe promotional coupon is unavailable")
        }
        // Stripe requires at least 30 minutes for a custom session expiry.
        const end = Math.floor(Date.parse(campaign.ends_at) / 1000)
        if (end - Math.floor(Date.now() / 1000) < 1860) {
          return json({ error: "Promotional checkout is closing; please try again after the campaign." }, 409, origin)
        }
        if (Deno.env.get("WINTER_PAYMENT_FULFILLMENT_READY") !== "true") {
          return json({ error: "Promotional payment fulfillment is not ready" }, 503, origin)
        }
        campaignCoupon = coupon.id
        authorizedAmount = Math.round(Number(plan.price_cents) * (100 - pct) / 100)
        params.discounts = [{ coupon: campaignCoupon }]
        params.expires_at = Math.min(end, fiveMinuteBucket * 300 + 3600)
        metadata.campaign_key = campaign.campaign_key
        metadata.campaign_coupon_id = campaignCoupon
      }
    }

    const existingCustomerId = String(
      existingSubscription
        ?.stripe_customer_id || "",
    ).trim()

    if (
      existingCustomerId.startsWith("cus_")
    ) {
      params.customer =
        existingCustomerId
    } else if (user.email) {
      params.customer_email =
        user.email
    }

    const session =
      await stripe.checkout.sessions.create(
        params,
        {
          idempotencyKey:
            `premium_checkout_` +
            `${user.id}_` +
            `${plan.code}_` +
            `${coinDistribution}_` +
            `${campaignCoupon || "regular"}_${fiveMinuteBucket}`,
        },
      )

    if (authorizedAmount !== null &&
        (session.amount_total !== authorizedAmount || session.currency !== "eur")) {
      if (session.status === "open") await stripe.checkout.sessions.expire(session.id)
      return json({ error: "Promotional price verification failed" }, 503, origin)
    }

    if (authorizedAmount !== null) {
      const admin = createClient(
        requireEnv("SUPABASE_URL"),
        requireEnv("SUPABASE_SERVICE_ROLE_KEY"),
        { auth: { persistSession: false, autoRefreshToken: false } },
      )
      const { error: authorizationError } = await admin
        .from("studio_premium_checkout_authorizations")
        .upsert({
          stripe_checkout_session_id: session.id,
          user_id: user.id,
          campaign_key: "winter-nations-2026",
          plan_code: plan.code,
          stripe_price_id: priceId,
          stripe_coupon_id: campaignCoupon,
          regular_amount_cents: Number(plan.price_cents),
          authorized_amount_cents: authorizedAmount,
          currency: "EUR",
          expires_at: new Date(session.expires_at * 1000).toISOString(),
        }, { onConflict: "stripe_checkout_session_id", ignoreDuplicates: true })
      if (authorizationError) {
        if (session.status === "open") await stripe.checkout.sessions.expire(session.id)
        return json({ error: "Promotional authorization failed" }, 503, origin)
      }
    }

    if (!session.url) {
      console.error(
        "Stripe Checkout Session has no URL:",
        {
          sessionId: session.id,
          status: session.status,
        },
      )

      return json(
        {
          error:
            "Stripe did not return a Checkout URL",
        },
        502,
        origin,
      )
    }

    return json(
      {
        url: session.url,
        session_id: session.id,
      },
      200,
      origin,
    )
  } catch (error) {
    console.error(
      "create-premium-checkout error:",
      error,
    )

    const message =
      error instanceof Error
        ? error.message
        : "Unknown server error"

    return json(
      {
        error: "Server error",
        details: message,
      },
      500,
      origin,
    )
  }
})