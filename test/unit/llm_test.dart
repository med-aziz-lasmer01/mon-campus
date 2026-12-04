// Campy 2.0: the conversation flow (history, retry, router fallback) and the
// meaning guard, in every language. Fake clients only.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/llm_client.dart';
import 'package:mon_campus/ai/llm_guard.dart';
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
  bool get configured => true;
  @override
  bool active;
  int calls = 0;
  List<Fact> facts = const [];
  List<ChatTurn> messages = const [];
  final retries = <bool>[];
  String? group, now;
  @override
  Future<LlmReply> chat(
    List<ChatTurn> messages,
    String group,
    String now,
    List<Fact> facts, {
    bool retry = false,
  }) async {
    calls++;
    retries.add(retry);
    this.messages = messages;
    this.facts = facts;
    this.group = group;
    this.now = now;
    return reply(messages.last.text);
  }
}

LlmReply rep(
  String kind,
  String text, [
  List<String> ids = const [],
  String lang = 'aeb-Latn',
]) => LlmReply(kind: kind, text: text, factIds: ids, lang: lang);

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

/// The router's card (no model answer): its sentence.
String routerDj(AppState app) {
  final m = lastAns(app);
  expect(m.answer, isNull, reason: 'a router answer');
  return app.ai.route(m.text!, app.askContext).dj;
}

void main() {
  group('flow', () {
    test('every typed ASK message goes to the model, with ≤ 12 turns', () async {
      final (app, llm) = await appWith((_) => rep('general', 'Behi, ebda.'));
      for (var i = 0; i < 9; i++) {
        app.ask('so2al $i');
        await idle();
      }
      expect(llm.calls, 9);
      expect(llm.messages.length, 12);
      expect(llm.messages.last, (role: 'student', text: 'so2al 8'));
      expect(llm.messages.map((m) => m.role).toSet(), {'student', 'campy'});
      expect(llm.group, 'SI2-Gr1');
      expect(llm.now, '2026-12-02T11:30:00+01:00');
      // a router-recognised question typed by the student goes too
      app.ask("wa9tech l'examen mta3 algo");
      await idle();
      expect(llm.calls, 10);
      app.dispose();
    });

    test('long messages are cut to 500 characters', () async {
      final (app, llm) = await appWith((_) => rep('general', 'Behi.'));
      app.ask('a' * 900);
      await idle();
      expect(llm.messages.single.text.length, 500);
      app.dispose();
    });

    test('campus reply citing salle:Salle 7 → shown with its facts', () async {
      final (app, llm) = await appWith(
        (_) => rep('campus', 'Emchi l Salle 7, fergha tout le mercredi.', [
          'salle:Salle 7',
        ]),
      );
      app.ask(offTopic);
      await idle();
      expect(llm.calls, 1);
      final a = lastAns(app).answer!;
      expect([a.ai, a.general, a.key], [true, false, 'salles']);
      expect(a.facts, [
        'Salle 7 · libre tout le mercredi · vérifiée sur place 11:30',
      ], reason: "the app's own text, never the model's");
      expect(a.tools, ['relevé des salles · 11:30']);
      expect(S.campyIa, 'Campy IA · données du campus');
      app.dispose();
    });

    test('action go_room only for a cited free room', () async {
      var value = 'Salle 7';
      final (app, _) = await appWith(
        (_) => LlmReply(
          kind: 'campus',
          text: 'Emchi l Salle 7, fergha.',
          factIds: const ['salle:Salle 7', 'salle:Salle 4'],
          actionType: 'go_room',
          actionValue: value,
        ),
      );
      app.ask(offTopic);
      await idle();
      expect(lastAns(app).answer!.act, (S.jyVaisCaps, 'go:Salle 7'));
      value = 'Salle 4';
      app.ask(offTopic);
      await idle();
      expect(lastAns(app).answer!.act, isNull);
      app.dispose();
    });

    test('"fasserli el commutateur" → general reply', () async {
      final (app, _) = await appWith(
        (_) => rep(
          'general',
          'El commutateur (switch) yab3ath el trame ken lel port el s7i7, 7asb el adresse MAC.',
        ),
      );
      app.ask('fasserli kifeh el commutateur yab3ath el trame');
      await idle();
      final a = lastAns(app).answer!;
      expect([a.ai, a.general, a.tools, a.act], [true, true, isEmpty, null]);
      expect(S.campyIaGeneral, 'Campy IA · réponse générale');
      app.dispose();
    });

    for (final bad in ['Emchi l Salle 2.', 'Rendez-vous 14:00.']) {
      test('general "$bad" → rejected, one retry, then the router', () async {
        final (app, llm) = await appWith((_) => rep('general', bad));
        app.ask(offTopic);
        await idle();
        expect(llm.retries, [false, true]);
        expect(routerDj(app), S.fallback);
        app.dispose();
      });
    }

    test('a rejected reply can be fixed by the retry', () async {
      var n = 0;
      final (app, llm) = await appWith(
        (_) => n++ == 0
            ? rep('campus', 'Salle 99 fergha.', ['salle:Salle 7'])
            : rep('campus', 'Salle 7 fergha.', ['salle:Salle 7']),
      );
      app.ask(offTopic);
      await idle();
      expect(llm.calls, 2);
      expect(lastAns(app).answer!.dj, 'Salle 7 fergha.');
      app.dispose();
    });

    test('"chkoun rbe7 el match?" → refuse, no label', () async {
      final (app, _) = await appWith(
        (_) => rep('refuse', 'Ma n7kich 3al sport, ama n3awnek fi 9rayet-ek.'),
      );
      app.ask('chkoun rbe7 el match?');
      await idle();
      final a = lastAns(app).answer!;
      expect([a.key, a.general, a.facts], ['refuse', false, isEmpty]);
      app.dispose();
    });

    test('offline → the model is not called; the student is told', () async {
      final (app, llm) = await appWith(
        (_) => rep('general', 'x'),
        active: false,
      );
      app.ask(offTopic);
      await idle();
      expect(llm.calls, 0);
      expect(lastAns(app).answer!.dj, S.campyHorsLigne);
      // a question the router knows is simply answered
      app.ask('wyn n3adi taw');
      await idle();
      expect(routerDj(app), 'Ey ! Salle 7 fergha lin lekher nhar.');
      app.dispose();
    });

    for (final (why, notice) in [
      ('quota', S.campyLimite),
      ('busy', S.campyOccupe),
      ('llm', S.campyOccupe),
      ('network', S.campyHorsLigne),
    ]) {
      test('$why error → clear message, never "Ma na3rafch"', () async {
        final (app, llm) = await appWith((_) => LlmReply.fail(why));
        app.ask(offTopic);
        await idle();
        expect(llm.calls, 1);
        expect(lastAns(app).answer!.dj, notice);
        app.ask('wyn n3adi taw');
        await idle();
        expect(
          lastAns(app).answer!.dj,
          '$notice\n\nEy ! Salle 7 fergha lin lekher nhar.',
        );
        app.dispose();
      });
    }

    test('timeout → the student is told', () async {
      final never = Completer<LlmReply>();
      final (app, _) = await appWith((_) => never.future);
      app.llmTimeout = const Duration(milliseconds: 30);
      app.ask(offTopic);
      expect(app.chat.thinking, isTrue);
      await idle();
      expect(lastAns(app).answer!.dj, S.campyOccupe);
      expect(app.chat.thinking, isFalse);
      app.dispose();
    });

    test('the suggested-question chips → router, no model', () async {
      final (app, llm) = await appWith((_) => rep('general', 'x'));
      for (final q in S.chips) {
        app.ask(q, chip: true);
        await idle();
        expect(routerDj(app), isNot(S.fallback), reason: q);
      }
      expect(llm.calls, 0);
      app.dispose();
    });

    test('QUIZ and EKTEB never call the model', () async {
      final (app, llm) = await appWith((_) => rep('general', 'x'));
      app.raja3ni();
      app.submit(offTopic); // Derja check
      await idle();
      app.chat.cur!.phase = Phase.masked;
      app.chat.chat = Chat.ekteb;
      app.submit('une réponse');
      await idle();
      expect(llm.calls, 0);
      app.dispose();
    });

    test('"Nouvelle conversation" clears ASK, keeps the quiz round', () async {
      final (app, llm) = await appWith((_) => rep('general', 'Behi.'));
      app.raja3ni();
      app.wa9f();
      app.ask(offTopic);
      await idle();
      expect(app.chat.hasAsk, isTrue);
      app.newConversation();
      expect(app.chat.hasAsk, isFalse);
      expect(app.chat.thread.any((m) => m.t == 'q'), isTrue);
      app.ask('jdid');
      await idle();
      expect(llm.messages, [(role: 'student', text: 'jdid')]);
      app.dispose();
    });

    test('the fact pack: ≤ 60 facts, stable ids, nothing personal', () async {
      final (app, llm) = await appWith((_) => rep('general', 'Behi.'));
      app.ask(offTopic);
      await idle();
      final f = llm.facts;
      expect(f.length, lessThanOrEqualTo(60));
      expect(f.map((x) => x.id).toSet().length, f.length);
      final ids = f.map((x) => x.id).toSet();
      expect(
        ids.containsAll([
          'dec:now',
          'ex:algo',
          'ex:archi',
          'moi:cours:wd3s0',
          'ann:a1',
          'salle:Salle 7',
        ]),
        isTrue,
      );
      expect(ids.where((x) => x.startsWith('salle:Salle ')), isNotEmpty);
      final byId = {for (final x in f) x.id: x.text};
      expect(byId['ann:a1'], contains('[À CONFIRMER]'));
      expect(byId['ex:reseaux'], isNot(contains('⟦')));
      expect(f.any((x) => x.text.contains('Aziz')), isFalse);
      expect(
        f.firstWhere((x) => x.id == 'salle:Salle 7').toJson()['status'],
        'ok',
      );
      app.dispose();
    });

    test('each turn → campy_messages with kind, lang, accepted', () async {
      final cloud = FakeCloud()..up = true;
      final (app, _) = await appWith(
        (_) => rep('campus', 'Salle 7 fergha.', ['salle:Salle 7']),
        cloud: cloud,
      );
      app.ask(offTopic);
      await idle();
      final m = cloud.tables[CloudTables.messages]!.values.toList();
      expect(m.map((r) => r['role']), ['student', 'campy']);
      final meta = m.last['meta'] as Map;
      expect(meta['kind'], 'campus');
      expect(meta['lang'], 'aeb-Latn');
      expect(meta['accepted'], isTrue);
      expect(meta['fact_ids'], ['salle:Salle 7']);
      app.dispose();
    });
  });

  group('guard', () {
    late AppState app;
    setUp(() async => (app, _) = await appWith((_) => rep('refuse', 'x')));
    tearDown(() => app.dispose());

    GuardResult check(
      String text,
      List<String> ids, {
      String kind = 'campus',
      String lang = 'aeb-Latn',
      List<Fact> extra = const [],
      List<String> roomTexts = const [],
    }) => guardReply(
      rep(kind, text, ids, lang),
      [...app.factPack, ...extra],
      rooms: app.campus.roomIds,
      roomTexts: roomTexts,
      decisionRoom: app.decRoom,
      subjects: const ['Algorithmes II', 'Services des réseaux'],
    );

    const s4 = ['salle:Salle 4'], s7 = ['salle:Salle 7'];
    const s47 = ['salle:Salle 4', 'salle:Salle 7'];

    test('"Emchi l Salle 4, ma t5afch" → rejected', () {
      expect(
        check('Emchi l Salle 4, ma t5afch.', s4).reason,
        'salle pas libre',
      );
    });
    test('"Salle 4 fergha" citing the booked fact → rejected', () {
      expect(check('Salle 4 fergha.', s4).accepted, isFalse);
    });
    test('"Salle 4 mouch fergha, emchi l Salle 7" → accepted', () {
      expect(
        check('Salle 4 mouch fergha, emchi l Salle 7.', s47).reason,
        'ok',
      );
    });
    test('a negation elsewhere does not cover a room', () {
      expect(check('Emchi l Salle 4 taw. Ma t5afch.', s4).accepted, isFalse);
      expect(
        check('Salle 7 mouch libre, emchi l Salle 4.', s47).accepted,
        isFalse,
      );
    });
    test('en "Go to Salle 7, it\'s free" → accepted', () {
      expect(check("Go to Salle 7, it's free.", s7, lang: 'en').reason, 'ok');
    });
    test('en "Room 9 is free" → rejected', () {
      expect(
        check('Room 9 is free.', ['salle:Salle 7'], lang: 'en').accepted,
        isFalse,
      );
      expect(check('Room 99 is free.', s7, lang: 'en').reason, 'salle inconnue');
    });
    test('en "isn\'t free" negates', () {
      expect(
        check("Room 4 isn't free, go to Room 7.", s47, lang: 'en').reason,
        'ok',
      );
    });
    test('ar "القاعة ٩ فارغة" → rejected', () {
      expect(
        check('القاعة ٩ فارغة', ['salle:Salle 9'], lang: 'ar').accepted,
        isFalse,
      );
      expect(check('القاعة ٩ فارغة', s7, lang: 'ar').accepted, isFalse);
    });
    test('ar free room with Arabic words → accepted', () {
      expect(check('القاعة ٧ فارغة', s7, lang: 'ar').reason, 'ok');
      expect(
        check('القاعة ٤ محجوزة، اذهب إلى القاعة ٧', s47, lang: 'ar').reason,
        'ok',
      );
    });
    test('fr "Salle 4 est libre" citing réservée → rejected', () {
      expect(check('La Salle 4 est libre.', s4, lang: 'fr').accepted, isFalse);
    });
    test('fr "La Salle 4 est réservée, va en Salle 7" → accepted', () {
      expect(
        check(
          'La Salle 4 est réservée, va en Salle 7.',
          s47,
          lang: 'fr',
        ).reason,
        'ok',
      );
    });
    test('en "on December 9" with no such date cited → rejected', () {
      expect(
        check('Your exam is on December 9.', ['ex:algo'], lang: 'en').reason,
        'date',
      );
      expect(
        check('Your exam is on December 8.', ['ex:algo'], lang: 'en').reason,
        'ok',
      );
      expect(
        check('Your exam is on the 8th of January.', [
          'ex:algo',
        ], lang: 'en').reason,
        'date',
      );
      expect(
        check('You may study: December 8, 08:30.', [
          'ex:algo',
        ], lang: 'en').reason,
        'ok',
      );
    });
    test('"١٠:١٠" is checked as 10:10, in every writing', () {
      const f = [Fact('cours:x', 'cours', 'MER · Cr Algo · 10:10–11:40')];
      for (final t in ['١٠:١٠', '10h10', '10.10', '10 h 10', '10:10 am']) {
        expect(
          check('Cours à $t.', ['cours:x'], lang: 'fr', extra: f).reason,
          'ok',
          reason: t,
        );
      }
      for (final t in ['١٠:١٥', '10h15', '10:10 pm', '۹:۰۰']) {
        expect(
          check('Cours à $t.', ['cours:x'], lang: 'fr', extra: f).reason,
          'heure',
          reason: t,
        );
      }
    });
    test('"Inscription session S1 ouverte" citing ann:a1 → accepted', () {
      expect(
        roomsIn('session S1, semestre S1, S1', app.campus.roomIds).ids,
        isEmpty,
      );
      expect(check('Inscription session S1 ouverte.', ['ann:a1']).reason, 'ok');
    });
    test('"fi salle d\'info" names no room', () {
      final r = roomsIn(
        "A9ra fi salle d'info wala fi salle de cours.",
        app.campus.roomIds,
      );
      expect([r.ids, r.unknown], [isEmpty, isEmpty]);
      expect(roomsIn('Salle D', app.campus.roomIds).ids, {'Salle D'});
    });
    const tp = [
      Fact(
        'moi:cours:wd4s0',
        'cours',
        'JEU · TP JEE · 08:30–10:00 · B12',
      ),
    ];
    test('"fin 3andi TP ghodwa?" naming the confirmed B12 → accepted', () {
      expect(
        check(
          'Ghodwa 3andek TP JEE fi B12.',
          ['moi:cours:wd4s0'],
          extra: tp,
          roomTexts: ['B12'],
        ).reason,
        'ok',
      );
    });
    test('"B12 fergha, emchi a9ra" → rejected', () {
      expect(
        check(
          'B12 fergha, emchi a9ra.',
          ['moi:cours:wd4s0'],
          extra: tp,
          roomTexts: ['B12'],
        ).reason,
        'salle pas libre',
      );
    });
    test('a room code the student never confirmed → rejected', () {
      expect(
        check('Emchi l C05.', ['salle:Salle 7']).accepted,
        isFalse,
      );
    });
    test('"Salle 99" → rejected, campus and general', () {
      expect(check('Emchi l Salle 99.', s7).reason, 'salle inconnue');
      expect(
        check('Ija l Salle 99.', [], kind: 'general').reason,
        'salle inconnue',
      );
    });
    test('unsupported language + campus → rejected; general → fine', () {
      expect(check('Sala 7 está libre.', s7, lang: 'es').reason, 'langue');
      expect(
        check('Estudia un poco cada día.', [], kind: 'general', lang: 'es')
            .reason,
        'ok',
      );
    });
    test('general: no room, time or date', () {
      GuardResult g(String t) => check(t, [], kind: 'general');
      expect(g('Ebda b chwaya exercices, 2h kol nhar.').reason, 'ok');
      expect(g('Emchi l Salle 7.').reason, 'salle');
      expect(g('A9ra m3a 14:00.').reason, 'heure');
      expect(g("L'examen d'Algorithmes II le 8 décembre.").reason, 'date');
    });
    test('campus: unknown id, invented number, uncited subject', () {
      expect(check('Salle 7 fergha.', ['salle:Salle 99']).reason, 'fact_id');
      expect(check('Salle 7 fergha.', []).reason, 'fact_id');
      expect(check('Andek 9 annonces.', ['ann:a1']).reason, 'nombre');
      expect(check('Examen Algorithmes II.', ['ann:a1']).reason, 'matiere');
    });
    test('refuse: shown as is, at most 200 characters', () {
      expect(check('Ma najemch.', [], kind: 'refuse').accepted, isTrue);
      expect(check('x' * 201, [], kind: 'refuse').accepted, isFalse);
    });
    test('spellings normalise to the 26 ids', () {
      final r = roomsIn(
        'salle s7, INFO3, labo telecom2, Amphi, lp3, Salla B, room 8, '
        'classroom 1, مدرج, مخبر electro, القاعة ٥',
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
        'Salle 1',
        'Labo Electro',
        'Salle 5',
      });
      expect(r.unknown, isEmpty);
    });
  });
}
