import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'ai/local_ai_client.dart';
import 'app.dart';
import 'data/file_campus_repository.dart';
import 'data/local_profile_repository.dart';
import 'data/local_user_repository.dart';
import 'data/photo_source.dart';
import 'data/sync.dart';
import 'logic/clock.dart';
import 'notifications/reminders.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final clock = RealClock();
  final campus = FileCampusRepository(
    cacheDir: getApplicationDocumentsDirectory,
  );
  final user = LocalUserRepository();
  runApp(
    App(
      campus: campus,
      user: user,
      profiles: LocalProfileRepository(),
      ai: LocalAiClient(() => user.student),
      clock: clock,
      reminders: LocalReminders(clock.location),
      sync: CampusSync(campus, url: CampusSync.defineUrl),
      photos: CameraPhotoSource(),
    ),
  );
}
