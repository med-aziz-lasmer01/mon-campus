// With accounts: sign in, pick the class, the guide, Accueil — and nothing to
// import or type.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/app.dart';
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

  testWidgets('every launch: the splash first, then straight to Accueil', (
    t,
  ) async {
    final cloud = AccountCloud()
      ..up = true
      ..mail = 'gg@exemple.test';
    final app = await pumpApp(
      t,
      cloud: cloud,
      profiles: MemProfiles(profileOf('Gg', 'SI2-Gr1')),
    );
    await settle(t);
    expect(app.screen, 1);
    expect(find.text(S.cestParti.toUpperCase()), findsOneWidget);
    expect(find.textContaining('Tfakker'), findsNothing);
    await t.tap(find.text(S.cestParti.toUpperCase()));
    await settle(t);
    expect(app.screen, anyOf(2, 3, 9));
    expect(find.textContaining(RegExp(r'^Bon(jour|soir)')), findsOneWidget);
    await finish(t, app);
  });

  testWidgets('the startup splash needs no data', (t) async {
    var taps = 0;
    await t.pumpWidget(StartupSplash(onStart: () => taps++));
    expect(find.text(S.cestParti.toUpperCase()), findsOneWidget);
    expect(find.text(S.foot), findsOneWidget);
    await t.tap(find.text(S.cestParti.toUpperCase()));
    expect(taps, 1);
  });

  testWidgets('"Mot de passe oublié": the e-mail only, "Envoyer", "Retour"', (
    t,
  ) async {
    final h = t.ensureSemantics();
    final app = await pumpApp(
      t,
      size: const Size(360, 640),
      cloud: AccountCloud()..up = true,
      profiles: MemProfiles(),
    );
    app.openAuth(create: false);
    await settle(t);
    await t.ensureVisible(find.text(S.motDePasseOublie));
    await t.pump();
    await t.tap(find.text(S.motDePasseOublie));
    await settle(t);
    expect(find.byType(EditableText), findsOneWidget);
    expect(find.text(S.envoyer.toUpperCase()), findsOneWidget);
    expect(find.text(S.retour), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await t.tap(find.text(S.envoyer.toUpperCase()));
    await settle(t);
    expect(find.text(S.emailInvalide), findsOneWidget);
    await t.enterText(find.byType(EditableText), 'gg@exemple.test');
    await t.tap(find.text(S.envoyer.toUpperCase()));
    await settle(t);
    expect(find.text(S.emailEnvoye), findsOneWidget);
    await t.tap(find.text(S.retour));
    await settle(t);
    expect(find.byType(EditableText), findsNWidgets(2));
    await finish(t, app);
    h.dispose();
  });
}
