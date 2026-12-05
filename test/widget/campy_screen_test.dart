// Campy is a normal chatbot: header, plain-text messages, composer and
// "Nouvelle conversation". No chip and no tool card, before or after an answer.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/llm_client.dart';
import 'package:mon_campus/data/db_campus.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/widgets/basics.dart';
import 'package:mon_campus/widgets/campy_bits.dart';

import '../unit/llm_test.dart' show FakeLlm;
import 'harness.dart';

/// Nothing chip-like, no tool card, no answer button.
void expectPlain(WidgetTester t, String where) {
  expect(find.byType(ChipBtn), findsNothing, reason: where);
  expect(find.byType(NoteCard), findsNothing, reason: where);
  for (final s in [
    'Outil',
    'Campy IA ·',
    'Rivezli',
    'RIVEZLI',
    'Wyn n3adi taw',
    'Chnowa 3andi lyoum',
    'Wa9tech el devoir',
    'VOIR LES',
    'Zid fasserli',
  ]) {
    expect(find.textContaining(s), findsNothing, reason: '$where: $s');
  }
}

void main() {
  testWidgets('zero chips before and after every kind of answer', (t) async {
    var reply = const LlmReply(kind: 'general', text: 'Ebda b les bases.');
    final llm = FakeLlm((_) => reply);
    final app = await pumpApp(t, llm: llm);
    app.goTo('7');
    await t.pump();
    await settle(t);
    expect(find.byType(CampyAvatar), findsOneWidget, reason: 'header only');
    expect(find.text(S.nouvelleConversation), findsNothing);
    expectPlain(t, 'empty');

    app.ask('kifeh net3allem java?');
    await settle(t);
    expect(find.text('Ebda b les bases.', findRichText: true), findsOneWidget);
    expectPlain(t, 'general');

    // a campus reply with follow-ups and an action: text only
    reply = LlmReply.fromJson({
      'kind': 'campus',
      'lang': 'aeb-Latn',
      'text': 'Emchi l Salle 7, fergha.',
      'fact_ids': ['salle:Salle 7'],
      'suggest': ['Zid fasserli'],
      'action': {'type': 'go_room', 'value': 'Salle 7'},
    });
    app.ask('wyn nemchi?');
    await settle(t);
    expect(
      find.text('Emchi l Salle 7, fergha.', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining("J'Y VAIS"), findsNothing);
    expectPlain(t, 'campus');

    // a router answer (the model failed): its lines, as text
    reply = LlmReply.fail('quota');
    app.ask("wa9tech l'examen mta3 algo");
    await settle(t);
    expect(find.textContaining(S.campyLimite, findRichText: true), findsOne);
    expect(
      find.textContaining('Algorithmes II', findRichText: true),
      findsOneWidget,
    );
    expectPlain(t, 'router');

    // no link under the chat: the conversations are in the left drawer
    expect(find.text(S.nouvelleConversation), findsNothing);
    await t.tap(find.byKey(const ValueKey('campy-menu')));
    await settle(t);
    expect(find.text(S.recents.toUpperCase()), findsOneWidget);
    await t.tap(find.text(S.nouvelleConversation.toUpperCase()));
    await settle(t);
    expect(find.textContaining('Ebda', findRichText: true), findsNothing);
    expectPlain(t, 'cleared');
    await finish(t, app);
  });

  testWidgets('drawer: opens, closes outside; MC Campy goes to Accueil', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    final app = await pumpApp(t, size: const Size(360, 640));
    app.goTo('7');
    await t.pump();
    app.ask('Quelle salle est libre à 11:50 ?');
    await settle(t);
    await t.tap(find.byKey(const ValueKey('campy-menu')));
    await settle(t);
    expect(app.campySheet, 'history');
    expect(find.text('Aziz · SI2-Gr1'), findsOneWidget);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await t.tapAt(const Offset(350, 300)); // outside the panel
    await settle(t);
    expect(app.campySheet, isNull);
    // Android back closes the drawer first, the app stays
    await t.tap(find.byKey(const ValueKey('campy-menu')));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect([app.campySheet, app.screen], [null, 7]);
    await t.tap(find.byKey(const ValueKey('campy-home')));
    await settle(t);
    expect(app.screen, anyOf(2, 3, 9));
    await finish(t, app);
    handle.dispose();
  });

  testWidgets('an announcement: tap opens its post, swipe left removes it', (
    t,
  ) async {
    final app = await pumpApp(
      t,
      campusJson: () async => campusFromDb(
        File('assets/data/campus.json').readAsStringSync(),
        (
          groupes: [],
          salles: [],
          seances: [],
          examens: [],
          annonces: [
            {
              'id': 'n1',
              'ref': 'n1',
              'titre': 'Journée portes ouvertes',
              'texte': 'Samedi à 10 h',
              'categorie': 'Événement',
              'cible': null,
              'date': '2026-12-02T08:00:00+00:00',
              'source_url': 'https://facebook.com/post/1',
            },
          ],
        ),
      ),
    );
    final opened = <Uri>[];
    app.openUrl = (u) async {
      opened.add(u);
      return true;
    };
    app.show(6);
    await settle(t);
    await t.tap(find.text('Journée portes ouvertes').last);
    await settle(t);
    expect(opened.single.toString(), 'https://facebook.com/post/1');
    await t.drag(
      find.byKey(const ValueKey('ann-n1')),
      const Offset(-420, 0),
    );
    await settle(t);
    expect(app.annsSorted, isEmpty);
    expect(app.campus.announcements, hasLength(1)); // local only
    await finish(t, app);
  });

  testWidgets('sign in: the eye shows and hides the password', (t) async {
    final app = await pumpApp(t, size: const Size(360, 640));
    app.openAuth();
    await settle(t);
    bool hidden() => t
        .widgetList<EditableText>(find.byType(EditableText))
        .any((e) => e.obscureText);
    expect(hidden(), isTrue);
    await t.tap(find.byKey(const ValueKey('auth-eye')));
    await settle(t);
    expect(hidden(), isFalse);
    await t.tap(find.byKey(const ValueKey('auth-eye')));
    await settle(t);
    expect(hidden(), isTrue);
    expect(find.text(S.nomComplet.toUpperCase()), findsOneWidget);
    expect(t.takeException(), isNull);
    await finish(t, app);
  });

  testWidgets('an Arabic reply reads right to left', (t) async {
    final llm = FakeLlm(
      (_) => const LlmReply(kind: 'general', text: 'راجع كل يوم.', lang: 'ar'),
    );
    final app = await pumpApp(t, llm: llm);
    app.goTo('7');
    await t.pump();
    app.ask('kifech?');
    await settle(t);
    final arabic = find.text('راجع كل يوم.', findRichText: true);
    expect(Directionality.of(t.element(arabic.first)), TextDirection.rtl);
    await finish(t, app);
  });
}
