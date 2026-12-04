import 'package:mon_campus/logic/clock.dart';

/// Test clock — Tunis wall time. Never used in lib/.
class FixedClock implements Clock {
  FixedClock(this.t);
  DateTime t;
  @override
  DateTime now() => t;
  void set(int h, int m, {int y = 2026, int mo = 12, int d = 2}) =>
      t = DateTime(y, mo, d, h, m);
}

/// Reference moment: Wed 2 Dec 2026 11:30.
FixedClock refClock() => FixedClock(DateTime(2026, 12, 2, 11, 30));
