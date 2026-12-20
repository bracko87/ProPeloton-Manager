// supabase/functions/stripe-webhook/index.ts
//
// Supports legacy and current Stripe Billing payloads, including
// parent/pricing invoice fields and item-level subscription periods.
import { serve } from "https://deno.land/std@0.224.0/http/server.ts"
import Stripe from "https://esm.sh/stripe@14.25.0?target=deno"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

function requireEnv(name: string): string {
  const value = Deno.env.get(name)
  if (!value) {
    throw new Error(`Missing required env var: ${name}`)
  }
  return value
}

const stripe = new Stripe(requireEnv("STRIPE_SECRET_KEY"), {
  apiVersion: "2024-06-20",
  httpClient: Stripe.createFetchHttpClient(),
})

const webhookSecret = requireEnv("STRIPE_WEBHOOK_SECRET")
const cryptoProvider = Stripe.createSubtleCryptoProvider()

const supabaseAdmin = createClient(
  requireEnv("SUPABASE_URL"),
  requireEnv("SUPABASE_SERVICE_ROLE_KEY"),
)

function corsHeaders(origin: string | null): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": origin ?? "*",
    "Access-Control-Allow-Headers":
      "authorization, apikey, content-type, stripe-signature",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  }
}

function textResponse(
  body: string,
  status: number,
  origin: string | null,
): Response {
  return new Response(body, {
    status,
    headers: {
      ...corsHeaders(origin),
      "Content-Type": "text/plain; charset=utf-8",
    },
  })
}

function objectId(
  value:
    | string
    | { id: string }
    | null
    | undefined,
): string | null {
  if (!value) return null
  return typeof value === "string" ? value : value.id
}

function unixToIso(
  value: number | null | undefined,
): string | null {
  if (
    value === null ||
    value === undefined ||
    !Number.isFinite(value)
  ) {
    return null
  }

  return new Date(value * 1000).toISOString()
}

function firstSubscriptionPriceId(
  subscription: Stripe.Subscription,
): string | null {
  return subscription.items.data[0]?.price?.id ?? null
}

function subscriptionBillingPeriod(
  subscription: Stripe.Subscription,
  priceId?: string | null,
): {
  periodStart: number | null
  periodEnd: number | null
} {
  const anySubscription = subscription as any
  const items = Array.isArray(
    anySubscription?.items?.data,
  )
    ? anySubscription.items.data
    : []

  const matchingItem =
    (priceId
      ? items.find(
          (item: any) =>
            objectId(item?.price) === priceId,
        )
      : null) ??
    items[0] ??
    null

  /*
   * Stripe Basil/Clover:
   * subscription.items.data[].current_period_start/end
   *
   * Legacy Stripe:
   * subscription.current_period_start/end
   */
  const rawPeriodStart =
    matchingItem?.current_period_start ??
    anySubscription?.current_period_start ??
    null

  const rawPeriodEnd =
    matchingItem?.current_period_end ??
    anySubscription?.current_period_end ??
    null

  return {
    periodStart: Number.isFinite(rawPeriodStart)
      ? rawPeriodStart
      : null,
    periodEnd: Number.isFinite(rawPeriodEnd)
      ? rawPeriodEnd
      : null,
  }
}

function isPremiumCheckoutSession(
  session: Stripe.Checkout.Session,
): boolean {
  return (
    session.metadata?.purchase_kind ===
      "premium_subscription" ||
    (
      session.mode === "subscription" &&
      Boolean(
        session.metadata?.user_id &&
          session.metadata?.plan_code,
      )
    )
  )
}

function premiumMetadata(
  subscription: Stripe.Subscription,
  fallback?: Stripe.Metadata | null,
): {
  userId: string
  planCode: string
} | null {
  const userId = String(
    subscription.metadata?.user_id ||
      fallback?.user_id ||
      "",
  ).trim()

  const planCode = String(
    subscription.metadata?.plan_code ||
      fallback?.plan_code ||
      "",
  ).trim()

  if (!userId || !planCode) return null

  return {
    userId,
    planCode,
  }
}

function invoiceLineSubscriptionId(
  line: unknown,
): string | null {
  const anyLine = line as any

  /*
   * Stripe Basil and later:
   * line.parent.subscription_item_details.subscription
   */
  if (
    anyLine?.parent?.type ===
      "subscription_item_details"
  ) {
    const subscriptionId = objectId(
      anyLine.parent
        .subscription_item_details
        ?.subscription,
    )

    if (subscriptionId) return subscriptionId
  }

  /*
   * Invoice-item lines can also reference a subscription.
   */
  if (
    anyLine?.parent?.type ===
      "invoice_item_details"
  ) {
    const subscriptionId = objectId(
      anyLine.parent
        .invoice_item_details
        ?.subscription,
    )

    if (subscriptionId) return subscriptionId
  }

  /*
   * Legacy Stripe invoice-line format.
   */
  return objectId(anyLine?.subscription)
}

function invoiceLinePriceId(
  line: unknown,
): string | null {
  const anyLine = line as any

  /*
   * Stripe Basil and later:
   * line.pricing.price_details.price
   */
  const currentPriceId = objectId(
    anyLine?.pricing?.price_details?.price,
  )

  if (currentPriceId) return currentPriceId

  /*
   * Legacy Stripe invoice-line format.
   */
  return objectId(anyLine?.price)
}

function invoiceSubscriptionId(
  invoice: Stripe.Invoice,
): string | null {
  const anyInvoice = invoice as any

  /*
   * Stripe Basil and later:
   * invoice.parent.subscription_details.subscription
   */
  if (
    anyInvoice?.parent?.type ===
      "subscription_details"
  ) {
    const subscriptionId = objectId(
      anyInvoice.parent
        .subscription_details
        ?.subscription,
    )

    if (subscriptionId) return subscriptionId
  }

  /*
   * Legacy Stripe invoice format.
   */
  const legacySubscriptionId = objectId(
    anyInvoice?.subscription,
  )

  if (legacySubscriptionId) {
    return legacySubscriptionId
  }

  /*
   * Final fallback: resolve it from a subscription line item.
   */
  for (const line of invoice.lines.data) {
    const subscriptionId =
      invoiceLineSubscriptionId(line)

    if (subscriptionId) return subscriptionId
  }

  return null
}

function invoicePremiumMetadata(
  invoice: Stripe.Invoice,
): {
  userId: string
  planCode: string
} | null {
  const anyInvoice = invoice as any

  const parentMetadata =
    anyInvoice?.parent?.type ===
      "subscription_details"
      ? anyInvoice.parent
          .subscription_details
          ?.metadata
      : null

  const lineMetadata =
    invoice.lines.data.find(line => {
      const metadata =
        (line as any)?.metadata

      return Boolean(
        metadata?.user_id &&
          metadata?.plan_code,
      )
    })?.metadata ?? null

  const userId = String(
    parentMetadata?.user_id ||
      lineMetadata?.user_id ||
      invoice.metadata?.user_id ||
      "",
  ).trim()

  const planCode = String(
    parentMetadata?.plan_code ||
      lineMetadata?.plan_code ||
      invoice.metadata?.plan_code ||
      "",
  ).trim()

  if (!userId || !planCode) return null

  return {
    userId,
    planCode,
  }
}

function invoicePriceId(
  invoice: Stripe.Invoice,
  subscriptionId: string,
): string | null {
  const matchingLine =
    invoice.lines.data.find(
      line =>
        invoiceLineSubscriptionId(line) ===
        subscriptionId,
    ) ?? invoice.lines.data[0]

  return matchingLine
    ? invoiceLinePriceId(matchingLine)
    : null
}

function invoiceServicePeriod(
  invoice: Stripe.Invoice,
  subscriptionId: string,
  priceId: string | null,
): {
  periodStart: number
  periodEnd: number
} {
  const matchingLine =
    invoice.lines.data.find(line => {
      const lineSubscriptionId =
        invoiceLineSubscriptionId(line)
      const linePriceId =
        invoiceLinePriceId(line)

      return (
        lineSubscriptionId === subscriptionId &&
        (!priceId || linePriceId === priceId)
      )
    }) ??
    invoice.lines.data.find(
      line =>
        invoiceLineSubscriptionId(line) ===
        subscriptionId,
    ) ??
    invoice.lines.data[0]

  const periodStart =
    matchingLine?.period?.start

  const periodEnd =
    matchingLine?.period?.end

  if (
    !Number.isFinite(periodStart) ||
    !Number.isFinite(periodEnd) ||
    periodEnd <= periodStart
  ) {
    throw new Error(
      `Invalid Premium invoice service period for invoice ${invoice.id}`,
    )
  }

  return {
    periodStart,
    periodEnd,
  }
}

function compactEventPayload(
  event: Stripe.Event,
  details: Record<string, unknown>,
): Record<string, unknown> {
  return {
    stripe_event_id: event.id,
    stripe_event_type: event.type,
    stripe_event_created: event.created,
    livemode: event.livemode,
    request_id: event.request?.id ?? null,
    ...details,
  }
}

async function getNotificationTypeId(
  code: string,
): Promise<number | null> {
  const { data, error } = await supabaseAdmin
    .from("notification_types")
    .select("id")
    .eq("code", code)
    .eq("is_active", true)
    .maybeSingle()

  if (error) {
    console.error("Failed to fetch notification type:", {
      code,
      error,
    })
    return null
  }

  return data?.id ?? null
}

async function createUserNotification(params: {
  userId: string
  typeCode: string
  title: string
  message: string
  actionUrl?: string | null
  payload: Record<string, unknown>
}): Promise<void> {
  const {
    userId,
    typeCode,
    title,
    message,
    actionUrl,
    payload,
  } = params

  const typeId = await getNotificationTypeId(typeCode)
  if (!typeId) {
    console.warn(
      "Notification type not found or inactive; skipping",
      {
        typeCode,
        userId,
      },
    )
    return
  }

  const systemKey =
    typeof payload.system_key === "string"
      ? payload.system_key
      : null

  let notificationId: number | null = null

  if (systemKey) {
    const {
      data: existingNotification,
      error: existingError,
    } = await supabaseAdmin
      .from("notifications")
      .select("id")
      .eq("type_id", typeId)
      .contains("payload_json", {
        system_key: systemKey,
      })
      .order("id", {
        ascending: false,
      })
      .limit(1)
      .maybeSingle()

    if (existingError) {
      console.error(
        "Failed checking existing notification:",
        {
          typeCode,
          userId,
          systemKey,
          error: existingError,
        },
      )
    } else if (existingNotification?.id) {
      notificationId = existingNotification.id
    }
  }

  if (!notificationId) {
    const {
      data: insertedNotification,
      error: insertNotificationError,
    } = await supabaseAdmin
      .from("notifications")
      .insert({
        type_id: typeId,
        title,
        message,
        source: "game",
        created_by_user_id: null,
        action_url: actionUrl ?? null,
        payload_json: payload,
        expires_at: null,
      })
      .select("id")
      .single()

    if (insertNotificationError) {
      console.error(
        "Failed creating notification:",
        {
          typeCode,
          userId,
          error: insertNotificationError,
        },
      )
      return
    }

    notificationId = insertedNotification.id
  }

  const { error: linkError } = await supabaseAdmin
    .from("user_notifications")
    .upsert(
      {
        user_id: userId,
        notification_id: notificationId,
        status: "unread",
        read_at: null,
        deleted_at: null,
      },
      {
        onConflict: "user_id,notification_id",
        ignoreDuplicates: true,
      },
    )

  if (linkError) {
    console.error(
      "Failed linking notification to user:",
      {
        typeCode,
        userId,
        notificationId,
        error: linkError,
      },
    )
  }
}

/* =========================================================
   EXISTING ONE-TIME COIN PURCHASE FLOW
   ========================================================= */

async function creditPurchaseAndCompleteReferral(params: {
  session: Stripe.Checkout.Session
  eventId: string
  origin: string | null
}): Promise<Response | null> {
  const {
    session,
    eventId,
    origin,
  } = params

  const userId = session.metadata?.user_id
  const coins = Number(
    session.metadata?.coins || 0,
  )
  const packageCode =
    session.metadata?.package_code || null
  const currency =
    session.currency?.toUpperCase() ?? null
  const amountTotal =
    session.amount_total ?? null

  if (
    !userId ||
    !Number.isFinite(coins) ||
    coins <= 0
  ) {
    console.warn(
      "Missing or invalid metadata; skipping coin credit",
      {
        eventId,
        sessionId: session.id,
        userId,
        coins,
        packageCode,
      },
    )

    return textResponse(
      "ok",
      200,
      origin,
    )
  }

  // Winter Nations: use the immutable checkout snapshot, not today's catalog.
  const { data: authorization, error: authorizationError } = await supabaseAdmin
    .from("studio_coin_checkout_authorizations")
    .select("user_id,campaign_key,package_code,coins,regular_amount_cents,authorized_amount_cents,currency,fulfilled_at")
    .eq("stripe_checkout_session_id", session.id).maybeSingle()
  if (authorizationError) throw new Error("Coin authorization lookup failed")
  if (authorization || session.metadata?.campaign_key) {
    const regular = Number(session.metadata?.regular_amount_cents)
    const authorized = Number(session.metadata?.authorized_amount_cents)
    if (!authorization ||
        authorization.campaign_key !== "winter-nations-2026" ||
        session.metadata?.campaign_key !== authorization.campaign_key ||
        authorization.user_id !== userId ||
        authorization.package_code !== packageCode ||
        Number(authorization.coins) !== coins ||
        Number(authorization.regular_amount_cents) !== regular ||
        Number(authorization.authorized_amount_cents) !== authorized ||
        authorization.currency !== "EUR" ||
        session.client_reference_id !== userId ||
        session.mode !== "payment" || session.status !== "complete" ||
        session.payment_status !== "paid" || currency !== "EUR" ||
        !Number.isSafeInteger(regular) || regular <= 0 ||
        !Number.isSafeInteger(authorized) || authorized <= 0 ||
        authorized !== Math.round(regular * 0.8) ||
        amountTotal !== authorized) {
      throw new Error("Winter coin payment authorization mismatch")
    }
    const items = await stripe.checkout.sessions.listLineItems(session.id, { limit: 2 })
    if (items.has_more || items.data.length !== 1 ||
        items.data[0].quantity !== 1 ||
        items.data[0].amount_total !== authorized ||
        items.data[0].price?.unit_amount !== authorized ||
        items.data[0].currency !== "eur") {
      throw new Error("Winter coin line item validation failed")
    }
  }

  const systemKey =
    `stripe_session_${session.id}`

  const { error: creditError } =
    await supabaseAdmin.rpc(
      "apply_coin_delta",
      {
        p_user_id: userId,
        p_delta: coins,
        p_reason: "purchase",
        p_payload_json: {
          system_key: systemKey,
          category: "purchase",
          provider: "stripe",
          package_code: packageCode,
          checkout_session_id:
            session.id,
          event_id: eventId,
          payment_intent_id:
            typeof session.payment_intent ===
              "string"
              ? session.payment_intent
              : null,
          currency,
          amount_total: amountTotal,
        },
      },
    )

  if (creditError) {
    console.error(
      "apply_coin_delta error:",
      creditError,
      {
        eventId,
        sessionId: session.id,
        userId,
        coins,
        packageCode,
      },
    )

    return textResponse(
      "Coin credit failed",
      500,
      origin,
    )
  }

  if (authorization && !authorization.fulfilled_at) {
    const { error: fulfillmentError } = await supabaseAdmin
      .from("studio_coin_checkout_authorizations")
      .update({ fulfilled_at: new Date().toISOString() })
      .eq("stripe_checkout_session_id", session.id)
      .is("fulfilled_at", null)
    if (fulfillmentError) throw new Error("Coin authorization fulfillment update failed")
  }

  await createUserNotification({
    userId,
    typeCode: "COIN_PURCHASE_COMPLETED",
    title: "Coins added to your account",
    message:
      `Thank you very much for your purchase. ` +
      `${coins} coins have been added to your balance.`,
    actionUrl: "/dashboard/pro",
    payload: {
      system_key:
        `coin_purchase_notification_${session.id}_${userId}`,
      category:
        "coin_purchase_completed",
      provider: "stripe",
      coins,
      package_code: packageCode,
      checkout_session_id:
        session.id,
      event_id: eventId,
      payment_intent_id:
        typeof session.payment_intent ===
          "string"
          ? session.payment_intent
          : null,
      currency,
      amount_total: amountTotal,
    },
  })

  const {
    data: referralCompleted,
    error: referralError,
  } = await supabaseAdmin.rpc(
    "try_complete_referral_after_purchase",
    {
      p_user_id: userId,
      p_purchase_system_key:
        systemKey,
    },
  )

  if (referralError) {
    console.error(
      "try_complete_referral_after_purchase error:",
      referralError,
      {
        eventId,
        sessionId: session.id,
        userId,
        systemKey,
      },
    )

    return textResponse(
      "Referral completion failed",
      500,
      origin,
    )
  }

  console.log(
    "Stripe one-time coin purchase processed",
    {
      eventId,
      sessionId: session.id,
      userId,
      coins,
      packageCode,
      referralCompleted,
    },
  )

  return null
}

/* =========================================================
   PREMIUM SUBSCRIPTION FLOW
   ========================================================= */

async function recordPremiumSubscriptionState(params: {
  subscription: Stripe.Subscription
  event: Stripe.Event
  fallbackMetadata?: Stripe.Metadata | null
}): Promise<void> {
  const {
    subscription,
    event,
    fallbackMetadata,
  } = params

  const metadata = premiumMetadata(
    subscription,
    fallbackMetadata,
  )

  if (!metadata) {
    throw new Error(
      `Missing Premium user_id/plan_code metadata for subscription ${subscription.id}`,
    )
  }

  const priceId =
    firstSubscriptionPriceId(subscription)

  const customerId =
    objectId(subscription.customer)

  const {
    periodStart: currentPeriodStart,
    periodEnd: currentPeriodEnd,
  } = subscriptionBillingPeriod(
    subscription,
    priceId,
  )

  const { error } = await supabaseAdmin.rpc(
    "record_premium_subscription_state_v1",
    {
      p_user_id:
        metadata.userId,
      p_plan_code:
        metadata.planCode,
      p_stripe_customer_id:
        customerId,
      p_stripe_subscription_id:
        subscription.id,
      p_stripe_price_id:
        priceId,
      p_stripe_status:
        subscription.status,
      p_cancel_at_period_end:
        subscription.cancel_at_period_end,
      p_current_period_start:
        unixToIso(currentPeriodStart),
      p_current_period_end:
        unixToIso(currentPeriodEnd),
      p_canceled_at:
        unixToIso(
          subscription.canceled_at,
        ),
      p_ended_at:
        unixToIso(
          subscription.ended_at,
        ),
      p_stripe_event_id:
        event.id,
      p_stripe_event_created:
        event.created,
      p_metadata:
        compactEventPayload(
          event,
          {
            source:
              "subscription_state",
            stripe_subscription_id:
              subscription.id,
            stripe_customer_id:
              customerId,
            stripe_price_id:
              priceId,
            current_period_start:
              currentPeriodStart,
            current_period_end:
              currentPeriodEnd,
          },
        ),
    },
  )

  if (error) {
    throw new Error(
      `record_premium_subscription_state_v1 failed: ${error.message}`,
    )
  }

  console.log(
    "Premium subscription state recorded",
    {
      eventId: event.id,
      eventType: event.type,
      userId: metadata.userId,
      planCode: metadata.planCode,
      subscriptionId:
        subscription.id,
      status:
        subscription.status,
      cancelAtPeriodEnd:
        subscription.cancel_at_period_end,
    },
  )
}

async function processPremiumCheckoutSession(params: {
  session: Stripe.Checkout.Session
  event: Stripe.Event
}): Promise<void> {
  const {
    session,
    event,
  } = params

  const subscriptionId =
    objectId(session.subscription)

  if (!subscriptionId) {
    throw new Error(
      `Premium Checkout Session ${session.id} has no subscription`,
    )
  }

  /*
   * Do not make an additional Stripe API request here.
   * Stripe sends customer.subscription.* and invoice.* events
   * containing the authoritative subscription and payment data.
   */
  console.log(
    "Premium Checkout Session completed; awaiting subscription and invoice events",
    {
      eventId: event.id,
      sessionId: session.id,
      subscriptionId,
      userId:
        session.metadata?.user_id ?? null,
      planCode:
        session.metadata?.plan_code ?? null,
      paymentStatus:
        session.payment_status,
    },
  )
}

async function processPremiumInvoicePaid(params: {
  invoice: Stripe.Invoice
  event: Stripe.Event
}): Promise<void> {
  const {
    invoice,
    event,
  } = params

  const subscriptionId =
    invoiceSubscriptionId(invoice)

  if (!subscriptionId) {
    console.log(
      "Paid invoice is not associated with a subscription; skipping Premium processing",
      {
        eventId: event.id,
        invoiceId: invoice.id,
      },
    )
    return
  }

  const metadata =
    invoicePremiumMetadata(invoice)

  if (!metadata) {
    console.log(
      "Paid invoice is not ProPeloton Premium; skipping",
      {
        eventId: event.id,
        invoiceId: invoice.id,
        subscriptionId,
      },
    )
    return
  }

  if (
    invoice.status !== "paid" ||
    Number(invoice.amount_paid ?? 0) <= 0
  ) {
    console.warn(
      "Premium invoice event did not meet grant conditions",
      {
        eventId: event.id,
        invoiceId: invoice.id,
        invoiceStatus:
          invoice.status,
        invoicePaidAt:
          (invoice as any)
            ?.status_transitions
            ?.paid_at ?? null,
        amountPaid:
          invoice.amount_paid,
      },
    )
    return
  }

  const priceId =
    invoicePriceId(
      invoice,
      subscriptionId,
    )

  const {
    periodStart,
    periodEnd,
  } = invoiceServicePeriod(
    invoice,
    subscriptionId,
    priceId,
  )

  // Winter Nations: resolve the paid first invoice to its authorized Checkout Session.
  // Stripe lookup avoids relying on checkout.completed delivery order.
  if (invoice.billing_reason === "subscription_create") {
    const sessions = await stripe.checkout.sessions.list({ subscription: subscriptionId, limit: 100 })
    const promotional = sessions.data.filter(session => session.metadata?.campaign_key === "winter-nations-2026")
    if (promotional.length > 1 || sessions.has_more) throw new Error("Ambiguous promotional checkout")
    if (promotional.length === 1) {
      const session = promotional[0]
      const { data: authorization, error: lookupError } = await supabaseAdmin
        .from("studio_premium_checkout_authorizations")
        .select("*").eq("stripe_checkout_session_id", session.id).single()
      if (lookupError || !authorization ||
          authorization.user_id !== metadata.userId ||
          authorization.plan_code !== metadata.planCode ||
          authorization.stripe_price_id !== priceId ||
          authorization.stripe_coupon_id !== session.metadata?.campaign_coupon_id ||
          authorization.campaign_key !== session.metadata?.campaign_key ||
          session.metadata?.user_id !== metadata.userId ||
          session.metadata?.plan_code !== metadata.planCode ||
          objectId(session.subscription) !== subscriptionId ||
          objectId(session.invoice) !== invoice.id ||
          objectId(session.customer) !== objectId(invoice.customer) ||
          session.status !== "complete" || session.payment_status !== "paid" ||
          session.currency !== "eur" || invoice.currency !== "eur" ||
          session.amount_total !== authorization.authorized_amount_cents ||
          invoice.amount_paid !== authorization.authorized_amount_cents) {
        throw new Error("Promotional invoice authorization mismatch")
      }
      const { data: bound, error: bindError } = await supabaseAdmin
        .from("studio_premium_checkout_authorizations")
        .update({ stripe_subscription_id: subscriptionId, stripe_first_invoice_id: invoice.id })
        .eq("stripe_checkout_session_id", session.id)
        .or("stripe_subscription_id.is.null,stripe_subscription_id.eq." + subscriptionId)
        .or("stripe_first_invoice_id.is.null,stripe_first_invoice_id.eq." + invoice.id)
        .select("stripe_checkout_session_id").single()
      if (bindError || !bound) throw new Error("Promotional invoice binding failed")
    } else {
      const subscription = await stripe.subscriptions.retrieve(subscriptionId)
      if (subscription.metadata?.campaign_key === "winter-nations-2026") {
        throw new Error("Promotional checkout not available yet")
      }
    }
  }

  const customerId =
    objectId(invoice.customer)

  console.log(
    "Premium paid invoice processing started",
    {
      eventId: event.id,
      invoiceId: invoice.id,
      subscriptionId,
      userId: metadata.userId,
      planCode: metadata.planCode,
      priceId,
      periodStart,
      periodEnd,
    },
  )

  const { data, error } =
    await supabaseAdmin.rpc(
      "process_premium_invoice_paid_v1",
      {
        p_user_id:
          metadata.userId,
        p_plan_code:
          metadata.planCode,
        p_stripe_customer_id:
          customerId,
        p_stripe_subscription_id:
          subscriptionId,
        p_stripe_price_id:
          priceId,
        p_stripe_status:
          "active",
        p_stripe_invoice_id:
          invoice.id,
        p_stripe_event_id:
          event.id,
        p_stripe_event_created:
          event.created,
        p_billing_reason:
          invoice.billing_reason,
        p_amount_paid_cents:
          invoice.amount_paid,
        p_currency:
          invoice.currency.toUpperCase(),
        p_period_start:
          unixToIso(periodStart),
        p_period_end:
          unixToIso(periodEnd),
        p_current_period_start:
          unixToIso(periodStart),
        p_current_period_end:
          unixToIso(periodEnd),
        p_cancel_at_period_end:
          false,
        p_payload:
          compactEventPayload(
            event,
            {
              source:
                "premium_invoice_paid",
              stripe_invoice_id:
                invoice.id,
              stripe_subscription_id:
                subscriptionId,
              stripe_customer_id:
                customerId,
              stripe_price_id:
                priceId,
              billing_reason:
                invoice.billing_reason,
              amount_paid:
                invoice.amount_paid,
              currency:
                invoice.currency,
              service_period_start:
                periodStart,
              service_period_end:
                periodEnd,
            },
          ),
      },
    )

  if (error) {
    throw new Error(
      `process_premium_invoice_paid_v1 failed: ${error.message}`,
    )
  }

  console.log(
    "Premium paid invoice processed",
    {
      eventId: event.id,
      invoiceId:
        invoice.id,
      subscriptionId,
      userId:
        metadata.userId,
      planCode:
        metadata.planCode,
      result: data,
    },
  )
}

async function processPremiumPaymentFailed(params: {
  invoice: Stripe.Invoice
  event: Stripe.Event
}): Promise<void> {
  const {
    invoice,
    event,
  } = params

  const subscriptionId =
    invoiceSubscriptionId(invoice)

  if (!subscriptionId) {
    console.log(
      "Failed invoice is not associated with a subscription; skipping Premium processing",
      {
        eventId:
          event.id,
        invoiceId:
          invoice.id,
      },
    )
    return
  }

  const metadata =
    invoicePremiumMetadata(invoice)

  if (!metadata) {
    console.log(
      "Failed invoice does not belong to ProPeloton Premium; skipping",
      {
        eventId:
          event.id,
        invoiceId:
          invoice.id,
        subscriptionId,
      },
    )
    return
  }

  const priceId =
    invoicePriceId(
      invoice,
      subscriptionId,
    )

  const customerId =
    objectId(invoice.customer)

  const inferredStatus =
    invoice.billing_reason ===
      "subscription_create"
      ? "incomplete"
      : "past_due"

  const { data, error } =
    await supabaseAdmin.rpc(
      "record_premium_payment_failed_v1",
      {
        p_user_id:
          metadata.userId,
        p_plan_code:
          metadata.planCode,
        p_stripe_customer_id:
          customerId,
        p_stripe_subscription_id:
          subscriptionId,
        p_stripe_price_id:
          priceId,
        p_stripe_status:
          inferredStatus,
        p_stripe_invoice_id:
          invoice.id,
        p_stripe_event_id:
          event.id,
        p_stripe_event_created:
          event.created,
        p_attempt_count:
          invoice.attempt_count,
        p_next_payment_attempt:
          unixToIso(
            invoice.next_payment_attempt,
          ),
        p_payload:
          compactEventPayload(
            event,
            {
              source:
                "premium_payment_failed",
              stripe_invoice_id:
                invoice.id,
              stripe_subscription_id:
                subscriptionId,
              stripe_customer_id:
                customerId,
              stripe_price_id:
                priceId,
              attempt_count:
                invoice.attempt_count,
              next_payment_attempt:
                invoice.next_payment_attempt,
            },
          ),
      },
    )

  if (error) {
    throw new Error(
      `record_premium_payment_failed_v1 failed: ${error.message}`,
    )
  }

  console.log(
    "Premium payment failure recorded",
    {
      eventId:
        event.id,
      invoiceId:
        invoice.id,
      subscriptionId,
      userId:
        metadata.userId,
      planCode:
        metadata.planCode,
      result:
        data,
    },
  )
}

/* =========================================================
   WEBHOOK ENTRY POINT
   ========================================================= */

serve(async req => {
  const origin =
    req.headers.get("origin")

  try {
    if (req.method === "OPTIONS") {
      return textResponse(
        "ok",
        200,
        origin,
      )
    }

    if (req.method !== "POST") {
      return textResponse(
        "Method Not Allowed",
        405,
        origin,
      )
    }

    const signature =
      req.headers.get(
        "stripe-signature",
      ) ??
      req.headers.get(
        "Stripe-Signature",
      )

    if (!signature) {
      return textResponse(
        "Missing stripe-signature",
        400,
        origin,
      )
    }

    const rawBody =
      await req.text()

    let event: Stripe.Event

    try {
      event =
        await stripe.webhooks
          .constructEventAsync(
            rawBody,
            signature,
            webhookSecret,
            undefined,
            cryptoProvider,
          )
    } catch (error) {
      console.error(
        "Webhook signature verification failed:",
        error,
      )

      return textResponse(
        "Invalid signature",
        400,
        origin,
      )
    }

    switch (event.type) {
      case "checkout.session.completed": {
        const session =
          event.data.object as Stripe.Checkout.Session

        if (isPremiumCheckoutSession(session)) {
          await processPremiumCheckoutSession({
            session,
            event,
          })
          break
        }

        if (
          session.payment_status !== "paid"
        ) {
          console.log(
            "One-time checkout completed but not paid; waiting",
            {
              eventId:
                event.id,
              sessionId:
                session.id,
              paymentStatus:
                session.payment_status,
            },
          )
          break
        }

        const response =
          await creditPurchaseAndCompleteReferral({
            session,
            eventId:
              event.id,
            origin,
          })

        if (response) return response
        break
      }

      case "checkout.session.async_payment_succeeded": {
        const session =
          event.data.object as Stripe.Checkout.Session

        if (isPremiumCheckoutSession(session)) {
          await processPremiumCheckoutSession({
            session,
            event,
          })
          break
        }

        const response =
          await creditPurchaseAndCompleteReferral({
            session,
            eventId:
              event.id,
            origin,
          })

        if (response) return response
        break
      }

      case "invoice.paid":
      case "invoice.payment_succeeded": {
        const invoice =
          event.data.object as Stripe.Invoice

        await processPremiumInvoicePaid({
          invoice,
          event,
        })
        break
      }

      case "invoice.payment_failed": {
        const invoice =
          event.data.object as Stripe.Invoice

        await processPremiumPaymentFailed({
          invoice,
          event,
        })
        break
      }

      case "customer.subscription.created":
      case "customer.subscription.updated":
      case "customer.subscription.deleted": {
        const subscription =
          event.data.object as Stripe.Subscription

        if (!premiumMetadata(subscription)) {
          console.log(
            "Subscription event is not ProPeloton Premium; skipping",
            {
              eventId:
                event.id,
              eventType:
                event.type,
              subscriptionId:
                subscription.id,
            },
          )
          break
        }

        await recordPremiumSubscriptionState({
          subscription,
          event,
        })
        break
      }

      default: {
        console.log(
          "Unhandled Stripe event type",
          {
            type:
              event.type,
            eventId:
              event.id,
          },
        )
      }
    }

    return textResponse(
      "ok",
      200,
      origin,
    )
  } catch (error) {
    console.error(
      "Stripe webhook error:",
      error,
    )

    return textResponse(
      "Webhook error",
      500,
      origin,
    )
  }
})
