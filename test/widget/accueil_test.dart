// Accueil has no extra action button and no camera button; Capture stays a screen.
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  testWidgets('no extra button, no camera on Accueil', (t) async {
    final handle = t.ensureSemantics();
    final app = await pumpApp(t);
    app.goTo('now');
    await settle(t);
    expect(find.textContaining(RegExp(r'^Bon(jour|soir)')), findsOneWidget);
    expect(find.bySemanticsLabel('Capturer une page de cours'), findsNothing);
    app.cam();
    await settle(t);
    expect(app.screen, 8, reason: 'Capture is still there');
    await finish(t, app);
    handle.dispose();
  });
}
