
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const CONTROL_CENTER_URL = "https://ucfnpprswwdsirvwoqzk.supabase.co";
const CONTROL_CENTER_KEY = "sb_publishable_17eBemosNQxGt21vnFX1EA_TTSwq-QU";
const ALLOWED = new Set(["aleksandarlevnajic@gmail.com","levnajic.aleksandar@gmail.com"]);

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type":"application/json",
      "cache-control":"no-store",
      "access-control-allow-origin":"*",
      "access-control-allow-headers":"authorization,content-type,x-control-center-token",
      "access-control-allow-methods":"POST,OPTIONS",
    },
  });
}

function decodePayload(token: string): Record<string, unknown> {
  try {
    const part = token.split(".")[1] ?? "";
    const normalized = part.replace(/-/g,"+").replace(/_/g,"/");
    const padded = normalized + "=".repeat((4 - normalized.length % 4) % 4);
    return JSON.parse(atob(padded));
  } catch { return {}; }
}


function hasStrongAuth(claims: Record<string, unknown>) {
  if (String(claims.aal ?? "") === "aal2") return true;
  const amr = claims.amr;
  if (!Array.isArray(amr)) return false;
  return amr.some((entry) => {
    if (typeof entry === "string") {
      return ["passkey","webauthn","mfa/webauthn"].includes(entry);
    }
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) return false;
    const method = String((entry as Record<string, unknown>).method ?? "");
    return ["passkey","webauthn","mfa/webauthn"].includes(method);
  });
}

async function validateControlCenterToken(token: string) {
  if (!token) return null;
  const response = await fetch(CONTROL_CENTER_URL + "/auth/v1/user", {
    headers:{ apikey:CONTROL_CENTER_KEY, Authorization:"Bearer " + token },
  });
  if (!response.ok) return null;
  const user = await response.json();
  const email = String(user?.email ?? "").trim().toLowerCase();
  const claims = decodePayload(token);
  if (!ALLOWED.has(email) || !hasStrongAuth(claims)) return null;
  return { id:String(user.id ?? ""), email };
}

function cleanUuid(value: unknown) {
  const s = String(value ?? "").trim();
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(s)) {
    throw new Error("Invalid record id.");
  }
  return s;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return json({ok:true});
  if (req.method !== "POST") return json({error:"Method not allowed"},405);

  const token = req.headers.get("x-control-center-token") ?? "";
  const identity = await validateControlCenterToken(token);
  if (!identity) return json({error:"Control Center administrator session requires passkey or AAL2."},401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceKey) return json({error:"Source administration service unavailable."},503);

  const admin = createClient(supabaseUrl,serviceKey,{auth:{persistSession:false,autoRefreshToken:false}});

  const { data: adminRows, error: adminError } = await admin
    .from("app_admins")
    .select("user_id,email,is_active")
    .eq("is_active",true)
    .ilike("email",identity.email)
    .limit(1);
  if (adminError || !adminRows?.length) return json({error:"Administrator is not authorized in ProPeloton Manager."},403);
  const actorUserId = (adminRows[0].user_id as string | null) ?? null;

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({error:"Invalid JSON"},400); }
  const action = String(body.action ?? "").trim().toLowerCase();
  const payload = (body.payload && typeof body.payload === "object" && !Array.isArray(body.payload))
    ? body.payload as Record<string, unknown> : {};

  try {
    if (action === "bug.update") {
      const id = cleanUuid(payload.id);
      const status = String(payload.status ?? "").toLowerCase();
      const priority = String(payload.priority ?? "").toLowerCase();
      if (!["open","in_progress","resolved","closed"].includes(status)) throw new Error("Invalid bug status.");
      if (!["low","normal","high","critical"].includes(priority)) throw new Error("Invalid bug priority.");
      const { error } = await admin.from("bug_reports").update({
        status,priority,updated_at:new Date().toISOString(),
        resolved_at:["resolved","closed"].includes(status) ? new Date().toISOString() : null,
      }).eq("id",id);
      if (error) throw error;
      return json({ok:true,id,status,priority});
    }

    if (action === "bug.resolution-info" || action === "bug.send-resolution") {
      const id = cleanUuid(payload.id);
      const sending = action === "bug.send-resolution";
      const message = sending ? String(payload.message ?? "").trim() : null;
      if (sending && (!message || message.length > 4000)) throw new Error("Message must contain 1–4000 characters.");
      const { data, error } = await admin.rpc("control_center_bug_resolution_message_v1", {
        p_report_id:id, p_actor_id:actorUserId, p_body:message,
      });
      if (error) return json({error:error.message},400);
      return json({ok:true,...data});
    }

    if (action === "bug.add-note") {
      const id = cleanUuid(payload.id);
      const note = String(payload.note ?? "").trim();
      if (!note || note.length > 4000) throw new Error("Note must contain 1–4000 characters.");
      const { error } = await admin.from("bug_report_notes").insert({
        bug_report_id:id,admin_user_id:actorUserId,note,
      });
      if (error) throw error;
      return json({ok:true});
    }

    if (action === "bug.notes") {
      const id = cleanUuid(payload.id);
      const { data,error } = await admin.from("bug_report_notes")
        .select("id,admin_user_id,note,created_at")
        .eq("bug_report_id",id)
        .order("created_at",{ascending:true});
      if (error) throw error;
      return json({ok:true,notes:data ?? []});
    }

    if (action === "bug.mark-read") {
      const id = cleanUuid(payload.id);
      if (actorUserId) {
        const { error } = await admin.from("bug_report_admin_reads").upsert(
          {bug_report_id:id,admin_user_id:actorUserId,read_at:new Date().toISOString()},
          {onConflict:"bug_report_id,admin_user_id"},
        );
        if (error) throw error;
      }
      return json({ok:true});
    }

    if (action === "bug.screenshot-url") {
      const id = cleanUuid(payload.id);
      const { data:report,error } = await admin.from("bug_reports").select("screenshot_path,screenshot_url").eq("id",id).maybeSingle();
      if (error) throw error;
      if (!report) throw new Error("Bug report not found.");
      if (report.screenshot_path) {
        const signed = await admin.storage.from("bug-report-screenshots").createSignedUrl(report.screenshot_path,300);
        if (signed.error) throw signed.error;
        return json({ok:true,url:signed.data.signedUrl});
      }
      return json({ok:true,url:report.screenshot_url ?? null});
    }

    if (action === "review.moderate") {
      const id = cleanUuid(payload.id);
      const status = String(payload.status ?? "").toLowerCase();
      const note = String(payload.moderationNote ?? "").trim() || null;
      if (!["approved","rejected"].includes(status)) throw new Error("Invalid review status.");
      if (status === "approved") {
        const { data,error } = await admin.from("homepage_player_reviews").update({
          status:"approved",
          approved_at:new Date().toISOString(),
          approved_by:actorUserId,
          rejected_at:null,
          rejected_by:null,
          moderation_note:note,
        }).eq("id",id).eq("status","pending").select("id").maybeSingle();
        if (error) throw error;
        if (!data) throw new Error("Pending review not found.");
      } else {
        const { data,error } = await admin.from("homepage_player_reviews").delete()
          .eq("id",id).eq("status","pending").select("id").maybeSingle();
        if (error) throw error;
        if (!data) throw new Error("Pending review not found.");
      }
      return json({ok:true,id,status});
    }

    if (action === "contact.mark-read") {
      const id = cleanUuid(payload.id);
      if (actorUserId) {
        const { error } = await admin.from("contact_message_admin_reads").upsert(
          {contact_message_id:id,admin_user_id:actorUserId,read_at:new Date().toISOString()},
          {onConflict:"contact_message_id,admin_user_id"},
        );
        if (error) throw error;
      }
      return json({ok:true});
    }

    if (action === "contact.archive") {
      const id = cleanUuid(payload.id);
      const archived = Boolean(payload.archived);
      const { error } = await admin.from("contact_messages").update({
        admin_status:archived ? "archived" : "open",
        archived_at:archived ? new Date().toISOString() : null,
        archived_by:archived ? actorUserId : null,
        updated_at:new Date().toISOString(),
      }).eq("id",id);
      if (error) throw error;
      return json({ok:true,id,archived});
    }

    return json({error:"Unsupported action."},400);
  } catch (error) {
    return json({error:error instanceof Error ? error.message : String(error)},400);
  }
});
