// With accounts: sign in, pick the class, the guide, Accueil — and nothing to
// import or type.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import '../unit/account_test.dart' show AccountCloud;
import 'harness.dart';

void main() {
  testWidgets('no import, no entry, no typed class', (t) async {
    final cloud = AccountCloud()
      ..up = true
      ..mail = 'gg@exemple.test';
    final app = await pumpApp(
      t,
      cloud: cloud,
      profiles: MemProfiles(profileOf('Gg', 'TIC3')),
    );
    final texts = [
      S.importerEdt,
      S.importerEdt.toUpperCase(),
      S.ajouterUnExamen,
      S.ajouterUnExamen.toUpperCase(),
    ];
    void nothing(String where) {
      for (final s in texts) {
        expect(find.text(s), findsNothing, reason: '$where: $s');
      }
      expect(t.takeException(), isNull, reason: where);
    }

    for (final n in [2, 4, 12]) {
      app.show(n, anim: false);
      await settle(t);
      nothing('screen $n');
    }
    app.mesDonnees();
    await settle(t);
    nothing('Mes données');
    expect(find.text('Cours'), findsOneWidget, reason: 'the nav only');
    app.obGoto(1);
    await settle(t);
    nothing('Profil');
    expect(find.text(S.toiTitre), findsWidgets);
    expect(find.byType(EditableText), findsOneWidget, reason: 'the name only');
    app.obNext();
    await settle(t);
    expect(app.ob!.step, 4);
    await finish(t, app);
  });
}
