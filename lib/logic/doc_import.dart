// Validation of what doc-extract read in the student's documents. Runs before
// anything is shown: what cannot be proven stays null ("[À CONFIRMER]"), it
// is never guessed.
import '../ai/grading.dart';
import '../data/models.dart';
import '../data/models/profile.dart';
import 'profile_validator.dart';

/// One course read in a document. [start] null = no usable time. [flags]:
/// 'creneau' (time unusable), 'horaire' (real hours, not an official slot),
/// 'conflit' (overlaps another course of the same day).
class DocEntry {
  DocEntry({
    required this.weekday,
    this.start,
    this.end,
    this.mat,
    this.type,
    this.room,
    this.roomText,
    Set<String>? flags,
  }) : flags = flags ?? {};
  final int weekday;
  final int? start, end; // minutes
  final String? mat, type, room, roomText;
  final Set<String> flags;

  /// Can be saved (a subject and a time).
  bool get complete => mat != null && start != null;

  /// Drawn dashed with an orange dot: something to check.
  bool get toCheck =>
      !complete ||
      type == null ||
      (room == null && roomText == null) ||
      flags.isNotEmpty;

  /// The official slot this course follows, or null (real hours).
  int? slotIn(List<Slot> slots) {
    final i = slots.indexWhere((s) => s.start == start);
    if (i < 0 || i > 5 || (end != null && end != slots[i].end)) return null;
    return i;
  }

  /// The grid column; null when there is no usable time.
  int? column(List<Slot> slots) =>
      start == null ? null : slotIn(slots) ?? columnOf(start!, end, slots);

  int endOr(List<Slot> slots) =>
      end ?? (slotIn(slots) == null ? start! + 90 : slots[slotIn(slots)!].end);

  bool overlaps(DocEntry o, List<Slot> slots) =>
      weekday == o.weekday &&
      start != null &&
      o.start != null &&
      start! < o.endOr(slots) &&
      o.start! < endOr(slots);

  /// Only for a [complete] course.
  ProfileEntry toProfile(List<Slot> slots) {
    final s = slotIn(slots);
    return ProfileEntry(
      weekday: weekday,
      slot: s,
      start: s == null ? _hm(start!) : null,
      end: s == null && end != null ? _hm(end!) : null,
      type: type ?? '',
      mat: mat!,
      room: room,
      roomText: room == null ? roomText : null,
      source: 'document',
    );
  }

  (int, int?, int?, String?, String?, String?, String?) get key =>
      (weekday, start, end, mat, type, room, roomText);
}

class DocExam {
  const DocExam({
    required this.mat,
    this.date,
    this.time,
    this.room,
    this.roomText,
    this.sallesTp = const {},
  });
  final String mat;
  final String? date, time, room, roomText;

  /// The room of each TP subgroup, read from the calendar's table
  /// (« TP1 → Salle 1 »): {'TP1': 'Salle 1', …}.
  final Map<String, String> sallesTp;
}

/// What one file held.
class DocFile {
  const DocFile({
    this.entries = const [],
    this.exams = const [],
    this.group,
    this.unreadable = false,
    this.error,
  });
  final List<DocEntry> entries;
  final List<DocExam> exams;

  /// The group written in the document, if any.
  final String? group;

  /// Unreadable, not a timetable / exam calendar, or a failed call.
  final bool unreadable;
  final String? error; // 'quota' | 'network' | 'timeout' | server code
  bool get usable => !unreadable && (entries.isNotEmpty || exams.isNotEmpty);
}

String _key(String s) => norm(s).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// A level ("SI2") and, when written, a group number in it.
typedef GroupId = ({String level, int? gr});

/// The groups / levels named in a header. TP sub-groups ("TP1+TP2") are
/// parts of a group, never another group.
List<GroupId> groupsIn(String text) {
  final s = text.toUpperCase().replaceAll(
    RegExp(r'\bTP\s*\d(\s*[+/,&-]\s*(TP\s*)?\d)*'),
    ' ',
  );
  final out = <GroupId>[
    for (final m in RegExp(
      r'\b(SI|TIC)\s*[-_ ]?\s*([1-3])(?!\d)'
      r'(?:\s*[-_./ ]?\s*(?:GROUPE|GRP|GR|G)\s*\.?\s*(\d)(?!\d))?',
    ).allMatches(s))
      (level: '${m[1]}${m[2]}', gr: m[3] == null ? null : int.parse(m[3]!)),
  ];
  if (out.isEmpty) {
    // "2ème année SI"
    for (final m in RegExp(
      r'\b([1-3])\s*(?:ÈRE|ERE|ÈME|EME|E)?\s*(?:ANNÉE|ANNEE)?\s*(SI|TIC)\b',
    ).allMatches(s)) {
      out.add((level: '${m[2]}${m[1]}', gr: null));
    }
  }
  return out;
}

bool _covers(GroupId doc, GroupId mine) =>
    doc.level == mine.level &&
    (doc.gr == null || mine.gr == null || doc.gr == mine.gr);

/// The document concerns the student's group: the same group, or its whole
/// level ("SI2" for any of its groups). A header naming no group, or a student who has
/// none yet, is not a mismatch.
bool sameGroup(String doc, String mine) {
  final m = groupsIn(mine), d = groupsIn(doc);
  return m.isEmpty || d.isEmpty || d.any((x) => _covers(x, m.first));
}

/// The one group of [groups] that [doc] can only mean, else null.
String? detectedGroup(String doc, List<String> groups) {
  final d = groupsIn(doc);
  final hits = [
    for (final g in groups)
      if (d.any((x) => _covers(x, groupsIn(g).first))) g,
  ];
  return hits.length == 1 ? hits.first : null;
}

/// The campus id a typed class means (however it is spaced or cased), else
/// the text as typed.
String canonGroup(String typed, List<String> groups) =>
    groups.contains(typed) ? typed : detectedGroup(typed, groups) ?? typed;

/// Normalised exact match to one of the 26 rooms, else null.
String? matchRoom(Object? s, List<String> rooms) {
  if (s is! String || s.trim().isEmpty) return null;
  final k = _key(s);
  for (final r in rooms) {
    if (_key(r) == k) return r;
  }
  return null;
}

/// One of the 26 rooms, else the name as written (when it is a plausible
/// room name), else nothing.
({String? room, String? roomText}) roomOf(Object? s, List<String> rooms) {
  final r = matchRoom(s, rooms);
  if (r != null) return (room: r, roomText: null);
  final t = _str(s);
  return (room: null, roomText: t != null && PV.roomText(t) == null ? t : null);
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

String? _cut(String? s) =>
    s != null && s.length > 60 ? s.substring(0, 60).trim() : s;

String _hm(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// "8h30", "08H", "8:30" → "08:30"; anything else is returned unchanged.
String? clockText(Object? v) {
  final s = _str(v);
  if (s == null) return null;
  final m = RegExp(r'^(\d{1,2})\s*(?:[hH]\s*(\d{2})?|[:.]\s*(\d{2}))$')
      .firstMatch(s);
  return m == null ? s : '${m[1]!.padLeft(2, '0')}:${m[2] ?? m[3] ?? '00'}';
}

/// "14/01/2027" → "2027-01-14"; anything else is returned unchanged.
String? dateText(Object? v) {
  final s = _str(v);
  if (s == null) return null;
  final m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$').firstMatch(s);
  return m == null
      ? s
      : '${m[3]}-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
}

/// A time of the teaching day (07:00–20:00), else null.
int? _time(Object? v) {
  final s = clockText(v);
  if (s == null) return null;
  final m = hmOrNull(s);
  return m == null || m < dayStart || m > dayEnd ? null : m;
}

DocEntry? _entry(Map x, CampusData c) {
  final wd = x['weekday'];
  if (wd is! int || !formDays.contains(wd)) return null;
  final mat = _cut(_str(x['matiere']));
  final (:room, :roomText) = roomOf(x['salle'], c.roomIds);
  if (mat == null && room == null && roomText == null) return null;
  final start = _time(x['start']);
  var end = start == null ? null : _time(x['end']);
  if (end != null && end <= start!) end = null;
  final type = _str(x['type']);
  final e = DocEntry(
    weekday: wd,
    start: start,
    end: end,
    mat: mat,
    type: types.contains(type) ? type : null,
    room: room,
    roomText: roomText,
  );
  if (start == null) {
    e.flags.add('creneau');
  } else if (e.slotIn(c.slots) == null) {
    e.flags.add('horaire');
  }
  return e;
}

/// 'conflit' on every course overlapping another one of its day.
void markConflicts(List<DocEntry> es, List<Slot> slots) {
  for (final e in es) {
    e.flags.remove('conflit');
  }
  for (var i = 0; i < es.length; i++) {
    for (var j = i + 1; j < es.length; j++) {
      if (es[i].overlaps(es[j], slots)) {
        es[i].flags.add('conflit');
        es[j].flags.add('conflit');
      }
    }
  }
}

/// Sep 1 → Jul 31 of the academic year containing [today].
(Day, Day) academicYear(Day today) {
  final y = today.m >= 9 ? today.y : today.y - 1;
  return (Day(y, 9, 1), Day(y + 1, 7, 31));
}

DocExam? _exam(Map x, CampusData c, Day today) {
  final mat = _cut(_str(x['matiere']));
  if (mat == null) return null;
  final (from, to) = academicYear(today);
  final min = today.add(-1);
  String? date;
  final d = dateText(x['date']);
  if (d != null) {
    try {
      final v = Day.parse(d);
      if (v.compareTo(from) >= 0 &&
          v.compareTo(to) <= 0 &&
          v.compareTo(min) >= 0) {
        date = v.iso;
      }
    } on SchemaError {
      date = null;
    }
  }
  final h = clockText(x['heure']);
  final (:room, :roomText) = roomOf(x['salle'], c.roomIds);
  final tp = <String, String>{};
  final raw = x['salles_tp'];
  if (raw is List) {
    for (final r in raw) {
      if (r is! Map) continue;
      final name = _str(r['tp'])?.toUpperCase().replaceAll(' ', '');
      final (room: rr, roomText: rt) = roomOf(r['salle'], c.roomIds);
      final where = rr ?? rt;
      if (name != null && RegExp(r'^TP\d{1,2}$').hasMatch(name) && where != null) {
        tp[name] = where;
      }
    }
  }
  return DocExam(
    sallesTp: tp,
    mat: mat,
    date: date,
    time: hmOrNull(h) != null ? h : null,
    room: room,
    roomText: roomText,
  );
}

/// The reply of doc-extract (kind "auto") for one file.
DocFile readDocument(Map<String, dynamic>? j, CampusData c, Day today) {
  if (j == null || j['unreadable'] == true || j['doc_type'] == 'other') {
    return DocFile(unreadable: true, error: j?['error'] as String?);
  }
  List<Map> maps(Object? v) => [
    if (v is List)
      for (final x in v)
        if (x is Map) x,
  ];
  return DocFile(
    group: _str(j['group_detected']),
    entries: [for (final x in maps(j['entries'])) ?_entry(x, c)],
    exams: [for (final x in maps(j['exams'])) ?_exam(x, c, today)],
  );
}
