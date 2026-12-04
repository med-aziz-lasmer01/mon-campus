import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/notifications/reminders.dart';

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
}
