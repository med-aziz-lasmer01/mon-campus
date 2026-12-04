// The keyboard never hides what the student types: composer, Ekteb answer
// field and onboarding fields stay above it, the send button is tappable.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/logic/chat_engine.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/presets.dart';
import 'harness.dart';

const _kb = 300.0; // logical px of a phone keyboard
const _h = 844.0;

Future<void> openKeyboard(WidgetTester t) async {
  t.view.viewInsets = const FakeViewPadding(bottom: _kb * 3); // DPR 3
  addTearDown(t.view.resetViewInsets);
  await t.pump();
  await settle(t);
}

void expectAboveKeyboard(WidgetTester t, Finder f, String what) {
  expect(f, findsOneWidget, reason: what);
  final r = t.getRect(f);
  expect(r.bottom, lessThanOrEqualTo(_h - _kb), reason: '$what above keys');
  expect(r.top, greaterThanOrEqualTo(0), reason: '$what on screen');
}

void main() {
  testWidgets('Campy: composer + send above the keyboard; latest message '
      'in view', (t) async {
    final app = await pumpApp(t);
    app.goTo('7');
    await t.pump();
    await settle(t);
    for (var i = 0; i < 4; i++) {
      app.ask('chnowa 3andi lyoum?');
      await settle(t);
    }
    await t.tap(find.byKey(const ValueKey('composer-field')));
    await openKeyboard(t);
    final field = find.byKey(const ValueKey('composer-field'));
    expectAboveKeyboard(t, field, 'composer');
    final send = find.bySemanticsLabel(S.envoyer);
    expectAboveKeyboard(t, send.last, 'send button');
    // the last Campy answer is visible above the composer
    final last = find
        .textContaining('Lyoum kmelt.', findRichText: true)
        .last;
    expect(t.getRect(last).bottom, lessThanOrEqualTo(t.getRect(field).top));
    // typing + send works with the keyboard open
    await t.enterText(find.byType(EditableText), 'aslema');
    await t.pump();
    expect(find.text('aslema'), findsOneWidget);
    await t.tap(send.last);
    await settle(t);
    expect(app.chat.thread.where((m) => m.text == 'aslema'), isNotEmpty);
    await finish(t, app);
  });

  testWidgets('Ekteb: the answer field and CORRIGER stay above the keyboard', (
    t,
  ) async {
    final app = await pumpApp(t);
    showEntry(app, board.firstWhere((e) => e.$2 == 'q1e'));
    await t.pump();
    await settle(t);
    expect(app.chat.chat, Chat.ekteb);
    await openKeyboard(t);
    expectAboveKeyboard(
      t,
      find.byKey(const ValueKey('composer-field')),
      'Ekteb field',
    );
    final corriger = find.text(S.corriger.toUpperCase());
    expectAboveKeyboard(t, corriger, 'CORRIGER');
    expect(corriger.hitTestable(), findsOneWidget);
    await finish(t, app);
  });

  testWidgets('Onboarding: the prénom field stays above the keyboard', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.ob = null;
    app.startOnboarding();
    app.show(10, anim: false);
    await t.pump();
    await settle(t);
    await t.tap(find.byType(EditableText).first);
    await openKeyboard(t);
    expectAboveKeyboard(t, find.byType(EditableText).first, 'prénom');
    await finish(t, app);
  });
}
