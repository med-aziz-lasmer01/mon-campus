import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/notifications/reminders.dart';

import 'harness.dart';

class ExactReminders extends NoReminders {
  ExactReminders(this.exact);
  final bool exact;
  int opened = 0;
  @override
  Future<bool> exactAllowed() async => exact;
  @override
  Future<void> openExactSettings() async => opened++;
}

void main() {
  for (final exact in [false, true]) {
    testWidgets('Infos · exact alarms ${exact ? 'allowed' : 'refused'}', (
      t,
    ) async {
      final r = ExactReminders(exact);
      final app = await pumpApp(t, reminders: r);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      app.show(6, anim: false);
      await t.pump();
      await settle(t);
      expect(find.text(S.rappelsApprox), exact ? findsNothing : findsOneWidget);
      expect(r.opened, 0, reason: 'never opened automatically');
      if (!exact) {
        await t.tap(find.text(S.autoriserExact));
        await t.pump();
        expect(r.opened, 1, reason: 'opened only on tap');
      }
      await finish(t, app);
    });
  }
}
