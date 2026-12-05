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

/// A relevé made on site by the student: free or occupied, valid only for
/// the day and slot in which it was made (the same rule as surveys).
class Releve {
  const Releve(this.room, this.day, this.slot, this.free, this.min, {this.id});
  final String room;

  /// local_id (uuid made on the phone), shared with the cloud copy.
  final String? id;
  final Day day;
  final int slot;
  final bool free;
  final int min;
  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'room': room,
    'day': day.iso,
    'slot': slot,
    'state': free ? 'free' : 'occupied',
    'at':
        '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}',
  };
  static Releve fromJson(Map<String, dynamic> j) => Releve(
    j['room'] as String,
    Day.parse(j['day'] as String),
    j['slot'] as int,
    switch (j['state']) {
      'free' => true,
      'occupied' => false,
      _ => throw const FormatException('state'),
    },
    parseHm(j['at'] as String),
    id: j['id'] as String?,
  );
}

/// Why a room is "ok": proven by a survey of this slot, by a relevé of the
/// student in this slot, or by complete timetables. [known] = no booking in
/// the timetables the app has (not all groups), not checked on site.
/// ([crowd] = another student's relevé, shared through the cloud.)
enum OkSource { survey, releve, crowd, timetable, known }

class StatusEngine {
  StatusEngine(
    this.campus, {
    this.reports = const [],
    this.checkins = const [],
    this.userOcc = const [],
    this.releves = const [],
    this.crowd = const [],
  });

  /// Other students' relevés of today (cloud, read-only). Same strict rule:
  /// only the current slot counts; verified data and your own relevé win.
  final List<Releve> crowd;

  /// Other students' relevés of [room] in the slot of [t].
  List<Releve> crowdFor(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return const [];
    return [
      for (final r in crowd)
        if (r.room == room && r.day == t.day && r.slot == s) r,
    ];
  }

  /// The latest crowd relevé of [room] this slot, when it is newer than the
  /// student's own one, or null: the latest relevé wins.
  Releve? crowdUsed(String room, Wall t) {
    final c = crowdFor(room, t);
    if (c.isEmpty) return null;
    final last = c.reduce((a, b) => b.min >= a.min ? b : a);
    final own = _ownFor(room, t);
    return own != null && own.min >= last.min ? null : last;
  }

  /// Occupied only because of other students' relevés.
  bool occByCrowd(String room, Wall t) {
    final s = slotAt(slots, t.min);
    final c = crowdUsed(room, t);
    return s != null &&
        c != null &&
        !c.free &&
        !_verifiedOcc(room, t, s) &&
        !_verifiedFree(room, t);
  }

  final CampusData campus;
  final List<Mark> reports, checkins;

  /// The student's own courses: their room counts as occupied at their slot
  /// ("selon ton emploi du temps"). Never makes a room free.
  final List<TimetableEntry> userOcc;

  /// The student's relevés (any day): only the one of the current slot counts.
  final List<Releve> releves;

  /// The student's own relevé of [room] this slot, unless another student's
  /// is newer.
  Releve? releveFor(String room, Wall t) {
    final own = _ownFor(room, t);
    if (own == null) return null;
    return crowdFor(room, t).any((c) => c.min > own.min) ? null : own;
  }

  Releve? _ownFor(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return null;
    for (final r in releves.reversed) {
      if (r.room == room && r.day == t.day && r.slot == s) return r;
    }
    return null;
  }

  /// Verified occupancy: the official timetable or the survey of the slot.
  bool _verifiedOcc(String room, Wall t, int s) =>
      entries(t.day.weekday, s, t.day).any((e) => e.room == room) ||
      (surveyFor(t)?.occupied.contains(room) ?? false);

  bool _verifiedFree(String room, Wall t) =>
      surveyFor(t)?.free.contains(room) ?? false;

  /// The relevé of this slot contradicts verified data (which wins).
  bool releveConflict(String room, Wall t) {
    final r = releveFor(room, t);
    if (r == null) return false;
    return r.free ? _verifiedOcc(room, t, r.slot) : _verifiedFree(room, t);
  }

  /// Occupied only because of the student's relevé.
  bool occByReleve(String room, Wall t) {
    final r = releveFor(room, t);
    return r != null && !r.free && !releveConflict(room, t);
  }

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

  Iterable<TimetableEntry> entries(int weekday, int slot, [Day? day]) => [
    ...campus.timetable.where((e) => e.weekday == weekday && e.slot == slot),
    if (day != null) ..._examsAt(day, slot),
  ];

  /// The exams of [day] taking a room during [slot] (90 minutes assumed).
  Iterable<TimetableEntry> _examsAt(Day day, int slot) sync* {
    for (final x in campus.exams) {
      final at = x.time, name = x.room?.toLowerCase();
      if (x.date != day || at == null || name == null) continue;
      if (at >= slots[slot].end || at + 90 <= slots[slot].start) continue;
      final room = campus.roomIds
          .where((r) => r.toLowerCase() == name)
          .firstOrNull;
      if (room == null) continue;
      yield TimetableEntry(
        group: x.groups?.firstOrNull ?? '',
        weekday: day.weekday,
        slot: slot,
        type: 'DS',
        mat: x.mat,
        court: x.court,
        room: room,
      );
    }
  }

  TimetableEntry? bookingNext(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null || s + 1 >= slots.length) return null;
    for (final e in entries(t.day.weekday, s + 1, t.day)) {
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
    final r = releveFor(room, t);
    if (r != null) {
      if (!r.free) return null;
      if (!releveConflict(room, t)) return OkSource.releve;
    }
    final c = crowdUsed(room, t);
    final s = slotAt(slots, t.min);
    if (c != null && s != null) {
      if (!c.free || _verifiedOcc(room, t, s)) return null;
      return OkSource.crowd;
    }
    if (campus.timetablesComplete[t.day.weekday] == true) {
      return OkSource.timetable;
    }
    // no data at all for this room right now → non vérifiée
    if (s == null || (sv?.unverified.contains(room) ?? false)) return null;
    return _timetableKnown(t.day.weekday) ? OkSource.known : null;
  }

  /// A timetable the app has holds courses that day.
  bool _timetableKnown(int weekday) =>
      campus.timetable.any((e) => e.weekday == weekday) ||
      userOcc.any((e) => e.weekday == weekday);

  /// §6.2 — rules applied in order: rep, me, occ, soon, ok, nv.
  RoomStatus status(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return RoomStatus.nv;
    if (_marked(reports, room, t, s)) return RoomStatus.rep;
    if (_marked(checkins, room, t, s)) return RoomStatus.me;
    final r = releveFor(room, t);
    if (_verifiedOcc(room, t, s) ||
        (_userAt(room, t.day.weekday, s) && !(r?.free ?? false)) ||
        (r != null && !r.free && !_verifiedFree(room, t)) ||
        occByCrowd(room, t)) {
      return RoomStatus.occ;
    }
    final ok = okSource(room, t);
    if (ok != null && bookingNext(room, t) != null) return RoomStatus.soon;
    if (ok != null) return RoomStatus.ok;
    return RoomStatus.nv;
  }

  /// What takes [room] on [day] during [slot]: sessions, exams of that date,
  /// the student's own courses. Empty = free on the published data.
  List<TimetableEntry> taking(String room, Day day, int slot) => [
    ...entries(day.weekday, slot, day).where((e) => e.room == room),
    ...userOcc.where(
      (e) => e.room == room && e.weekday == day.weekday && e.slot == slot,
    ),
  ];

  bool _userAt(String room, int weekday, int slot) => userOcc.any(
    (e) => e.room == room && e.weekday == weekday && e.slot == slot,
  );

  /// Occupied only because of the student's own timetable.
  bool occByUser(String room, Wall t) {
    final s = slotAt(slots, t.min);
    if (s == null) return false;
    return _userAt(room, t.day.weekday, s) &&
        !entries(t.day.weekday, s, t.day).any((e) => e.room == room) &&
        !(surveyFor(t)?.occupied.contains(room) ?? false);
  }

  /// Survey `freeUntil` for [room], valid only while that survey is in use.
  /// A relevé never says more than "free until the end of this slot".
  int? freeUntil(String room, Wall t) {
    final v = surveyFor(t)?.freeUntil[room];
    if (v != null) return v;
    final src = okSource(room, t);
    if (src == OkSource.releve || src == OkSource.crowd) {
      return slots[slotAt(slots, t.min)!].end;
    }
    return null;
  }

  Counts counts(Wall t) {
    var l = 0, o = 0, nv = 0;
    for (final r in campus.studyRoomIds) {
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
