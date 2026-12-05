import 'package:flutter_test/flutter_test.dart';

import '../fixtures/profiles.dart';
import '../flows.dart';
import '../helpers.dart';
import 'harness.dart';

void main() {
  testWidgets('§11 flow by taps (FixedClock, Wed 2 Dec 2026 11:30)', (t) async {
    // a trou at 11:30: the revision decision is on the card
    final app = await pumpApp(
      t,
      campusJson: unpublishedCampus,
      profiles: MemProfiles(azizTrou()),
    );
    await runFlow(t, app);
    await finish(t, app);
  });
}
