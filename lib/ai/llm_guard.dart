// Every Campy IA reply is checked against the facts it cites before it is
// shown: words AND meaning. Anything it cannot prove is rejected.
import 'grading.dart';
import 'llm_client.dart';

/// campus: answered from the facts (cited). general: greeting, advice,
/// culture — may cite nothing, but must not name an uncited fact.
const llmIntents = ['campus', 'general', 'none'];

/// The tool of a campus reply: the most cited tool (ties: first cited).
String? toolOf(List<Fact> cited) {
  final n = <String, int>{};
  for (final f in cited) {
    n[f.tool] = (n[f.tool] ?? 0) + 1;
  }
  String? best;
  for (final f in cited) {
    if (best == null || n[f.tool]! > n[best]!) best = f.tool;
  }
  return best;
}

class GuardResult {
  const GuardResult(this.accepted, this.intent, this.cited, this.reason);

  /// The sentence may be shown.
  final bool accepted;

  /// campus | general | none ('none' when the model has none or failed).
  final String intent;
  final List<Fact> cited;
  final String reason;
}

final _time = RegExp(r'(\d{1,2})\s*[:hH]\s*(\d{2})');
// digits not glued to letters (Arabizi words like "3andek" are ignored)
final _number = RegExp(r'(?<![A-Za-z0-9])\d+(?![A-Za-z0-9])');
const _months = [
  'janv', 'janvier', 'fevr', 'fevrier', 'mars', 'avril', 'avr', 'mai', //
  'juin', 'juil', 'juillet', 'aout', 'sept', 'septembre', 'oct', 'octobre',
  'nov', 'novembre', 'dec', 'decembre',
];

// Room mentions in any case / spelling, matched on the normalised sentence
// (accents removed, lower case): salle 7, salla 7, s7, info 3, info3,
// labo …, amphi, lp3.
final _rooms = <(RegExp, String)>[
  (RegExp(r'\b(?:salle|salla)\s*(\d{1,2}|l\s*[12]|[a-e])\b'), 'salle'),
  (RegExp(r'\bs\s?(\d{1,2})\b'), 'salle'),
  (RegExp(r'\binfo\s*(\d{1,2})\b'), 'info'),
  (RegExp(r'\blabo\s+([a-z]+(?:\s*\d)?)'), 'labo'),
  (RegExp(r'\b(amphi)\b'), ''),
  (RegExp(r'\blp\s*(3)\b'), 'lp'),
];

String _roomKey(String s) => norm(s).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Words saying a room is NOT free (Derja / French), normalised.
const _negations = [
  'ma', 'mouch', 'mech', 'pas', 'occupee', 'reservee', '3amra', //
];
const _freeStatus = {'ok', 'me'};

/// Room ids named in [dj], and the mentions that match none of [rooms].
({Set<String> ids, Set<String> unknown}) roomsIn(
  String dj,
  List<String> rooms,
) {
  final byKey = {for (final r in rooms) _roomKey(r): r};
  final t = norm(dj);
  final ids = <String>{}, unknown = <String>{};
  for (final (re, prefix) in _rooms) {
    for (final m in re.allMatches(t)) {
      final k = _roomKey('$prefix${m[1]}');
      final id = byKey[k];
      id == null ? unknown.add(k) : ids.add(id);
    }
  }
  return (ids: ids, unknown: unknown);
}

String _hm(String h, String m) => '${h.padLeft(2, '0')}:$m';

/// Validates [r] against [pack]. [subjects]: every subject name the app
/// knows (a subject named in the sentence must be in the cited facts).
/// [rooms]: the 26 room ids. [decisionRoom]: the room of the decision card.
GuardResult guardReply(
  LlmReply? r,
  List<Fact> pack, {
  Iterable<String> subjects = const [],
  List<String> rooms = const [],
  String? decisionRoom,
}) {
  GuardResult no(String intent, String why) =>
      GuardResult(false, intent, const [], why);
  if (r == null || r.error != null) return no('none', r?.error ?? 'none');
  if (!llmIntents.contains(r.intent)) return no('none', 'intent');
  if (r.intent == 'none') return no('none', 'none');
  final byId = {for (final f in pack) f.id: f};
  final dj = r.dj.trim();
  if (dj.isEmpty || dj.length > 280) return no(r.intent, 'longueur');
  if ((r.factIds.isEmpty && r.intent == 'campus') ||
      !r.factIds.every(byId.containsKey)) {
    return no(r.intent, 'fact_id');
  }
  final cited = [for (final id in r.factIds) byId[id]!];
  final text = cited.map((f) => f.text).join(' \n ');
  final low = text.toLowerCase();
  final citedTimes = {
    for (final m in _time.allMatches(text)) _hm(m[1]!, m[2]!),
  };
  final citedNumbers = {
    for (final m in _number.allMatches(text)) int.parse(m[0]!),
  };

  // rooms: one of the 26, cited, and — for salles — free unless negated
  final named = roomsIn(dj, rooms);
  if (named.unknown.isNotEmpty) return no(r.intent, 'salle inconnue');
  final djw0 = normW(dj);
  final negated = _negations.any((w) => djw0.contains(' $w '));
  for (final id in named.ids) {
    if (!low.contains(id.toLowerCase())) return no(r.intent, 'salle');
    if (r.intent != 'campus' || id == decisionRoom) continue;
    Fact? f;
    for (final c in cited) {
      if (c.id == 'salle:$id') f = c;
    }
    final free = f != null && _freeStatus.contains(f.status);
    if (!free && !negated) return no(r.intent, 'salle pas libre');
  }
  // times
  for (final m in _time.allMatches(dj)) {
    if (!citedTimes.contains(_hm(m[1]!, m[2]!))) return no(r.intent, 'heure');
  }
  // numbers (dates, counts, J-n) outside the times already checked
  final rest = dj.replaceAll(_time, ' ');
  for (final m in _number.allMatches(rest)) {
    if (!citedNumbers.contains(int.parse(m[0]!))) {
      return no(r.intent, 'nombre');
    }
  }
  // month names
  final djw = normW(dj), textw = normW(text);
  for (final mo in _months) {
    if (djw.contains(' $mo ') && !textw.contains(' $mo ')) {
      return no(r.intent, 'date');
    }
  }
  // subjects
  for (final s in subjects) {
    final w = normW(s);
    if (w.trim().length < 3) continue;
    if (djw.contains(w) && !textw.contains(w)) return no(r.intent, 'matiere');
  }
  return GuardResult(true, r.intent, cited, 'ok');
}
