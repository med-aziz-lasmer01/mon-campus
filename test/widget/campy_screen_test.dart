// Campy is a normal chatbot: header, plain-text messages, composer and
// "Nouvelle conversation". No chip and no tool card, before or after an answer.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/llm_client.dart';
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

    await t.tap(find.text(S.nouvelleConversation));
    await settle(t);
    expect(find.textContaining('Ebda', findRichText: true), findsNothing);
    expectPlain(t, 'cleared');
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
