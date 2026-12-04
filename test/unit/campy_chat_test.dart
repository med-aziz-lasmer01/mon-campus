// Language detection, offline greetings and English router wording.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/lang.dart';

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
    test('"$q" offline → deterministic greeting', () async {
      final (app, llm) = await appWith(
        (_) => rep('general', 'x'),
        active: false,
      );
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

  test('English questions → English wording, same facts', () async {
    final (app, _) = await appWith((_) => rep('refuse', 'x'));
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
