// Campy IA — called only when the app's router returns 'none'.
// The Gemini key and model are Supabase secrets (GEMINI_API_KEY, GEMINI_MODEL);
// they never reach the app. The app re-checks every reply against its facts.
import { createClient } from "npm:@supabase/supabase-js@2";

const TOOLS = ["examens", "cours", "salles", "annonces"] as const;
// campus: answered from the facts (cited); general: greeting, culture,
// advice, motivation (free, short, never an uncited fact); none: unknown.
const INTENTS = ["campus", "general", "none"];
const QUOTA_PER_DAY = 40;

const SYSTEM =
  "Tu es Campy, assistant de campus amical. Réponds dans LA MÊME LANGUE que le message de l'utilisateur : anglais → anglais, français → français, derja (arabe tunisien en lettres latines) → derja. 1-2 phrases. Si la question concerne le campus (emploi, examens, salles, annonces), réponds UNIQUEMENT à partir des faits fournis et cite leurs ids. Sinon (salutation, culture générale, conseil, motivation), réponds librement et brièvement, mais n'invente JAMAIS une salle, une heure, une date, un nombre ou un nom de matière. Si tu ne sais pas, dis-le. " +
  "Format : intent = campus (réponse tirée des faits, fact_ids non vide), general (réponse libre, fact_ids peut être vide) ou none (tu ne sais pas : dj vide).";

const NONE = { intent: "none", dj: "", fact_ids: [] as string[] };

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

type Fact = { id: string; tool: string; text: string };

function parseInput(b: unknown): { q: string; group: string; facts: Fact[] } | null {
  if (!b || typeof b !== "object") return null;
  const { q, group, facts } = b as Record<string, unknown>;
  if (typeof q !== "string" || q.length === 0 || q.length > 300) return null;
  if (typeof group !== "string" || group.length > 40) return null;
  if (!Array.isArray(facts) || facts.length > 40) return null;
  const out: Fact[] = [];
  for (const f of facts) {
    if (!f || typeof f !== "object") return null;
    const { id, tool, text } = f as Record<string, unknown>;
    if (typeof id !== "string" || typeof text !== "string") return null;
    if (!TOOLS.includes(tool as typeof TOOLS[number])) return null;
    if (id.length > 80 || text.length > 400) return null;
    out.push({ id, tool: tool as string, text });
  }
  return { q, group, facts: out };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);

  // 1 · a valid user JWT (the app's anonymous session)
  const auth = req.headers.get("Authorization") ?? "";
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: auth } } },
  );
  const { data: { user }, error: authError } = await supabase.auth.getUser(
    auth.replace(/^Bearer\s+/i, ""),
  );
  if (authError || !user) return json({ error: "auth" }, 401);

  let input;
  try {
    input = parseInput(await req.json());
  } catch {
    input = null;
  }
  if (!input) return json({ error: "input" }, 400);

  // 2 · rate limit: 40 'campy' calls per owner over the last 24 h (RLS: own rows)
  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { count, error: countError } = await supabase
    .from("ai_calls")
    .select("id", { count: "exact", head: true })
    .eq("owner", user.id)
    .eq("kind", "campy")
    .gte("created_at", since);
  if (countError) return json({ ...NONE, error: "llm" });
  if ((count ?? 0) >= QUOTA_PER_DAY) return json({ error: "quota" }, 429);
  const { error: insertError } = await supabase
    .from("ai_calls")
    .insert({ owner: user.id, kind: "campy" });
  if (insertError) return json({ ...NONE, error: "llm" });

  // 3 · Gemini generateContent, JSON only, 8 s timeout
  const key = Deno.env.get("GEMINI_API_KEY");
  const model = Deno.env.get("GEMINI_MODEL");
  if (!key || !model) return json({ ...NONE, error: "llm" });
  const prompt = JSON.stringify({ question: input.q, groupe: input.group, faits: input.facts });
  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`,
      {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: { "content-type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: SYSTEM }] },
          contents: [{ role: "user", parts: [{ text: prompt }] }],
          generationConfig: {
            temperature: 0.3,
            responseMimeType: "application/json",
            responseSchema: {
              type: "OBJECT",
              properties: {
                intent: { type: "STRING", enum: INTENTS },
                dj: { type: "STRING" },
                fact_ids: { type: "ARRAY", items: { type: "STRING" } },
              },
              required: ["intent", "dj", "fact_ids"],
            },
          },
        }),
      },
    );
    if (!res.ok) return json({ ...NONE, error: "llm" });
    const data = await res.json();
    const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
    const out = JSON.parse(text ?? "");
    if (
      !INTENTS.includes(out?.intent) || typeof out?.dj !== "string" ||
      !Array.isArray(out?.fact_ids) || !out.fact_ids.every((x: unknown) => typeof x === "string")
    ) {
      return json({ ...NONE, error: "llm" });
    }
    return json({ intent: out.intent, dj: out.dj, fact_ids: out.fact_ids });
  } catch {
    return json({ ...NONE, error: "llm" });
  }
});
