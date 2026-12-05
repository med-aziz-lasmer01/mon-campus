// What a database event says to the students. Only published values are
// written: a missing time or room is left out, never invented.
export interface Note {
  title: string;
  body: string;
  /** null = everyone */
  groupe: string | null;
  screen: "cours" | "infos";
  /** The announcement's source: a tap on the notification opens it. */
  url?: string;
}

type Row = Record<string, unknown>;

const days = [
  "lundi",
  "mardi",
  "mercredi",
  "jeudi",
  "vendredi",
  "samedi",
  "dimanche",
];

const hm = (t: unknown) => (t ? String(t).slice(0, 5) : null);
const dm = (d: unknown) =>
  d ? `${String(d).slice(8, 10)}/${String(d).slice(5, 7)}` : null;
const line = (...parts: unknown[]) => parts.filter(Boolean).join(" · ");

const changed = (a: Row, b: Row, keys: string[]) =>
  keys.some((k) => a[k] !== b[k]);

function session(type: string, r: Row, old: Row | null): Note | null {
  let title: string;
  if (type === "INSERT") {
    if (r.statut === "annule") return null;
    title = "Nouveau cours";
  } else if (!old) {
    return null;
  } else if (r.statut === "annule") {
    if (old.statut === "annule") return null;
    title = "Cours annulé";
  } else if (
    changed(r, old, ["jour", "debut", "fin", "salle_id", "statut"])
  ) {
    title = "Cours déplacé";
  } else {
    return null;
  }
  const hours = [hm(r.debut), hm(r.fin)].filter(Boolean).join("–");
  return {
    title,
    body: line(r.matiere, days[Number(r.jour) - 1], hours, r.salle_id),
    groupe: String(r.groupe_id),
    screen: "cours",
  };
}

const examBody = (r: Row) =>
  line(r.matiere, dm(r.date), hm(r.debut), r.salle_id);

function exam(type: string, r: Row, old: Row | null): Note | null {
  let title: string;
  if (type === "INSERT") {
    if (r.statut === "annule") return null;
    title = "Examen publié";
  } else if (!old) {
    return null;
  } else if (r.statut === "annule") {
    if (old.statut === "annule") return null;
    title = "Examen annulé";
  } else if (
    changed(r, old, ["date", "debut", "fin", "salle_id", "statut"])
  ) {
    title = "Examen modifié";
  } else {
    return null;
  }
  return {
    title,
    body: examBody(r),
    groupe: String(r.groupe_id),
    screen: "cours",
  };
}

export function messagesFor(
  event: { kind?: string; table?: string; type?: string; record?: Row; old?: Row | null },
  tomorrow: Row[],
): Note[] {
  if (event.kind === "rappel") {
    return tomorrow.map((e) => ({
      title: "Examen demain",
      body: examBody(e),
      groupe: String(e.groupe_id),
      screen: "cours",
    }));
  }
  const r = event.record;
  if (!r || !event.type) return [];
  if (event.table === "annonces") {
    return event.type === "INSERT"
      ? [{
        title: String(r.titre),
        body: String(r.texte ?? r.categorie ?? "").slice(0, 200),
        groupe: r.cible ? String(r.cible) : null,
        screen: "infos",
        ...(r.source_url ? { url: String(r.source_url) } : {}),
      }]
      : [];
  }
  const note = event.table === "seances"
    ? session(event.type, r, event.old ?? null)
    : event.table === "examens"
    ? exam(event.type, r, event.old ?? null)
    : null;
  return note ? [note] : [];
}
