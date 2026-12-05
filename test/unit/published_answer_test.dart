// Phase 5: Campy answers from what the admin published.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/asked_when.dart';
import 'package:mon_campus/data/db_campus.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../fixtures/profiles.dart';
import '../helpers.dart';
import 'db_campus_test.dart' as db;

Future<AppState> student(
  String groupe, {
  String? statut,
  FixedClock? clock,
}) => makeApp(
  clock: clock,
  profiles: MemProfiles(profileOf('Sana', groupe)),
  campusJson: statut == null
      ? null
      : () async => campusFromDb(db.base, db.rows(statut: statut)),
);

void main() {
  test('the day and the time of a question', () {
    expect(daysAhead("Est-ce que j'ai cours demain ?", 3), 1);
    expect(daysAhead('3andi cours ghodwa ?', 3), 1);
    expect(daysAhead('mes cours de lundi', 3), 5);
    expect(daysAhead('cours après-demain', 3), 2);
    expect(daysAhead("j'ai cours ?", 3), isNull);
    expect(askedTime('Quelle salle est libre à 11:50 ?'), 11 * 60 + 50);
    expect(askedTime('salle libre à 14h'), 14 * 60);
    expect(askedTime('la salle 4 est libre ?'), isNull);
  });

  test('"cours demain ?" lists the published day', () async {
    final app = await student('SI2-Gr1'); // Wed 2 Dec: tomorrow is Thursday
    final a = app.publishedAnswer("Est-ce que j'ai cours demain ?")!;
    expect(a.key, 'cours');
    expect(a.dj, startsWith('JEU. 3 DÉC : tu as '));
    expect(a.dj, contains('08:30–10:00'));
    expect(app.publishedAnswer('3andi cours ghodwa ?')!.dj, contains('3andek'));
    app.dispose();
  });

  test('"quelle salle est libre à 11:50 ?" skips the booked rooms', () async {
    final app = await student('SI2-Gr1');
    final a = app.publishedAnswer('Quelle salle est libre à 11:50 ?')!;
    expect(a.dj, contains('11:50–13:20'));
    // Salle 4 is booked at 11:50 on Wednesday
    final rooms = a.dj.split('\n').last.split(', ');
    expect(rooms, isNot(contains('Salle 4')));
    expect(rooms, contains('Salle 7'));
    app.dispose();
  });

  test('a moved and a cancelled course are said', () async {
    // the course is on Wednesday: asked on Tuesday 1 Dec for tomorrow
    for (final (statut, word) in [
      ('deplace', S.coursDeplace),
      ('annule', S.coursAnnule),
    ]) {
      final app = await student(
        'SI3',
        statut: statut,
        clock: FixedClock(DateTime(2026, 12, 1, 11, 30)),
      );
      final a = app.publishedAnswer("Est-ce que j'ai cours demain ?")!;
      expect(a.dj, contains(word));
      expect(a.dj, contains('Réseaux'));
      expect(app.factPack.map((f) => f.text).join('\n'), contains(word));
      app.dispose();
    }
  });

  test('today and other questions keep their usual answer', () async {
    final app = await student('SI2-Gr1');
    for (final q in [
      'Chnowa 3andi lyoum ?',
      'Fama salle fergha taw ?',
      'Wa9tech el devoir ?',
      "explique-moi le cours de demain",
    ]) {
      expect(app.publishedAnswer(q), isNull, reason: q);
    }
    app.dispose();
  });

  test('the question sent in Campy gets that answer', () async {
    final app = await student('SI2-Gr1');
    app.reduceMotion = true;
    app.show(7);
    app.ask('Quelle salle est libre à 11:50 ?');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(app.chat.thread.last.answer!.dj, contains('11:50–13:20'));
    app.dispose();
  });
}
