import { createClient } from "npm:@supabase/supabase-js@2";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
function reply(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) return reply({ error: "Unauthorized" }, 401);
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !key) return reply({ error: "Service unavailable" }, 503);
  const client = createClient(url, key, { global: { headers: { Authorization: authorization } }, auth: { persistSession: false, autoRefreshToken: false } });
  const { data: user, error: authError } = await client.auth.getUser();
  if (authError || !user.user) return reply({ error: "Unauthorized" }, 401);
  let body;
  try { body = await req.json(); } catch { return reply({ error: "Invalid request" }, 400); }
  if (!body || typeof body !== "object") return reply({ error: "Invalid request" }, 400);
  const { race_id, club_id, travel_days } = body;
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  if (typeof race_id !== "string" || typeof club_id !== "string" || !uuid.test(race_id) || !uuid.test(club_id) || ![1,2,3].includes(travel_days)) return reply({ error: "Invalid travel selection" }, 400);
  const { data, error } = await client.rpc("set_race_travel_option_v1", { p_race_id: race_id, p_club_id: club_id, p_days: travel_days });
  if (error) return reply({ error: "Travel selection rejected" }, error.code === "42501" ? 403 : 409);
  return reply(data);
});
