import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin/admin_repo.dart';
import 'ai/doc_extractor.dart';
import 'ai/llm_client.dart';
import 'ai/local_ai_client.dart';
import 'ai/supabase_llm.dart';
import 'app.dart';
import 'data/cloud_repository.dart';
import 'data/db_campus.dart';
import 'data/doc_source.dart';
import 'data/file_campus_repository.dart';
import 'data/local_profile_repository.dart';
import 'data/local_user_repository.dart';
import 'data/photo_source.dart';
import 'data/supabase_cloud_repository.dart';
import 'data/sync.dart';
import 'logic/clock.dart';
import 'notifications/background.dart';
import 'notifications/fcm_push.dart';
import 'notifications/push.dart';
import 'notifications/reminders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // the splash page at once; a tap on it is kept until the app is ready
  var startAsked = false;
  runApp(StartupSplash(onStart: () => startAsked = true));
  // Cloud copy only when built with --dart-define-from-file=supabase.env.json
  CloudRepository cloud = const NoCloud();
  LlmClient llm = const NoLlm();
  DocExtractor docs = const NoDocExtractor();
  AdminRepo admin = const NoAdmin();
  if (SupabaseCloudRepository.configured) {
    try {
      await Supabase.initialize(
        url: SupabaseCloudRepository.url,
        publishableKey: SupabaseCloudRepository.key,
      );
      cloud = SupabaseCloudRepository(Supabase.instance.client);
      llm = SupabaseLlm(Supabase.instance.client);
      docs = SupabaseDocExtractor(Supabase.instance.client, cloud);
      admin = SupabaseAdminRepo(Supabase.instance.client);
    } catch (e) {
      debugPrint('cloud indisponible: $e');
    }
  }
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  unawaited(scheduleAnnouncementCheck(cloud: cloud is SupabaseCloudRepository));
  final clock = RealClock();
  void openLink(String url) {
    final u = Uri.tryParse(url);
    if (u == null || !const {'http', 'https'}.contains(u.scheme)) return;
    unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
  }

  final reminders = LocalReminders(
    clock.location,
    plugin: FlnPlugin(onOpen: openLink),
  );
  final Push push = cloud is SupabaseCloudRepository
      ? FcmPush(
          Supabase.instance.client,
          signIn: cloud.signIn,
          show: reminders.push,
          open: openLink,
        )
      : const NoPush();
  // a build with the cloud starts with nothing published: the rooms and the
  // groups are the ones the faculty's admin enters, never those of the file
  final campus = FileCampusRepository(
    cacheDir: getApplicationDocumentsDirectory,
    bundled: cloud is SupabaseCloudRepository
        ? () async => campusFromDb(
            await rootBundle.loadString('assets/data/campus.json'),
            noRows,
          )
        : null,
  );
  final user = LocalUserRepository();
  runApp(
    App(
      startAsked: () => startAsked,
      campus: campus,
      user: user,
      profiles: LocalProfileRepository(),
      ai: LocalAiClient(() => user.student),
      clock: clock,
      reminders: reminders,
      push: push,
      // the shared database when the cloud is built in, else the online file
      sync: cloud is SupabaseCloudRepository
          ? CampusSync(
              campus,
              fetch: () async {
                final rows = await (cloud as SupabaseCloudRepository)
                    .campusRows();
                return rows == null
                    ? null
                    : campusFromDb(
                        await rootBundle.loadString('assets/data/campus.json'),
                        rows,
                      );
              },
            )
          : CampusSync(campus, url: CampusSync.defineUrl),
      photos: CameraPhotoSource(),
      cloud: cloud,
      llm: llm,
      docs: docs,
      docSource: DeviceDocSource(),
      adminRepo: admin,
    ),
  );
}
