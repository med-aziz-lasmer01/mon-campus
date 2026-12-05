// New announcements while the app is closed: Android runs this about every
// 15 minutes when there is a network (the system may delay it to save power).
import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../data/campus_repository.dart';
import '../data/file_campus_repository.dart';
import '../data/supabase_cloud_repository.dart';
import '../data/sync.dart';
import '../logic/clock.dart';
import 'reminders.dart';

/// Ids announced in the background. A key of its own: the app's saved state
/// is never written from the background.
const bgNotifiedKey = 'bg.notified';
const _task = 'annonces';

/// Syncs campus.json and notifies the announcements never seen. Nothing
/// before the first launch, or when the student turned announcements off.
Future<void> checkAnnouncements({
  required CampusRepository campus,
  required CampusSync sync,
  required Reminders reminders,
}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final raw = prefs.getString('mc.user.v1');
  if (raw == null) return;
  final user = jsonDecode(raw) as Map<String, dynamic>;
  if (user['notif'] == false) return;
  await campus.load();
  await sync.run();
  final done = prefs.getStringList(bgNotifiedKey) ?? const [];
  final seen = {
    ...done,
    ...(user['notified'] as List? ?? const []).cast<String>(),
    ...(user['read'] as List? ?? const []).cast<String>(),
  };
  final fresh = [
    for (final a in campus.data.announcements)
      if (!seen.contains(a.id)) a,
  ];
  for (final a in fresh) {
    await reminders.announce(a);
  }
  if (fresh.isNotEmpty) {
    await prefs.setStringList(bgNotifiedKey, [
      ...done,
      for (final a in fresh) a.id,
    ]);
  }
}

@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((_, _) async {
    try {
      // a cloud build never reads the online file (see below)
      if (SupabaseCloudRepository.configured) return true;
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      final campus = FileCampusRepository(
        cacheDir: getApplicationDocumentsDirectory,
      );
      final reminders = LocalReminders(RealClock().location);
      await reminders.init();
      await checkAnnouncements(
        campus: campus,
        sync: CampusSync(campus, url: CampusSync.defineUrl),
        reminders: reminders,
      );
    } catch (e) {
      debugPrint('annonces en arrière-plan: $e');
    }
    return true; // the next period tries again
  });
}

/// Called at start-up. No campus URL: nothing to watch. A [cloud] build gets
/// its announcements from the shared database (server push), so the online
/// file is no longer read: it would overwrite what the database published.
Future<void> scheduleAnnouncementCheck({bool cloud = false}) async {
  if (CampusSync.defineUrl.isEmpty) return;
  try {
    await Workmanager().initialize(backgroundDispatcher);
    if (cloud) {
      await Workmanager().cancelByUniqueName(_task);
      return;
    }
    await Workmanager().registerPeriodicTask(
      _task,
      _task,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (e) {
    debugPrint('arrière-plan indisponible: $e');
  }
}
