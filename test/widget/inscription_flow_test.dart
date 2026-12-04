import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/app.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import '../flows_inscription.dart';
import '../helpers.dart';
import 'harness.dart';

Future<AppState> restartApp(WidgetTester t, AppState old) async {
  final profiles = old.profiles;
  await finish(t, old);
  late AppState app;
  await t.runAsync(() async => app = await makeApp(profiles: profiles));
  await t.pumpWidget(
    App(
      state: app,
      campus: app.campusRepo,
      user: app.user,
      profiles: app.profiles,
      ai: app.ai,
      clock: app.clock,
    ),
  );
  await t.pump();
  return app;
}

void main() {
  testWidgets('§7 inscription by taps (FixedClock, Wed 2 Dec 2026 11:30)', (
    t,
  ) async {
    final h = t.ensureSemantics();
    final app = await pumpApp(t, profiles: MemProfiles());
    final last = await runInscription(t, app, restartApp);
    await finish(t, last);
    h.dispose();
  });

  for (final g in const ['SI2-Gr1', 'TIC3']) {
    testWidgets('fast path ($g): 5 taps, then a free room in ≤ 3', (t) async {
      final app = await pumpApp(
        t,
        size: const Size(360, 640),
        profiles: MemProfiles(),
      );
      final h = t.ensureSemantics();
      await runFastPath(t, app, g);
      await finish(t, app);
      h.dispose();
    });
  }
}
