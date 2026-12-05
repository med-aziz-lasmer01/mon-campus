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
      // Campy and Matières hold nothing remote: they only must not get stuck
      n == 7 || n == 12
          ? expect(requests, before, reason: 'screen $n')
          : expect(requests, greaterThan(before), reason: 'screen $n');
      expect(app.refreshing, isFalse, reason: 'screen $n is not stuck');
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

  test('refresh(): one run at a time, never stuck, stamps the time', () async {
    final app = await makeApp();
    final a = app.refresh();
    final b = app.refresh(); // ignored: already running
    await Future.wait([a, b]);
    expect(app.refreshing, isFalse);
    expect(app.refreshedAt, isNotNull);
    app.dispose();
  });

  test('a slow network: the spinner stops after the cap, cached data stays',
      () async {
    final body = File('assets/data/campus.json').readAsStringSync();
    final client = MockClient((_) async {
      await Future<void>.delayed(const Duration(seconds: 9));
      return http.Response.bytes(utf8.encode(body), 200);
    });
    final app = await makeApp(
      sync: (repo) =>
          CampusSync(repo, url: 'https://campus.test/c.json', client: client),
      syncPeriod: const Duration(hours: 1),
    );
    app.show(6, anim: false);
    final sw = Stopwatch()..start();
    await app.refresh();
    expect(app.refreshing, isFalse);
    expect(sw.elapsed, lessThan(const Duration(seconds: 7)));
    expect(app.campus.announcements, isNotEmpty); // the cached copy
    app.dispose();
  });

  test('only what changed is downloaded: the ETag, then the same body', () async {
    final body = File('assets/data/campus.json').readAsStringSync();
    final sent = <String?>[];
    final client = MockClient((req) async {
      sent.add(req.headers['If-None-Match']);
      return req.headers['If-None-Match'] == 'v1'
          ? http.Response('', 304)
          : http.Response.bytes(
              utf8.encode(body),
              200,
              headers: {'etag': 'v1'},
            );
    });
    final app = await makeApp(
      sync: (repo) =>
          CampusSync(repo, url: 'https://campus.test/c.json', client: client),
      syncPeriod: const Duration(hours: 1),
    );
    await app.runSync();
    await app.runSync();
    expect(sent.where((x) => x == 'v1'), isNotEmpty, reason: '304 asked for');
    app.dispose();
  });
}
