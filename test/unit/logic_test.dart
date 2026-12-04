import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/logic/countdown.dart';
import 'package:mon_campus/logic/dayline.dart';
import 'package:mon_campus/logic/decision.dart';
import 'package:mon_campus/logic/status.dart';

final campus = FileCampusRepository.parse(
  File('assets/data/campus.json').readAsStringSync(),
);
Wall at(int h, int m, [int d = 2]) => Wall(Day(2026, 12, d), h * 60 + m);

void main() {
  final day = StudentDay(campus, 'SI2-Gr1');
  test('counts at 11:30', () {
    final c = StatusEngine(campus).counts(at(11, 30));
    expect([c.libres, c.occ, c.nv], [14, 11, 1]);
  });
  test('decision Salle 7 dès 11:40, Salle 4 avoided, Plan B Salle 8', () {
    final st = StatusEngine(campus);
    final d = DecisionEngine(campus, day, st).decide(at(11, 30))!;
    expect(d.room, 'Salle 7');
    expect(d.freeFrom.min, 11 * 60 + 40);
    expect(d.planB, 'Salle 8');
    expect(d.avoided!.room, 'Salle 4');
    expect(d.avoided!.at, 11 * 60 + 50);
    expect(st.status('Salle 4', at(11, 30)), RoomStatus.soon);
  });
  test('report Salle 7 → Plan B Salle 8, 13 libres · 12 occupées', () {
    final st = StatusEngine(
      campus,
      reports: [Mark('Salle 7', const Day(2026, 12, 2), 1, 690)],
    );
    final d = DecisionEngine(campus, day, st).decide(at(11, 30))!;
    expect(d.room, 'Salle 8');
    expect(d.reportedFirst, 'Salle 7');
    final c = st.counts(at(11, 30));
    expect([c.libres, c.occ], [13, 12]);
  });
  test('11:50: Salle 4 occ, stale survey → only the known timetables', () {
    final st = StatusEngine(campus);
    expect(st.status('Salle 4', at(11, 50)), RoomStatus.occ);
    for (final r in ['Salle 7', 'Salle 2']) {
      expect(st.okSource(r, at(11, 50)), OkSource.known, reason: r);
    }
  });
  test('day without timetable → no decision room', () {
    final d = DecisionEngine(
      campus,
      day,
      StatusEngine(campus),
    ).decide(at(10, 0, 6))!; // Sunday
    expect(d.room, isNull);
    expect(day.nextClass(at(10, 0, 6)), isNull);
  });
  test('dayline + next class + J-N', () {
    expect(
      dayline(day, at(11, 30), 'Salle 7').foot,
      "Plus de cours aujourd'hui · libre dès **11:40**",
    );
    final n = day.nextClass(at(11, 30))!;
    expect(
      [n.day, n.e.mat, n.e.room, n.e.slot],
      [const Day(2026, 12, 3), 'JEE', 'Labo Telecom2', 0],
    );
    expect(jMinus(campus.exams[0].date!, const Day(2026, 12, 2)), 6);
    expect(jMinus(campus.exams[1].date!, const Day(2026, 12, 2)), 14);
    expect(jPlus2(const Day(2026, 12, 2)), const Day(2026, 12, 4));
  });
}
