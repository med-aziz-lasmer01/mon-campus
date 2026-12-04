// Every Campy IA reply is checked against the facts it cites before it is
// shown: words AND meaning, in every language. Anything it cannot prove is
// rejected.
import 'grading.dart';
import 'llm_client.dart';

/// campus: answered from the cited facts; general: study help with no campus
/// fact at all; refuse: off topic, one polite sentence.
const llmKinds = ['campus', 'general', 'refuse'];

/// Languages in which a campus reply can be checked.
const campusLangs = {'aeb-latn', 'fr', 'en', 'ar'};

const maxReplyLen = 1200, maxRefuseLen = 200;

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
  const GuardResult(
    this.accepted,
    this.kind,
    this.cited,
    this.reason, {
    this.goRoom,
    this.openScreen,
  });

  /// The reply may be shown.
  final bool accepted;

  /// campus | general | refuse ('none' when the model failed).
  final String kind;
  final List<Fact> cited;
  final String reason;

  /// action go_room, only for a cited room that is free.
  final String? goRoom;

  /// action open_screen: cours | salles | annonces.
  final String? openScreen;
}

// ------------------------------------------------------------ normalisation
final _arabicMarks = RegExp('[ً-ٰٟـ]');
final _alef = RegExp('[آأإٱ]'); // آ أ إ ٱ → ا

/// Arabic-Indic and Persian digits → 0-9, accents and Arabic marks removed,
/// lower case, "isn't" → "isnt".
String normalize(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + r - 0x06F0);
    } else {
      b.writeCharCode(r);
    }
  }
  return norm(b.toString())
      .replaceAll(_arabicMarks, '')
      .replaceAll(_alef, 'ا')
      .replaceAll(RegExp(r"n['’]t(?![a-z])"), 'nt');
}

// ------------------------------------------------------------ room mentions
const _roomWord =
    r'(?:(?<![a-z0-9])(?:salle|salla|classroom|room|hall)(?![a-z])|(?:ال)?قاع[ةه])';
const _num = r'\s*(?:n[°o]\s*|num(?:ero)?\s*|number\s*|رقم\s*)?';

/// Matched on the normalised sentence. Not rooms: "S1" / "session S1" /
/// "semestre S1" (a bare `s<n>` needs a room word), "salle d'info",
/// "salle de …" (a letter glued to ' or another letter is not Salle A–E).
final _patterns = <(RegExp, String)>[
  (
    RegExp('$_roomWord$_num(\\d{1,3}|l\\s*[12]|[a-e])(?![a-z0-9\'’])'),
    'salle',
  ),
  (RegExp('$_roomWord\\s+s\\s?(\\d{1,2})(?![a-z0-9])'), 'salle'),
  (RegExp('(?<![a-z0-9])s\\s?(\\d{1,2})\\s+$_roomWord'), 'salle'),
  (RegExp(r'(?<![a-z0-9])info\s*(\d{1,2})(?![a-z0-9])'), 'info'),
  (
    RegExp(
      r'(?:(?<![a-z0-9])(?:laboratory|labo|lab)(?![a-z])|(?:ال)?مخبر)'
      r'\s+(telecom\s*\d*|electro[a-z]*|phys[a-z]*\s*\d*|chimie\s*\d*|chemistry\s*\d*|bio[a-z]*\s*\d*|\d{1,2})',
    ),
    'labo',
  ),
  (RegExp(r'(?<![a-z0-9])(amphi)(?:theatre|theater)?(?![a-z])'), ''),
  (RegExp('(?:ال)?(مدرج)'), 'amphi'),
  (RegExp(r'(?<![a-z0-9])lp\s*(\d)(?![a-z0-9])'), 'lp'),
];

String _roomKey(String s) => norm(s).replaceAll(RegExp(r'[^a-z0-9]'), '');

String _mentionKey(String prefix, String name) {
  if (prefix == 'amphi') return 'amphi';
  var n = _roomKey(name);
  if (prefix == 'labo') {
    n = n
        .replaceFirst(RegExp(r'^electro[a-z]*'), 'electro')
        .replaceFirst(RegExp(r'^phys[a-z]*'), 'phys');
  }
  return '$prefix$n';
}

class _Mention {
  _Mention(this.id, this.start, this.end, {required this.key, this.text = false});
  final String? id; // null = not an allowed room
  final String key;
  final int start, end; // characters
  final bool text; // the student's own roomText
  int from = 0, to = 0; // tokens
  bool pos = false, neg = false;
}

List<_Mention> _mentions(String t, List<String> rooms, List<String> roomTexts) {
  final out = <_Mention>[];
  bool overlaps(int s, int e) => out.any((m) => s < m.end && e > m.start);
  // the student's own room names first: they win over the patterns
  for (final rt in roomTexts) {
    final parts = [
      for (final m in RegExp(r'[a-z]+|\d+').allMatches(norm(rt))) m[0]!,
    ];
    if (parts.isEmpty) continue;
    final re = RegExp(
      '(?<![a-z0-9])${parts.join(r'[\s\-./]*')}(?![a-z0-9])',
    );
    for (final m in re.allMatches(t)) {
      if (!overlaps(m.start, m.end)) {
        out.add(_Mention(rt, m.start, m.end, key: _roomKey(rt), text: true));
      }
    }
  }
  final byKey = {for (final r in rooms) _roomKey(r): r};
  for (final (re, prefix) in _patterns) {
    for (final m in re.allMatches(t)) {
      if (overlaps(m.start, m.end)) continue;
      final k = _mentionKey(prefix, m[1]!);
      out.add(_Mention(byKey[k], m.start, m.end, key: k));
    }
  }
  return out;
}

/// Room ids named in [text], and the mentions that match no allowed room.
({Set<String> ids, Set<String> unknown}) roomsIn(
  String text,
  List<String> rooms, [
  List<String> roomTexts = const [],
]) {
  final ms = _mentions(normalize(text), rooms, roomTexts);
  return (
    ids: {for (final m in ms) ?m.id},
    unknown: {
      for (final m in ms)
        if (m.id == null) m.key,
    },
  );
}

// ------------------------------------------------------------ meaning
/// Words presenting a room as usable.
const _positives = {
  'fergha', 'libre', 'libres', 'emchi', 'rou7', 'a9ra', 'nqra', 'free', //
  'available', 'empty', 'vide', 'disponible', 'dispo', 'va', 'vas',
  'فارغة', 'فارغه', 'متاحة', 'متاحه', 'شاغرة', 'شاغره', 'خالية', 'خاليه',
  'فاضية', 'فاضيه', 'امش', 'اذهب', 'توجه',
};

/// Words saying a room is NOT free.
const _negations = {
  'ma', 'mouch', 'mech', 'pas', 'occupee', 'occupe', 'occupees', //
  'reservee', 'reserve', 'reservees', '3amra', 'mesker', 'm3abbia', 'not',
  'isnt', 'arent', 'no', 'busy', 'taken', 'occupied', 'booked', 'reserved',
  'مش', 'ليس', 'ليست', 'غير', 'محجوزة', 'محجوزه', 'مشغولة', 'مشغوله',
  'مسكرة', 'مسكره',
};

/// Clause breaks: a keyword only speaks about a room of its own clause.
const _breaks = {'ama', 'mais', 'but', 'however', 'لكن'};
const _freeStatus = {'ok', 'me'};
const _window = 3;

typedef _Tok = ({String w, int start, int end});

// punctuation between two digits ("11:30") is not a clause break
final _token = RegExp(
  '[a-z0-9ء-ي]+|(?<!\\d)[.,;:!?،؛؟\n]|[.,;:!?،؛؟\n](?!\\d)',
);
final _punct = RegExp('^[.,;:!?،؛؟\n]\$');

List<_Tok> _tokens(String t) => [
  for (final m in _token.allMatches(t))
    (w: m[0]!, start: m.start, end: m.end),
];

/// An Arabic word may carry "و" / "ف" ("وفارغة").
bool _in(Set<String> set, String w) =>
    set.contains(w) ||
    (w.length > 2 &&
        (w.startsWith('و') || w.startsWith('ف')) &&
        set.contains(w.substring(1)));

/// Marks, for each mention, a positive / negation word of its own clause
/// within [_window] tokens. A word belongs to the nearest mention only. A
/// positive word right after a negation ("mouch fergha", "pas libre") is a
/// negation.
void _scope(List<_Mention> ms, List<_Tok> toks) {
  for (final m in ms) {
    final inside = [
      for (var i = 0; i < toks.length; i++)
        if (toks[i].start < m.end && toks[i].end > m.start) i,
    ];
    m.from = inside.isEmpty ? 0 : inside.first;
    m.to = inside.isEmpty ? 0 : inside.last;
  }
  bool brk(int i) => _punct.hasMatch(toks[i].w) || _breaks.contains(toks[i].w);
  int clause(int i) {
    var c = 0;
    for (var j = 0; j < i; j++) {
      if (brk(j)) c++;
    }
    return c;
  }

  for (var i = 0; i < toks.length; i++) {
    final w = toks[i].w;
    final goTo = w == 'go' && i + 1 < toks.length && toks[i + 1].w == 'to';
    final isNeg = _in(_negations, w);
    final isPos = goTo || _in(_positives, w);
    if (!isNeg && !isPos) continue;
    if (ms.any((m) => i >= m.from && i <= m.to)) continue; // part of a name
    final negated =
        isPos &&
        [for (var j = i - 1; j >= 0 && j >= i - 2 && !brk(j); j--) toks[j].w]
            .any((x) => _in(_negations, x));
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

// ------------------------------------------------------------ times and dates
// 10:10 · 10h10 · 10 h 10 · 10.10 · 10:10 am · 2pm · 8h · الساعة 10
final _ampm = RegExp(
  r'(?<![\d.:])(\d{1,2})(?:\s?[:h.]\s?([0-5]\d))?\s?([ap])\.?m\.?(?![a-z0-9])',
);
final _clock = RegExp(r'(?<!\d)(\d{1,2})(?::|\s?h\s?|\.)([0-5]\d)(?!\d)');
// a bare "Nh" is an hour of the day from 7 h on ("2h de révision" is not)
final _bareHour = RegExp(r'(?<![\d.:])([7-9]|1\d|2[0-3])\s?h(?![a-z0-9])');
final _arHour = RegExp(r'الساعة\s*(\d{1,2})(?![\d:.])');

/// The times of [t] (minutes), and [t] without them.
({Set<int> times, String rest}) _times(String t) {
  final out = <int>{};
  var rest = t;
  void take(RegExp re, int? Function(RegExpMatch) value) {
    rest = rest.replaceAllMapped(re, (m) {
      final v = value(m as RegExpMatch);
      if (v == null) return m[0]!;
      out.add(v);
      return ' ';
    });
  }

  take(_ampm, (m) {
    var h = int.parse(m[1]!);
    if (h > 12) return null;
    h = h % 12 + (m[3] == 'p' ? 12 : 0);
    return h * 60 + int.parse(m[2] ?? '0');
  });
  take(_clock, (m) {
    final h = int.parse(m[1]!);
    return h > 23 ? null : h * 60 + int.parse(m[2]!);
  });
  take(_bareHour, (m) => int.parse(m[1]!) * 60);
  take(_arHour, (m) {
    final h = int.parse(m[1]!);
    return h > 23 ? null : h * 60;
  });
  return (times: out, rest: rest);
}

const _monthNames = [
  ['janvier', 'janv', 'january', 'jan', 'جانفي', 'يناير'],
  ['fevrier', 'fevr', 'february', 'feb', 'فيفري', 'فبراير'],
  ['mars', 'march', 'مارس'],
  ['avril', 'avr', 'april', 'apr', 'افريل', 'ابريل'],
  ['mai', 'may', 'ماي', 'مايو'],
  ['juin', 'june', 'jun', 'جوان', 'يونيو'],
  ['juillet', 'juil', 'july', 'jul', 'جويلية', 'يوليو'],
  ['aout', 'august', 'aug', 'اوت', 'اغسطس'],
  ['septembre', 'september', 'sept', 'sep', 'سبتمبر'],
  ['octobre', 'october', 'oct', 'اكتوبر'],
  ['novembre', 'november', 'nov', 'نوفمبر'],
  ['decembre', 'december', 'dec', 'ديسمبر'],
];
final _monthOf = {
  for (var i = 0; i < _monthNames.length; i++)
    for (final n in _monthNames[i]) n: i + 1,
};
// ordinary words too ("you may", "sept salles"): a month only next to a day
const _ambiguous = {'may', 'march', 'sept', 'jan'};

final _month =
    '(${(_monthOf.keys.toList()..sort((a, b) => b.length - a.length)).join('|')})';
const _after = '(?![a-z0-9ء-ي])';
const _before = '(?<![a-z0-9ء-ي])';
const _ord = r'(?:st|nd|rd|th|er|eme)?';
final _dayMonth = RegExp(
  '(?<!\\d)(\\d{1,2})$_ord(?:\\s*(?:-|–|et|and|au)\\s*(\\d{1,2})$_ord)?'
  '\\s+(?:of\\s+|de\\s+)?$_month$_after',
);
final _monthDay = RegExp(
  '$_before$_month\\.?\\s+(?:the\\s+)?(\\d{1,2})$_ord(?![a-z0-9])',
);
final _monthWord = RegExp('$_before$_month$_after');
final _numericDate = RegExp(
  r'(?<![\d/])(\d{1,2})/(\d{1,2})(?:/\d{2,4})?(?![\d/])',
);

/// (day, month) pairs and months named in [t] (times already removed).
({Set<(int, int)> pairs, Set<int> months}) _dates(String t) {
  final pairs = <(int, int)>{};
  final months = <int>{};
  void add(int day, int month) {
    if (day < 1 || day > 31 || month < 1 || month > 12) return;
    pairs.add((day, month));
    months.add(month);
  }

  for (final m in _dayMonth.allMatches(t)) {
    final mo = _monthOf[m[3]!]!;
    add(int.parse(m[1]!), mo);
    if (m[2] != null) add(int.parse(m[2]!), mo);
  }
  for (final m in _monthDay.allMatches(t)) {
    add(int.parse(m[2]!), _monthOf[m[1]!]!);
  }
  for (final m in _numericDate.allMatches(t)) {
    add(int.parse(m[1]!), int.parse(m[2]!));
  }
  for (final m in _monthWord.allMatches(t)) {
    if (!_ambiguous.contains(m[1]!)) months.add(_monthOf[m[1]!]!);
  }
  return (pairs: pairs, months: months);
}

// digits not glued to letters (Arabizi words like "3andek", "S1" are
// ignored); ordinals ("9th", "2eme") count
final _number = RegExp(
  r'(?<![a-z0-9])\d+(?=(?:st|nd|rd|th|er|eme)(?![a-z0-9])|(?![a-z0-9]))',
);
// room-like codes ("c04", "j-14"): two digits or more
final _code = RegExp(r'(?<![a-z0-9])[a-z]{1,3}-?\d{2,3}(?![a-z0-9])');

Set<int> _numbers(String t) => {
  for (final m in _number.allMatches(t)) int.parse(m[0]!),
};

// ------------------------------------------------------------ the guard
/// Validates [r] against [pack]. [subjects]: every subject name the app
/// knows. [rooms]: the 26 room ids. [roomTexts]: the other room names of the
/// student's confirmed entries. [decisionRoom]: the room of the decision card.
GuardResult guardReply(
  LlmReply? r,
  List<Fact> pack, {
  Iterable<String> subjects = const [],
  List<String> rooms = const [],
  List<String> roomTexts = const [],
  String? decisionRoom,
}) {
  GuardResult no(String kind, String why) =>
      GuardResult(false, kind, const [], why);
  if (r == null || r.error != null) return no('none', r?.error ?? 'none');
  if (!llmKinds.contains(r.kind)) return no('none', 'kind');
  final reply = r.text.trim();
  if (reply.isEmpty) return no(r.kind, 'vide');
  if (r.kind == 'refuse') {
    return reply.length > maxRefuseLen
        ? no('refuse', 'longueur')
        : const GuardResult(true, 'refuse', [], 'ok');
  }
  if (reply.length > maxReplyLen) return no(r.kind, 'longueur');

  final t = normalize(reply);
  final ms = _mentions(t, rooms, roomTexts);
  if (ms.any((m) => m.id == null)) return no(r.kind, 'salle inconnue');
  // the text without room names and times, for numbers and dates
  var bare = t;
  for (final m in ms) {
    bare = bare.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
  }
  final (:times, :rest) = _times(bare);
  final dates = _dates(rest);

  if (r.kind == 'general') {
    if (ms.isNotEmpty) return no('general', 'salle');
    if (times.isNotEmpty) return no('general', 'heure');
    if (dates.pairs.isNotEmpty) return no('general', 'date');
    return const GuardResult(true, 'general', [], 'ok');
  }

  // ---- campus
  final lang = r.lang.toLowerCase();
  if (!campusLangs.contains(lang) &&
      !const {'fr', 'en', 'ar'}.contains(lang.split('-').first)) {
    return no('campus', 'langue');
  }
  final byId = {for (final f in pack) f.id: f};
  if (r.factIds.isEmpty || !r.factIds.every(byId.containsKey)) {
    return no('campus', 'fact_id');
  }
  final cited = [for (final id in r.factIds) byId[id]!];
  final citedText = normalize(cited.map((f) => f.text).join(' \n '));

  // rooms: named by a cited fact, and the meaning matches the status
  final citedRooms = <String>{
    for (final f in cited)
      if (f.id.startsWith('salle:')) f.id.substring(6),
    for (final f in cited) ...roomsIn(f.text, rooms, roomTexts).ids,
  };
  bool free(String id) =>
      id == decisionRoom ||
      cited.any(
        (f) => f.id == 'salle:$id' && _freeStatus.contains(f.status),
      );
  _scope(ms, _tokens(t));
  for (final id in {for (final m in ms) m.id!}) {
    if (!citedRooms.contains(id)) return no('campus', 'salle');
    final mine = ms.where((m) => m.id == id);
    final pos = mine.any((m) => m.pos), neg = mine.any((m) => m.neg);
    if (mine.any((m) => m.text)) {
      // the student's own room name: never "free", never "go study there"
      if (pos) return no('campus', 'salle pas libre');
      continue;
    }
    if (free(id)) {
      // a free room said to be taken (and never said free): wrong
      if (neg && !pos) return no('campus', 'salle libre niée');
      continue;
    }
    // not free (or status unknown): "fergha / emchi …" next to it → reject,
    // even if a negation is also near
    if (pos) return no('campus', 'salle pas libre');
    if (neg) continue;
    // a plain mention: only when a cited course / exam fact names it
    final anchored = cited.any(
      (f) =>
          !f.id.startsWith('salle:') &&
          roomsIn(f.text, rooms, roomTexts).ids.contains(id),
    );
    if (!anchored) return no('campus', 'salle pas libre');
  }

  final allowed = _times(citedText);
  if (!allowed.times.containsAll(times)) return no('campus', 'heure');
  final citedDates = _dates(allowed.rest);
  if (!citedDates.months.containsAll(dates.months) ||
      !citedDates.pairs.containsAll(dates.pairs)) {
    return no('campus', 'date');
  }
  final citedNumbers = _numbers(allowed.rest);
  if (!citedNumbers.containsAll(_numbers(rest))) return no('campus', 'nombre');
  for (final m in _code.allMatches(rest)) {
    if (!citedText.contains(m[0]!)) return no('campus', 'code');
  }
  final said = normW(reply), proven = normW(citedText);
  for (final s in subjects) {
    final w = normW(s);
    if (w.trim().length < 3) continue;
    if (said.contains(w) && !proven.contains(w)) return no('campus', 'matiere');
  }

  String? goRoom, openScreen;
  if (r.actionType == 'go_room') {
    final named = roomsIn(r.actionValue, rooms).ids;
    final id = named.length == 1
        ? named.first
        : rooms.where((x) => x == r.actionValue).firstOrNull;
    if (id != null && citedRooms.contains(id) && free(id)) goRoom = id;
  } else if (r.actionType == 'open_screen' &&
      const {'cours', 'salles', 'annonces'}.contains(r.actionValue)) {
    openScreen = r.actionValue;
  }
  return GuardResult(
    true,
    'campus',
    cited,
    'ok',
    goRoom: goRoom,
    openScreen: openScreen,
  );
}
