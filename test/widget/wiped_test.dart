// Every screen draws on a database with nothing published yet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/db_campus.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import 'harness.dart';

void main() {
  testWidgets('every screen on a wiped database', (t) async {
    final app = await pumpApp(
      t,
      profiles: MemProfiles(profileOf('Gg', 'SI2-Gr1')),
      campusJson: () async => campusFromDb(
        File('assets/data/campus.json').readAsStringSync(),
        noRows,
      ),
    );
    for (final n in [2, 4, 5, 6, 7, 12, 2]) {
      app.show(n, anim: false);
      await settle(t);
      expect(t.takeException(), isNull, reason: 'screen $n');
    }
    app.mesDonnees();
    await settle(t);
    for (var step = 1; step <= 4; step++) {
      app.obGoto(step);
      await settle(t);
      expect(t.takeException(), isNull, reason: 'step $step');
    }
    await finish(t, app);
  });
}
