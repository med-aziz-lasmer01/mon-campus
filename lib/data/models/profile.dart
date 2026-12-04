// The student's own registration (profile.json). Entered by the student:
// never "vérifiée", never a default. `null` = "Je ne sais pas" → À CONFIRMER.

/// Version of profile.json. 2: roomText and real hours (version 1 files load
/// unchanged).
const profileVersion = 2;

/// One course of the student's timetable: an official slot of one weekday, or
/// real hours ([start] "HH:MM", [slot] null).
class ProfileEntry {
  const ProfileEntry({
    required this.weekday,
    this.slot,
    required this.type,
    required this.mat,
    this.court,
    this.room,
    this.roomText,
    this.start,
    this.end,
    this.source = 'user',
  });
  final int weekday; // 1 = LUN … 6 = SAM
  final int? slot; // 0–5, campus.json slots
  final String type; // Cr | TD | TP, '' = not written in the document
  final String mat;
  final String? court;

  /// One of the 26 rooms, or [roomText] (any other name) — never both.
  final String? room, roomText;

  /// Set only when [slot] is null.
  final String? start, end;

  /// 'user' (typed by the student), 'imported' (copied from verified data
  /// by an explicit tap on "Importer") or 'document' (read in the student's
  /// own document, then checked and confirmed by the student).
  final String source;

  ProfileEntry copyWith({
    String? type,
    String? mat,
    String? Function()? court,
    String? Function()? room,
    String? Function()? roomText,
    String? source,
  }) => ProfileEntry(
    weekday: weekday,
    slot: slot,
    start: start,
    end: end,
    type: type ?? this.type,
    mat: mat ?? this.mat,
    court: court == null ? this.court : court(),
    room: room == null ? this.room : room(),
    roomText: roomText == null ? this.roomText : roomText(),
    source: source ?? this.source,
  );

  Map<String, dynamic> toJson() => {
    'weekday': weekday,
    'slot': slot,
    'type': type,
    'mat': mat,
    'court': court,
    'room': room,
    'roomText': ?roomText,
    'start': ?start,
    'end': ?end,
    'source': source,
  };

  static ProfileEntry fromJson(Map<String, dynamic> j) => ProfileEntry(
    weekday: j['weekday'] as int,
    slot: j['slot'] as int?,
    type: j['type'] as String,
    mat: j['mat'] as String,
    court: j['court'] as String?,
    room: j['room'] as String?,
    roomText: j['roomText'] as String?,
    start: j['start'] as String?,
    end: j['end'] as String?,
    source: j['source'] as String? ?? 'user',
  );

  @override
  bool operator ==(Object other) =>
      other is ProfileEntry &&
      other.weekday == weekday &&
      other.slot == slot &&
      other.type == type &&
      other.mat == mat &&
      other.court == court &&
      other.room == room &&
      other.roomText == roomText &&
      other.start == start &&
      other.end == end &&
      other.source == source;
  @override
  int get hashCode => Object.hash(
    weekday,
    slot,
    type,
    mat,
    court,
    room,
    roomText,
    start,
    end,
    source,
  );
}

/// An exam entered by the student, or the student's answer for the null
/// fields of a campus exam ([fills] = its id).
class ProfileExam {
  const ProfileExam({
    required this.id,
    this.fills,
    required this.mat,
    this.date,
    this.time,
    this.room,
    this.roomText,
    this.source = 'user',
  });
  final String id;
  final String? fills;
  final String mat;
  final String? date; // YYYY-MM-DD
  final String? time; // HH:MM
  final String? room, roomText;

  /// 'user' or 'document' (read in the student's document, confirmed).
  final String source;

  ProfileExam copyWith({
    String? mat,
    String? Function()? date,
    String? Function()? time,
    String? Function()? room,
    String? Function()? roomText,
  }) => ProfileExam(
    id: id,
    fills: fills,
    mat: mat ?? this.mat,
    date: date == null ? this.date : date(),
    time: time == null ? this.time : time(),
    room: room == null ? this.room : room(),
    roomText: roomText == null ? this.roomText : roomText(),
    source: source,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'fills': fills,
    'mat': mat,
    'date': date,
    'time': time,
    'room': room,
    'roomText': ?roomText,
    'source': source,
  };

  static ProfileExam fromJson(Map<String, dynamic> j) => ProfileExam(
    id: j['id'] as String,
    fills: j['fills'] as String?,
    mat: j['mat'] as String,
    date: j['date'] as String?,
    time: j['time'] as String?,
    room: j['room'] as String?,
    roomText: j['roomText'] as String?,
    source: j['source'] == 'document' ? 'document' : 'user',
  );

  @override
  bool operator ==(Object other) =>
      other is ProfileExam &&
      other.source == source &&
      other.id == id &&
      other.fills == fills &&
      other.mat == mat &&
      other.date == date &&
      other.time == time &&
      other.room == room &&
      other.roomText == roomText;
  @override
  int get hashCode => Object.hash(id, fills, mat, date, time, room, roomText);
}

class Skipped {
  const Skipped({this.timetable = false, this.exams = false});
  final bool timetable, exams;
  Map<String, dynamic> toJson() => {'timetable': timetable, 'exams': exams};
  static Skipped fromJson(Map<String, dynamic>? j) => Skipped(
    timetable: j?['timetable'] as bool? ?? false,
    exams: j?['exams'] as bool? ?? false,
  );
  @override
  bool operator ==(Object other) =>
      other is Skipped && other.timetable == timetable && other.exams == exams;
  @override
  int get hashCode => Object.hash(timetable, exams);
}

class StudentProfile {
  const StudentProfile({
    this.version = profileVersion,
    required this.createdAt,
    required this.updatedAt,
    required this.prenom,
    required this.groupe,
    this.timetable = const [],
    this.exams = const [],
    this.skipped = const Skipped(),
  });
  final int version;
  final String createdAt, updatedAt; // ISO-8601
  final String prenom, groupe;
  final List<ProfileEntry> timetable;
  final List<ProfileExam> exams;
  final Skipped skipped;

  Map<String, dynamic> toJson() => {
    'version': version,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'prenom': prenom,
    'groupe': groupe,
    'timetable': [for (final e in timetable) e.toJson()],
    'exams': [for (final e in exams) e.toJson()],
    'skipped': skipped.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is StudentProfile &&
      other.version == version &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.prenom == prenom &&
      other.groupe == groupe &&
      _eq(other.timetable, timetable) &&
      _eq(other.exams, exams) &&
      other.skipped == skipped;
  @override
  int get hashCode => Object.hash(prenom, groupe, timetable.length);
}

bool _eq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The registration form while it is being filled (profile.draft.json).
/// Text fields are kept as typed, even when not valid yet.
class ProfileDraft {
  ProfileDraft({
    this.step = 1,
    this.prenom = '',
    this.groupe,
    List<ProfileEntry>? timetable,
    List<ProfileExam>? exams,
    this.skipped = const Skipped(),
    this.createdAt,
  }) : timetable = timetable ?? [],
       exams = exams ?? [];
  int step;
  String prenom;
  String? groupe;
  List<ProfileEntry> timetable;
  List<ProfileExam> exams;
  Skipped skipped;
  String? createdAt;

  Map<String, dynamic> toJson() => {
    'step': step,
    'prenom': prenom,
    'groupe': groupe,
    'timetable': [for (final e in timetable) e.toJson()],
    'exams': [for (final e in exams) e.toJson()],
    'skipped': skipped.toJson(),
    'createdAt': createdAt,
  };

  static ProfileDraft fromJson(Map<String, dynamic> j) => ProfileDraft(
    step: j['step'] as int? ?? 1,
    prenom: j['prenom'] as String? ?? '',
    groupe: j['groupe'] as String?,
    timetable: [
      for (final x in j['timetable'] as List? ?? const [])
        ProfileEntry.fromJson(x as Map<String, dynamic>),
    ],
    exams: [
      for (final x in j['exams'] as List? ?? const [])
        ProfileExam.fromJson(x as Map<String, dynamic>),
    ],
    skipped: Skipped.fromJson(j['skipped'] as Map<String, dynamic>?),
    createdAt: j['createdAt'] as String?,
  );

  static ProfileDraft of(StudentProfile p) => ProfileDraft(
    step: 4,
    prenom: p.prenom,
    groupe: p.groupe,
    timetable: [...p.timetable],
    exams: [...p.exams],
    skipped: p.skipped,
    createdAt: p.createdAt,
  );
}
