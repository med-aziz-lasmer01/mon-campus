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
      end ??
      (slotIn(slots) == null ? start! + 90 : slots[slotIn(slots)!].end);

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
  });
  final String mat;
  final String? date, time, room, roomText;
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

/// Same group, whatever the spacing, the case or a sub-group note such as
/// "( TP1+TP2)" in the document's header.
bool sameGroup(String a, String b) {
  String bare(String s) => _key(
    s
        .replaceAll(RegExp(r'\([^)]*\)?'), ' ')
        .replaceAll(RegExp(r'\bTP\s*\d.*$', caseSensitive: false), ' '),
  );
  return bare(a) == bare(b);
}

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
  return (
    room: null,
    roomText: t != null && PV.roomText(t) == null ? t : null,
  );
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

String? _cut(String? s) =>
    s != null && s.length > 60 ? s.substring(0, 60).trim() : s;

String _hm(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// A time of the teaching day (07:00–20:00), else null.
int? _time(Object? v) {
  var s = _str(v);
  if (s == null) return null;
  if (s.length == 4) s = '0$s'; // "9:00"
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
  final d = _str(x['date']);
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
  final h = _str(x['heure']);
  final (:room, :roomText) = roomOf(x['salle'], c.roomIds);
  return DocExam(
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
