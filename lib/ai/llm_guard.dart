// Every Campy IA reply is checked against the facts it cites before it is
// shown. Anything it cannot prove is rejected.
import 'grading.dart';
import 'llm_client.dart';

const llmIntents = ['examens', 'cours', 'salles', 'annonces', 'none'];

class GuardResult {
  const GuardResult(this.accepted, this.intent, this.cited, this.reason);

  /// The sentence may be shown.
  final bool accepted;

  /// A valid tool intent ('none' when the model has none or failed).
  final String intent;
  final List<Fact> cited;
  final String reason;
}

final _time = RegExp(r'(\d{1,2})\s*[:hH]\s*(\d{2})');
// digits not glued to letters (Arabizi words like "3andek" are ignored)
final _number = RegExp(r'(?<![A-Za-z0-9])\d+(?![A-Za-z0-9])');
final _room = RegExp(
  r'\b(?:[Ss]alle\s+(?:\d+|[A-Z]\d?)|Info\s+\d+|Labo\s+[A-Z][\w]*(?:\s+\d+)?|Amphi|AMPHI|LP3)\b',
);
const _months = [
  'janv', 'janvier', 'fevr', 'fevrier', 'mars', 'avril', 'avr', 'mai', //
  'juin', 'juil', 'juillet', 'aout', 'sept', 'septembre', 'oct', 'octobre',
  'nov', 'novembre', 'dec', 'decembre',
];

String _hm(String h, String m) => '${h.padLeft(2, '0')}:$m';

/// Validates [r] against [pack]. [subjects]: every subject name the app
/// knows (a subject named in the sentence must be in the cited facts).
GuardResult guardReply(
  LlmReply? r,
  List<Fact> pack, {
  Iterable<String> subjects = const [],
}) {
  GuardResult no(String intent, String why) =>
      GuardResult(false, intent, const [], why);
  if (r == null || r.error != null) return no('none', r?.error ?? 'none');
  if (!llmIntents.contains(r.intent)) return no('none', 'intent');
  if (r.intent == 'none') return no('none', 'none');
  final byId = {for (final f in pack) f.id: f};
  final dj = r.dj.trim();
  if (dj.isEmpty || dj.length > 280) return no(r.intent, 'longueur');
  if (r.factIds.isEmpty || !r.factIds.every(byId.containsKey)) {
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
  // rooms
  for (final m in _room.allMatches(dj)) {
    final name = m[0]!.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (!low.contains(name)) return no(r.intent, 'salle');
  }
  // subjects
  for (final s in subjects) {
    final w = normW(s);
    if (w.trim().length < 3) continue;
    if (djw.contains(w) && !textw.contains(w)) return no(r.intent, 'matiere');
  }
  return GuardResult(true, r.intent, cited, 'ok');
}
