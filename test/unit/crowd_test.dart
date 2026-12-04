import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/status.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../helpers.dart';
import 'cloud_test.dart' show FakeCloud;

/// Sat 5 Dec 2026 10:00 (slot 0), no survey, no timetable.
FixedClock sat() => FixedClock(DateTime(2026, 12, 5, 10, 0));

Map<String, dynamic> row(
  String owner,
  String room,
  String state, {
  int slot = 0,
  String day = '2026-12-05',
  String at = '09:52',
}) => {
  'owner': owner,
  'local_id': '$owner-$room-$slot',
  'room': room,
  'day': day,
  'slot': slot,
  'state': state,
  'at': '${day}T$at:00+01:00',
};

Future<(AppState, FakeCloud)> withCrowd(
  List<Map<String, dynamic>> rows, {
  FixedClock? clock,
}) async {
  final cloud = FakeCloud()..up = true;
  cloud.shared.addAll(rows);
  final app = await makeApp(cloud: cloud, clock: clock ?? sat());
  await Future<void>.delayed(const Duration(milliseconds: 50));
  app.show(2, anim: false);
  await app.refreshCrowd(force: true);
  return (app, cloud);
}

void main() {
  test(
    "another student's relevé → candidate, labelled «un étudiant»",
    () async {
      final (app, _) = await withCrowd([row('other-1', 'Salle 7', 'free')]);
      expect(app.st.okSource('Salle 7', app.now), OkSource.crowd);
      expect(app.decRoom, 'Salle 7');
      expect(app.trustTxt('Salle 7'), 'relevé par un étudiant · 09:52');
      // never extended beyond the slot
      expect(F.hm(app.st.freeUntil('Salle 7', app.now)!), '10:00');
      app.dispose();
    },
  );

  test('two students disagree → no recommendation, À CONFIRMER', () async {
    final (app, _) = await withCrowd([
      row('a', 'Salle 7', 'free'),
      row('b', 'Salle 7', 'occupied'),
    ]);
    expect(app.st.crowdConflict('Salle 7', app.now), isTrue);
    expect(app.st.status('Salle 7', app.now), RoomStatus.nv);
    expect(app.decRoom, isNull);
    expect(app.trustTxt('Salle 7'), AC(L.acCrowdConflit));
    app.dispose();
  });

  test('a survey wins over any relevé', () async {
    // Wed 11:30, survey: Salle 1 occupied, Salle 2 free
    final (app, _) = await withCrowd([
      row('a', 'Salle 1', 'free', slot: 1, day: '2026-12-02', at: '11:20'),
      row('b', 'Salle 2', 'occupied', slot: 1, day: '2026-12-02', at: '11:20'),
    ], clock: refClock());
    expect(app.st.status('Salle 1', app.now), RoomStatus.occ);
    expect(app.st.okSource('Salle 2', app.now), OkSource.survey);
    expect([app.counts.libres, app.counts.occ, app.counts.nv], [14, 11, 1]);
    expect(app.decRoom, 'Salle 7');
    app.dispose();
  });

  test('a relevé from another slot is ignored', () async {
    final (app, _) = await withCrowd([row('a', 'Salle 7', 'free', slot: 1)]);
    expect(app.st.okSource('Salle 7', app.now), isNull);
    expect(app.decRoom, isNull);
    app.dispose();
  });

  test('ranking: your own relevé before other students\'', () async {
    final (app, _) = await withCrowd([row('a', 'Salle 7', 'free')]);
    app.releve('Salle 8', true);
    expect(app.decRoom, 'Salle 8');
    expect(app.decision!.planB, 'Salle 7');
    // your own relevé wins over the crowd for the same room
    app.releve('Salle 7', false);
    expect(app.st.status('Salle 7', app.now), RoomStatus.occ);
    app.dispose();
  });

  test(
    'your own rows are not counted as "un étudiant"; one row per slot',
    () async {
      final (app, cloud) = await withCrowd([]);
      app.releve('Salle 7', true);
      app.releve('Salle 7', false); // same room, same slot: an update
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cloud.tables['releves']!.length, 1);
      expect(cloud.tables['releves']!.values.single['state'], 'occupied');
      await app.refreshCrowd(force: true);
      expect(app.crowd, isEmpty);
      app.dispose();
    },
  );
}
