// Supabase Edge Function: send-push
//
// Trigger: a Database Webhook on `public.notifications` (INSERT).
// It sends an FCM v1 message to every device token stored for that student.
//
// Required secrets (supabase secrets set …):
//   FCM_SERVICE_ACCOUNT  – the full JSON of a Firebase service account key
//                          (Firebase console → Project settings → Service accounts
//                           → Generate new private key)
//   FCM_PROJECT_ID       – your Firebase project id
//   PUSH_WEBHOOK_SECRET  – any random string; also set it on the webhook header
//
// Deploy: supabase functions deploy send-push --no-verify-jwt
// (JWT verification is skipped so the database webhook can call it; the shared
//  secret header is checked instead.)

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

interface ServiceAccount {
  client_email: string;
  private_key: string;
  token_uri: string;
  project_id: string;
}

interface NotificationRow {
  id?: number;
  user_id: string;
  title: string;
  body: string;
  link?: string | null;
}

const encoder = new TextEncoder();

function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const clean = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const raw = atob(clean);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes.buffer;
}

async function accessToken(account: ServiceAccount): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const now = Math.floor(Date.now() / 1000);
  const claims = {
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: account.token_uri || "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${base64url(encoder.encode(JSON.stringify(header)))}.${
    base64url(encoder.encode(JSON.stringify(claims)))
  }`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    encoder.encode(unsigned),
  );
  const jwt = `${unsigned}.${base64url(new Uint8Array(signature))}`;

  const res = await fetch(account.token_uri || "https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!res.ok) throw new Error(`OAuth failed: ${await res.text()}`);
  const json = await res.json();
  return json.access_token as string;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });

  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  // Fail closed: an unset secret must never turn the webhook into a public endpoint.
  if (!secret || req.headers.get("x-webhook-secret") !== secret) {
    return new Response("Unauthorized", { status: 401 });
  }

  let payload: { record?: NotificationRow };
  try {
    payload = await req.json();
  } catch {
    return new Response("Bad JSON", { status: 400 });
  }
  const record = payload.record;
  if (!record?.user_id) return new Response("No record", { status: 400 });

  const accountJson = Deno.env.get("FCM_SERVICE_ACCOUNT");
  const projectId = Deno.env.get("FCM_PROJECT_ID");
  if (!accountJson || !projectId) {
    return new Response("FCM is not configured", { status: 500 });
  }
  const account = JSON.parse(accountJson) as ServiceAccount;

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
  const { data: tokens, error } = await supabase
    .from("user_push_tokens")
    .select("token")
    .eq("user_id", record.user_id);
  if (error) return new Response(error.message, { status: 500 });
  if (!tokens?.length) return new Response("No devices", { status: 200 });

  const bearer = await accessToken(account);
  const results: unknown[] = [];
  for (const { token } of tokens) {
    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${bearer}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: record.title, body: record.body },
            data: { link: record.link ?? "" },
            // No channel_id: Padhora only creates channels for local alarms,
            // so let FCM use the app's default channel instead of dropping the
            // message for an unknown channel on Android 8+.
            android: {
              priority: "high",
              notification: { sound: "default" },
            },
          },
        }),
      },
    );
    results.push(res.ok ? "sent" : await res.text());
  }

  return new Response(JSON.stringify({ sent: results.length, results }), {
    headers: { "Content-Type": "application/json" },
  });
});
