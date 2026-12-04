import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/data/sync.dart';
import 'package:mon_campus/notifications/background.dart';
import 'package:mon_campus/notifications/reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

class FakeReminders extends NoReminders {
  final announced = <String>[];
  @override
  Future<void> announce(Announcement a) async => announced.add(a.id);
}

Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  test('first launch: no notification; a new id: 1 notification + badge; '
      'opening Infos clears the badge', () async {
    final r = FakeReminders();
    final app = await makeApp(reminders: r);
    await idle();
    expect(r.announced, isEmpty);
    expect(app.user.notifiedIds, {'a1', 'a2'});

    // opening Infos once clears the existing unread badge
    app.show(6);
    expect(app.hasUnread, isFalse);

    // a sync brings a new announcement
    final j = jsonDecode(
      File('assets/data/campus.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    (j['announcements'] as List).add({
      'id': 'a3',
      'kind': 'ADMIN',
      'at': '2026-12-02T10:00:00+01:00',
      'title': 'Salle 7 fermée demain',
      'body': null,
    });
    await (app.campusRepo as FileCampusRepository).applyJson(jsonEncode(j));
    await app.dataChanged();
    expect(r.announced, ['a3']);
    expect(app.hasUnread, isTrue);
    await app.dataChanged();
    expect(r.announced, ['a3'], reason: 'notified once');
    app.show(6);
    expect(app.hasUnread, isFalse);
    app.dispose();
  });

  test('app closed: a new announcement is notified once, never twice', () async {
    final j = jsonDecode(
      File('assets/data/campus.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    (j['announcements'] as List).add({
      'id': 'a3',
      'kind': 'ADMIN',
      'at': '2026-12-02T10:00:00+01:00',
      'title': 'Salle 7 fermee demain',
      'body': null,
    });
    Future<FakeReminders> run(Map<String, Object> prefs) async {
      SharedPreferences.setMockInitialValues(prefs);
      final repo = FileCampusRepository(
        bundled: () async => File('assets/data/campus.json').readAsString(),
      );
      final r = FakeReminders();
      for (var i = 0; i < 2; i++) {
        await checkAnnouncements(
          campus: repo,
          sync: CampusSync(
            repo,
            url: 'https://exemple.test/campus.json',
            client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode(j)), 200)),
          ),
          reminders: r,
        );
      }
      return r;
    }

    String user(bool notif) => jsonEncode({
      'notif': notif,
      'notified': ['a1', 'a2'],
      'read': <String>[],
    });
    expect((await run({'mc.user.v1': user(true)})).announced, ['a3']);
    expect((await run({'mc.user.v1': user(false)})).announced, isEmpty);
    expect((await run({})).announced, isEmpty, reason: 'never launched');
  });
}
