import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/widgets/motion.dart';

import 'harness.dart';

void main() {
  testWidgets('entrance animations replay on every screen change', (t) async {
    final app = await pumpApp(t);
    app.show(4);
    await t.pump();
    await settle(t);
    final afterCours = Enter.debugStarts;
    app.show(5);
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(Enter.debugStarts, greaterThan(afterCours));
    expect(t.hasRunningAnimations, isTrue);
    final afterSalles = Enter.debugStarts;
    app.show(4);
    await t.pump();
    expect(Enter.debugStarts, greaterThan(afterSalles));
    await finish(t, app);
  });

  testWidgets('system "disable animations": no motion', (t) async {
    final app = await pumpApp(t);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pump();
    final before = Enter.debugStarts;
    app.show(4);
    await t.pump();
    app.show(5);
    await t.pump();
    expect(Enter.debugStarts, before);
    await finish(t, app);
  });
}
