// Every bottom sheet carries the drag handle (the small ink bar at its top).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:mon_campus/theme/tokens.dart';
import 'package:mon_campus/widgets/chrome.dart';

import '../fixtures/onboarding_states.dart';
import '../fixtures/presets.dart';
import '../fixtures/profiles.dart';
import 'harness.dart';

final handle = find.byWidgetPredicate(
  (w) =>
      w is Container &&
      w.constraints?.maxWidth == 36 &&
      w.constraints?.maxHeight == 5 &&
      (w.decoration as BoxDecoration?)?.color == K.ink,
);

void main() {
  testWidgets('registration sheets: import, course, exam, fills, erase', (
    t,
  ) async {
    final app = await pumpApp(t, profiles: MemProfiles());
    const sheets = [
      'doc-sheet', 'cours-sheet', 'cours-edit', 'cours-pending-sheet', //
      'exam-sheet', 'fill-room', 'fill-time', 'fill-date', 'erase',
    ];
    for (final v in sheets) {
      obEntry(app, v);
      if (v == 'erase') app.obErase();
      await t.pump();
      await settle(t);
      expect(find.byType(SheetBox), findsOneWidget, reason: v);
      expect(handle, findsOneWidget, reason: v);
    }
    await finish(t, app);
  });

  testWidgets('room sheet and Campy source sheet', (t) async {
    final app = await pumpApp(t);
    for (final e in [...board, ...loop]) {
      showEntry(app, e);
      await t.pump();
      await settle(t);
      final sheets = find.byType(SheetBox).evaluate().length;
      expect(handle.evaluate().length, sheets, reason: '${e.$1} ${e.$2}');
      if (e.$1 == 5) expect(sheets, 1, reason: 'the room sheet');
      if (e.$2 == 'src') expect(sheets, 1, reason: 'the source sheet');
    }
    await finish(t, app);
  });
}
