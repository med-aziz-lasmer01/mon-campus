// What the decision card is about right now. A revision room is only proposed
// during a "trou": a free stretch between two classes of the same day.
import '../data/models.dart';
import 'decision.dart';

/// 'trou' revise now · 'day' in class, between two back-to-back classes or
/// before the first one · 'preview' the day is over (or has no class) ·
/// 'holiday' · 'noWeek' no timetable known.
enum DayKind { trou, day, preview, holiday, noWeek }

/// A free stretch between two classes.
typedef Trou = ({int start, int end});

/// Shorter gaps are breaks, not time to go and revise somewhere.
const minTrou = 60;

List<Trou> trousOf(StudentDay sday, Day d) {
  final classes = sday.classes(d);
  final slots = sday.slots;
  final out = <Trou>[];
  var end = classes.isEmpty ? 0 : classes.first.endMin(slots);
  for (final e in classes.skip(1)) {
    final start = e.startMin(slots);
    if (start - end >= minTrou) out.add((start: end, end: start));
    if (e.endMin(slots) > end) end = e.endMin(slots);
  }
  return out;
}

class DayView {
  const DayView(this.kind, {this.trou, this.day, this.holiday});
  final DayKind kind;

  /// trou: the current one · day: the next one today · preview: the first of
  /// [day].
  final Trou? trou;

  /// preview: the next teaching day · holiday: the day classes resume.
  final Day? day;
  final Holiday? holiday;
}

/// The first day after [d] with classes, holidays skipped.
Day? nextTeachingDay(CampusData c, StudentDay sday, Day d) {
  for (var i = 1; i <= 120; i++) {
    final x = d.add(i);
    if (c.holidayOn(x) == null && sday.classes(x).isNotEmpty) return x;
  }
  return null;
}

DayView dayView(CampusData c, StudentDay sday, Wall now) {
  final today = now.day;
  final h = c.holidayOn(today);
  if (h != null) {
    return DayView(
      DayKind.holiday,
      holiday: h,
      day: nextTeachingDay(c, sday, h.to) ?? h.to.add(1),
    );
  }
  if (sday.own.isEmpty) return const DayView(DayKind.noWeek);
  final classes = sday.classes(today);
  final slots = sday.slots;
  final over =
      classes.isEmpty ||
      classes.every((e) => now.min >= e.endMin(slots));
  if (over) {
    final next = nextTeachingDay(c, sday, today);
    return DayView(
      DayKind.preview,
      day: next,
      trou: next == null ? null : trousOf(sday, next).firstOrNull,
    );
  }
  final trous = trousOf(sday, today);
  for (final t in trous) {
    if (now.min >= t.start && now.min < t.end) {
      return DayView(DayKind.trou, trou: t);
    }
  }
  return DayView(
    DayKind.day,
    trou: trous.where((t) => t.start > now.min).firstOrNull,
  );
}
