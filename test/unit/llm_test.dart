import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/llm_client.dart';
import 'package:mon_campus/ai/llm_guard.dart';
import 'package:mon_campus/ai/route.dart';
import 'package:mon_campus/data/cloud_repository.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/logic/chat_engine.dart';
import 'package:mon_campus/state/app_state.dart';

import '../helpers.dart';
import 'cloud_test.dart' show FakeCloud;

class FakeLlm implements LlmClient {
  FakeLlm(this.reply, {this.active = true});
  FutureOr<LlmReply> Function(String q) reply;
  @override
  bool active;
  int calls = 0;
  List<Fact> facts = const [];
  String? group;
  @override
  Future<LlmReply> ask(String q, String group, List<Fact> facts) async {
    calls++;
    this.facts = facts;
    this.group = group;
    return reply(q);
  }
}

LlmReply rep(String intent, String dj, List<String> ids) =>
    LlmReply(intent: intent, dj: dj, factIds: ids);

Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 60));

/// A question the router does not recognise.
const offTopic = 'fin najem nekhdem ?';

Future<(AppState, FakeLlm)> appWith(
  FutureOr<LlmReply> Function(String) r, {
  bool active = true,
  CloudRepository cloud = const NoCloud(),
}) async {
  final llm = FakeLlm(r, active: active);
  final app = await makeApp(llm: llm, cloud: cloud);
  app.reduceMotion = true;
  return (app, llm);
}

Msg lastAns(AppState app) => app.chat.thread.lastWhere((m) => m.t == 'ans');

void main() {
  test('router hit → the LLM is not called', () async {
    final (app, llm) = await appWith((_) => rep('none', '', []));
    app.ask("wa9tech l'examen mta3 algo");
    await idle();
    expect(llm.calls, 0);
    expect([lastAns(app).answer, lastAns(app).key], [null, null]);
    // "fin najem nqra lyoum?" holds the router keywords nqra + lyoum
    expect(route('fin najem nqra lyoum?'), 'salles');
    app.ask('fin najem nqra lyoum?');
    await idle();
    expect(llm.calls, 0);
    app.dispose();
  });

  test('"chkoun rbe7 el match" → LLM says none → Ma na3rafch', () async {
    final (app, llm) = await appWith((_) => rep('none', '', []));
    app.ask('chkoun rbe7 el match');
    await idle();
    expect(llm.calls, 1);
    final m = lastAns(app);
    expect([m.answer, m.key], [null, null]);
    expect(app.ai.route(m.text!, app.askContext).dj, S.fallback);
    app.dispose();
  });

  test('a valid reply citing salle:Salle 7 is shown with the label', () async {
    final (app, llm) = await appWith(
      (_) => rep('campus', 'Emchi l Salle 7, fergha tout le mercredi.', [
        'salle:Salle 7',
      ]),
    );
    expect(route(offTopic), 'none');
    app.ask(offTopic);
    await idle();
    expect(llm.calls, 1);
    final a = lastAns(app).answer!;
    expect(a.ai, isTrue);
    expect(a.dj, 'Emchi l Salle 7, fergha tout le mercredi.');
    expect(a.facts, [
      'Salle 7 · libre tout le mercredi · vérifiée sur place 11:30',
    ], reason: "the app's own text, never the model's");
    expect(a.tool, 'relevé des salles · 11:30');
    expect(a.act, (S.jyVaisCaps, 'go:Salle 7'));
    app.dispose();
  });

  for (final bad in ['Emchi l Salle 9, fergha.', 'Salle 7 fergha lin 14:00.']) {
    test('"$bad" not in the facts → rejected → deterministic', () async {
      final (app, _) = await appWith(
        (_) => rep('campus', bad, ['salle:Salle 7']),
      );
      app.ask(offTopic);
      await idle();
      final m = lastAns(app);
      expect(m.answer, isNull);
      expect(m.key, 'salles');
      expect(
        app.ai.answer('salles', app.askContext).dj,
        'Ey ! Salle 7 fergha lin lekher nhar.',
      );
      app.dispose();
    });
  }

  test('unknown fact_id → rejected', () async {
    final (app, _) = await appWith(
      (_) => rep('campus', 'Salle 7 fergha.', ['salle:Salle 99']),
    );
    app.ask(offTopic);
    await idle();
    // no valid fact → no tool → Ma na3rafch
    expect([lastAns(app).answer, lastAns(app).key], [null, null]);
    app.dispose();
  });

  test('timeout → Ma na3rafch', () async {
    final never = Completer<LlmReply>();
    final (app, _) = await appWith((_) => never.future);
    app.llmTimeout = const Duration(milliseconds: 30);
    app.ask(offTopic);
    expect(app.chat.thinking, isTrue, reason: 'the scribble while waiting');
    await idle();
    expect([lastAns(app).answer, lastAns(app).key], [null, null]);
    expect(app.chat.thinking, isFalse);
    app.dispose();
  });

  test('429 quota → Ma na3rafch', () async {
    final (app, _) = await appWith((_) => LlmReply.fail('quota'));
    app.ask(offTopic);
    await idle();
    expect([lastAns(app).answer, lastAns(app).key], [null, null]);
    app.dispose();
  });

  test('offline → the LLM is not called', () async {
    final (app, llm) = await appWith(
      (_) => rep('campus', 'Salle 7.', ['salle:Salle 7']),
      active: false,
    );
    app.ask(offTopic);
    await idle();
    expect(llm.calls, 0);
    app.dispose();
  });

  test('QUIZ mode → the LLM is never called', () async {
    final (app, llm) = await appWith(
      (_) => rep('campus', 'Salle 7.', ['salle:Salle 7']),
    );
    app.raja3ni();
    app.submit(offTopic);
    await idle();
    expect(app.chat.chat, isNot(Chat.ask));
    expect(llm.calls, 0);
    app.dispose();
  });

  test('the fact pack: ≤ 40 facts, stable ids, nothing personal', () async {
    final (app, llm) = await appWith((_) => rep('none', '', []));
    app.ask(offTopic);
    await idle();
    final f = llm.facts;
    expect(f.length, lessThanOrEqualTo(40));
    expect(f.map((x) => x.id).toSet().length, f.length);
    final ids = f.map((x) => x.id).toSet();
    expect(
      ids.containsAll([
        'dec:now',
        'ex:algo',
        'ex:archi',
        'cours:wd3s0',
        'ann:a1',
        'salle:Salle 7',
      ]),
      isTrue,
    );
    final byId = {for (final x in f) x.id: x.text};
    expect(byId['ann:a1'], contains('[À CONFIRMER]'));
    expect(byId['ex:reseaux'], isNot(contains('⟦')));
    expect(f.any((x) => x.text.contains('Aziz')), isFalse);
    expect(llm.group, 'SI2-Gr1');
    app.dispose();
  });

  test('guard: Arabizi digits are words, real numbers must be cited', () {
    const pack = [Fact('ann:n', 'annonces', '2 annonces · Hackathon 5-6 déc.')];
    expect(
      guardReply(
        rep('campus', 'Andek 2 annonces, 3andek hackathon.', ['ann:n']),
        pack,
      ).accepted,
      isTrue,
    );
    expect(
      guardReply(rep('campus', 'Andek 3 annonces.', ['ann:n']), pack).accepted,
      isFalse,
    );
    expect(
      guardReply(
        rep('campus', 'Examen Algorithmes II.', ['ann:n']),
        pack,
        subjects: const ['Algorithmes II'],
      ).accepted,
      isFalse,
    );
    expect(
      guardReply(rep('campus', 'x' * 281, ['ann:n']), pack).accepted,
      isFalse,
    );
    expect(guardReply(rep('meteo', 'x', ['ann:n']), pack).intent, 'none');
  });

  group('guard checks meaning, not only words', () {
    late AppState app;
    setUp(() async => (app, _) = await appWith((_) => rep('none', '', [])));
    tearDown(() => app.dispose());
    GuardResult g(String dj, List<String> ids) => guardReply(
      rep('campus', dj, ids),
      app.factPack,
      rooms: app.campus.roomIds,
      decisionRoom: app.decRoom,
    );

    test('"Salle 4 fergha" citing the réservée fact → rejected', () {
      expect(
        app.factPack.firstWhere((f) => f.id == 'salle:Salle 4').status,
        'soon',
      );
      expect(g('Salle 4 fergha.', ['salle:Salle 4']).accepted, isFalse);
    });
    test('"Salle 4 réservée, emchi l Salle 7" → accepted', () {
      expect(
        g('Salle 4 réservée, emchi l Salle 7.', [
          'salle:Salle 4',
          'salle:Salle 7',
        ]).accepted,
        isTrue,
      );
    });
    test('"info 9" (not one of the 26) → rejected', () {
      expect(g('Emchi l info 9.', ['salle:Salle 7']).reason, 'salle inconnue');
    });
    test('"salla 7" citing salle:Salle 7 (free) → accepted', () {
      expect(g('Emchi l salla 7, fergha.', ['salle:Salle 7']).accepted, isTrue);
    });
    test('an occupied room named as free → rejected; negated → accepted', () {
      expect(g('Salle 1 fergha.', ['salle:Salle 1']).accepted, isFalse);
      expect(g('Salle 1 mouch fergha.', ['salle:Salle 1']).accepted, isTrue);
    });
    // step 3 · per-mention meaning, every intent
    GuardResult gi(String intent, String dj, List<String> ids) => guardReply(
      rep(intent, dj, ids),
      app.factPack,
      rooms: app.campus.roomIds,
      decisionRoom: app.decRoom,
    );
    test('"Emchi l Salle 4, ma t5afch" → rejected (positive word wins)', () {
      expect(
        g('Emchi l Salle 4, ma t5afch.', ['salle:Salle 4']).reason,
        'salle pas libre',
      );
    });
    test('status checked for every intent', () {
      expect(
        gi('cours', 'Salle 4 fergha.', ['salle:Salle 4']).accepted,
        isFalse,
      );
      expect(
        gi('general', 'Salle 4 fergha.', ['salle:Salle 4']).reason,
        'salle pas libre',
      );
      expect(
        gi('campus', 'Salle 4 fergha.', ['salle:Salle 4']).reason,
        'salle pas libre',
      );
    });
    test(
      '"Salle 4 mouch fergha, emchi l Salle 7" → accepted (local negation)',
      () {
        expect(
          g('Salle 4 mouch fergha, emchi l Salle 7.', [
            'salle:Salle 4',
            'salle:Salle 7',
          ]).accepted,
          isTrue,
        );
      },
    );
    test('a negation elsewhere in the sentence does not cover a room', () {
      expect(
        g('Emchi l Salle 4 taw. Ma t5afch.', ['salle:Salle 4']).accepted,
        isFalse,
      );
      expect(
        g('Salle 7 mouch libre, emchi l Salle 4.', [
          'salle:Salle 4',
          'salle:Salle 7',
        ]).accepted,
        isFalse,
      );
    });
    test('"Inscription session S1 ouverte" citing ann:a1 → accepted', () {
      expect(
        roomsIn('session S1, semestre S1, S1', app.campus.roomIds).ids,
        isEmpty,
      );
      expect(
        gi('campus', 'Inscription session S1 ouverte.', ['ann:a1']).accepted,
        isTrue,
      );
    });
    test("\"fi salle d'info\" / \"salle de cours\" → no room named", () {
      final r = roomsIn(
        "A9ra fi salle d'info wala fi salle de cours.",
        app.campus.roomIds,
      );
      expect([r.ids, r.unknown], [isEmpty, isEmpty]);
      expect(roomsIn('Salle D', app.campus.roomIds).ids, {'Salle D'});
    });
    test('a general reply naming Salle 9 → rejected', () {
      expect(
        gi('general', 'Ija nqraw fi Salle 9.', []).reason,
        'salle inconnue',
      );
      expect(
        gi('general', 'Ebda b chwaya exercices kol nhar.', []).accepted,
        isTrue,
      );
      expect(gi('general', 'A9ra 3 sw3at kol nhar.', []).reason, 'nombre');
      expect(gi('general', 'Rendez-vous 14:00.', []).reason, 'heure');
      expect(gi('general', 'Emchi l Salle 7.', []).reason, 'salle');
    });
    test('a course fact anchors a plain mention of its room', () {
      final k = app.factPack.firstWhere((f) => f.id == 'cours:wd4s0');
      expect(k.text, contains('Labo Telecom2'));
      expect(
        gi('campus', 'Ghodwa 3andek TP JEE fi Labo Telecom2.', [
          'cours:wd4s0',
        ]).accepted,
        isTrue,
      );
    });
    test('spellings normalise to the 26 ids', () {
      final r = roomsIn(
        'salle s7, INFO3, labo telecom2, Amphi, lp3, Salla B, room 8',
        app.campus.roomIds,
      );
      expect(r.ids, {
        'Salle 7',
        'Info 3',
        'Labo Telecom2',
        'Amphi',
        'LP3',
        'Salle B',
        'Salle 8',
      });
      expect(r.unknown, isEmpty);
    });
  });

  test('each turn → campy_messages with {llm, accepted, fact_ids}', () async {
    final cloud = FakeCloud()..up = true;
    final (app, _) = await appWith(
      (_) => rep('campus', 'Salle 7 fergha.', ['salle:Salle 7']),
      cloud: cloud,
    );
    app.ask(offTopic);
    await idle();
    final m = cloud.tables[CloudTables.messages]!.values.toList();
    expect(m.map((r) => r['role']), ['student', 'campy']);
    expect(m.last['meta']['llm'], isTrue);
    expect(m.last['meta']['accepted'], isTrue);
    expect(m.last['meta']['fact_ids'], ['salle:Salle 7']);
    app.dispose();
  });
}
