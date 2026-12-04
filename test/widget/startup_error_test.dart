// A missing / unreadable campus.json (e.g. an APK built without its assets)
// shows a message instead of an endless blank page.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/app.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

import '../helpers.dart';

void main() {
  testWidgets('campus.json missing → visible error, not a blank screen', (
    t,
  ) async {
    late final AppState app;
    await t.runAsync(
      () async => app = await makeApp(
        campusJson: () async => throw FlutterError(
          'Unable to load asset: "assets/data/campus.json".',
        ),
      ),
    );
    expect(app.ready, isFalse);
    expect(app.initError, S.erreurDonnees);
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
    expect(find.text(S.erreurDonnees), findsOneWidget);
    app.dispose();
  });
}
