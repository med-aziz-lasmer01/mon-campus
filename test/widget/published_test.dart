// Phase 3: what the admin publishes is what the student reads.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../fixtures/profiles.dart';
import 'harness.dart';

void main() {
  for (final (size, scale) in [
    (const Size(390, 844), 1.0),
    (const Size(360, 640), 1.3),
  ]) {
    testWidgets('Salles: a chosen day and slot @$size ×$scale', (t) async {
      final handle = t.ensureSemantics();
      final app = await pumpApp(
        t,
        size: size,
        textScale: scale,
        profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
      );
      app.show(5);
      await settle(t);
      app.pickSalleDay(3);
      app.pickSalleSlot(1);
      app.pick('Amphi');
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text(S.salleRegle), findsOneWidget);
      expect(find.textContaining(S.occupeeMot), findsWidgets);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      app.pickSalleDay(null);
      await settle(t);
      expect(app.salleAt, isNull);
      await finish(t, app);
      handle.dispose();
    });
  }

  testWidgets('the inscription says the week is published and counts it', (
    t,
  ) async {
    final app = await pumpApp(t, profiles: MemProfiles());
    app.startOnboarding();
    app.obGroupe('SI2-Gr1');
    app.obGoto(2);
    await settle(t);
    expect(find.textContaining('SI2-Gr1 est déjà publié'), findsOneWidget);
    app.obGoto(4);
    await settle(t);
    expect(find.textContaining('0 cours'), findsNothing);
    await finish(t, app);
  });

  testWidgets('Cours names the next class of a published week', (t) async {
    // Saturday afternoon: the next one is on Monday
    final app = await pumpApp(
      t,
      clock: FixedClock(DateTime(2026, 12, 5, 16, 0)),
      profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
    );
    app.show(4);
    await settle(t);
    expect(app.nextListedClass!.day, app.today.add(2));
    expect(
      find.textContaining('emploi du temps]', findRichText: true),
      findsNothing,
    );
    await finish(t, app);
  });

  testWidgets('a new student of a group: timetable, next class, categories', (
    t,
  ) async {
    final app = await pumpApp(
      t,
      profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
    );
    await settle(t);
    expect(find.byKey(const ValueKey('next-class')), findsOneWidget);
    expect(app.merged.own, isNotEmpty);
    expect(app.exams, hasLength(3));
    app.show(4);
    await settle(t);
    app.pickCoursDay(5);
    await settle(t);
    expect(app.coursWeekday, 5);
    expect(t.takeException(), isNull);
    app.show(6);
    await settle(t);
    app.setAnnCat('Club');
    await settle(t);
    expect(find.text(S.aucuneAnnonce), findsOneWidget);
    app.setAnnCat(null);
    await settle(t);
    expect(find.text(S.aucuneAnnonce), findsNothing);
    await finish(t, app);
  });
}
