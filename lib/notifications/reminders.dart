import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../l10n/templates.dart';

/// Exam reminders (J-7 / J-1 / H-2), new announcements, J+2 revisions.
abstract class Reminders {
  Future<void> init();
  Future<void> requestPermission();

  /// Exact alarms allowed (else reminders fire ± a few minutes).
  Future<bool> exactAllowed();

  /// Opens the system setting for exact alarms — only on the student's tap.
  Future<void> openExactSettings();

  /// Cancels and reschedules every exam reminder from the toggles.
  Future<void> rescheduleExams(
    List<Exam> exams,
    Map<String, Map<String, bool>> toggles,
    DateTime now,
  );
  Future<void> announce(Announcement a);
  Future<void> revision({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  });
}

class NoReminders implements Reminders {
  const NoReminders();
  @override
  Future<void> init() async {}
  @override
  Future<void> requestPermission() async {}
  @override
  Future<bool> exactAllowed() async => true;
  @override
  Future<void> openExactSettings() async {}
  @override
  Future<void> rescheduleExams(
    List<Exam> exams,
    Map<String, Map<String, bool>> toggles,
    DateTime now,
  ) async {}
  @override
  Future<void> announce(Announcement a) async {}
  @override
  Future<void> revision({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  }) async {}
}

const reminderTags = ['J-7', 'J-1', 'H-2'];
const defaultToggles = {'J-7': false, 'J-1': true, 'H-2': true};

/// When a reminder fires, in Tunis wall time. Null when the exam has no
/// confirmed date AND time.
DateTime? reminderAt(Exam e, String tag) {
  if (e.date == null || e.time == null) return null;
  final at = DateTime(
    e.date!.y,
    e.date!.m,
    e.date!.d,
    e.time! ~/ 60,
    e.time! % 60,
  );
  return switch (tag) {
    'J-7' => at.subtract(const Duration(days: 7)),
    'J-1' => at.subtract(const Duration(days: 1)),
    'H-2' => at.subtract(const Duration(hours: 2)),
    _ => null,
  };
}

class LocalReminders implements Reminders {
  LocalReminders(this.location);
  final tz.Location location;
  final _p = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'mon_campus',
      'MON CAMPUS',
      channelDescription: 'Examens, annonces, révisions',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _p
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> init() async {
    try {
      await _p.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_mc'),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('notifications indisponibles: $e');
    }
  }

  @override
  Future<void> requestPermission() async {
    if (!_ready) return;
    await _android?.requestNotificationsPermission();
  }

  @override
  Future<bool> exactAllowed() async {
    if (!_ready) return true;
    return await _android?.canScheduleExactNotifications() ?? true;
  }

  @override
  Future<void> openExactSettings() async {
    if (!_ready) return;
    await _android?.requestExactAlarmsPermission();
  }

  Future<AndroidScheduleMode> _mode() async =>
      (await _android?.canScheduleExactNotifications() ?? false)
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  tz.TZDateTime _tz(DateTime wall) => tz.TZDateTime(
    location,
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
  );

  @override
  Future<void> rescheduleExams(
    List<Exam> exams,
    Map<String, Map<String, bool>> toggles,
    DateTime now,
  ) async {
    if (!_ready) return;
    for (var i = 0; i < 64; i++) {
      await _p.cancel(id: 1000 + i);
    }
    final mode = await _mode();
    for (var i = 0; i < exams.length && i < 20; i++) {
      final e = exams[i];
      for (var t = 0; t < reminderTags.length; t++) {
        final tag = reminderTags[t];
        final on = toggles[e.id]?[tag] ?? defaultToggles[tag]!;
        final at = reminderAt(e, tag);
        if (!on || at == null || !at.isAfter(now)) continue;
        await _p.zonedSchedule(
          id: 1000 + i * 3 + t,
          scheduledDate: _tz(at),
          notificationDetails: _details,
          androidScheduleMode: mode,
          title: Tpl.rappelTitre(e.mat),
          body: Tpl.rappelCorps(
            tag,
            '${F.dayCaps(e.date!)} · ${F.hm(e.time!)} · ${e.room ?? acText('salle')}',
          ),
        );
      }
    }
  }

  @override
  Future<void> announce(Announcement a) async {
    if (!_ready) return;
    await _p.show(
      id: 5000 + a.id.hashCode % 1000,
      title: Tpl.nouvelleAnnonce(a.title),
      body: a.body ?? acText(L.acContenu),
      notificationDetails: _details,
    );
  }

  @override
  Future<void> revision({
    required int id,
    required DateTime at,
    required String title,
    required String body,
  }) async {
    if (!_ready) return;
    await _p.zonedSchedule(
      id: 7000 + id % 1000,
      scheduledDate: _tz(at),
      notificationDetails: _details,
      androidScheduleMode: await _mode(),
      title: title,
      body: body,
    );
  }
}
