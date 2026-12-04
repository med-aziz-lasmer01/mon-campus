// §11 integration flow, by taps. Shared by test/widget/flow_test.dart
// (runs in `flutter test`) and integration_test/app_test.dart (on a device).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:mon_campus/widgets/chrome.dart';

Finder rt(String s) => find.textContaining(s, findRichText: true);
Finder inNav(String s) =>
    find.descendant(of: find.byType(Nav), matching: find.text(s));

Future<void> secs(WidgetTester t, int n) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(seconds: 1));
  }
}

Future<void> tapText(WidgetTester t, String s) async {
  final f = find.text(s);
  expect(f, findsWidgets, reason: 'button "$s"');
  await t.ensureVisible(f.last);
  await t.pump();
  await t.tap(f.last);
  await t.pump();
}

Future<void> answer(WidgetTester t, String text, String button) async {
  await t.enterText(find.byType(TextField), text);
  await t.pump();
  await tapText(t, button);
}

/// Derja answer, then the 10 s Chouf, then the Ekteb answer.
Future<void> question(WidgetTester t, String derja, String ekteb) async {
  await answer(t, derja, S.verifier.toUpperCase());
  await t.pump(const Duration(milliseconds: 800));
  await secs(t, 11);
  await answer(t, ekteb, S.corriger.toUpperCase());
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> runFlow(WidgetTester t, AppState app) async {
  final q = app.quizItems;
  app.show(2);
  await t.pump(const Duration(seconds: 2));

  // 1 · Abda → "port destination" → the reply card is BELOW the user bubble
  await tapText(t, S.abda.toUpperCase());
  await t.pump(const Duration(milliseconds: 300));
  await answer(t, 'port destination', S.verifier.toUpperCase());
  await t.pump(const Duration(milliseconds: 100));
  expect(
    t.getTopLeft(find.text('port destination')).dy,
    lessThan(t.getTopLeft(find.text(S.juste.toUpperCase()).first).dy),
  );

  // 2 · During Chouf: no "Wa9f" chip, no composer button
  await t.pump(const Duration(milliseconds: 800));
  expect(find.text(q[0].fr), findsOneWidget);
  expect(find.text(S.wa9f), findsNothing);
  expect(find.text(S.verifier.toUpperCase()), findsNothing);
  expect(find.text(S.corriger.toUpperCase()), findsNothing);

  // 3 · After 10 s: Q.fr only inside the collapsed "Version corrigée" (not built)
  await secs(t, 11);
  expect(find.text(q[0].fr), findsNothing);
  expect(find.text(S.masque), findsWidgets);

  // 4 · Ekteb → Pas tout à fait; verdict card ≤ 360 px tall
  await answer(
    t,
    "Le commutateur envoie la trame selon l'adresse de destination.",
    S.corriger.toUpperCase(),
  );
  await t.pump(const Duration(milliseconds: 500));
  final v1 = find.byKey(const ValueKey('v1-1'));
  expect(
    find.descendant(of: v1, matching: find.text(S.pasToutAFait.toUpperCase())),
    findsOneWidget,
  );
  expect(t.getSize(v1).height, lessThanOrEqualTo(360));

  // 5 · Q2 with "table" + "acheminement" → Juste
  await tapText(t, 'QUESTION 2 →');
  await question(
    t,
    q[1].attendu,
    "Le commutateur utilise une table pour l'acheminement du trafic.",
  );
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('v1-2')),
      matching: find.text(S.juste.toUpperCase()),
    ),
    findsOneWidget,
  );

  // 6 · Q3 without "EA" → Pas tout à fait
  await tapText(t, 'QUESTION 3 →');
  await question(
    t,
    q[2].attendu,
    'Le commutateur fait sortir le message du port 1 par le port 4.',
  );
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('v1-3')),
      matching: find.text(S.pasToutAFait.toUpperCase()),
    ),
    findsOneWidget,
  );

  // 7 · Terminer → Fini → Retour à l'accueil: slip, greeting, camera; the
  // missed questions one tap away (the room detail)
  await tapText(t, S.terminer.toUpperCase());
  await t.pump(const Duration(milliseconds: 500));
  expect(find.text(S.fini.toUpperCase()), findsOneWidget);
  await tapText(t, S.retourAccueil.toUpperCase());
  await t.pump(const Duration(seconds: 2));
  expect(find.text(S.boucle.toUpperCase()), findsOneWidget);
  expect(find.text('Bonjour, Aziz.'), findsOneWidget);
  expect(find.bySemanticsLabel(S.camLabel), findsOneWidget);
  await t.tap(inNav(S.navSalles));
  await t.pump(const Duration(seconds: 2));
  expect(rt("t'as raté 2 questions · tirées de ta page 19"), findsOneWidget);

  // 8 · Back to Campy → Rivezli: no error, new Q1, old folds intact
  await t.tap(inNav(S.navCampy));
  await t.pump(const Duration(milliseconds: 500));
  await tapText(t, S.rivezli);
  await t.pump(const Duration(milliseconds: 500));
  expect(t.takeException(), isNull);
  expect(app.chat.round, 2);
  expect(rt('Q1 · ligne 6 · Pas tout à fait · J+2'), findsOneWidget);
  expect(rt('Q2 · ligne 7 · Juste'), findsOneWidget);
  expect(rt('Q3 · ligne 8 · Pas tout à fait · J+2'), findsOneWidget);
  expect(rt('LIGNE 6 · 1/3'), findsOneWidget);

  // 9 · Leave during Chouf and come back: reference hidden, "Chouf →" restarts from 10
  await answer(t, q[0].attendu, S.verifier.toUpperCase());
  await t.pump(const Duration(milliseconds: 800));
  await secs(t, 3);
  await t.tap(inNav(S.navNow));
  await t.pump(const Duration(seconds: 1));
  await t.tap(inNav(S.navCampy));
  await t.pump(const Duration(milliseconds: 500));
  expect(find.text(q[0].fr), findsNothing);
  await tapText(t, S.choufBtn.toUpperCase());
  await t.pump(const Duration(milliseconds: 100));
  expect(find.text(q[0].fr), findsOneWidget);
  expect(find.text('10'), findsOneWidget);
  await secs(t, 11);

  // 10 · Bark: strip "2 min · 1 question", bark verdict has no "Question 2 →"
  await t.tap(inNav(S.navNow));
  await t.pump(const Duration(seconds: 2));
  await tapText(t, S.bark);
  await t.pump(const Duration(milliseconds: 500));
  expect(find.text(S.barkStrip), findsOneWidget);
  await question(t, q[0].attendu, 'Le commutateur utilise la destination.');
  expect(find.text('QUESTION 2 →'), findsNothing);
  expect(find.text(S.full.toUpperCase()), findsOneWidget);
  expect(t.takeException(), isNull);
}
