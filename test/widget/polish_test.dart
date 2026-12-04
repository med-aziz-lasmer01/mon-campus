// UI rules: Infos without the mock lock screen, "ligne n" in Capture, the exam
// chip, flat un-rotated relevé buttons, one giant stamp per screen, colours.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/theme/tokens.dart';
import 'package:mon_campus/widgets/stamp.dart';

import '../fixtures/presets.dart';
import 'harness.dart';

void main() {
  testWidgets('Infos has no lock-screen block; "Nouveau" on the unread card', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.show(6);
    await settle(t);
    expect(find.text(F.hm(app.now.min)), findsNothing, reason: 'big clock');
    expect(find.text(F.dayLong(app.today)), findsNothing);
    expect(find.text(S.nouveau.toUpperCase()), findsOneWidget);
    expect(find.text(S.annNotif), findsOneWidget);
    await finish(t, app);
  });

  testWidgets('Capture shows "ligne 6", never "l.6"', (t) async {
    expect(Tpl.ln(6), 'ligne 6');
    final app = await pumpApp(t);
    app.cam();
    app.shoot();
    await settle(t);
    expect(find.textContaining('l.6'), findsNothing);
    await finish(t, app);
  });

  testWidgets('exam chip: "Capture une page" when the count is 0', (t) async {
    final app = await pumpApp(t);
    final mat = app.nearestExam!.mat;
    expect(app.pagesOf(mat), 0);
    app.show(2, anim: false);
    await settle(t);
    expect(find.text(S.captureUnePage), findsOneWidget);
    app.user.pageCounts[mat] = 3;
    app.show(4, anim: false);
    await t.pump();
    app.show(2, anim: false);
    await settle(t);
    expect(find.text(F.pages(3)), findsOneWidget);
    expect(find.text(S.captureUnePage), findsNothing);
    await finish(t, app);
  });

  testWidgets('relevé buttons are not rotated; a small stamp after a tap', (
    t,
  ) async {
    final app = await pumpApp(t);
    app.show(5);
    await settle(t);
    final label = find.text(S.libreMaintenant);
    expect(label, findsOneWidget);
    expect(
      find.ancestor(of: label, matching: find.byType(Stamp)),
      findsNothing,
    );
    expect(find.textContaining('RELEVÉ · '), findsNothing);
    app.releve(app.selRoom!, true);
    await settle(t);
    expect(find.text('RELEVÉ · 11:30'), findsOneWidget);
    await finish(t, app);
  });

  testWidgets('at most one giant stamp per screen', (t) async {
    final app = await pumpApp(t);
    for (final e in [...board, ...loop]) {
      showEntry(app, e);
      await t.pump();
      await settle(t);
      final giant = t
          .widgetList<Stamp>(find.byType(Stamp))
          .where((s) => s.fontSize >= 40);
      expect(giant.length, lessThanOrEqualTo(1), reason: '${e.$1} ${e.$2}');
    }
    await finish(t, app);
  });

  testWidgets('full green: only the recommended room in Salles', (t) async {
    final app = await pumpApp(t);
    app.show(5);
    await settle(t);
    final greens = find.byWidgetPredicate(
      (w) =>
          w is AnimatedContainer &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).color == K.green,
    );
    expect(greens, findsOneWidget);
    await finish(t, app);
  });
}
