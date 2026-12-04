import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mon_campus/data/sync.dart';

import '../helpers.dart';
import 'announce_test.dart' show FakeReminders;

Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('foreground sync: a new announcement → exactly 1 notification; '
      'paused → no runs; resume → a run', () async {
    final base = jsonDecode(
      File('assets/data/campus.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    var body = jsonEncode(base);
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response.bytes(utf8.encode(body), 200);
    });
    final r = FakeReminders();
    final app = await makeApp(
      reminders: r,
      sync: (repo) => CampusSync(
        repo,
        url: 'https://campus.test/campus.json',
        client: client,
      ),
      syncPeriod: const Duration(milliseconds: 60),
      syncDebounce: Duration.zero,
    );
    await wait(30);
    expect(r.announced, isEmpty, reason: 'first launch: marked as seen');

    // a 3rd announcement is published while the app is open
    final j = jsonDecode(body) as Map<String, dynamic>;
    (j['announcements'] as List).add({
      'id': 'a3',
      'kind': 'ADMIN',
      'at': '2026-12-02T10:00:00+01:00',
      'title': 'Résultats du DS publiés',
      'body': null,
    });
    body = jsonEncode(j);
    await wait(200); // ≥ 1 period
    expect(r.announced, ['a3'], reason: 'exactly one notification');
    expect(app.hasUnread, isTrue);

    app.lifecycle(AppLifecycleState.paused);
    await wait(20);
    final paused = requests;
    await wait(200);
    expect(requests, paused, reason: 'no runs while paused');

    app.lifecycle(AppLifecycleState.resumed);
    await wait(20);
    expect(requests, greaterThan(paused), reason: 'resume → a run');
    expect(r.announced, ['a3']);
    app.dispose();
  });
}
