// node --experimental-strip-types supabase/functions/notify/messages_test.mjs
import assert from "node:assert/strict";
import { messagesFor } from "./messages.ts";

const s = { groupe_id: "SI2-Gr1", matiere: "JEE", jour: 4, debut: "08:30:00", fin: "10:00:00", salle_id: "Salle 1", statut: "prevu" };
const of = (table, type, record, old) => messagesFor({ table, type, record, old }, []);

assert.equal(of("seances", "INSERT", s)[0].title, "Nouveau cours");
const moved = of("seances", "UPDATE", { ...s, jour: 5, statut: "deplace" }, s)[0];
assert.deepEqual([moved.title, moved.groupe, moved.body], ["Cours déplacé", "SI2-Gr1", "JEE · vendredi · 08:30–10:00 · Salle 1"]);
assert.equal(of("seances", "UPDATE", { ...s, statut: "annule" }, s)[0].title, "Cours annulé");
assert.equal(of("seances", "UPDATE", { ...s, enseignant: "x" }, s).length, 0);
const ex = of("examens", "INSERT", { groupe_id: "SI3", matiere: "Algo", date: "2026-12-08", debut: null, salle_id: null, statut: "prevu" })[0];
assert.equal(ex.body, "Algo · 08/12");
assert.equal(of("annonces", "INSERT", { titre: "T", texte: "x", cible: null })[0].groupe, null);
assert.equal(of("annonces", "UPDATE", { titre: "T" }, {}).length, 0);
assert.equal(messagesFor({ kind: "rappel" }, [{ groupe_id: "SI3", matiere: "Algo", date: "2026-12-08" }])[0].title, "Examen demain");
const linked = of("annonces", "INSERT", { titre: "T", texte: "x", cible: null, source_url: "https://facebook.com/p/1" })[0];
assert.equal(linked.url, "https://facebook.com/p/1");
console.log("messages: all assertions passed");
