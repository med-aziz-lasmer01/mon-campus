// Every Campy IA reply is checked against the facts it cites before it is
// shown: words AND meaning, for every intent. Anything it cannot prove is
// rejected.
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
// digits not glued to letters (Arabizi words like "3andek", "S1" are ignored)
final _number = RegExp(r'(?<![A-Za-z0-9])\d+(?![A-Za-z0-9])');
const _months = [
  'janv', 'janvier', 'fevr', 'fevrier', 'mars', 'avril', 'avr', 'mai', //
  'juin', 'juil', 'juillet', 'aout', 'sept', 'septembre', 'oct', 'octobre',
  'nov', 'novembre', 'dec', 'decembre',
];

// Room mentions, matched on the normalised sentence (lower case, accents
// removed): salle 7, salla 7, room 7, salle B, salle L1, salle s7, info 3,
// info3, labo telecom2, amphi, lp3. Not rooms: "S1" / "session S1" /
// "semestre S1" (a bare s<n> needs a room word), "salle d'info",
// "salle de …" (a letter glued to ' or another letter is not Salle A–E).
const _roomWord = r'(?:salle|salla|room)';
final _rooms = <(RegExp, String)>[
  (
    RegExp('\\b$_roomWord\\s*(\\d{1,2}|l\\s*[12]|[a-e])(?![a-z0-9\'’])'),
    'salle',
  ),
  (RegExp('\\b$_roomWord\\s+s\\s?(\\d{1,2})\\b'), 'salle'),
  (RegExp('\\bs\\s?(\\d{1,2})\\s+$_roomWord\\b'), 'salle'),
  (RegExp(r'\binfo\s*(\d{1,2})\b'), 'info'),
  (RegExp(r'\blabo\s+(telecom\s*\d*|electro|phys\s*\d*)'), 'labo'),
  (RegExp(r'\b(amphi)\b'), ''),
  (RegExp(r'\blp\s*(\d)\b'), 'lp'),
];

String _roomKey(String s) => norm(s).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Words saying a room is NOT free (Derja / French / English), normalised.
const _negations = {
  'ma', 'mouch', 'mech', 'pas', 'occupee', 'occupe', 'reservee', 'reserve', //
  '3amra', 'mesker', 'm3abbia', 'not', 'taken', 'occupied', 'booked',
};

/// Words presenting a room as usable now.
const _positives = {
  'fergha', 'libre', 'libres', 'emchi', 'rou7', 'a9ra', 'nqra', 'free', //
  'available',
};

/// Clause breaks: a keyword only speaks about a room of its own clause.
const _breaks = {'ama', 'mais', 'but', 'however'};
const _freeStatus = {'ok', 'me'};
const _window = 3;

class _Mention {
  _Mention(this.id, this.from, this.to, {required this.key});
  final String? id; // null = not one of the 26
  final String key;
  final int from, to; // token range, inclusive
  bool pos = false, neg = false;
}

/// Room ids named in [dj], and the mentions that match none of [rooms].
({Set<String> ids, Set<String> unknown}) roomsIn(
  String dj,
  List<String> rooms,
) {
  final ms = _mentions(norm(dj), rooms, _tokens(norm(dj)));
  return (
    ids: {for (final m in ms) ?m.id},
    unknown: {
      for (final m in ms)
        if (m.id == null) m.key,
    },
  );
}

typedef _Tok = ({String w, int start, int end});

List<_Tok> _tokens(String t) => [
  for (final m in RegExp(r'[a-z0-9]+|[.,;:!?]').allMatches(t))
    (w: m[0]!, start: m.start, end: m.end),
];

List<_Mention> _mentions(String t, List<String> rooms, List<_Tok> toks) {
  final byKey = {for (final r in rooms) _roomKey(r): r};
  final out = <_Mention>[];
  for (final (re, prefix) in _rooms) {
    for (final m in re.allMatches(t)) {
      final k = _roomKey('$prefix${m[1]}');
      var from = -1, to = -1;
      for (var i = 0; i < toks.length; i++) {
        if (toks[i].start >= m.start && toks[i].end <= m.end) {
          if (from < 0) from = i;
          to = i;
        }
      }
      if (from < 0) continue;
      out.add(_Mention(byKey[k], from, to, key: k));
    }
  }
  return out;
}

/// Marks, for each mention, a positive / negation word of its own clause
/// within [_window] tokens. A word belongs to the nearest mention only. A
/// positive word right after a negation ("mouch fergha", "pas libre") is a
/// negation.
void _scope(List<_Mention> ms, List<_Tok> toks) {
  bool brk(int i) =>
      RegExp(r'^[.,;:!?]$').hasMatch(toks[i].w) || _breaks.contains(toks[i].w);
  int clause(int i) {
    var c = 0;
    for (var j = 0; j < i; j++) {
      if (brk(j)) c++;
    }
    return c;
  }

  for (var i = 0; i < toks.length; i++) {
    final w = toks[i].w;
    final isNeg = _negations.contains(w);
    final isPos = _positives.contains(w);
    if (!isNeg && !isPos) continue;
    if (ms.any((m) => i >= m.from && i <= m.to)) continue; // part of a name
    final negated =
        isPos &&
        [for (var j = i - 1; j >= 0 && j >= i - 2 && !brk(j); j--) toks[j].w]
            .any(_negations.contains);
    _Mention? best;
    var bestD = 1 << 30;
    for (final m in ms) {
      if (clause(m.from) != clause(i)) continue;
      final d = i < m.from ? m.from - i : i - m.to;
      if (d <= _window && d < bestD) {
        best = m;
        bestD = d;
      }
    }
    if (best == null) continue;
    if (isPos && !negated) {
      best.pos = true;
    } else {
      best.neg = true;
    }
  }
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
  // campus: at least one fact; general: may cite none. Never an unknown id.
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

  // rooms — every intent: one of the 26, in a cited fact, and its meaning
  // matches its status (each mention judged by the words next to it)
  final t = norm(dj), toks = _tokens(t);
  final ms = _mentions(t, rooms, toks);
  if (ms.any((m) => m.id == null)) return no(r.intent, 'salle inconnue');
  _scope(ms, toks);
  for (final id in {for (final m in ms) m.id!}) {
    if (!low.contains(id.toLowerCase())) return no(r.intent, 'salle');
    final mine = ms.where((m) => m.id == id);
    final pos = mine.any((m) => m.pos), neg = mine.any((m) => m.neg);
    final status = byId['salle:$id']?.status;
    final free = id == decisionRoom || _freeStatus.contains(status);
    if (free) {
      // a free room said to be taken (and never said free): wrong
      if (neg && !pos) return no(r.intent, 'salle libre niée');
      continue;
    }
    // not free (or status unknown): "fergha / emchi …" next to it → reject,
    // even if a negation is also near
    if (pos) return no(r.intent, 'salle pas libre');
    if (neg) continue;
    // a plain mention: only when a cited course / exam fact names it
    final anchored = cited.any(
      (f) => !f.id.startsWith('salle:') && f.text.contains(id),
    );
    if (!anchored) return no(r.intent, 'salle pas libre');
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
