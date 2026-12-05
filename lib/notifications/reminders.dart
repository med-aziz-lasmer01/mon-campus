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

/// The few calls of flutter_local_notifications the app makes — a seam so
/// tests can check what is scheduled (and when) without a device.
abstract class NotifPlugin {
  Future<bool> init();
  Future<void> requestPermission();
  Future<bool> canScheduleExact();
  Future<void> requestExact();
  Future<void> cancel(int id);
  Future<void> schedule(
    int id,
    tz.TZDateTime at, {
    required String title,
    required String body,
    required bool exact,
  });
  Future<void> show(
    int id, {
    required String title,
    required String body,
    String? payload,
  });
}

class FlnPlugin implements NotifPlugin {
  FlnPlugin({this.onOpen});

  /// A tap on a notification that carries a link.
  final void Function(String payload)? onOpen;
  final _p = FlutterLocalNotificationsPlugin();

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
  Future<bool> init() async {
    await _p.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_mc'),
      ),
      onDidReceiveNotificationResponse: (r) {
        final p = r.payload;
        if (p != null) onOpen?.call(p);
      },
    );
    // the server push uses this channel, even before any local notification
    await _android?.createNotificationChannel(
      const AndroidNotificationChannel(
        'mon_campus',
        'MON CAMPUS',
        description: 'Examens, annonces, révisions',
        importance: Importance.high,
      ),
    );
    return true;
  }

  @override
  Future<void> requestPermission() async =>
      _android?.requestNotificationsPermission();

  @override
  Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? true;

  @override
  Future<void> requestExact() async => _android?.requestExactAlarmsPermission();

  @override
  Future<void> cancel(int id) => _p.cancel(id: id);

  @override
  Future<void> schedule(
    int id,
    tz.TZDateTime at, {
    required String title,
    required String body,
    required bool exact,
  }) => _p.zonedSchedule(
    id: id,
    scheduledDate: at,
    notificationDetails: _details,
    androidScheduleMode: exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
    title: title,
    body: body,
  );

  @override
  Future<void> show(
    int id, {
    required String title,
    required String body,
    String? payload,
  }) => _p.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: _details,
    payload: payload,
  );
}

/// Ids: exams 1000 + exam × 3 + tag, announcements 5000+, revisions 7000+.
class LocalReminders implements Reminders {
  LocalReminders(this.location, {NotifPlugin? plugin})
    : _p = plugin ?? FlnPlugin();
  final tz.Location location;
  final NotifPlugin _p;
  bool _ready = false;

  @override
  Future<void> init() async {
    try {
      _ready = await _p.init();
    } catch (e) {
      debugPrint('notifications indisponibles: $e');
    }
  }

  @override
  Future<void> requestPermission() async {
    if (!_ready) return;
    await _p.requestPermission();
  }

  @override
  Future<bool> exactAllowed() async {
    if (!_ready) return true;
    return _p.canScheduleExact();
  }

  @override
  Future<void> openExactSettings() async {
    if (!_ready) return;
    await _p.requestExact();
  }

  /// A server push received while the app is open.
  int _pushed = 0;
  Future<void> push(String title, String body, [String? url]) async {
    if (!_ready) return;
    await _p.show(
      9000 + (_pushed++ % 100),
      title: title,
      body: body,
      payload: url,
    );
  }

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
      await _p.cancel(1000 + i);
    }
    final exact = await _p.canScheduleExact();
    for (var i = 0; i < exams.length && i < 20; i++) {
      final e = exams[i];
      for (var t = 0; t < reminderTags.length; t++) {
        final tag = reminderTags[t];
        final on = toggles[e.id]?[tag] ?? defaultToggles[tag]!;
        final at = reminderAt(e, tag);
        if (!on || at == null || !at.isAfter(now)) continue;
        await _p.schedule(
          1000 + i * 3 + t,
          _tz(at),
          exact: exact,
          title: Tpl.rappelTitre(e.mat),
          body: Tpl.rappelCorps(
            tag,
            '${F.dayCaps(e.date!)} · ${F.hm(e.time!)} · ${e.where ?? acText('salle')}',
          ),
        );
      }
    }
  }

  @override
  Future<void> announce(Announcement a) async {
    if (!_ready) return;
    await _p.show(
      5000 + a.id.hashCode % 1000,
      title: Tpl.nouvelleAnnonce(a.title),
      body: a.body ?? acText(L.acContenu),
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
    await _p.schedule(
      7000 + id % 1000,
      _tz(at),
      exact: await _p.canScheduleExact(),
      title: title,
      body: body,
    );
  }
}
