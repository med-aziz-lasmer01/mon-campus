import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mon_campus/ai/local_ai_client.dart';
import 'package:mon_campus/app.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/local_user_repository.dart';
import 'package:mon_campus/data/profile_repository.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/fixed_clock.dart';
import '../test/fixtures/profiles.dart';
import '../test/flows_inscription.dart';
import '../test/helpers.dart';

/// On a device: `flutter test integration_test`. FixedClock; the profile is
/// kept in memory so the device's own registration is never touched.
Future<AppState> boot(WidgetTester t, ProfileRepository profiles) async {
  final user = LocalUserRepository(docs: null);
  final app = AppState(
    campusRepo: FileCampusRepository(),
    user: user,
    profiles: profiles,
    ai: LocalAiClient(() => user.student, ocr: ocrP19),
    clock: refClock(),
    photos: FakePhotos(),
  );
  await app.init();
  await t.pumpWidget(
    App(
      state: app,
      campus: app.campusRepo,
      user: user,
      profiles: profiles,
      ai: app.ai,
      clock: app.clock,
    ),
  );
  await t.pump();
  return app;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('inscription on device', (t) async {
    SharedPreferences.setMockInitialValues({});
    final app = await boot(t, MemProfiles());
    final last = await runInscription(t, app, (t, old) async {
      await t.pumpWidget(const SizedBox());
      old.dispose();
      return boot(t, old.profiles);
    });
    last.dispose();
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('fast path on device', (t) async {
    SharedPreferences.setMockInitialValues({});
    final app = await boot(t, MemProfiles());
    await runFastPath(t, app, 'TIC3');
    app.dispose();
    await t.pumpWidget(const SizedBox());
  });
}
