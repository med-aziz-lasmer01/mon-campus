import 'package:flutter_test/flutter_test.dart';

import '../flows.dart';
import 'harness.dart';

void main() {
  testWidgets('§11 flow by taps (FixedClock, Wed 2 Dec 2026 11:30)', (t) async {
    final app = await pumpApp(t);
    await runFlow(t, app);
    await finish(t, app);
  });
}
