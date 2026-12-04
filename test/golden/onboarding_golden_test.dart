import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/app.dart';

import '../fixtures/onboarding_states.dart';
import '../fixtures/profiles.dart';
import '../widget/contrast.dart';
import '../widget/harness.dart';

void main() {
  testWidgets('golden inscription 390×844', (t) async {
    final app = await pumpApp(t, profiles: MemProfiles());
    for (final v in obStates) {
      obEntry(app, v);
      await t.pump();
      await settle(t);
      checkContrast(t, v);
      await expectLater(
        find.byType(App),
        matchesGoldenFile('goldens/inscription/$v.png'),
      );
    }
    await finish(t, app);
  });
}
