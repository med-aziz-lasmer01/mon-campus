import 'package:flutter_test/flutter_test.dart';

import '../fixtures/presets.dart';
import 'harness.dart';

void main() {
  testWidgets('every board state renders at 390×844', (t) async {
    final app = await pumpApp(t);
    for (final e in board) {
      showEntry(app, e);
      await t.pump();
      await settle(t);
      expect(t.takeException(), isNull, reason: '${e.$1} ${e.$2}');
    }
    await finish(t, app);
  });
}
