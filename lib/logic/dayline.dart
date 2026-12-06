import 'dart:math' as math;

import '../data/models.dart';
import '../l10n/templates.dart';
import 'decision.dart';

class DlSeg {
  const DlSeg({
    this.label,
    this.cur = false,
    this.gap = false,
    this.tbc = false,
    required this.w,
    this.name,
    this.from = 0,
    this.to = 0,
    this.now = false,
  });

  /// The course's full name, its hours (minutes), and whether the clock is
  /// in it today.
  final String? name;
  final int from, to;
  final bool now;
  final String? label;
  final bool cur, gap, tbc;
  final double w; // percent
}

class DlTime {
  const DlTime(this.t, this.x, this.align);
  final String t;
  final double x; // percent
  final String align; // 'l' | 'start' | 'r'
}

class DayLineModel {
  const DayLineModel({
    required this.segs,
    required this.times,
    required this.nowX,
    required this.past,
    required this.foot,
    required this.aria,
    this.preview,
    this.nowMin,
  });

  /// The clock, in minutes, when the line is today's (else no now dot).
  final int? nowMin;

  /// Set when the line is not today's now: the day it shows (no now-dot).
  final Day? preview;
  final List<DlSeg> segs;
  final List<DlTime> times;
  final double nowX, past;

  /// Footer with "**bold**" markers for the green figures, or an AC() placeholder.
  final String foot;
  final String aria;
}

/// A gap this long is drawn (shorter ones are breaks).
const _gapMin = 60;

/// Two hour labels closer than this (percent of the line) would overlap.
const _labelRoom = 13.0;

/// The whole day, from its first course: every course in order, the gaps
/// between them, and the free time after the last one. The footer says what
/// comes now.
DayLineModel dayline(
  StudentDay day,
  Wall now,
  String? room, {
  bool preview = false,
}) {
  final slots = day.slots;
  final cur = day.inProgress(now);
  final a0 = cur == null ? now.min : cur.startMin(slots);
  final a1 = cur == null ? now.min : cur.endMin(slots);
  final classes = day.classes(now.day);
  final later = classes.where((e) => e.startMin(slots) > a1).toList();
  final next = later.isEmpty ? null : later.first;
  final complete = day.complete(now.day);
  final free = next == null && complete;
  final b0 = next != null ? next.startMin(slots) : math.max(slots.last.end, a1);

  // what the line shows, in minutes; label null on a class = a gap
  final items =
      <({int from, int to, String? label, String? name, bool gap, bool cur})>[];
  var roomUsed = false;
  void gap(int from, int to) {
    // the room proposed goes on the first gap not already over
    final here = !roomUsed && to > now.min;
    roomUsed = roomUsed || here;
    items.add((
      from: from,
      to: to,
      label: here ? room : null,
      name: null,
      gap: true,
      cur: false,
    ));
  }

  int? end;
  for (final e in classes) {
    final from = e.startMin(slots), to = e.endMin(slots);
    if (end != null && from - end >= _gapMin) gap(end, from);
    items.add((
      from: from,
      to: to,
      label: e.label,
      name: e.mat,
      gap: false,
      cur: identical(e, cur) || (cur != null && from == a0 && to == a1),
    ));
    end = end == null ? to : math.max(end, to);
  }
  final trailing = end != null && complete && end < slots.last.end;
  if (trailing) gap(end, slots.last.end);
  if (items.isEmpty) {
    // no course that day: the free stretch alone
    gap(now.min, math.max(slots.last.end, now.min + 1));
  }

  // a long free stretch is drawn shorter, so the course names stay readable
  final span = [
    for (final x in items)
      math.max(1, x.gap ? math.min(x.to - x.from, 110) : x.to - x.from),
  ];
  final tot = span.fold<int>(0, (x, y) => x + y);
  var w = span.map((x) => math.max(_labelRoom + 1, x / tot * 100)).toList();
  final k = 100 / w.fold<double>(0, (x, y) => x + y);
  w = w.map((x) => x * k).toList();
  final at = <double>[];
  var sum = 0.0;
  for (final x in w) {
    at.add(sum);
    sum += x;
  }
  final out = [
    for (final (i, x) in items.indexed)
      DlSeg(
        label: x.label,
        name: x.name,
        cur: x.cur,
        gap: x.gap,
        w: w[i],
        from: x.from,
        to: x.to,
        now: !preview && now.min >= x.from && now.min <= x.to,
      ),
  ];
  // each hour once, at the start of what it opens; the day's end on the right
  final times = <DlTime>[];
  for (final (i, x) in items.indexed) {
    final last = times.isEmpty ? null : times.last.x;
    if (last != null && at[i] - last < _labelRoom * .9) continue;
    times.add(DlTime(F.hm(x.from), at[i], i == 0 ? 'l' : 'start'));
  }
  final endLabel = F.hm(items.last.to);
  if (items.last.gap && times.every((t) => t.t != endLabel)) {
    if (times.length > 1 && 100 - times.last.x < _labelRoom * 2) {
      times.removeLast();
    }
    times.add(DlTime(endLabel, 100, 'r'));
  }
  // the now dot, on the course or gap the clock is in
  var nowX = now.min >= items.last.to ? 100.0 : 0.0;
  var past = 0.0;
  for (final (i, x) in items.indexed) {
    if (now.min >= x.from && now.min <= x.to) {
      final f = (now.min - x.from) / math.max(1, x.to - x.from);
      nowX = at[i] + w[i] * f;
      if (x.cur) past = f * 100;
      break;
    }
    if (now.min > x.to) nowX = at[i] + w[i];
  }
  final foot = free
      ? Tpl.plusDeCours('**${F.hm(a1)}**')
      : next != null
      ? Tpl.pause('**${F.dur(b0 - a1)}**', F.hm(a1), F.hm(b0))
      : Tpl.suiteInconnue;
  final r = room ?? 'aucune salle connue';
  final aria = StringBuffer();
  if (cur != null) {
    aria.write(
      "en cours ${cur.type} ${cur.mat} en ${cur.where ?? acText(L.acSalle)} jusqu'à ${F.hm(a1)}, puis ",
    );
  }
  aria.write('libre en $r');
  if (free) aria.write(", plus de cours aujourd'hui");
  if (next != null) aria.write(" jusqu'à ${F.hm(b0)}");
  return DayLineModel(
    segs: out,
    times: times,
    nowX: nowX,
    past: preview ? 0 : past,
    foot: foot,
    aria: 'Ligne du jour : $aria',
    preview: preview ? now.day : null,
    nowMin: preview ? null : now.min,
  );
}
