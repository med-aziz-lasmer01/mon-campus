// The screens of the last round: Cours exams, exam review, TOI, Mes données.
import 'package:flutter/widgets.dart' show FittedBox, Text, ValueKey;
import 'package:flutter/painting.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/data/supports.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/doc_import.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../fixtures/profiles.dart';
import 'package:mon_campus/widgets/chrome.dart' show SheetBox;
import 'package:mon_campus/widgets/support_viewer.dart';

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
      profiles: MemProfiles(profileOf('Sana', 'TIC3')),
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

  testWidgets('TOI: the class is picked from the list or typed', (t) async {
    final app = await pumpApp(t, profiles: MemProfiles());
    app.startOnboarding();
    await settle(t);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text(S.classe.toUpperCase()), findsOneWidget);
    for (final g in app.campus.groups) {
      expect(find.text(g), findsWidgets, reason: g);
    }
    await t.ensureVisible(find.text('SI3'));
    await t.pump();
    await t.tap(find.text('SI3'));
    await settle(t);
    expect(app.draft.groupe, 'SI3');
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

  testWidgets('Friday night: Saturday is previewed, no trou, no room', (
    t,
  ) async {
    final app = await pumpApp(
      t,
      clock: FixedClock(DateTime(2026, 12, 4, 23, 59)),
    );
    await settle(t);
    // Saturday's classes follow each other: nothing to revise between them
    expect(app.cardDecision, isNull);
    expect(anyText('PROCHAIN JOUR DE COURS : SAM. 5 DÉC'), findsWidgets);
    expect(find.text('VA EN'), findsNothing);
    await finish(t, app);
  });

  testWidgets('long subject and slot times stay readable', (t) async {
    final app = await pumpApp(
      t,
      size: const Size(360, 780),
      profiles: MemProfiles(
        profileOf(
          'Sana',
          'TIC3',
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

  testWidgets('the Examens review has no week grid; the Cours review has it', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.mesDonnees();
    final exams = [const DocExam(mat: 'Réseaux avancés')];
    app.ob!.draft.step = 3;
    app.ob!.review = DocReview(const [], exams);
    app.show(10, anim: false);
    await settle(t);
    expect(find.text(S.maSemaine), findsNothing);
    expect(anyText(S.examensLus.toUpperCase()), findsOneWidget);
    app.ob!.draft.step = 2;
    app.show(10, anim: false);
    await settle(t);
    expect(find.text(S.maSemaine), findsOneWidget);
    await finish(t, app);
  });

  testWidgets('a sheet follows the finger on its handle and closes', (t) async {
    final app = await pumpApp(t);
    app.mesDonnees();
    app.obCourse(1, 0);
    await settle(t);
    expect(app.ob!.course, isNotNull);
    // the handle sits at the top of the sheet: pull it down
    final top = t.getTopLeft(find.byType(SheetBox).first);
    await t.dragFrom(top + const Offset(150, 10), const Offset(0, 300));
    await settle(t);
    expect(app.ob!.course, isNull);
    // Salles: the room sheet can be pulled down, a tile brings it back
    app.show(5, anim: false);
    await settle(t);
    expect(app.roomSheetHidden, isFalse);
    app.hideRoomSheet();
    await settle(t);
    app.pick('Salle 2');
    expect(app.roomSheetHidden, isFalse);
    await finish(t, app);
  });

  testWidgets('a new student: empty Cours with the import button', (t) async {
    final app = await pumpApp(
      t,
      profiles: MemProfiles(profileOf('Sana', 'TIC3')),
    );
    app.show(4);
    await settle(t);
    expect(find.text(S.aucunEdt), findsOneWidget);
    expect(find.text(S.importerEdt.toUpperCase()), findsOneWidget);
    expect(find.text('Graphe et optimisat'), findsNothing);
    await t.tap(find.text(S.importerEdt.toUpperCase()));
    await settle(t);
    expect([app.screen, app.draft.step], [10, 2]);
    await finish(t, app);
  });

  testWidgets('Matières: the gallery numbers each material', (t) async {
    final app = await pumpApp(t);
    app.supports.all.addAll([
      Support(id: 'a', subject: 'Services des réseaux', path: 'a.jpg', ext: 'jpg', at: '2026-12-02T10:00:00'),
      Support(id: 'b', subject: 'Services des réseaux', path: 'b.pdf', ext: 'pdf', at: '2026-12-02T11:00:00', text: 'Le hub'),
    ]);
    app.openMatieres();
    await settle(t);
    await t.tap(find.byKey(const ValueKey('matiere-Services des réseaux')));
    await settle(t);
    for (final n in ['1', '2']) {
      expect(find.byKey(ValueKey('support-$n')), findsOneWidget);
      expect(find.text(n), findsOneWidget);
    }
    expect(find.text(S.ajouterSupport.toUpperCase()), findsOneWidget);

    // a tap opens the material full screen; swipe to the next; X closes
    await t.tapAt(
      t.getTopLeft(find.byKey(const ValueKey('support-1'))) + const Offset(24, 24),
    );
    await settle(t);
    expect(find.byType(SupportViewer), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await t.drag(find.byType(SupportViewer), const Offset(-300, 0));
    await settle(t);
    expect(find.text('2 / 2'), findsOneWidget);
    await t.tap(find.text('✕'));
    await settle(t);
    expect(find.byType(SupportViewer), findsNothing);
    expect(app.viewAt, isNull);
    await finish(t, app);
  });
}
