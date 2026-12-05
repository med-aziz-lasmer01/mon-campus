// Refresh: every screen can be pulled down from the top; a relevé of another
// student reaches the screen through Realtime without a restart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Offset, SingleChildScrollView;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mon_campus/data/sync.dart';
import 'package:mon_campus/logic/status.dart';

import '../fixed_clock.dart';
import '../helpers.dart';
import '../unit/cloud_test.dart' show FakeCloud;
import 'harness.dart';

void main() {
  testWidgets('pulling down from the top refreshes every screen', (t) async {
    var requests = 0;
    final body = File('assets/data/campus.json').readAsStringSync();
    final client = MockClient((_) async {
      requests++;
      return http.Response.bytes(utf8.encode(body), 200);
    });
    final app = await pumpApp(
      t,
      sync: (repo) =>
          CampusSync(repo, url: 'https://campus.test/c.json', client: client),
    );
    // 1 Accueil · 2 Maintenant · 4 Cours · 5 Salles · 6 Infos · 7 Campy ·
    // 12 Matières
    for (final n in [1, 2, 4, 5, 6, 7, 12]) {
      app.show(n, anim: false);
      await t.pump();
      await settle(t);
      final before = requests;
      await t.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 320),
      );
      await t.pump(const Duration(milliseconds: 300));
      await settle(t);
      expect(requests, greaterThan(before), reason: 'screen $n');
    }
    expect(app.refreshedAt, isNotNull);
    await finish(t, app);
  });

  test("Realtime: another student's relevé shows without a restart", () async {
    final cloud = FakeCloud()..up = true;
    final app = await makeApp(
      cloud: cloud,
      clock: FixedClock(DateTime(2026, 12, 5, 10, 0)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    app.show(2, anim: false);
    await app.refreshCrowd(force: true);
    expect(app.crowd, isEmpty);
    // the other phone marks Salle 7 occupied
    cloud.shared.add({
      'owner': 'other',
      'local_id': 'o1',
      'room': 'Salle 7',
      'day': '2026-12-05',
      'slot': 0,
      'state': 'occupied',
      'at': '2026-12-05T09:58:00+01:00',
    });
    cloud.relevesLive.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(app.crowd, hasLength(1));
    expect(app.st.status('Salle 7', app.now), RoomStatus.occ);
    app.dispose();
  });

  test('refresh(): one run at a time, stamps the time, toast', () async {
    final app = await makeApp();
    final a = app.refresh();
    final b = app.refresh(); // ignored: already running
    await Future.wait([a, b]);
    expect(app.refreshing, isFalse);
    expect(app.refreshedAt, isNotNull);
    expect(app.toast?.msg, startsWith('Actualisé'));
    app.dispose();
  });
}
