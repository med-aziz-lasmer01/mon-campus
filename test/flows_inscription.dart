// Registration flows by taps (FixedClock, Wed 2 Dec 2026 11:30). Shared by
// test/widget/inscription_flow_test.dart and integration_test/.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/status.dart';
import 'package:mon_campus/state/app_state.dart';

import 'flows.dart';

/// Rebuilds the app on the same stored profile ("process restart").
typedef Restart = Future<AppState> Function(WidgetTester t, AppState old);

Future<void> settleUi(WidgetTester t, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapRich(WidgetTester t, String s) async {
  final f = rt(s);
  expect(f, findsWidgets, reason: '"$s"');
  await t.ensureVisible(f.last);
  await t.pump();
  await t.tap(f.last);
  await t.pump();
}

/// §7.2 · integration test, steps 1–6.
Future<AppState> runInscription(
  WidgetTester t,
  AppState app,
  Restart restart,
) async {
  // 1 · Fresh install → Accueil → form
  expect(app.screen, 1);
  expect(find.text(S.cestParti.toUpperCase()), findsOneWidget);
  await tapText(t, S.cestParti.toUpperCase());
  await settleUi(t);
  // TOI: two typed fields, no group grid
  await t.enterText(find.byType(TextField).first, 'Aziz');
  await t.enterText(find.byType(TextField).last, 'SI2-Gr1');
  await t.pump();
  await tapText(t, S.suivant.toUpperCase());
  await settleUi(t);
  expect(app.draft.step, 2); // Cours, not the guide
  app.obImport(); // the week of the group, as a student's own
  await t.pump();
  await settleUi(t, 300);
  await tapText(t, 'MER');
  await settleUi(t, 300);
  expect(find.text("Conception des systèmes d'information"), findsOneWidget);
  expect(find.text('Ingénierie des bases de données'), findsOneWidget);
  await tapText(t, S.suivant.toUpperCase());
  await settleUi(t);
  // exams start empty: the campus subject added by name takes its values
  await tapText(t, S.ajouterExamen);
  await settleUi(t, 300);
  await t.enterText(find.byType(TextField), 'Architecture des systèmes');
  await t.pump();
  await tapText(t, S.enregistrer.toUpperCase());
  await settleUi(t, 300);
  await tapRich(t, 'Architecture des systèmes · salle');
  await settleUi(t, 300);
  await tapText(t, 'Salle B');
  await tapText(t, S.enregistrer.toUpperCase());
  await settleUi(t, 300);
  expect(rt('salle Salle B · saisi par toi'), findsOneWidget);
  await tapText(t, S.suivant.toUpperCase());
  await settleUi(t);
  expect(find.text(S.cestNote.toUpperCase()), findsWidgets);
  await tapText(t, S.voirDecision.toUpperCase());
  await settleUi(t, 1500);
  // the guide, once, then Accueil
  expect(app.screen, 11);
  await tapText(t, S.passer);
  await settleUi(t, 1500);

  // 2 · The decision card
  expect(app.screen, 2);
  expect(find.textContaining(RegExp(r'^Bon(jour|soir)')), findsOneWidget);
  // 11:30 is in class with nothing after it: no revision room is proposed
  expect(find.text(S.vaEn.toUpperCase()), findsNothing);
  expect(
    find.text(Tpl.enCours('Ingénierie des bases de données')),
    findsOneWidget,
  );
  expect(find.text(S.pasDeTrou), findsOneWidget);

  // 3 · Campy · "Chnowa 3andi lyoum ?" → the imported Wednesday courses
  await t.tap(inNav(S.navCampy));
  await settleUi(t);
  // no suggestion chips: the student types the question
  await t.enterText(find.byType(TextField), 'Chnowa 3andi lyoum ?');
  await t.pump();
  await t.tap(find.bySemanticsLabel(S.envoyer).last);
  await settleUi(t, 1500);
  // plain text: no tool card under the answer
  expect(find.textContaining('Outil'), findsNothing);
  expect(
    rt("Cr Conception des systèmes d'information · 08:30–10:00 · Amphi"),
    findsOneWidget,
  );
  expect(
    rt('Cr Ingénierie des bases de données · 10:10–11:40 · Amphi'),
    findsOneWidget,
  );

  // 4 · Cours: Archi "Salle B · saisi par toi", no Archi room placeholder
  await t.tap(inNav(S.navCours));
  await settleUi(t, 1000);
  final archi = app.exams.firstWhere((e) => e.id == 'archi');
  expect([archi.room, archi.userFields], ['Salle B', {'room'}]);
  expect(rt(acText(L.acSalle)), findsNothing);

  // 5 · Restart → straight to the decision card
  app = await restart(t, app);
  expect(app.screen, 2);
  expect(find.text(S.cestParti.toUpperCase()), findsNothing);
  expect(find.textContaining(RegExp(r'^Bon(jour|soir)')), findsOneWidget);

  // 6 · Cours → Modifier → Effacer mes données → Effacer → Accueil
  await t.tap(find.bySemanticsLabel('Profil'));
  await settleUi(t);
  await tapText(t, S.mesDonnees);
  await settleUi(t);
  await tapText(t, S.effacerDonnees);
  await settleUi(t, 300);
  expect(find.text(S.effacerQ), findsOneWidget);
  await tapText(t, S.effacer.toUpperCase());
  await settleUi(t, 1000);
  expect(app.screen, 1);
  expect(app.profiles.onboarded, isFalse);
  expect(find.text(S.cestParti.toUpperCase()), findsOneWidget);
  expect(t.takeException(), isNull);
  return app;
}

/// Fast path: prénom + class + Suivant + Plus tard + Plus tard + Voir ma
/// décision + Passer; then a free room in ≤ 3 taps.
Future<void> runFastPath(WidgetTester t, AppState app, String groupe) async {
  var taps = 0;
  Future<void> tap(String s) async {
    taps++;
    await tapText(t, s);
    await settleUi(t);
  }

  await tapText(t, S.cestParti.toUpperCase());
  await settleUi(t);
  await t.enterText(find.byType(TextField).first, 'Aziz');
  await t.enterText(find.byType(TextField).last, groupe);
  await t.pump();
  await tap(S.suivant.toUpperCase());
  await tap(S.plusTard);
  await tap(S.plusTard);
  await tap(S.voirDecision.toUpperCase());
  await tap(S.passer);
  await settleUi(t, 1500);
  expect(taps, 5);
  expect(app.profiles.onboarded, isTrue);
  expect(app.sp!.groupe, groupe);

  // the published week of the class is there at once; without one, no
  // revision decision and the card says what to do
  final room = app.decRoom!;
  expect(find.text(S.vaEn.toUpperCase()), findsNothing);
  expect(
    find.text(Tpl.importePourSavoir),
    app.merged.own.isEmpty ? findsOneWidget : findsNothing,
  );
  expect(app.merged.own.isEmpty, groupe == 'TIC3');
  // a free room is in the Salles grid
  expect(app.st.status(room, app.decision!.freeFrom), RoomStatus.ok);
  // and from the Salles grid: 1 tap on the nav, 1 on the tile
  var roomTaps = 0;
  await t.tap(inNav(S.navSalles));
  roomTaps++;
  await settleUi(t, 1500);
  await tapText(t, room);
  roomTaps++;
  await settleUi(t, 300);
  expect(find.text(S.jyVais.toUpperCase()), findsOneWidget);
  expect(roomTaps, lessThanOrEqualTo(3));
  expect(t.takeException(), isNull);
}
