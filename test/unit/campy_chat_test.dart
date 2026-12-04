// Campy as a plain multilingual chatbot: greetings, general replies, English.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/lang.dart';
import 'package:mon_campus/l10n/strings_fr.dart';

import 'llm_test.dart' show appWith, rep, idle, lastAns;

void main() {
  test('language of a message', () {
    expect(
      {
        for (final q in [
          'chnowa 3andi lyoum?',
          'Fama salle fergha taw ?',
          'kifeh net3allem java?',
          'what do I have today?',
          'is there a free room now?',
          'when is the algo exam?',
          "Quand est l'examen d'algo ?",
          'Quelle salle est libre ?',
        ])
          q: langOf(q),
      },
      {
        'chnowa 3andi lyoum?': Lang.dj,
        'Fama salle fergha taw ?': Lang.dj,
        'kifeh net3allem java?': Lang.dj,
        'what do I have today?': Lang.en,
        'is there a free room now?': Lang.en,
        'when is the algo exam?': Lang.en,
        "Quand est l'examen d'algo ?": Lang.fr,
        'Quelle salle est libre ?': Lang.fr,
      },
    );
  });

  test('only a greeting → a reply in its language; anything more → null', () {
    expect(greeting('aslema'), greetDj);
    expect(greeting('Ahla Campy !'), greetDj);
    expect(greeting('Bonjour'), greetFr);
    expect(greeting('salut !'), greetFr);
    expect(greeting('hello'), greetEn);
    expect(greeting('Hi there'), greetEn);
    expect(greeting('aslema, chnowa 3andi lyoum?'), isNull);
    expect(greeting('bonjour, kifeh net3allem java'), isNull);
    expect(greeting(''), isNull);
  });

  for (final (q, want) in [
    ('aslema', greetDj),
    ('bonjour', greetFr),
    ('hello', greetEn),
  ]) {
    test('"$q" → deterministic greeting, the LLM is not called', () async {
      final (app, llm) = await appWith((_) => rep('general', 'x', []));
      app.ask(q);
      await idle();
      expect(llm.calls, 0);
      final m = lastAns(app);
      expect(m.answer, isNull);
      final a = app.ai.route(m.text!, app.askContext);
      expect([a.key, a.dj, a.tool, a.facts], ['greet', want, null, isEmpty]);
      app.dispose();
    });
  }

  test(
    '"kifeh net3allem java?" → general reply: "Campy IA", no tool',
    () async {
      final (app, llm) = await appWith(
        (_) =>
            rep('general', 'Ebda b les bases w a3mel exercices kol nhar.', []),
      );
      app.ask('kifeh net3allem java?');
      await idle();
      expect(llm.calls, 1);
      final a = lastAns(app).answer!;
      expect([a.ai, a.general, a.tool, a.act], [true, true, null, null]);
      expect(a.dj, 'Ebda b les bases w a3mel exercices kol nhar.');
      app.dispose();
    },
  );

  test('a campus reply → "vérifié sur les données" + tool chip', () async {
    final (app, _) = await appWith(
      (_) => rep('campus', 'Emchi l Salle 7, fergha.', ['salle:Salle 7']),
    );
    app.ask('chnowa a9rab 7aja lazemni nhadharlha?');
    await idle();
    final a = lastAns(app).answer!;
    expect([a.ai, a.general, a.key], [true, false, 'salles']);
    expect(a.tool, isNotNull);
    expect(S.campyIa, 'Campy IA · vérifié sur les données');
    app.dispose();
  });

  test('a general reply naming an uncited room → Ma na3rafch', () async {
    final (app, _) = await appWith(
      (_) => rep('general', 'Emchi a9ra fi Salle 9.', []),
    );
    app.ask('kifeh net3allem java?');
    await idle();
    final m = lastAns(app);
    expect([m.answer, m.key], [null, null]);
    expect(app.ai.route(m.text!, app.askContext).dj, S.fallback);
    app.dispose();
  });

  test('English questions → English wording, same facts', () async {
    final (app, _) = await appWith((_) => rep('none', '', []));
    final ctx = app.askContext;
    final ex = app.ai.route('when is the algo exam?', ctx);
    final dj = app.ai.route('wa9tech imti7an algo', ctx);
    expect(ex.key, 'examens');
    expect(ex.dj, startsWith('You have '));
    expect(ex.facts, dj.facts, reason: 'campus data stays in French');
    expect(ex.tool, dj.tool);
    final an = app.ai.route('any news?', ctx);
    expect([an.key, an.dj], ['annonces', startsWith('2 announcements')]);
    final fr = app.ai.route('Quelle salle est libre ?', ctx);
    expect(fr.dj, isNot(startsWith('You')));
    app.dispose();
  });
}
