// Validation of what doc-extract read in the student's document. Runs
// before anything is shown: what cannot be proven stays null
// ("[À CONFIRMER]"), it is never guessed.
import '../ai/grading.dart';
import '../data/models.dart';
import 'profile_validator.dart';

/// One course read in the document. [slot] null = the start time is not one
/// of the 6 official slots. [flags]: 'creneau' (slot unknown), 'conflit'
/// (two courses on the same day and slot).
class DocEntry {
  DocEntry({
    required this.weekday,
    required this.slot,
    required this.mat,
    this.type,
    this.room,
    Set<String>? flags,
  }) : flags = flags ?? {};
  final int weekday;
  final int? slot;
  final String mat;
  final String? type, room;
  final Set<String> flags;

  /// Fits the form directly (else listed "à vérifier" until the student
  /// picks the missing slot / type).
  bool get placed => slot != null && type != null && flags.isEmpty;
}

class DocExam {
  const DocExam({required this.mat, this.date, this.time, this.room});
  final String mat;
  final String? date, time, room;
}

class DocRead<T> {
  const DocRead(this.items, {this.unreadable = false, this.error});
  final List<T> items;
  final bool unreadable;
  final String? error; // 'quota' | 'network' | 'timeout' | server code
  bool get empty => unreadable || items.isEmpty;
}

String _key(String s) => norm(s).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Normalised exact match to one of the 26 rooms, else null.
String? matchRoom(Object? s, List<String> rooms) {
  if (s is! String || s.trim().isEmpty) return null;
  final k = _key(s);
  for (final r in rooms) {
    if (_key(r) == k) return r;
  }
  return null;
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

final _hhmm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

DocRead<DocEntry> readTimetable(Map<String, dynamic>? j, CampusData c) {
  if (j == null || j['unreadable'] == true) {
    return DocRead(const [], unreadable: true, error: j?['error'] as String?);
  }
  final starts = [for (final s in c.slots) s.start];
  final out = <DocEntry>[];
  for (final x in j['entries'] as List? ?? const []) {
    if (x is! Map) continue;
    final wd = x['weekday'];
    final mat = _str(x['matiere']);
    if (wd is! int || !formDays.contains(wd) || mat == null) continue;
    final st = _str(x['start']);
    final i = st != null && _hhmm.hasMatch(st)
        ? starts.indexOf(parseHm(st))
        : -1;
    final type = _str(x['type']);
    out.add(
      DocEntry(
        weekday: wd,
        slot: i < 0 || i > 5 ? null : i,
        mat: mat.length > 60 ? mat.substring(0, 60).trim() : mat,
        type: types.contains(type) ? type : null,
        room: matchRoom(x['salle'], c.roomIds),
        flags: {if (i < 0 || i > 5) 'creneau'},
      ),
    );
  }
  final seen = <(int, int), List<DocEntry>>{};
  for (final e in out) {
    if (e.slot != null) seen.putIfAbsent((e.weekday, e.slot!), () => []).add(e);
  }
  for (final g in seen.values) {
    if (g.length > 1) {
      for (final e in g) {
        e.flags.add('conflit');
      }
    }
  }
  return DocRead(out);
}

/// Sep 1 → Jul 31 of the academic year containing [today].
(Day, Day) academicYear(Day today) {
  final y = today.m >= 9 ? today.y : today.y - 1;
  return (Day(y, 9, 1), Day(y + 1, 7, 31));
}

DocRead<DocExam> readExams(Map<String, dynamic>? j, CampusData c, Day today) {
  if (j == null || j['unreadable'] == true) {
    return DocRead(const [], unreadable: true, error: j?['error'] as String?);
  }
  final (from, to) = academicYear(today);
  final min = today.add(-1);
  final out = <DocExam>[];
  for (final x in j['exams'] as List? ?? const []) {
    if (x is! Map) continue;
    final mat = _str(x['matiere']);
    if (mat == null) continue;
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
    out.add(
      DocExam(
        mat: mat.length > 60 ? mat.substring(0, 60).trim() : mat,
        date: date,
        time: h != null && _hhmm.hasMatch(h) ? h : null,
        room: matchRoom(x['salle'], c.roomIds),
      ),
    );
  }
  return DocRead(out);
}
