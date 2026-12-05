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
  });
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
  });

  /// Set when the line is not today's now: the day it shows (no now-dot).
  final Day? preview;
  final List<DlSeg> segs;
  final List<DlTime> times;
  final double nowX, past;

  /// Footer with "**bold**" markers for the green figures, or an AC() placeholder.
  final String foot;
  final String aria;
}

/// Port of dayline(room): current class → green break → next class.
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
  final later = day
      .classes(now.day)
      .where((e) => e.startMin(slots) > a1)
      .toList();
  final next = later.isEmpty ? null : later.first;
  final complete = day.complete(now.day);
  final free = next == null && complete;
  final unknown = next == null && !complete;
  final b0 = next != null ? next.startMin(slots) : math.max(slots.last.end, a1);
  final segs = <DlSeg>[];
  final span = <int>[];
  if (cur != null) {
    segs.add(DlSeg(label: cur.label, cur: true, w: 0));
    span.add(a1 - a0);
  }
  // after the last class known: nothing is claimed, nothing is a placeholder
  segs.add(DlSeg(gap: !unknown, label: unknown ? null : room, w: 0));
  span.add(math.max(1, b0 - a1));
  if (next != null) {
    segs.add(DlSeg(label: next.label, w: 0));
    span.add(next.endMin(slots) - b0);
  }
  final tot = span.fold<int>(0, (x, y) => x + y);
  var w = span.map((x) => math.max(30.0, x / tot * 100)).toList();
  final k = 100 / w.fold<double>(0, (x, y) => x + y);
  w = w.map((x) => x * k).toList();
  final out = [
    for (var i = 0; i < segs.length; i++)
      DlSeg(
        label: segs[i].label,
        cur: segs[i].cur,
        gap: segs[i].gap,
        tbc: segs[i].tbc,
        w: w[i],
      ),
  ];
  final times = <DlTime>[];
  if (cur != null) {
    times.add(DlTime(F.hm(a0), 0, 'l'));
    times.add(DlTime(F.hm(a1), w[0], 'start'));
    // the last class ends with the day: its end hour is written once
    if (next != null || b0 != a1) {
      times.add(
        DlTime(
          F.hm(b0),
          next != null ? w[0] + w[1] : 100,
          next != null ? 'start' : 'r',
        ),
      );
    }
  } else {
    times.add(DlTime(F.hm(a1), 0, 'l'));
    times.add(
      DlTime(F.hm(b0), next != null ? w[0] : 100, next != null ? 'start' : 'r'),
    );
  }
  final foot = free
      ? Tpl.plusDeCours('**${F.hm(a1)}**')
      : next != null
      ? Tpl.pause('**${F.dur(b0 - a1)}**', F.hm(a1), F.hm(b0))
      : Tpl.suiteInconnue;
  final past = cur == null
      ? 0.0
      : ((now.min - a0) / (a1 - a0) * 100).clamp(0, 100).toDouble();
  final nowX = cur == null ? 0.0 : past / 100 * w[0];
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
  );
}
