import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mon_campus/ai/local_ai_client.dart';
import 'package:mon_campus/app.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/local_user_repository.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/fixed_clock.dart';
import '../test/fixtures/profiles.dart';
import '../test/flows.dart';
import '../test/helpers.dart';

/// On a device: `flutter test integration_test`. The RealClock is replaced by a FixedClock.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('§11 flow on device', (t) async {
    SharedPreferences.setMockInitialValues({});
    final user = LocalUserRepository(docs: null);
    final app = AppState(
      campusRepo: FileCampusRepository(),
      user: user,
      profiles: MemProfiles(azizSkipped()),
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
        profiles: app.profiles,
        ai: app.ai,
        clock: app.clock,
      ),
    );
    await t.pump();
    await runFlow(t, app);
    app.dispose();
    await t.pumpWidget(const SizedBox());
  });
}
