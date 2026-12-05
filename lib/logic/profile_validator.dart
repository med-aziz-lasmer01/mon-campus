// Validation of the student's registration. Pure functions: every check
// returns null when valid, or the reason (French, from strings_fr.dart).
import '../data/models.dart';
import '../data/models/profile.dart';
import '../l10n/strings_fr.dart';
import 'doc_import.dart' show canonGroup;

/// Values that the build prompt forbids anywhere in the data. They can never
/// be stored, even typed by the student.
final _forbidden = RegExp(
  r'\b(Salle 6|Amphi A|B12|C04|A04|Labo 2|12:40|14:10)\b',
  caseSensitive: false,
);
final _letters = RegExp(
  r"^[\p{L}\p{M}](?:[\p{L}\p{M} '’\-]*[\p{L}\p{M}])?$",
  unicode: true,
);
final _hhmm = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

const types = ['Cr', 'TD', 'TP'];

final _roomText = RegExp(r'^[\p{L}\p{M}\p{N} .\-]{1,30}$', unicode: true);

/// Courses of the student's timetable start and end within these hours.
const dayStart = 7 * 60, dayEnd = 20 * 60;

/// "HH:MM" → minutes, or null.
int? hmOrNull(String? v) {
  final m = v == null ? null : _hhmm.firstMatch(v);
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

/// The official column of real hours: the slot they overlap most, else the
/// nearest one.
int columnOf(int start, int? end, List<Slot> slots) {
  final to = end ?? start + 90;
  var best = 0, score = -100000;
  for (var i = 0; i < slots.length && i < 6; i++) {
    // overlap in minutes; negative = distance
    final o =
        (to < slots[i].end ? to : slots[i].end) -
        (start > slots[i].start ? start : slots[i].start);
    if (o > score) {
      best = i;
      score = o;
    }
  }
  return best;
}

/// The column of a profile entry (its slot, else from its real hours).
int slotOf(ProfileEntry e, List<Slot> slots) =>
    e.slot ?? columnOf(hmOrNull(e.start) ?? 0, hmOrNull(e.end), slots);

/// Start of a profile entry in minutes.
int startOf(ProfileEntry e, List<Slot> slots) =>
    hmOrNull(e.start) ?? slots[e.slot ?? 0].start;

/// Last date an exam can be entered for.
const examMaxDate = Day(2027, 7, 31);
const examMinTime = 7 * 60, examMaxTime = 19 * 60;

/// Official weekdays of the form: LUN … SAM.
const formDays = [1, 2, 3, 4, 5, 6];

abstract final class PV {
  static String? prenom(String v) {
    final t = v.trim();
    if (t.isEmpty) return S.errPrenomVide;
    if (t.length > 40) return S.errPrenomLong;
    if (!_letters.hasMatch(t)) return S.errPrenomLettres;
    return null;
  }

  static String? groupe(String? g, List<String> groups) =>
      g != null && groups.contains(g) ? null : S.errGroupe;

  /// The prénom may be left empty.
  static String? prenomOpt(String v) => v.trim().isEmpty ? null : prenom(v);

  /// The class is typed freely and may be left empty.
  static String? groupeOpt(String? g) =>
      g == null || g.trim().length <= 30 ? null : S.errGroupe;

  static String? _text(String? v, int max, String empty, String long) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return empty;
    if (t.length > max) return long;
    if (_forbidden.hasMatch(t)) return S.errInterdit;
    return null;
  }

  static String? mat(String v) => _text(v, 60, S.errMatVide, S.errMatLong);

  /// Optional abbreviation: null/empty is valid.
  static String? court(String? v) => (v == null || v.trim().isEmpty)
      ? null
      : _text(v, 12, S.errCourtLong, S.errCourtLong);

  /// Another room name written in the student's document.
  static String? roomText(String? r) =>
      r == null || (r.trim() == r && _roomText.hasMatch(r)) ? null : S.errSalle;

  /// One of the 26 verified rooms, or null ("Je ne sais pas").
  static String? room(String? r, CampusData c) =>
      r == null || c.roomIds.contains(r) ? null : S.errSalle;

  static String? entry(ProfileEntry e, CampusData c) {
    if (!formDays.contains(e.weekday)) return S.errJour;
    final slot = e.slot;
    if (slot != null) {
      if (slot < 0 || slot >= c.slots.length || slot > 5) return S.errCreneau;
      if (e.start != null || e.end != null) return S.errCreneau;
    } else {
      final s = hmOrNull(e.start), end = hmOrNull(e.end);
      if (s == null || s < dayStart || s > dayEnd) return S.errCreneau;
      if (e.end != null && (end == null || end <= s || end > dayEnd)) {
        return S.errCreneau;
      }
    }
    // '' = the type was not written in the student's document
    if (!types.contains(e.type) && !(e.type == '' && e.source == 'document')) {
      return S.errType;
    }
    if (!const ['user', 'imported', 'document'].contains(e.source)) {
      return S.errSource;
    }
    if (e.room != null && e.roomText != null) return S.errSalle;
    return mat(e.mat) ??
        court(e.court) ??
        room(e.room, c) ??
        roomText(e.roomText);
  }

  /// Two courses at the same start of a day are kept only when both were read
  /// in the student's document (their week really holds both).
  static bool clashes(ProfileEntry a, ProfileEntry b, CampusData c) =>
      a.weekday == b.weekday &&
      startOf(a, c.slots) == startOf(b, c.slots) &&
      (a == b || a.source != 'document' || b.source != 'document');

  /// Per-entry reason (null = valid).
  static List<String?> timetable(List<ProfileEntry> es, CampusData c) {
    final seen = <ProfileEntry>[];
    return [
      for (final e in es)
        entry(e, c) ??
            () {
              if (seen.any((x) => clashes(x, e, c))) return S.errDoublon;
              seen.add(e);
              return null;
            }(),
    ];
  }

  /// Date: null, or a valid date in [today … 2027-07-31]. [today] null skips
  /// the lower bound (a stored exam does not become invalid once it is past).
  static String? date(String? d, {Day? today}) {
    if (d == null) return null;
    final Day v;
    try {
      v = Day.parse(d);
    } on SchemaError {
      return S.errDate;
    }
    if (today != null && v.compareTo(today) < 0) return S.errDatePassee;
    if (v.compareTo(examMaxDate) > 0) return S.errDateMax;
    return null;
  }

  /// Time: null, or HH:MM between 07:00 and 19:00 in 5-minute steps.
  static String? time(String? t) {
    if (t == null) return null;
    final m = _hhmm.firstMatch(t);
    if (m == null) return S.errHeure;
    final v = int.parse(m[1]!) * 60 + int.parse(m[2]!);
    if (v < examMinTime || v > examMaxTime || v % 5 != 0) return S.errHeure;
    return null;
  }

  /// The campus exams a group may see (no `groups` key = every group).
  static bool visible(Exam e, String groupe) =>
      e.groups == null || e.groups!.contains(groupe);

  static String? exam(
    ProfileExam e,
    CampusData c,
    String groupe, {
    Day? today,
  }) {
    final f = e.fills;
    if (f != null && !c.exams.any((x) => x.id == f && visible(x, groupe))) {
      return S.errExamen;
    }
    if (e.id.trim().isEmpty) return S.errExamen;
    if (e.room != null && e.roomText != null) return S.errSalle;
    return mat(e.mat) ??
        date(e.date, today: today) ??
        time(e.time) ??
        room(e.room, c) ??
        roomText(e.roomText);
  }

  /// profile.json → a valid profile + the reasons of every dropped entry.
  /// Throws [FormatException] when the file cannot be a profile at all
  /// (bad JSON shape, invalid prénom or groupe).
  static ({StudentProfile profile, List<String> dropped}) load(
    Map<String, dynamic> j,
    CampusData c,
  ) {
    final prenom = j['prenom'], groupe = j['groupe'];
    if (prenom is! String || PV.prenomOpt(prenom) != null) {
      throw const FormatException('prenom');
    }
    if (groupe is! String || PV.groupeOpt(groupe) != null) {
      throw const FormatException('groupe');
    }
    final dropped = <String>[];
    final tt = <ProfileEntry>[];
    for (final x in j['timetable'] as List? ?? const []) {
      ProfileEntry e;
      try {
        e = ProfileEntry.fromJson(x as Map<String, dynamic>);
      } catch (_) {
        dropped.add(S.errFormat);
        continue;
      }
      final why =
          entry(e, c) ??
          (tt.any((x) => clashes(x, e, c)) ? S.errDoublon : null);
      if (why != null) {
        dropped.add(why);
        continue;
      }
      tt.add(e.copyWith(mat: e.mat.trim(), court: () => _blank(e.court)));
    }
    final exams = <ProfileExam>[];
    for (final x in j['exams'] as List? ?? const []) {
      ProfileExam e;
      try {
        e = ProfileExam.fromJson(x as Map<String, dynamic>);
      } catch (_) {
        dropped.add(S.errFormat);
        continue;
      }
      final why = exam(e, c, canonGroup(groupe, c.groups));
      if (why != null) {
        dropped.add(why);
        continue;
      }
      exams.add(e.copyWith(mat: e.mat.trim()));
    }
    final now = DateTime.now().toIso8601String();
    return (
      profile: StudentProfile(
        // migration: older files only lack the new optional keys
        version: profileVersion,
        createdAt: j['createdAt'] as String? ?? now,
        updatedAt: j['updatedAt'] as String? ?? now,
        prenom: prenom.trim(),
        groupe: groupe,
        timetable: tt,
        exams: exams,
        skipped: Skipped.fromJson(j['skipped'] as Map<String, dynamic>?),
      ),
      dropped: dropped,
    );
  }

  static String? _blank(String? v) =>
      v == null || v.trim().isEmpty ? null : v.trim();
}
