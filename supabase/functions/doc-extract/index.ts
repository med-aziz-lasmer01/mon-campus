// doc-extract — reads a timetable or an exam list in the student's own
// document (PDF / photo / screenshot) for the registration form.
// The key and model are Supabase secrets (GEMINI_API_KEY, GEMINI_MODEL).
// The app validates everything returned before showing it.
import { createClient } from "npm:@supabase/supabase-js@2";
import { encodeBase64 } from "jsr:@std/encoding@1/base64";

const QUOTA_PER_DAY = 10;
const MAX_BYTES = 15 * 1024 * 1024;
const MIMES = ["application/pdf", "image/jpeg", "image/png", "image/webp"];
// the 12 group ids of campus.json (anything else is refused)
const GROUPS = [
  "SI1-Gr1", "SI1-Gr2", "SI1-Gr3", "SI1-Gr4", "SI1-Gr5", "SI2-Gr1", "SI3",
  "TIC1-Gr1", "TIC1-Gr2", "TIC1-Grp3", "TIC2-Gr1", "TIC3",
];

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}
const fail = (error: string, status = 200) => json({ unreadable: true, error }, status);

const SCHEMAS = {
  timetable: {
    type: "OBJECT",
    properties: {
      unreadable: { type: "BOOLEAN" },
      entries: {
        type: "ARRAY",
        items: {
          type: "OBJECT",
          properties: {
            weekday: { type: "INTEGER" },
            start: { type: "STRING", nullable: true },
            matiere: { type: "STRING", nullable: true },
            type: { type: "STRING", enum: ["Cr", "TD", "TP"], nullable: true },
            salle: { type: "STRING", nullable: true },
          },
          required: ["weekday", "start", "matiere", "type", "salle"],
        },
      },
    },
    required: ["unreadable", "entries"],
  },
  exams: {
    type: "OBJECT",
    properties: {
      unreadable: { type: "BOOLEAN" },
      exams: {
        type: "ARRAY",
        items: {
          type: "OBJECT",
          properties: {
            matiere: { type: "STRING", nullable: true },
            date: { type: "STRING", nullable: true },
            heure: { type: "STRING", nullable: true },
            salle: { type: "STRING", nullable: true },
          },
          required: ["matiere", "date", "heure", "salle"],
        },
      },
    },
    required: ["unreadable", "exams"],
  },
} as const;

// kind 'auto': one file may be the week or the exam calendar
const AUTO = {
  type: "OBJECT",
  properties: {
    doc_type: { type: "STRING", enum: ["timetable", "exams", "other"] },
    group_detected: { type: "STRING", nullable: true },
    unreadable: { type: "BOOLEAN" },
    entries: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: {
          weekday: { type: "INTEGER" },
          start: { type: "STRING", nullable: true },
          end: { type: "STRING", nullable: true },
          matiere: { type: "STRING", nullable: true },
          type: { type: "STRING", enum: ["Cr", "TD", "TP"], nullable: true },
          salle: { type: "STRING", nullable: true },
        },
        required: ["weekday", "start", "end", "matiere", "type", "salle"],
      },
    },
    exams: SCHEMAS.exams.properties.exams,
  },
  required: ["doc_type", "group_detected", "unreadable", "entries", "exams"],
} as const;

/// One more try when Google says it is overloaded (503), inside the same
/// time limit.
async function gemini(url: string, init: RequestInit): Promise<Response> {
  const signal = AbortSignal.timeout(30000);
  const res = await fetch(url, { ...init, signal });
  if (res.status !== 503) return res;
  console.error("gemini 503, one more try");
  await new Promise((r) => setTimeout(r, 1200));
  return await fetch(url, { ...init, signal });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail("method", 405);

  const auth = req.headers.get("Authorization") ?? "";
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: auth } } },
  );
  const { data: { user }, error: authError } = await supabase.auth.getUser(
    auth.replace(/^Bearer\s+/i, ""),
  );
  if (authError || !user) return fail("auth", 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail("input", 400);
  }
  const { path, kind, group, rooms, slots } = body as {
    path: unknown; kind: unknown; group: unknown; rooms: unknown; slots: unknown;
  };
  if (
    typeof path !== "string" || !path.startsWith(`${user.id}/`) || path.includes("..") ||
    (kind !== "auto" && kind !== "timetable" && kind !== "exams") ||
    typeof group !== "string" || !GROUPS.includes(group) ||
    !Array.isArray(rooms) || rooms.length !== 26 || !rooms.every((r) => typeof r === "string") ||
    !Array.isArray(slots) || slots.length !== 6 ||
    !slots.every((s) => Array.isArray(s) && s.length === 2 && s.every((x) => typeof x === "string"))
  ) {
    return fail("input", 400);
  }

  // rate limit: 10 document reads per owner over 24 h ('auto' counts as a
  // timetable read: ai_calls.kind keeps its three values)
  const callKind = kind === "exams" ? "exams" : "timetable";
  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { count, error: countError } = await supabase
    .from("ai_calls")
    .select("id", { count: "exact", head: true })
    .eq("owner", user.id)
    .in("kind", ["timetable", "exams"])
    .gte("created_at", since);
  if (countError) return fail("llm");
  if ((count ?? 0) >= QUOTA_PER_DAY) return json({ unreadable: true, error: "quota" }, 429);

  // the student's own file, read with their JWT (storage RLS applies)
  const { data: blob, error: dlError } = await supabase.storage.from("user-files").download(path);
  if (dlError || !blob) return fail("download");
  if (blob.size > MAX_BYTES) return fail("size");
  const mime = blob.type || (path.endsWith(".pdf") ? "application/pdf" : "");
  if (!MIMES.includes(mime)) return fail("mime");

  const { error: insertError } = await supabase.from("ai_calls").insert({ owner: user.id, kind: callKind });
  if (insertError) return fail("llm");

  const key = Deno.env.get("GEMINI_API_KEY");
  const model = Deno.env.get("GEMINI_MODEL");
  if (!key || !model) return fail("llm");
  const base =
    `Lis UNIQUEMENT ce qui est écrit dans le document, pour le groupe ${group}. ` +
    `Si un champ est illisible ou absent, mets null. Ne devine jamais. ` +
    `Les salles possibles sont: ${(rooms as string[]).join(", ")}. ` +
    `Les créneaux sont: ${(slots as string[][]).map((s) => s.join("–")).join(", ")}.`;
  const instruction = kind !== "auto" ? base : `${base} ` +
    `Détermine si le document est un emploi du temps ou un calendrier d'examens, et le groupe s'il est écrit. ` +
    `Lis uniquement le groupe ${group}. ` +
    `Recopie le nom de la salle exactement comme il est écrit, même s'il n'est pas dans la liste. ` +
    `Recopie l'heure de début et de fin exactement (format HH:MM). ` +
    `Si un champ est illisible : null. Ne devine jamais. ` +
    `weekday : 1 = lundi … 6 = samedi. Date au format YYYY-MM-DD. ` +
    `Si le document n'est ni l'un ni l'autre : doc_type = other, entries et exams vides.`;
  try {
    const data64 = encodeBase64(new Uint8Array(await blob.arrayBuffer()));
    const res = await gemini(
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`,
      {
        method: "POST",
        headers: { "content-type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify({
          contents: [{
            role: "user",
            parts: [{ text: instruction }, { inline_data: { mime_type: mime, data: data64 } }],
          }],
          generationConfig: {
            temperature: 0,
            responseMimeType: "application/json",
            responseSchema: kind === "auto"
              ? AUTO
              : SCHEMAS[kind as "timetable" | "exams"],
          },
        }),
      },
    );
    if (!res.ok) {
      // status and Google's message only: never the document or the key
      console.error("gemini", res.status, (await res.text()).slice(0, 400));
      return fail("llm");
    }
    const out = await res.json();
    const text = out?.candidates?.[0]?.content?.parts?.[0]?.text;
    const parsed = JSON.parse(text ?? "");
    if (!parsed || typeof parsed !== "object") return fail("llm");
    return json(parsed);
  } catch (e) {
    console.error("gemini", String(e));
    return fail("timeout");
  }
});
