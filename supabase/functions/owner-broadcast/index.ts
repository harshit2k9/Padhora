// Owner-only broadcast endpoint. Configure ADMIN_USER_ID as a Supabase secret.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "https://padhora.pages.dev",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const adminId = Deno.env.get("ADMIN_USER_ID");
  const authHeader = req.headers.get("Authorization") ?? "";
  const jwt = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  if (!adminId || !jwt) return json({ error: "Not authorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) return json({ error: "Server configuration incomplete" }, 500);

  const authClient = createClient(url, anonKey, { auth: { persistSession: false } });
  const { data: { user }, error: authError } = await authClient.auth.getUser(jwt);
  if (authError || !user || user.id !== adminId) return json({ error: "Owner access only" }, 403);

  let input: { title?: string; body?: string; link?: string };
  try { input = await req.json(); } catch { return json({ error: "Invalid request" }, 400); }
  const title = (input.title ?? "").trim();
  const body = (input.body ?? "").trim();
  const link = (input.link ?? "").trim();
  if (!title || !body || title.length > 90 || body.length > 500 || link.length > 300) {
    return json({ error: "Add a title (max 90), message (max 500), and a valid-length link." }, 400);
  }

  const db = createClient(url, serviceKey, { auth: { persistSession: false } });
  const { data: profiles, error: profileError } = await db.from("profiles").select("id");
  if (profileError) return json({ error: "Could not load recipients: " + profileError.message }, 500);
  if (!profiles?.length) return json({ sentTo: 0 });

  let inserted = 0;
  for (let i = 0; i < profiles.length; i += 250) {
    const rows = profiles.slice(i, i + 250).map((p: { id: string }) => ({
      user_id: p.id, title, body, kind: "broadcast", link,
    }));
    const { error } = await db.from("notifications").insert(rows);
    if (error) return json({ error: "Broadcast partially inserted. Check notifications before retrying: " + error.message }, 500);
    inserted += rows.length;
  }
  return json({ sentTo: inserted });
});
