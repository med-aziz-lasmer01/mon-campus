import '../data/models.dart';
import 'slots.dart';
import 'status.dart';

/// The student's day, computed from the timetable and the clock.
class StudentDay {
  /// [own]: the student's classes (§5.1); defaults to the group's verified
  /// entries. [ownDays]: weekdays the student described themself.
  StudentDay(
    this.campus,
    this.group, {
    List<TimetableEntry>? own,
    this.ownDays = const {},
  }) : _campusOwn = own == null,
       own =
           own ??
           [
             for (final e in campus.timetable)
               if (e.group == group) e,
           ];
  final CampusData campus;
  final String group;
  final List<TimetableEntry> own;
  final Set<int> ownDays;

  /// No own week was given: the verified entries of the group stand in (only
  /// tests do this; a student's week is what they imported).
  final bool _campusOwn;

  List<Slot> get slots => campus.slots;

  /// One entry per time. A slot split between sub-groups (two rooms, or two
  /// subjects) is shown as one entry naming both ("Info 3 / Info 4"): the
  /// app does not know the student's sub-group, so it never picks one.
  List<TimetableEntry> classes(Day d) {
    final byTime = <(int, int), List<TimetableEntry>>{};
    for (final e in own.where((e) => e.weekday == d.weekday)) {
      (byTime[(e.startMin(slots), e.endMin(slots))] ??= []).add(e);
    }
    final out = [for (final es in byTime.values) mergeSlot(es)];
    return out
      ..sort((a, b) => a.startMin(slots).compareTo(b.startMin(slots)));
  }

  /// The student's schedule for [d] is known to be complete.
  bool complete(Day d) =>
      ownDays.contains(d.weekday) ||
      (_campusOwn &&
          (campus.timetablesComplete[d.weekday] == true ||
              (campus.groupDaysComplete[group]?.contains(d.weekday) ??
                  false)));

  /// The next day after [d] (within a week) that has at least one real entry.
  Day? nextDayWithClasses(Day d) {
    for (var i = 1; i <= 7; i++) {
      final x = d.add(i);
      if (classes(x).isNotEmpty) return x;
    }
    return null;
  }

  /// Class in progress at [t] (now inside its slot), if any.
  TimetableEntry? inProgress(Wall t) {
    for (final e in classes(t.day)) {
      if (t.min >= e.startMin(slots) && t.min <= e.endMin(slots)) return e;
    }
    return null;
  }

  /// Later classes today; null when unknown (incomplete and none known).
  ({List<TimetableEntry> later, bool known}) laterToday(Wall t) {
    final later = classes(t.day)
        .where((e) => e.startMin(slots) > t.min)
        .toList();
    return (later: later, known: later.isNotEmpty || complete(t.day));
  }

  /// The last class of the day when the day is complete (for "Lyoum kmelt").
  TimetableEntry? lastClass(Day d) {
    if (!complete(d)) return null;
    final c = classes(d);
    return c.isEmpty ? null : c.last;
  }

  /// Next class strictly after [t]. Only returned when provably the next one:
  /// either nothing can come before it (known complete days in between and an
  /// entry that is the first of its day or of a complete day).
  ({Day day, TimetableEntry e})? nextClass(Wall t) {
    final rest = laterToday(t);
    if (rest.later.isNotEmpty) {
      final e = rest.later.first;
      // Only provable if today is complete or no slot lies between now and it.
      final s = slotAt(slots, t.min);
      if (complete(t.day) || s == null || e.slot <= s + 1) {
        return (day: t.day, e: e);
      }
      return null;
    }
    if (!rest.known) return null;
    for (var i = 1; i <= 7; i++) {
      final d = t.day.add(i);
      final c = classes(d);
      if (c.isNotEmpty &&
          (c.first.startMin(slots) <= slots.first.start || complete(d))) {
        return (day: d, e: c.first);
      }
      if (c.isNotEmpty || !complete(d)) return null;
    }
    return null;
  }
}

/// Entries of the same slot as one: distinct values joined with " / ".
TimetableEntry mergeSlot(List<TimetableEntry> es) {
  if (es.length == 1) return es.first;
  String join(Iterable<String> xs) =>
      xs.where((x) => x.isNotEmpty).toSet().join(' / ');
  final rooms = [for (final e in es) ?e.room];
  final names = [for (final e in es) ?e.where];
  return TimetableEntry(
    group: es.first.group,
    weekday: es.first.weekday,
    slot: es.first.slot,
    type: join(es.map((e) => e.type)),
    mat: join(es.map((e) => e.mat)),
    court: join(es.map((e) => e.label)),
    room: rooms.length == es.length ? join(rooms) : null,
    roomText: rooms.length != es.length && names.length == es.length
        ? join(names)
        : null,
    start: es.first.start,
    end: es.first.end,
    source: es.first.source,
    statut: es.any((e) => e.statut == 'deplace') ? 'deplace' : es.first.statut,
  );
}

class Decision {
  Decision({
    required this.freeFrom,
    required this.room,
    required this.planB,
    required this.avoided,
    required this.reportedFirst,
  });

  /// Wall time from which the student is free (end of the class in progress, or now).
  final Wall freeFrom;

  /// "Va en {room}" — null when no candidate (placeholder state).
  final String? room;
  final String? planB;

  /// First "soon" room at freeFrom, with the start of the booking.
  final ({String room, int at, TimetableEntry entry})? avoided;

  /// The room the decision would be without the user's reports, when the
  /// user reported it (Plan B state).
  final String? reportedFirst;
  bool get isPlanB => reportedFirst != null;
}

class DecisionEngine {
  DecisionEngine(this.campus, this.day, this.status);
  final CampusData campus;
  final StudentDay day;
  final StatusEngine status;

  Wall freeFrom(Wall now) {
    final e = day.inProgress(now);
    return e == null ? now : Wall(now.day, e.endMin(campus.slots));
  }

  /// §6.3. Null when outside the teaching day (no decision at all).
  Decision? decide(Wall now) {
    final ff = freeFrom(now);
    if (slotAt(campus.slots, now.min) == null ||
        ff.min >= campus.slots.last.end) {
      return null;
    }
    final ranked = _rank(status, ff);
    final unreported = _rank(
      StatusEngine(
        campus,
        checkins: status.checkins,
        userOcc: status.userOcc,
        releves: status.releves,
        crowd: status.crowd,
      ),
      ff,
    );
    final first = unreported.isEmpty ? null : unreported.first;
    final reportedFirst =
        first != null && status.status(first, ff) == RoomStatus.rep
        ? first
        : null;
    ({String room, int at, TimetableEntry entry})? avoided;
    for (final r in campus.studyRoomIds) {
      if (status.status(r, ff) == RoomStatus.soon) {
        final b = status.bookingNext(r, ff)!;
        avoided = (room: r, at: campus.slots[b.slot].start, entry: b);
        break;
      }
    }
    return Decision(
      freeFrom: ff,
      room: ranked.isEmpty ? null : ranked.first,
      planB: ranked.length > 1 ? ranked[1] : null,
      avoided: avoided,
      reportedFirst: reportedFirst,
    );
  }

  List<String> _rank(StatusEngine st, Wall ff) {
    final ids = campus.studyRoomIds;
    final rank = campus.settings.roomRank;
    final cands = [
      for (final r in ids)
        if (const {RoomStatus.ok, RoomStatus.me}.contains(st.status(r, ff))) r,
    ];
    int key(String r) {
      final eod = st.freeUntil(r, ff) == campus.slots.last.end ? 0 : 1;
      // survey-verified (or checked in) → the student's relevé → the rest
      final verified =
          (st.status(r, ff) == RoomStatus.me ||
              st.okSource(r, ff) == OkSource.survey)
          ? 0
          : st.okSource(r, ff) == OkSource.releve
          ? 1
          : st.okSource(r, ff) == OkSource.crowd
          ? 2
          : 3;
      final ri = rank.indexOf(r);
      return eod * 1000000 +
          verified * 100000 +
          (ri < 0 ? 999 : ri) * 100 +
          ids.indexOf(r);
    }

    cands.sort((a, b) => key(a).compareTo(key(b)));
    return cands;
  }
}
