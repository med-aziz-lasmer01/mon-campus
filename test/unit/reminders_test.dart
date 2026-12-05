// Exam reminders through a fake notifications plugin (no device).
// The Infos "Rappels approximatifs" line is covered by
// test/widget/exact_alarm_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/notifications/reminders.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class FakePlugin implements NotifPlugin {
  FakePlugin({this.exact = true});
  bool exact;
  final scheduled = <int, tz.TZDateTime>{};
  final cancelled = <int>{};
  final exactFlags = <int, bool>{};
  int exactRequests = 0;
  @override
  Future<bool> init() async => true;
  @override
  Future<void> requestPermission() async {}
  @override
  Future<bool> canScheduleExact() async => exact;
  @override
  Future<void> requestExact() async => exactRequests++;
  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> schedule(
    int id,
    tz.TZDateTime at, {
    required String title,
    required String body,
    required bool exact,
  }) async {
    scheduled[id] = at;
    exactFlags[id] = exact;
  }

  @override
  Future<void> show(
    int id, {
    required String title,
    required String body,
    String? payload,
  }) async {}
}

void main() {
  tzdata.initializeTimeZones();
  final tunis = tz.getLocation('Africa/Tunis');
  final algo = Exam(
    id: 'algo',
    mat: 'Algorithmes II',
    date: const Day(2026, 12, 8),
    time: 8 * 60 + 30,
    room: 'AMPHI',
  );
  final now = DateTime(2026, 12, 2, 11, 30);

  Future<(LocalReminders, FakePlugin)> make({bool exact = true}) async {
    final p = FakePlugin(exact: exact);
    final r = LocalReminders(tunis, plugin: p);
    await r.init();
    return (r, p);
  }

  String iso(tz.TZDateTime d) =>
      '${d.toIso8601String().substring(0, 16)} ${d.location.name} '
      '+${d.timeZoneOffset.inHours}';

  test(
    'Algo II 08/12 08:30, J-1 + H-2 on → 07/12 08:30 and 08/12 06:30',
    () async {
      final (r, p) = await make();
      await r.rescheduleExams([algo], {}, now); // defaults: J-1 + H-2 on
      expect(p.scheduled.values.map(iso).toList()..sort(), [
        '2026-12-07T08:30 Africa/Tunis +1',
        '2026-12-08T06:30 Africa/Tunis +1',
      ]);
      expect(p.exactFlags.values.every((x) => x), isTrue);
    },
  );

  test(
    'J-7 off → nothing on 01/12; J-7 on but already past → nothing',
    () async {
      final (r, p) = await make();
      await r.rescheduleExams([algo], {}, now);
      expect(p.scheduled.values.any((d) => d.day == 1), isFalse);
      // J-7 = 01/12 08:30, before "now" (02/12): never scheduled
      await r.rescheduleExams(
        [algo],
        {
          'algo': {'J-7': true, 'J-1': true, 'H-2': true},
        },
        now,
      );
      expect(p.scheduled, hasLength(2));
      expect(p.scheduled.values.any((d) => d.day == 1), isFalse);
    },
  );

  test('a past exam time → not scheduled', () async {
    final (r, p) = await make();
    await r.rescheduleExams([algo], {}, DateTime(2026, 12, 8, 7));
    expect(p.scheduled, isEmpty, reason: 'H-2 (06:30) and J-1 are past');
  });

  test(
    'toggling H-2 off → its reminder is cancelled, not rescheduled',
    () async {
      final (r, p) = await make();
      await r.rescheduleExams([algo], {}, now);
      final h2 = 1000 + 2; // exam 0, tag H-2
      expect(p.scheduled.keys, contains(h2));
      await r.rescheduleExams(
        [algo],
        {
          'algo': {'J-1': true, 'H-2': false},
        },
        now,
      );
      expect(p.cancelled, contains(h2));
      expect(p.scheduled.keys, isNot(contains(h2)));
      expect(p.scheduled, hasLength(1));
    },
  );

  test('an exam with no date or no time → nothing scheduled', () async {
    final (r, p) = await make();
    await r.rescheduleExams(
      [
        Exam(
          id: 'archi',
          mat: 'Architecture des systèmes',
          date: const Day(2026, 12, 16),
        ),
        Exam(id: 'reseaux', mat: 'Services des réseaux'),
        Exam(id: 'x', mat: 'X', time: 10 * 60),
      ],
      {},
      now,
    );
    expect(p.scheduled, isEmpty);
  });

  test('exact alarms refused → scheduled inexact; settings never opened '
      'by scheduling', () async {
    final (r, p) = await make(exact: false);
    await r.rescheduleExams([algo], {}, now);
    expect(p.scheduled, hasLength(2));
    expect(p.exactFlags.values.every((x) => !x), isTrue);
    expect(await r.exactAllowed(), isFalse);
    expect(p.exactRequests, 0);
    await r.openExactSettings();
    expect(p.exactRequests, 1);
  });
}
