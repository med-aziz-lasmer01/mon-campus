// The full SI2-Gr1 week (S1 2026/2027, official photo) as the screens show it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/widgets/slot_row.dart';

import '../fixed_clock.dart';
import 'harness.dart';

void main() {
  testWidgets("Friday 10:00 · Cours › Aujourd'hui: the 4 Friday courses, "
      'every room known', (t) async {
    final app = await pumpApp(t, clock: FixedClock(DateTime(2026, 12, 4, 10)));
    app.goTo('4');
    await t.pump();
    await settle(t);
    expect(find.byType(CourseCard), findsNWidgets(4));
    for (final m in [
      'Ingénierie des bases de données',
      'Anglais 3',
      'JEE',
    ]) {
      expect(find.text(m), findsWidgets, reason: m);
    }
    for (final r in ['Info 6', 'Info 2', 'Salle 1', 'Amphi']) {
      expect(
        find.textContaining(r, findRichText: true),
        findsWidgets,
        reason: r,
      );
    }
    expect(
      find.textContaining('À CONFIRMER · salle', findRichText: true),
      findsNothing,
    );
    expect(
      find.textContaining('À CONFIRMER · emploi du temps', findRichText: true),
      findsNothing,
    );
    await finish(t, app);
  });

  testWidgets('Monday 08:40: a split slot names both rooms, never one', (
    t,
  ) async {
    final app = await pumpApp(t, clock: FixedClock(DateTime(2026, 12, 7, 8, 40)));
    final k = app.sday.classes(app.today);
    expect(
      [for (final e in k) '${e.slot} ${e.type} ${e.mat} ${e.room}'],
      [
        '0 TP Programation java Labo Telecom2 / Info 2',
        '1 TP Programation java Info 1 / Info 2',
        '3 TD Proba et statistique Salle 5',
        '4 Cr Théorie Lang et Auto Amphi',
        '5 Cr Dévelop mobile Amphi',
      ],
    );
    // both rooms are occupied for the room engine
    expect(app.st.status('Labo Telecom2', app.now).name, 'occ');
    expect(app.st.status('Info 2', app.now).name, 'occ');
    await finish(t, app);
  });
}
