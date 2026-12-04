import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/app.dart';

import '../fixtures/presets.dart';
import '../widget/contrast.dart';
import '../widget/harness.dart';

String _name((int, String, String) e) =>
    '${e.$1.toString().padLeft(2, '0')}_${e.$2.isEmpty ? 'base' : e.$2}';

void main() {
  for (final (set, list) in [('board', board), ('loop', loop)]) {
    testWidgets('golden $set 390×844', (t) async {
      final app = await pumpApp(t);
      for (final e in list) {
        showEntry(app, e);
        await t.pump();
        await settle(t);
        // every golden state: text contrast >= 4.5:1
        checkContrast(t, '$set ${_name(e)}');
        await expectLater(
          find.byType(App),
          matchesGoldenFile('goldens/$set/${_name(e)}.png'),
        );
      }
      await finish(t, app);
    });
  }
}
