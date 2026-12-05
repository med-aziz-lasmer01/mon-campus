// Phase 4: the phone registers its class for the server push.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/notifications/push.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';

class FakePush implements Push {
  final calls = <(String?, bool)>[];
  int off = 0;
  @override
  Future<bool> register(String? groupe, {required bool annonces}) async {
    calls.add((groupe, annonces));
    return true;
  }

  @override
  Future<void> unregister() async => off++;
}

void main() {
  test('the class is registered once; the switch and erasing follow', () async {
    final push = FakePush();
    final app = await makeApp(
      push: push,
      profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
    );
    await app.dataChanged();
    await app.dataChanged();
    expect(push.calls, [('SI2-Gr1', true)]);
    app.notif();
    await Future<void>.delayed(Duration.zero);
    expect(push.calls.last, ('SI2-Gr1', false));
    app.mesDonnees();
    await app.obEraseConfirm();
    expect(push.off, 1);
    app.dispose();
  });

  test('a class that is not published gets the announcements only', () async {
    final push = FakePush();
    final app = await makeApp(
      push: push,
      profiles: MemProfiles(profileOf('Sana', 'Autre classe')),
    );
    await app.dataChanged();
    expect(push.calls, [(null, true)]);
    app.dispose();
  });
}
