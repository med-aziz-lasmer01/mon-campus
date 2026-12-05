import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import '../fixtures/profiles.dart';
import '../helpers.dart';
import 'package:mon_campus/ai/ai_client.dart';
import 'package:mon_campus/ai/local_ai_client.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/data_merge.dart';
import 'package:mon_campus/logic/status.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/onboarding_states.dart';
import '../fixtures/presets.dart';
import '../fixed_clock.dart';
import '../fixtures/register.dart';

Answer ask(AppState app, String q) =>
    (app.ai as LocalAiClient).route(q, app.askContext);

const archiSalleB = ProfileExam(
  id: 'f-archi',
  fills: 'archi',
  mat: 'Architecture des systèmes',
  room: 'Salle B',
);

void main() {
  test('Aziz + Importer: every §9 reference assertion still holds', () async {
    final app = await register('Aziz', 'SI2-Gr1', import: true);
    expect(app.screen, 2);
    expect(app.merged.edtSource, EdtSource.verified);
    expect(app.sp!.timetable.every((e) => e.source == 'imported'), isTrue);
    final c = app.counts;
    expect([c.libres, c.occ, c.nv], [8, 6, 1]);
    final d = app.decision!;
    expect(d.room, 'Salle 7');
    expect(F.hm(d.freeFrom.min), '11:40');
    expect(d.planB, 'Salle 8');
    expect([d.avoided!.room, F.hm(d.avoided!.at)], ['Salle 4', '11:50']);
    expect(
      app.dayLine('Salle 7').foot,
      "Plus de cours aujourd'hui · libre dès **11:40**",
    );
    final n = app.sday.nextClass(app.now)!;
    expect(
      Tpl.prochainCours(
        F.jour(n.day),
        F.hm(app.campus.slots[n.e.slot].start),
        n.e.type,
        n.e.mat,
        n.e.room!,
      ),
      'Prochain cours · JEU. 08:30 · TP JEE · Labo Telecom2',
    );
    expect(app.nearestExam!.date!.diff(app.today), 6);
    expect(
      app.exams.firstWhere((e) => e.id == 'archi').date!.diff(app.today),
      14,
    );
    expect(
      ask(app, 'Wa9tech el devoir ?').dj,
      'Andek 3 devoirs. Lo9rab : Algo II.',
    );
    expect(
      ask(app, 'Chnowa 3andi lyoum ?').dj,
      'Lyoum kmelt. Ba3d 11:40 ma 3andekch cours.',
    );
    expect(ask(app, 'Chnowa 3andi lyoum ?').tool, 'emploi du temps SI2-Gr1');
    expect(
      ask(app, 'Fama salle fergha taw ?').dj,
      'Ey ! Salle 7 fergha lin lekher nhar.',
    );
    expect(app.revPage, isNotNull);
    expect(app.quizItems.length, 3);

    reportSeven(app);
    expect(app.decRoom, 'Salle 8');
    expect([app.counts.libres, app.counts.occ], [7, 7]);
    expect(
      ask(app, 'Fama salle fergha taw ?').dj,
      AC('phrase salles · Plan B'),
    );
    app.dispose();
  });

  test('a profile exam fills archi.room = "Salle B"', () async {
    final app = await register(
      'Aziz',
      'SI2-Gr1',
      skipTimetable: true,
      exams: [archiSalleB],
    );
    final archi = app.exams.firstWhere((e) => e.id == 'archi');
    expect(archi.room, 'Salle B');
    expect(archi.userFields, {'room'});
    final a = ask(app, 'Wa9tech el devoir ?');
    expect(a.tool, Tpl.toolMixte);
    final f = a.facts.firstWhere((x) => x.startsWith('Architecture'));
    expect(
      f,
      'Architecture des systèmes · MER. 16 DÉC · 10:00 · Salle B · J-14 · saisi par toi',
    );
    expect(f.contains('⟦'), isFalse);
    // the week is the one published for the class
    expect(ask(app, 'Chnowa 3andi lyoum ?').tool, 'emploi du temps SI2-Gr1');
    expect(app.draftMergedOf.filled, 1);
    app.dispose();
  });

  test(
    'a conflicting value: the verified one is used, conflict shown',
    () async {
      final app = await register(
        'Aziz',
        'SI2-Gr1',
        skipTimetable: true,
        exams: [conflictFill],
      );
      final archi = app.exams.firstWhere((e) => e.id == 'archi');
      expect(F.hm(archi.time!), '10:00');
      expect(archi.userFields, isEmpty);
      expect(app.merged.conflicts.map((c) => c.line), [
        'Architecture des systèmes · Heure · Ta saisie : 11:00 · donnée vérifiée : 10:00',
      ]);
      app.dispose();
    },
  );

  test('another group (SI1-Gr2): SI2 exams and seed notes hidden', () async {
    final app = await register('Aziz', 'SI1-Gr2', skipTimetable: true);
    expect(app.exams, isEmpty);
    expect(app.ownsSeed, isFalse);
    expect(app.revPage, isNull);
    expect(app.quizItems, isEmpty);
    expect(app.pagesOf('Services des réseaux'), 0);
    expect(app.capturedPages, 0);
    expect(app.merged.edtSource, EdtSource.none);
    expect(ask(app, 'Chnowa 3andi lyoum ?').dj, AC('phrase cours'));
    app.bark();
    expect(app.screen, 7, reason: 'no material: Campy says what to add');
    expect(app.chat.thread.last.custom!.dj, S.quizSansSupport);
    app.dispose();
  });

  test('same group, another prénom: the seed notes stay hidden', () async {
    final app = await register('Sarra', 'SI2-Gr1', skipTimetable: true);
    expect(app.ownsSeed, isFalse);
    expect(app.exams.length, 3);
    expect(app.profile.name, 'Sarra');
    app.dispose();
  });

  test('the owner match is case-insensitive', () async {
    final app = await register('aziz', 'SI2-Gr1', skipTimetable: true);
    expect(app.ownsSeed, isTrue);
    expect(app.quizItems.length, 3);
    app.dispose();
  });

  test(
    'student courses: occupied "selon ton emploi du temps", never free',
    () async {
      final app = await register(
        'Sarra',
        'SI1-Gr2',
        courses: const [
          ProfileEntry(
            weekday: 3,
            slot: 1,
            type: 'TD',
            mat: 'Algèbre',
            room: 'Salle 2',
          ),
        ],
      );
      expect(app.st.status('Salle 2', app.now), RoomStatus.occ);
      expect(app.st.occByUser('Salle 2', app.now), isTrue);
      expect(app.trustTxt('Salle 2'), Tpl.occUser);
      final c = app.counts;
      expect([c.libres, c.occ, c.nv], [7, 7, 1]);
      expect(app.st.okSource('Salle 5', app.now), isNull);
      // the student's own Wednesday: freeFrom = end of the class in progress
      expect(F.hm(app.decision!.freeFrom.min), '11:40');
      expect(ask(app, 'Chnowa 3andi lyoum ?').tool, Tpl.toolTonEdt);
      app.dispose();
    },
  );

  test('the class sees its published week; a class without one is empty', () async {
    final none = await register('Sana', 'TIC3');
    expect(none.merged.own, isEmpty);
    expect(none.merged.edtSource, EdtSource.none);
    final fresh = await makeApp(
      profiles: MemProfiles(profileOf('Aziz', 'SI2-Gr1')),
    );
    expect(fresh.merged.own, isNotEmpty);
    expect(fresh.merged.edtSource, EdtSource.verified);
    // a personal course of a published subject or time adds nothing
    final extra = await makeApp(
      profiles: MemProfiles(
        profileOf(
          'Aziz',
          'SI2-Gr1',
          timetable: const [
            ProfileEntry(weekday: 3, slot: 0, type: 'Cr', mat: 'Chant'),
            ProfileEntry(weekday: 6, slot: 5, type: 'Cr', mat: 'Théâtre'),
          ],
        ),
      ),
    );
    expect(extra.merged.own.length, fresh.merged.own.length + 1);
    expect(extra.merged.own.last.mat, 'Théâtre');
    none.dispose();
    fresh.dispose();
    extra.dispose();
  });

  test(
    'a day without classes: next day with real entries, never guessed',
    () async {
      final app = await register(
        'Aziz',
        'SI2-Gr1',
        clock: FixedClock(DateTime(2026, 12, 6, 10, 0)),
      );
      // Sun 6 Dec: nothing; next real entries: Mon 7 Dec
      expect(app.sday.classes(app.today), isEmpty);
      expect(F.dayCaps(app.sday.nextDayWithClasses(app.today)!), 'LUN. 7 DÉC');
      app.dispose();
    },
  );

  test('"Plus tard" + "Plus tard": verified data of the group', () async {
    final app = await register('Aziz', 'SI2-Gr1', skipTimetable: true);
    expect(app.merged.edtSource, EdtSource.verified);
    expect(app.sp!.skipped, const Skipped(timetable: true));
    expect(app.decRoom, 'Salle 7');
    app.dispose();
  });
}

extension on AppState {
  Merged get draftMergedOf => merge(campus, sp);
}
