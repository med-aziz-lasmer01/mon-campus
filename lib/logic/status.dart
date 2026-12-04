import '../data/models.dart';
import 'slots.dart';

enum RoomStatus { ok, soon, occ, nv, rep, me }

/// A user mark ("Pas libre ?" report or "J'y suis ✓" check-in), valid only in
/// the slot in which it was made.
class Mark {
  const Mark(this.room, this.day, this.slot, this.min);
  final String room;
  final Day day;
  final int slot;
  final int min;
  Map<String, dynamic> toJson() => {
    'room': room,
    'day': day.iso,
    'slot': slot,
    'min': min,
  };
  static Mark fromJson(Map<String, dynamic> j) => Mark(
    j['room'] as String,
    Day.parse(j['day'] as String),
    j['slot'] as int,
    j['min'] as int,
  );
}

/// Why a room is "ok": proven by a survey of this slot, or by complete timetables.
enum OkSource { survey, timetable }

class StatusEngine {
  StatusEngine(
    this.campus, {
    this.reports = const [],
    this.checkins = const [],
    this.userOcc = const [],
  });
  final CampusData campus;
  final List<Mark> reports, checkins;

  /// The student's own courses: their room counts as occupied at their slot
  /// ("selon ton emploi du temps"). Never makes a room free.
  final List<TimetableEntry> userOcc;

  List<Slot> get slots => campus.slots;
  int get dayEnd => slots.last.end;

  /// The survey valid at [t]: taken the same day, in the same slot. Latest wins.
  Survey? surveyFor(Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return null;
    Survey? best;
    for (final sv in campus.surveys) {
      if (sv.at.day == t.day &&
          slotAt(slots, sv.at.min) == s &&
          (best == null || sv.at.min >= best.at.min)) {
        best = sv;
      }
    }
    return best;
  }

  Iterable<TimetableEntry> entries(int weekday, int slot) =>
      campus.timetable.where((e) => e.weekday == weekday && e.slot == slot);

  TimetableEntry? bookingNext(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null || s + 1 >= slots.length) return null;
    for (final e in entries(t.day.weekday, s + 1)) {
      if (e.room == room) return e;
    }
    return null;
  }

  bool _marked(List<Mark> ms, String room, Wall t, int s) =>
      ms.any((m) => m.room == room && m.day == t.day && m.slot == s);

  Mark? checkinFor(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return null;
    for (final m in checkins.reversed) {
      if (m.room == room && m.day == t.day && m.slot == s) return m;
    }
    return null;
  }

  OkSource? okSource(String room, Wall t) {
    final sv = surveyFor(t);
    if (sv != null && sv.free.contains(room)) return OkSource.survey;
    if (campus.timetablesComplete[t.day.weekday] == true) {
      return OkSource.timetable;
    }
    return null;
  }

  /// §6.2 — rules applied in order: rep, me, occ, soon, ok, nv.
  RoomStatus status(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return RoomStatus.nv;
    if (_marked(reports, room, t, s)) return RoomStatus.rep;
    if (_marked(checkins, room, t, s)) return RoomStatus.me;
    final sv = surveyFor(t);
    if (entries(t.day.weekday, s).any((e) => e.room == room) ||
        (sv?.occupied.contains(room) ?? false) ||
        _userAt(room, t.day.weekday, s)) {
      return RoomStatus.occ;
    }
    final ok = okSource(room, t);
    if (ok != null && bookingNext(room, t) != null) return RoomStatus.soon;
    if (ok != null) return RoomStatus.ok;
    return RoomStatus.nv;
  }

  bool _userAt(String room, int weekday, int slot) => userOcc.any(
    (e) => e.room == room && e.weekday == weekday && e.slot == slot,
  );

  /// Occupied only because of the student's own timetable.
  bool occByUser(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return false;
    return _userAt(room, t.day.weekday, s) &&
        !entries(t.day.weekday, s).any((e) => e.room == room) &&
        !(surveyFor(t)?.occupied.contains(room) ?? false);
  }

  /// Survey `freeUntil` for [room], valid only while that survey is in use.
  int? freeUntil(String room, Wall t) => surveyFor(t)?.freeUntil[room];

  Counts counts(Wall t) {
    var l = 0, o = 0, nv = 0;
    for (final r in campus.roomIds) {
      switch (status(r, t)) {
        case RoomStatus.ok || RoomStatus.soon || RoomStatus.me:
          l++;
        case RoomStatus.occ || RoomStatus.rep:
          o++;
        case RoomStatus.nv:
          nv++;
      }
    }
    return Counts(l, o, nv);
  }
}

class Counts {
  const Counts(this.libres, this.occ, this.nv);
  final int libres, occ, nv;
}
