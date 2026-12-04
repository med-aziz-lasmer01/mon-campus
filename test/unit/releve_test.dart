import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/local_ai_client.dart';
import 'package:mon_campus/data/local_user_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/status.dart';

import '../fixed_clock.dart';
import '../helpers.dart';

/// Sat 5 Dec 2026 10:00 — the 08:30–10:00 slot (inclusive end), no data.
FixedClock sat() => FixedClock(DateTime(2026, 12, 5, 10, 0));

void main() {
  test('Sat 10:00, no survey → free from the known timetables', () async {
    final app = await makeApp(clock: sat());
    expect(app.st.okSource(app.decRoom!, app.now), OkSource.known);
    // Amphi: Cr Proba et statistique (SI2-Gr1, Sat slot 1)
    expect([app.counts.occ, app.counts.nv], [1, 0]);
    app.dispose();
  });

  test(
    'a relevé "Salle 7 libre" → decision Salle 7, "relevé par toi"',
    () async {
      final app = await makeApp(clock: sat());
      app.releve('Salle 7', true);
      expect(app.decRoom, 'Salle 7');
      expect(app.st.okSource('Salle 7', app.now), OkSource.releve);
      expect(app.trustTxt('Salle 7'), 'relevé par toi · 10:00');
      // never extended beyond the current slot
      expect(F.hm(app.st.freeUntil('Salle 7', app.now)!), '10:00');
      expect([app.counts.libres, app.counts.nv], [25, 0]);
      // Campy uses the same StatusEngine
      final a = (app.ai as LocalAiClient).route(
        'wyn n3adi taw',
        app.askContext,
      );
      expect(a.facts.first, 'Salle 7 · relevé par toi · 10:00');
      expect(a.dj, AC('phrase salles'), reason: 'not proven free all day');
      app.dispose();
    },
  );

  test('a relevé from another slot or another day is ignored', () async {
    final app = await makeApp(clock: sat());
    app.user.releves
      ..add(Releve('Salle 7', const Day(2026, 12, 5), 1, true, 10 * 60 + 30))
      ..add(Releve('Salle 8', const Day(2026, 12, 4), 0, true, 9 * 60));
    expect(app.st.okSource('Salle 7', app.now), OkSource.known);
    expect(app.st.releveFor('Salle 7', app.now), isNull);
    app.dispose();
  });

  test(
    'relevé "free" on Salle 4 while the timetable has a class → conflict',
    () async {
      // Wed 12:00: SI1-Gr5 TD Analyse 1 in Salle 4 (11:50–13:20)
      final app = await makeApp(
        clock: FixedClock(DateTime(2026, 12, 2, 12, 0)),
      );
      app.releve('Salle 4', true);
      expect(app.st.status('Salle 4', app.now), RoomStatus.occ);
      expect(app.st.releveConflict('Salle 4', app.now), isTrue);
      expect(app.trustTxt('Salle 4'), AC(L.acReleveConflit));
      expect(app.decRoom, isNot('Salle 4'));
      app.dispose();
    },
  );

  test('the survey wins over a contradicting relevé', () async {
    final app = await makeApp(); // Wed 11:30, survey of 11:30
    app.releve('Salle 1', true); // survey: occupied
    app.releve('Salle 2', false); // survey: free
    expect(app.st.status('Salle 1', app.now), RoomStatus.occ);
    expect(app.st.status('Salle 2', app.now), RoomStatus.ok);
    expect(app.st.okSource('Salle 2', app.now), OkSource.survey);
    expect(app.st.releveConflict('Salle 1', app.now), isTrue);
    expect(app.st.releveConflict('Salle 2', app.now), isTrue);
    final c = app.counts;
    expect([c.libres, c.occ, c.nv], [14, 11, 1]);
    app.dispose();
  });

  test('ranking: survey-verified rooms before relevé rooms', () async {
    final app = await makeApp();
    app.releve('Salle 5', true); // unverified in the survey
    expect(app.st.okSource('Salle 5', app.now), OkSource.releve);
    expect(app.decRoom, 'Salle 7');
    expect(app.counts.libres, 15);
    app.dispose();
  });

  test(
    'relevé "occupied" with no other data → occupée · relevé par toi',
    () async {
      final app = await makeApp(clock: sat());
      app.releve('Salle 3', false);
      expect(app.st.status('Salle 3', app.now), RoomStatus.occ);
      expect(app.trustTxt('Salle 3'), 'occupée · relevé par toi · 10:00');
      app.dispose();
    },
  );

  test('outside slot hours: no relevé, no decision', () async {
    final app = await makeApp(clock: FixedClock(DateTime(2026, 12, 5, 19, 0)));
    app.releve('Salle 7', true);
    expect(app.user.releves, isEmpty);
    expect(app.decision, isNull);
    app.dispose();
  });

  test('relevés are saved and read back', () async {
    final app = await makeApp(clock: sat());
    app.releve('Salle 7', true);
    await app.user.save();
    final u = LocalUserRepository(
      bundled: () async => File('assets/data/student.json').readAsString(),
      docs: null,
    );
    await u.load();
    final saved = u.releves.single.toJson();
    expect(saved['id'], app.user.releves.single.id);
    expect(saved..remove('id'), {
      'room': 'Salle 7',
      'day': '2026-12-05',
      'slot': 0,
      'state': 'free',
      'at': '10:00',
    });
    expect(S.libreMaintenant, 'Libre maintenant');
    app.dispose();
  });
}
