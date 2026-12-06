// doc-extract — reads a timetable or an exam list in the student's own
// document (PDF / photo / screenshot) for the registration form.
// The key and model are Supabase secrets (GEMINI_API_KEY, GEMINI_MODEL).
// The app validates everything returned before showing it.
import { createClient } from "npm:@supabase/supabase-js@2";
import { encodeBase64 } from "jsr:@std/encoding@1/base64";

const QUOTA_PER_DAY = 30;
const MAX_BYTES = 15 * 1024 * 1024;
const MIMES = ["application/pdf", "image/jpeg", "image/png", "image/webp"];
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
            salles_tp: {
              type: "ARRAY",
              items: {
                type: "OBJECT",
                properties: {
                  tp: { type: "STRING" },
                  salle: { type: "STRING" },
                },
                required: ["tp", "salle"],
              },
            },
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

// The free Gemini allowance is counted per model (20 requests a day for
// gemini-3.5-flash): on a quota, overload or retired-model error the next
// model is tried. Overload is retried once with a backoff first.
const FALLBACKS = [
  "gemini-3.1-flash-lite",
  "gemini-3.5-flash-lite",
  "gemini-3-flash-preview",
  "gemini-flash-latest",
  "gemini-flash-lite-latest",
];
const TOTAL_MS = 70000, EACH_MS = 35000;

// a model out of quota is left alone for a while (per function instance)
const resting = new Map<string, number>();

type Generated = { res: Response } | { error: "quota" | "busy" | "llm" };

async function generate(key: string, first: string, body: string): Promise<Generated> {
  const all = [...new Set([first, ...(Deno.env.get("GEMINI_FALLBACKS")?.split(",") ?? FALLBACKS)])];
  const awake = all.filter((m) => (resting.get(m) ?? 0) < Date.now());
  const models = awake.length ? awake : all;
  const end = Date.now() + TOTAL_MS;
  let quota = false, busy = false;
  for (const model of models) {
    for (let attempt = 0; attempt < 2; attempt++) {
      const left = end - Date.now();
      if (left < 2000) return { error: busy ? "busy" : quota ? "quota" : "llm" };
      let res: Response;
      try {
        res = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`,
          {
            method: "POST",
            signal: AbortSignal.timeout(Math.min(left, EACH_MS)),
            headers: { "content-type": "application/json", "x-goog-api-key": key },
            body,
          },
        );
      } catch (e) {
        console.error("gemini", model, String(e));
        busy = true;
        break;
      }
      if (res.ok) {
        console.log("gemini ok", model);
        return { res };
      }
      // status and Google's message only: never the content or the key
      console.error("gemini", res.status, model, (await res.text()).replace(/\s+/g, " ").slice(0, 300));
      if (res.status === 429) {
        quota = true;
        resting.set(model, Date.now() + 10 * 60 * 1000);
        break;
      }
      if (res.status !== 503 && res.status !== 500) break;
      busy = true;
      await new Promise((r) => setTimeout(r, 800 * (attempt + 1)));
    }
  }
  return { error: busy ? "busy" : quota ? "quota" : "llm" };
}

// kind 'notes': a photo of the student's own course page, to revise it.
// The app grades the answers itself (keywords), never the model.
const NOTES = {
  type: "OBJECT",
  properties: {
    unreadable: { type: "BOOLEAN" },
    text: { type: "STRING" },
    questions: {
      type: "ARRAY",
      maxItems: 3,
      items: {
        type: "OBJECT",
        properties: {
          q: { type: "STRING" },
          attendu: { type: "STRING" },
          cles: { type: "ARRAY", maxItems: 3, items: { type: "STRING" } },
        },
        required: ["q", "attendu", "cles"],
      },
    },
  },
  required: ["unreadable", "text", "questions"],
} as const;

const NOTES_INSTRUCTION =
  "C'est un cours d'un étudiant tunisien : la photo d'une page, ou un PDF. " +
  "text : recopie le texte lisible (4000 caractères au plus), sans rien ajouter. " +
  "questions : 3 questions de révision au plus, uniquement sur ce texte. " +
  "q : la question en Derja tunisienne en lettres latines, les termes techniques en français. " +
  "attendu : la réponse attendue, une phrase courte en français tirée du texte. " +
  "cles : 1 à 2 mots-clés indispensables à la réponse, recopiés exactement du texte (mots courts, sans article). " +
  "Si le document est illisible, flou ou sans texte de cours : unreadable = true, text vide, questions vides. N'invente jamais.";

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
    (kind !== "auto" && kind !== "timetable" && kind !== "exams" && kind !== "notes") ||
    // "" = the student has not chosen a group yet
    typeof group !== "string" || group.length > 40 ||
    !Array.isArray(rooms) || rooms.length > 200 || !rooms.every((r) => typeof r === "string") ||
    !Array.isArray(slots) || slots.length !== 6 ||
    !slots.every((s) => Array.isArray(s) && s.length === 2 && s.every((x) => typeof x === "string"))
  ) {
    return fail("input", 400);
  }

  // rate limit: 30 document reads per owner over 24 h ('auto' counts as a
  // timetable read: ai_calls.kind keeps its three values)
  // a revision photo counts as a Campy call (80 a day, with the chat)
  const notes = kind === "notes";
  const callKind = notes ? "campy" : kind === "exams" ? "exams" : "timetable";
  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { count, error: countError } = await supabase
    .from("ai_calls")
    .select("id", { count: "exact", head: true })
    .eq("owner", user.id)
    .in("kind", notes ? ["campy"] : ["timetable", "exams"])
    .gte("created_at", since);
  if (countError) return fail("llm");
  if ((count ?? 0) >= (notes ? 80 : QUOTA_PER_DAY)) {
    return json({ unreadable: true, error: "quota" }, 429);
  }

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
  // the app compares the groups itself: the model reads what is written
  const level = group.split("-")[0];
  const who = group === ""
    ? `Le groupe de l'étudiant n'est pas connu : lis tout le document. `
    : `L'étudiant est dans le groupe ${group} (niveau ${level}). ` +
      `Un document pour tout le niveau ${level} le concerne. ` +
      `Si le document couvre plusieurs groupes, lis seulement ce qui concerne ${group} ou tout le niveau ${level}. ` +
      `S'il porte sur un seul groupe ou niveau, même différent, lis-le en entier. `;
  const base =
    `Lis UNIQUEMENT ce qui est écrit dans le document. ` + who +
    `« TP1 », « TP2 » ou « (TP1+TP2) » sont des sous-groupes de TP, pas un autre groupe : lis aussi leurs séances. ` +
    `Si un champ est illisible ou absent, mets null. Ne devine jamais. ` +
    `Les salles possibles sont: ${(rooms as string[]).join(", ")}. ` +
    `Les créneaux sont: ${(slots as string[][]).map((s) => s.join("–")).join(", ")}.`;
  const instruction = notes ? NOTES_INSTRUCTION : kind !== "auto" ? base : `${base} ` +
    `Détermine si le document est un emploi du temps (doc_type = timetable) ou un calendrier d'examens ou de DS (doc_type = exams). ` +
    `group_detected : le groupe ou niveau écrit dans l'en-tête, recopié tel quel, sinon null. ` +
    `Pour un calendrier d'examens : une entrée dans exams par épreuve (matiere, date, heure, salle). ` +
    `Recopie le nom de la salle exactement comme il est écrit, même s'il n'est pas dans la liste. ` +
    `Si le calendrier contient un tableau « Groupe → Salle » (TP1 → Salle 1, TP2 → Salle 2, …), recopie-le dans salles_tp de CHAQUE examen concerné : une entrée {tp, salle} par ligne du tableau. Ne devine jamais une salle absente du tableau. ` +
    `Heures au format HH:MM (8h30 → 08:30). ` +
    `Si un champ est illisible : null. Ne devine jamais. ` +
    `weekday : 1 = lundi … 6 = samedi. Date au format YYYY-MM-DD. ` +
    `Si le document n'est ni l'un ni l'autre : doc_type = other, entries et exams vides.`;
  try {
    const data64 = encodeBase64(new Uint8Array(await blob.arrayBuffer()));
    const g = await generate(
        key,
        model,
        JSON.stringify({
          contents: [{
            role: "user",
            parts: [{ text: instruction }, { inline_data: { mime_type: mime, data: data64 } }],
          }],
          generationConfig: {
            temperature: 0,
            responseMimeType: "application/json",
            responseSchema: notes
              ? NOTES
              : kind === "auto"
              ? AUTO
              : SCHEMAS[kind as "timetable" | "exams"],
          },
        }),
    );
    if ("error" in g) {
      return g.error === "quota"
        ? json({ unreadable: true, error: "quota" }, 429)
        : fail(g.error);
    }
    const res = g.res;
    const out = await res.json();
    const text = out?.candidates?.[0]?.content?.parts?.[0]?.text;
    const parsed = JSON.parse(text ?? "");
    if (!parsed || typeof parsed !== "object") return fail("llm");
    // what was read, never the content
    console.log(
      "doc",
      JSON.stringify({
        doc_type: parsed.doc_type,
        group: parsed.group_detected ?? null,
        unreadable: parsed.unreadable,
        entries: parsed.entries?.length ?? 0,
        exams: parsed.exams?.length ?? 0,
        questions: parsed.questions?.length ?? 0,
      }),
    );
    return json(parsed);
  } catch (e) {
    console.error("gemini", String(e));
    return fail("timeout");
  }
});
