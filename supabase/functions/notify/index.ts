// Push notifications through FCM (HTTP v1). Called only by the database
// (triggers and the evening job), which proves itself with the secret of
// public.push_config. The Firebase service account is the project secret
// FCM_SERVICE_ACCOUNT; without it nothing is sent.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { messagesFor, type Note } from "./messages.ts";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

const b64url = (data: Uint8Array | string) =>
  btoa(
    typeof data === "string"
      ? data
      : String.fromCharCode(...data),
  ).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

interface Account {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri: string;
}

/** A short-lived OAuth token of the service account. */
async function accessToken(a: Account): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${
    b64url(JSON.stringify({
      iss: a.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: a.token_uri,
      iat: now,
      exp: now + 3600,
    }))
  }`;
  const pem = a.private_key.replace(/-----[^-]+-----|\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(unsigned),
    ),
  );
  const r = await fetch(a.token_uri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${b64url(signature)}`,
    }),
  });
  if (!r.ok) throw new Error(`oauth ${r.status}`);
  return (await r.json()).access_token;
}

/** Sends [note] to the phones of its group; forgets the dead tokens. */
async function send(a: Account, bearer: string, note: Note) {
  let q = db.from("push_tokens").select("token");
  if (note.groupe) q = q.eq("groupe_id", note.groupe);
  if (note.screen === "infos") q = q.eq("annonces", true);
  const { data, error } = await q;
  if (error) throw new Error(`tokens ${error.code}`);
  let sent = 0, failed = 0;
  for (const token of new Set((data ?? []).map((r) => r.token as string))) {
    const r = await fetch(
      `https://fcm.googleapis.com/v1/projects/${a.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${bearer}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: note.title, body: note.body },
            data: { screen: note.screen, ...(note.url ? { url: note.url } : {}) },
            android: {
              priority: "HIGH",
              notification: { channel_id: "mon_campus" },
            },
          },
        }),
      },
    );
    if (r.ok) {
      sent++;
      continue;
    }
    failed++;
    const why = await r.text();
    if (r.status === 404 || why.includes("UNREGISTERED")) {
      await db.from("push_tokens").delete().eq("token", token);
    } else {
      console.error("fcm", r.status);
    }
  }
  return { sent, failed };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply({ error: "method" }, 405);
  const { data: config } = await db.from("push_config").select("secret")
    .single();
  if (!config || req.headers.get("x-push-secret") !== config.secret) {
    return reply({ error: "forbidden" }, 403);
  }
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return reply({ skipped: "no FCM_SERVICE_ACCOUNT" });
  try {
    const event = await req.json();
    let exams: Record<string, unknown>[] = [];
    if (event.kind === "rappel") {
      // tomorrow in Tunis (UTC+1)
      const tomorrow = new Date(Date.now() + 25 * 3600 * 1000)
        .toISOString().slice(0, 10);
      const { data } = await db.from("examens").select()
        .eq("date", tomorrow).neq("statut", "annule");
      exams = data ?? [];
    }
    const notes = messagesFor(event, exams);
    if (!notes.length) return reply({ sent: 0 });
    const account = JSON.parse(raw) as Account;
    const bearer = await accessToken(account);
    const results = [];
    for (const n of notes) results.push(await send(account, bearer, n));
    return reply({
      sent: results.reduce((s, r) => s + r.sent, 0),
      failed: results.reduce((s, r) => s + r.failed, 0),
    });
  } catch (e) {
    console.error("notify", e instanceof Error ? e.message : "error");
    return reply({ error: "failed" }, 500);
  }
});
