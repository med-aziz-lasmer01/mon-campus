// Campy screen: messages + composer only, the MC avatar, no suggestion chips.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/widgets/campy_bits.dart';

import 'harness.dart';

const _chips = [
  'Wa9tech el devoir ?',
  'Chnowa 3andi lyoum ?',
  'Fama salle fergha taw ?',
];

void main() {
  testWidgets('no chips anywhere; avatar in the header and beside answers', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.goTo('7');
    await t.pump();
    await settle(t);
    for (final c in _chips) {
      expect(find.text(c), findsNothing, reason: 'empty state: $c');
    }
    expect(find.byType(CampyAvatar), findsOneWidget, reason: 'header');
    expect(find.text(S.rivezli.toUpperCase()), findsWidgets);

    // "Ma na3rafch" fallback: no chips under it
    app.ask('chkoun rbe7 el match');
    await settle(t);
    expect(find.textContaining('Ma na3rafch'), findsOneWidget);
    for (final c in _chips) {
      expect(find.text(c), findsNothing, reason: 'fallback: $c');
    }
    // greeting reply: no chips either
    app.ask('aslema');
    await settle(t);
    expect(find.text('Aslema! Chnowa t7eb ta3ref 3al campus?'), findsOneWidget);
    for (final c in _chips) {
      expect(find.text(c), findsNothing, reason: 'greeting: $c');
    }
    expect(find.byType(CampyAvatar), findsNWidgets(3), reason: 'header + 2');
    await finish(t, app);
  });
}
