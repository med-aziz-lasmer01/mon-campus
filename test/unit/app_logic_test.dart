import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/local_ai_client.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/chat_engine.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../fixtures/presets.dart';
import '../helpers.dart';

String dj(AppState app, String q) =>
    (app.ai as LocalAiClient).route(q, app.askContext).dj;

void main() {
  late AppState app;
  setUp(() async => app = await makeApp());
  tearDown(() => app.dispose());

  test('Campy says exactly (reference moment)', () {
    expect(
      dj(app, 'Wa9tech el devoir ?'),
      'Andek 3 devoirs. Lo9rab : Algo II.',
    );
    expect(
      dj(app, 'Chnowa 3andi lyoum ?'),
      'Lyoum kmelt. Ba3d 11:40 ma 3andekch cours.',
    );
    expect(
      dj(app, 'Fama salle fergha taw ?'),
      'Ey ! Salle 7 fergha lin lekher nhar.',
    );
    expect(
      dj(app, 'fama annonce ?'),
      '2 annonces. Jdida : Inscription session S1 ouverte.',
    );
    expect(dj(app, 'Chkoun rbe7 el match ?'), S.fallback);
  });

  test(
    'Plan B Derja line stays À CONFIRMER (Salle 8 not verified beyond 11:30)',
    () {
      reportSeven(app);
      expect(app.decRoom, 'Salle 8');
      expect(dj(app, 'Fama salle fergha taw ?'), AC('phrase salles · Plan B'));
      expect([app.counts.libres, app.counts.occ], [13, 12]);
    },
  );

  test('tool chips and facts are computed', () {
    final a = (app.ai as LocalAiClient).route(
      'Fama salle fergha taw ?',
      app.askContext,
    );
    expect(a.tool, 'relevé des salles · 11:30');
    expect(a.facts, [
      'Salle 7 · libre tout le mercredi · vérifiée sur place 11:30',
      '14 libres · 11 occupées · 1 non vérifiée',
      'Évitée : Salle 4 · réservée à 11:50',
    ]);
    final c = (app.ai as LocalAiClient).route(
      'Chnowa 3andi lyoum ?',
      app.askContext,
    );
    expect(c.tool, 'emploi du temps SI2-Gr1');
    expect(c.facts.last, 'Demain · JEU. 08:30 · TP JEE · Labo Telecom2');
  });

  test('home lines and next class', () {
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
    expect(
      Tpl.whyQuestions(app.quizItems.length, app.revPage!.p),
      '3 questions · tirées de ta page 19',
    );
  });

  test('a day without timetable → placeholders, never a guess', () async {
    app.dispose();
    // Sunday: no timetable for any group
    app = await makeApp(clock: FixedClock(DateTime(2026, 12, 6, 10, 0)));
    expect(app.decRoom, isNull);
    expect(app.sday.nextClass(app.now), isNull);
    expect(dj(app, 'Chnowa 3andi lyoum ?'), AC('phrase cours'));
    expect(dj(app, 'Fama salle fergha taw ?'), AC('phrase salles'));
    expect(app.counts.nv, 26);
  });

  test(
    'rounds: from "end", Rivezli opens a new round, old fold rows unchanged',
    () {
      preset(app, 'end');
      final before = app.chat
          .render()
          .whereType<FoldItem>()
          .map((f) => '${f.r}-${f.k}-${f.open}')
          .toList();
      expect(before, ['1-1-false', '1-2-false', '1-3-false']);
      app.raja3ni();
      final items = app.chat.render();
      expect(app.chat.round, 2);
      expect(
        items
            .whereType<FoldItem>()
            .map((f) => '${f.r}-${f.k}-${f.open}')
            .toList(),
        before,
      );
      expect(
        items.last,
        isA<QItem>().having((x) => x.r, 'r', 2).having((x) => x.k, 'k', 1),
      );
      expect(items.whereType<EndItem>(), isEmpty);
    },
  );

  test('a new question during the quiz stops it at once', () {
    app.raja3ni();
    app.submit('Fama salle fergha taw ?');
    expect(app.chat.paused, isTrue);
    expect(app.chat.chat, Chat.ask);
    expect(app.chat.thread.where((m) => m.t == 'user').last.text,
        'Fama salle fergha taw ?');
  });

  test('finloop: missed count of the LAST round', () {
    preset(app, 'end');
    app.finloop();
    expect(app.chat.trail, 'fini');
    expect(
      Tpl.rate(app.chat.missed.length, app.revPage!.p),
      "t'as raté 2 questions · tirées de ta page 19",
    );
  });
}
