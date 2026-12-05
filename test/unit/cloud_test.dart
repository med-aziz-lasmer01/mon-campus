import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/cloud_repository.dart';
import 'package:mon_campus/data/supabase_cloud_repository.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';

/// In-memory backend: rows keyed like the server's conflict keys.
class FakeCloud implements CloudRepository {
  final deletedConversations = <String>[];
  final relevesLive = StreamController<void>.broadcast();
  @override
  Stream<void> get releveChanges => relevesLive.stream;
  final campusLive = StreamController<void>.broadcast();
  @override
  Stream<void> get campusChanges => campusLive.stream;
  @override
  Future<void> deleteConversation(String id) async =>
      deletedConversations.add(id);
  bool up = false;

  /// The server refuses anonymous sign-in (e.g. provider disabled).
  bool refuse = false;
  CloudLink _link = CloudLink.offline;
  @override
  CloudLink get link => _uid != null ? CloudLink.connected : _link;
  String? _uid;
  int upserts = 0;
  final tables = <String, Map<String, Map<String, dynamic>>>{};
  final files = <String>[];
  final _net = StreamController<bool>.broadcast();

  void goOnline() {
    up = true;
    _net.add(true);
  }

  void _check() {
    if (!up) throw const SocketException('hors ligne');
  }

  @override
  bool get enabled => true;
  @override
  String? get uid => _uid;
  @override
  Future<bool> signIn() async {
    if (!up) return false;
    if (refuse) {
      _link = CloudLink.refused;
      return false;
    }
    _uid ??= '7f3c0000-0000-4000-8000-000000000001';
    return true;
  }

  @override
  Future<void> upsertRow(String table, Map<String, dynamic> row) async {
    _check();
    upserts++;
    final k = table == CloudTables.profiles
        ? row['id'] as String
        : '${row['owner']}|${row['local_id']}';
    tables.putIfAbsent(table, () => {})[k] = row;
  }

  @override
  Future<void> uploadFile(String path, String localPath, String mime) async {
    _check();
    files.add(path);
  }

  @override
  Future<List<Map<String, dynamic>>> rows(String table) async {
    _check();
    return [...?tables[table]?.values];
  }

  @override
  Future<void> eraseAll() async {
    tables.clear();
    files.clear();
  }

  /// Rows of other students, visible through the shared read policy.
  final shared = <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> relevesOf(String day, int slot) async {
    _check();
    return [
      for (final r in [...?tables[CloudTables.releves]?.values, ...shared])
        if (r['day'] == day && r['slot'] == slot) r,
    ];
  }

  @override
  Stream<bool> get online => _net.stream;
}

Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  test('two sign-ins at once → one attempt (one anonymous account)', () async {
    final flight = SingleFlight<int>();
    var calls = 0;
    Future<int> signUp() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return ++calls;
    }

    final both = await Future.wait([flight.run(signUp), flight.run(signUp)]);
    expect(both, [1, 1]);
    expect(await flight.run(signUp), 2, reason: 'a later call tries again');
  });

  test('no config → NoCloud: the app behaves as before', () async {
    expect(SupabaseCloudRepository.configured, isFalse);
    final app = await makeApp();
    expect(app.cloud, isA<NoCloud>());
    app.releve('Salle 7', true);
    expect(app.outbox.pending, 0);
    expect(app.cloudLine, S.cloudOff);
    app.dispose();
  });

  test('offline save → queued; back online → uploaded once', () async {
    final cloud = FakeCloud();
    final app = await makeApp(cloud: cloud);
    await idle();
    app.releve('Salle 7', true);
    await idle();
    expect(app.user.releves, hasLength(1), reason: 'saved locally first');
    expect(app.outbox.pending, 1);
    expect(app.cloudLine, 'En attente de réseau · 1 élément');
    cloud.goOnline();
    await idle();
    expect(app.outbox.pending, 0);
    final rows = cloud.tables[CloudTables.releves]!.values.toList();
    expect(rows, hasLength(1));
    expect(rows.single['owner'], cloud.uid);
    expect(rows.single['local_id'], app.user.releves.single.id);
    expect(
      [rows.single['room'], rows.single['state'], rows.single['slot']],
      ['Salle 7', 'free', 1],
    );
    expect(app.cloudLine, 'Sauvegardé dans le cloud · 11:30');
    final n = cloud.upserts;
    await app.outbox.flush();
    expect(cloud.upserts, n, reason: 'nothing left to send');
    app.dispose();
  });

  test('the same local_id uploaded twice → one row', () async {
    final cloud = FakeCloud()..up = true;
    final app = await makeApp(cloud: cloud);
    const row = {
      'local_id': 'same-id',
      'room': 'Salle 8',
      'day': '2026-12-02',
      'slot': 1,
      'state': 'occupied',
      'at': '2026-12-02T11:30:00+01:00',
    };
    app.outbox.add(CloudTables.releves, row);
    await idle();
    app.outbox.add(CloudTables.releves, row);
    await idle();
    expect(cloud.upserts, 2);
    expect(cloud.tables[CloudTables.releves], hasLength(1));
    app.dispose();
  });

  test(
    'restore merges by local_id, never overwrites newer local items',
    () async {
      final cloud = FakeCloud()..up = true;
      final app = await makeApp(cloud: cloud);
      app.releve('Salle 7', true);
      await idle();
      final mine = app.user.releves.single;
      final uid = cloud.uid!;
      // the cloud copy of my relevé was changed elsewhere: local wins
      cloud.tables[CloudTables.releves]!['$uid|${mine.id}']!['state'] =
          'occupied';
      cloud.tables[CloudTables.releves]!['$uid|cloud-1'] = {
        'owner': uid,
        'local_id': 'cloud-1',
        'room': 'Salle 2',
        'day': '2026-12-02',
        'slot': 1,
        'state': 'free',
        'at': '2026-12-02T10:45:00+01:00',
      };
      // an older profile in the cloud never replaces the local one
      cloud.tables[CloudTables.profiles] = {
        uid: {
          'id': uid,
          'data': profileOf('Aziz', 'TIC3').toJson()
            ..['updatedAt'] = '2026-11-01T09:00:00',
        },
      };
      await app.cloudRestore();
      expect(app.user.releves.map((r) => r.id), [mine.id, 'cloud-1']);
      expect(app.user.releves.first.free, isTrue, reason: 'local kept');
      expect(app.user.releves.last.room, 'Salle 2');
      expect(app.profile.group, 'SI2-Gr1');
      app.dispose();
    },
  );

  test('Capture photo → storage path starts with the uid', () async {
    final cloud = FakeCloud()..up = true;
    final app = await makeApp(cloud: cloud);
    app.cam();
    await app.shoot();
    app.capok();
    await idle();
    final path = cloud.files.single;
    expect(path, startsWith('${cloud.uid}/photo_note/'));
    expect(path, endsWith('.jpg'));
    final row = cloud.tables[CloudTables.files]!.values.single;
    expect(row['storage_path'], path);
    expect(
      [row['kind'], row['page_id'], row['recognised'], row['mime']],
      ['photo_note', 'reseaux-ch1-p19', true, 'image/jpeg'],
    );
    app.dispose();
  });

  test(
    'Mes données shows the real link state, never a silent failure',
    () async {
      final refused = FakeCloud()
        ..up = true
        ..refuse = true;
      final app = await makeApp(cloud: refused);
      await idle();
      expect(app.cloud.link, CloudLink.refused);
      expect(app.linkLine, S.linkRefused);
      app.dispose();

      final ok = FakeCloud()..up = true;
      final app2 = await makeApp(cloud: ok);
      await idle();
      expect(ok.uid, isNotNull, reason: 'signed in at start, queue empty');
      expect(app2.linkLine, S.linkOk);
      app2.dispose();

      final off = FakeCloud();
      final app3 = await makeApp(cloud: off);
      await idle();
      expect(app3.linkLine, S.linkOffline);
      app3.dispose();

      final none = await makeApp();
      expect(none.linkLine, isNull);
      none.dispose();
    },
  );

  test('Campy messages are logged with the routed tool', () async {
    final cloud = FakeCloud()..up = true;
    final app = await makeApp(cloud: cloud);
    app.reduceMotion = true;
    app.ask('wyn n3adi taw');
    await idle();
    final m = cloud.tables[CloudTables.messages]!.values.toList();
    expect(m.map((r) => '${r['role']}:${r['tool']}'), [
      'student:salles',
      'campy:salles',
    ]);
    expect(m.last['body'], 'Ey ! Salle 7 fergha lin lekher nhar.');
    app.dispose();
  });
}
