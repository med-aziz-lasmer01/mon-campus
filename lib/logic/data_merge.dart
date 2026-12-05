// §5.1 precedence: what the app uses once the student is registered.
// Verified data always wins; the student's values only fill what is null,
// and are always labelled as the student's.
import '../data/models.dart';
import '../data/models/profile.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import 'doc_import.dart' show canonGroup;
import 'profile_validator.dart';

/// A student value that disagrees with a non-null verified value. The
/// verified value is the one used.
class Conflict {
  const Conflict(this.mat, this.field, this.user, this.verified);
  final String mat, field, user, verified;
  String get line => '$mat · $field · ${Tpl.conflit(user, verified)}';
}

/// Where the student's own classes come from.
enum EdtSource { profile, verified, none }

class Merged {
  const Merged({
    required this.own,
    required this.edtSource,
    required this.ownDays,
    required this.userOcc,
    required this.exams,
    required this.conflicts,
    required this.filled,
    this.cancelled = const [],
  });

  static const empty = Merged(
    own: [],
    edtSource: EdtSource.none,
    ownDays: {},
    userOcc: [],
    exams: [],
    conflicts: [],
    filled: 0,
  );

  /// The student's classes (every weekday).
  final List<TimetableEntry> own;
  final EdtSource edtSource;

  /// Weekdays on which the student entered at least one course: their day
  /// as they described it (see README · Écarts).
  final Set<int> ownDays;

  /// The profile's courses, counted as occupied rooms at their slot.
  final List<TimetableEntry> userOcc;

  /// Exams for this student: the campus exams they added (verified values,
  /// null fields filled by them), then their own exams.
  final List<Exam> exams;
  final List<Conflict> conflicts;

  /// Null campus fields completed by the student.
  final int filled;

  /// Sessions of the group the admin cancelled (shown, not counted).
  final List<TimetableEntry> cancelled;
}

TimetableEntry entryOf(
  ProfileEntry e,
  String groupe,
  List<Slot> slots, [
  int? slot,
]) => TimetableEntry(
  group: groupe,
  weekday: e.weekday,
  slot: slot ?? slotOf(e, slots),
  type: e.type,
  mat: e.mat,
  court: e.court,
  room: e.room,
  roomText: e.roomText,
  start: hmOrNull(e.start),
  end: hmOrNull(e.end),
  source: e.source,
);

/// The official slots a course occupies (a real-hour course: every slot it
/// overlaps).
List<int> occupiedSlots(TimetableEntry e, List<Slot> slots) => e.start == null
    ? [e.slot]
    : [
        for (var i = 0; i < slots.length; i++)
          if (e.startMin(slots) < slots[i].end &&
              e.endMin(slots) > slots[i].start)
            i,
      ];

/// Verified timetable entries of [groupe], as importable profile entries.
/// A slot split between sub-groups: same subject → imported without a room
/// (the student picks theirs); different subjects → not imported.
List<ProfileEntry> importable(CampusData c, String groupe) {
  final bySlot = <(int, int), List<TimetableEntry>>{};
  for (final e in c.timetable) {
    if (e.group == groupe && formDays.contains(e.weekday)) {
      (bySlot[(e.weekday, e.slot)] ??= []).add(e);
    }
  }
  return [
    for (final es in bySlot.values)
      if (es.map((e) => (e.type, e.mat)).toSet().length == 1)
        ProfileEntry(
          weekday: es.first.weekday,
          slot: es.first.slot,
          type: es.first.type,
          mat: es.first.mat,
          court: es.first.court,
          room: es.length == 1 ? es.first.room : null,
          source: 'imported',
        ),
  ];
}

Merged merge(CampusData c, StudentProfile? p) {
  if (p == null) return Merged.empty;
  final g = canonGroup(p.groupe, c.groups);

  // ------------------------------------------------------------ timetable
  // the group's published timetable; the student's own courses only add what
  // it does not hold (another subject, at a free time)
  final published = [
    for (final e in c.timetable)
      if (e.group == g) e,
  ];
  final cancelled = [
    for (final e in c.cancelled)
      if (e.group == g) e,
  ];
  final names = {
    for (final e in [...published, ...cancelled]) e.mat.toLowerCase(),
  };
  bool extra(ProfileEntry e) {
    if (names.contains(e.mat.toLowerCase())) return false;
    final x = entryOf(e, g, c.slots);
    return !published.any(
      (o) =>
          o.weekday == x.weekday &&
          o.startMin(c.slots) < x.endMin(c.slots) &&
          x.startMin(c.slots) < o.endMin(c.slots),
    );
  }

  final extras = [
    for (final e in p.timetable)
      if (extra(e)) e,
  ];
  final List<TimetableEntry> own = [
    ...published,
    for (final e in extras) entryOf(e, g, c.slots),
  ];
  final src = published.isNotEmpty
      ? EdtSource.verified
      : own.isEmpty
      ? EdtSource.none
      : EdtSource.profile;
  // only the 26 rooms: a roomText never counts
  final userOcc = [
    for (final e in extras)
      if (e.room != null)
        for (final s in occupiedSlots(entryOf(e, g, c.slots), c.slots))
          entryOf(e, g, c.slots, s),
  ];

  // ------------------------------------------------------------ exams
  final conflicts = <Conflict>[];
  var filled = 0;
  final exams = <Exam>[];
  for (final x in c.exams) {
    if (!PV.visible(x, g)) continue;
    final fills = [
      for (final e in p.exams)
        if (e.fills == x.id) e,
    ];
    // the group's published exams show for everyone of the group; one with no
    // group in the data only once the student added it
    if (fills.isEmpty && (x.groups == null || g.isEmpty)) continue;
    var date = x.date, time = x.time, room = x.room;
    String? roomText;
    final user = <String>{};
    for (final f in fills) {
      final fd = f.date == null ? null : Day.parse(f.date!);
      final ft = f.time == null ? null : parseHm(f.time!);
      if (fd != null) {
        if (x.date == null) {
          date = fd;
          user.add('date');
        } else if (x.date != fd) {
          conflicts.add(
            Conflict(x.mat, S.date, F.dayCaps(fd), F.dayCaps(x.date!)),
          );
        }
      }
      if (ft != null) {
        if (x.time == null) {
          time = ft;
          user.add('time');
        } else if (x.time != ft) {
          conflicts.add(Conflict(x.mat, S.heure, F.hm(ft), F.hm(x.time!)));
        }
      }
      final fr = f.room ?? f.roomText;
      if (fr != null) {
        if (x.room == null) {
          room = f.room;
          roomText = f.roomText;
          user.add('room');
        } else if (x.room != fr) {
          conflicts.add(Conflict(x.mat, S.salle, fr, x.room!));
        }
      }
    }
    filled += user.length;
    exams.add(
      user.isEmpty
          ? x
          : Exam(
              id: x.id,
              mat: x.mat,
              court: x.court,
              djName: x.djName,
              date: date,
              time: time,
              room: room,
              roomText: roomText,
              tombe: x.tombe,
              captureRef: x.captureRef,
              groups: x.groups,
              userFields: user,
            ),
    );
  }
  for (final e in p.exams) {
    if (e.fills != null) continue;
    exams.add(
      Exam(
        id: 'p:${e.id}',
        mat: e.mat,
        djName: e.mat,
        date: e.date == null ? null : Day.parse(e.date!),
        time: e.time == null ? null : parseHm(e.time!),
        room: e.room,
        roomText: e.roomText,
        userFields: {
          if (e.date != null) 'date',
          if (e.time != null) 'time',
          if (e.room != null || e.roomText != null) 'room',
        },
        source: 'user',
      ),
    );
  }

  return Merged(
    own: own,
    edtSource: src,
    ownDays: {
      for (final e in own) e.weekday,
      for (final e in cancelled) e.weekday,
    },
    cancelled: cancelled,
    userOcc: userOcc,
    exams: exams,
    conflicts: conflicts,
    filled: filled,
  );
}

/// "Outil · …" label of the exams Campy cites.
String examTool(List<Exam> cited) {
  final student = cited.any((e) => e.fromStudent);
  final verified = cited.any((e) => e.source == 'verified');
  if (student && !verified) return Tpl.toolTesExamens;
  if (student && verified) return Tpl.toolMixte;
  return S.toolExamens;
}
