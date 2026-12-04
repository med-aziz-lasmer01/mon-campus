// Campy screen: the MC avatar, the question chips with Rivezli, labels of a
// model answer, Arabic right to left, follow-up chips, "Nouvelle conversation".
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:mon_campus/ai/llm_client.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/widgets/campy_bits.dart';

import '../unit/llm_test.dart' show FakeLlm;
import 'harness.dart';

void main() {
  testWidgets('chips beside Rivezli; avatar in the header and by answers', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.goTo('7');
    await t.pump();
    await settle(t);
    for (final c in S.chips) {
      expect(find.text(c), findsOneWidget, reason: c);
    }
    expect(find.byType(CampyAvatar), findsOneWidget, reason: 'header');
    expect(find.text(S.campySub), findsOneWidget);
    expect(find.text(S.nouvelleConversation), findsNothing);

    await t.tap(find.text(S.chips[2]));
    await settle(t);
    expect(find.textContaining('Salle 7 fergha'), findsOneWidget);
    expect(find.byType(CampyAvatar), findsNWidgets(2), reason: 'header + 1');

    await t.tap(find.text(S.nouvelleConversation));
    await settle(t);
    expect(find.textContaining('Salle 7 fergha'), findsNothing);
    await finish(t, app);
  });

  testWidgets('model answers: label, follow-ups, Arabic right to left', (
    t,
  ) async {
    var reply = const LlmReply(
      kind: 'general',
      text: 'Ebda b les bases.',
      suggest: ['Zid fasserli'],
    );
    final llm = FakeLlm((_) => reply);
    final app = await pumpApp(t, llm: llm);
    app.goTo('7');
    await t.pump();
    app.ask('kifeh net3allem java?');
    await settle(t);
    expect(find.text(S.campyIaGeneral), findsOneWidget);
    expect(find.text('Zid fasserli'), findsOneWidget);

    reply = const LlmReply(kind: 'general', text: 'راجع كل يوم.', lang: 'ar');
    await t.tap(find.text('Zid fasserli'));
    await settle(t);
    expect(llm.calls, 2);
    final arabic = t
        .widgetList<RichText>(find.byType(RichText))
        .where((w) => w.text.toPlainText() == 'راجع كل يوم.');
    expect(arabic.single.textDirection, TextDirection.rtl);

    reply = const LlmReply(kind: 'refuse', text: 'Ma n7kich 3al sport.');
    app.ask('chkoun rbe7 el match?');
    await settle(t);
    expect(find.text(S.campyIaGeneral), findsNWidgets(2), reason: 'not refuse');
    await finish(t, app);
  });
}
