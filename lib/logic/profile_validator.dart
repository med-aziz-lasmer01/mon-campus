// Validation of the student's registration. Pure functions: every check
// returns null when valid, or the reason (French, from strings_fr.dart).
import '../data/models.dart';
import '../data/models/profile.dart';
import '../l10n/strings_fr.dart';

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

/// Last date an exam can be entered for.
const examMaxDate = Day(2027, 7, 31);
const examMinTime = 7 * 60, examMaxTime = 19 * 60;

/// Official weekdays of the form: LUN … SAM.
const formDays = [1, 2, 3, 4, 5, 6];

abstract final class PV {
  static String? prenom(String v) {
    final t = v.trim();
    if (t.isEmpty) return S.errPrenomVide;
    if (t.length > 30) return S.errPrenomLong;
    if (!_letters.hasMatch(t)) return S.errPrenomLettres;
    return null;
  }

  static String? groupe(String? g, List<String> groups) =>
      g != null && groups.contains(g) ? null : S.errGroupe;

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

  /// One of the 26 verified rooms, or null ("Je ne sais pas").
  static String? room(String? r, CampusData c) =>
      r == null || c.roomIds.contains(r) ? null : S.errSalle;

  static String? entry(ProfileEntry e, CampusData c) {
    if (!formDays.contains(e.weekday)) return S.errJour;
    if (e.slot < 0 || e.slot >= c.slots.length || e.slot > 5) {
      return S.errCreneau;
    }
    if (!types.contains(e.type)) return S.errType;
    if (!const ['user', 'imported', 'document'].contains(e.source)) {
      return S.errSource;
    }
    return mat(e.mat) ?? court(e.court) ?? room(e.room, c);
  }

  /// Per-entry reason (null = valid). A second entry on the same
  /// (weekday, slot) is rejected.
  static List<String?> timetable(List<ProfileEntry> es, CampusData c) {
    final seen = <(int, int)>{};
    return [
      for (final e in es)
        entry(e, c) ?? (seen.add((e.weekday, e.slot)) ? null : S.errDoublon),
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
    return mat(e.mat) ??
        date(e.date, today: today) ??
        time(e.time) ??
        room(e.room, c);
  }

  /// profile.json → a valid profile + the reasons of every dropped entry.
  /// Throws [FormatException] when the file cannot be a profile at all
  /// (bad JSON shape, invalid prénom or groupe).
  static ({StudentProfile profile, List<String> dropped}) load(
    Map<String, dynamic> j,
    CampusData c,
  ) {
    final prenom = j['prenom'], groupe = j['groupe'];
    if (prenom is! String || PV.prenom(prenom) != null) {
      throw const FormatException('prenom');
    }
    if (groupe is! String || PV.groupe(groupe, c.groups) != null) {
      throw const FormatException('groupe');
    }
    final dropped = <String>[];
    final tt = <ProfileEntry>[];
    final seen = <(int, int)>{};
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
          (seen.contains((e.weekday, e.slot)) ? S.errDoublon : null);
      if (why != null) {
        dropped.add(why);
        continue;
      }
      seen.add((e.weekday, e.slot));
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
      final why = exam(e, c, groupe);
      if (why != null) {
        dropped.add(why);
        continue;
      }
      exams.add(e.copyWith(mat: e.mat.trim()));
    }
    final now = DateTime.now().toIso8601String();
    return (
      profile: StudentProfile(
        version: j['version'] as int? ?? 1,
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
