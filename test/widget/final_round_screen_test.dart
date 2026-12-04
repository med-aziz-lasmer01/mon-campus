// The screens of the last round: Cours exams, exam review, TOI, Mes données.
import 'package:flutter/widgets.dart' show FittedBox, Text, ValueKey;
import 'package:flutter/painting.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/doc_import.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../fixtures/profiles.dart';
import 'harness.dart';

Finder anyText(String s) => find.textContaining(s, findRichText: true);

void main() {
  testWidgets('Cours: the closest exam as the hero, every other in a row', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.show(4);
    await settle(t);
    expect(app.nearestExam!.mat, 'Algorithmes II');
    for (final e in app.upcomingExams) {
      expect(anyText(e.mat), findsWidgets);
      expect(
        find.byKey(ValueKey('exam-row-${e.id}')),
        e == app.nearestExam ? findsNothing : findsOneWidget,
      );
    }
    // the others follow the dates
    double top(String id) =>
        t.getTopLeft(find.byKey(ValueKey('exam-row-$id'))).dy;
    expect(top('archi'), lessThan(top('reseaux')));
    // all visible, with "Aujourd'hui", without scrolling
    expect(t.getRect(find.text(S.aujourdhui)).bottom, lessThan(844 - 72));
    expect(anyText('À CONFIRMER ·'), findsNothing);
    expect(find.text(S.confirmerSalle.toUpperCase()), findsNothing);
    expect(anyText(S.confirmerSalle), findsWidgets);
    expect(anyText(S.ajouterDate), findsWidgets);
    await finish(t, app);
  });

  testWidgets('Cours, new student: empty state and "Ajouter un examen"', (
    t,
  ) async {
    final app = await pumpApp(
      t,
      profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
    );
    app.show(4);
    await settle(t);
    expect(find.text(S.aucunExamen), findsOneWidget);
    await t.tap(find.text(S.ajouterUnExamen.toUpperCase()));
    await settle(t);
    expect([app.screen, app.draft.step], [10, 3]);
    await finish(t, app);
  });

  testWidgets('exam review and form never show "[À CONFIRMER]"', (t) async {
    final app = await pumpApp(t);
    app.mesDonnees();
    app.ob!.review = DocReview(const [], [const DocExam(mat: 'Réseaux avancés')]);
    app.show(10, anim: false);
    await settle(t);
    expect(anyText('CONFIRMER'), findsNothing);
    expect(anyText('${S.salle} : —'), findsOneWidget);
    await t.ensureVisible(anyText(S.ajouterSalle));
    await t.pump();
    await t.tap(anyText(S.ajouterSalle));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Salle B');
    await t.pump();
    await t.tap(find.text(S.enregistrer.toUpperCase()));
    await settle(t);
    expect(app.ob!.review!.exams.single.room, 'Salle B');
    expect(anyText('${S.salle} : Salle B'), findsOneWidget);
    app.ob!.review = null;
    app.obGoto(3);
    await settle(t);
    expect(anyText('CONFIRMER'), findsNothing);
    await finish(t, app);
  });

  testWidgets('TOI: two text fields, no group grid', (t) async {
    final app = await pumpApp(t, profiles: MemProfiles());
    app.startOnboarding();
    await settle(t);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text(S.classe.toUpperCase()), findsOneWidget);
    for (final g in app.campus.groups.skip(1).take(3)) {
      expect(find.text(g), findsNothing);
    }
    await finish(t, app);
  });

  testWidgets('Mes données: four sections, no "Voir ma décision"', (t) async {
    final app = await pumpApp(t);
    app.mesDonnees();
    await settle(t);
    for (final s in [S.tonProfil, S.mesDonnees, S.danger, S.effacerDonnees]) {
      expect(find.text(s, skipOffstage: false), findsWidgets, reason: s);
    }
    expect(find.text(S.voirDecision.toUpperCase()), findsNothing);
    await finish(t, app);
  });

  testWidgets('the decision card never shows "[À CONFIRMER]"', (t) async {
    // Wed 11:30 (teaching), Fri 23:59, Sun 10:00, and a class with no course
    for (final (at, profile) in [
      (DateTime(2026, 12, 2, 11, 30), azizSkipped()),
      (DateTime(2026, 12, 4, 23, 59), azizSkipped()),
      (DateTime(2026, 12, 6, 10, 0), azizSkipped()),
      (DateTime(2026, 12, 4, 23, 59), profileOf('Sana', 'TIC3')),
    ]) {
      final app = await pumpApp(
        t,
        clock: FixedClock(at),
        profiles: MemProfiles(profile),
      );
      await settle(t);
      expect(anyText('CONFIRMER'), findsNothing, reason: '$at');
      await finish(t, app);
    }
  });

  testWidgets('Friday night: the real decision of Saturday', (t) async {
    final app = await pumpApp(
      t,
      clock: FixedClock(DateTime(2026, 12, 4, 23, 59)),
    );
    await settle(t);
    // Graphe 08:30–10:00: free from 10:00, as the line of that day shows
    expect(app.cardDecision!.room, 'Salle 7');
    expect(anyText('DEMAIN DÈS 10:00'), findsOneWidget);
    expect(find.text('SALLE 7'), findsOneWidget);
    await finish(t, app);
  });

  testWidgets('long subject and slot times stay readable', (t) async {
    final app = await pumpApp(
      t,
      size: const Size(360, 780),
      profiles: MemProfiles(
        profileOf(
          'Sana',
          'SI2-Gr1',
          exams: const [
            ProfileExam(
              id: 'e1',
              mat: "Conception des systèmes d'information",
              date: '2027-01-04',
            ),
          ],
        ),
      ),
    );
    await settle(t);
    void readable(String s) {
      final f = find.text(s);
      expect(f, findsOneWidget, reason: s);
      expect(t.widget<Text>(f).style!.fontSize, greaterThanOrEqualTo(14));
      expect(find.ancestor(of: f, matching: find.byType(FittedBox)), findsNothing);
    }

    readable("Conception des systèmes d'information");
    app.show(4);
    await settle(t);
    for (final s in app.campus.slots) {
      readable(F.hm(s.start));
    }
    await finish(t, app);
  });
}
