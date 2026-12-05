// The Accueil line shows the whole day, from its first course.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/db_campus.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/logic/dayline.dart';
import 'package:mon_campus/logic/decision.dart';

Map<String, dynamic> seance(String mat, String debut, String fin) => {
  'groupe_id': 'SI1',
  'jour': 1,
  'debut': '$debut:00',
  'fin': '$fin:00',
  'type': 'Cr',
  'matiere': mat,
  'matiere_court': null,
  'salle_id': 'Salle 1',
  'statut': 'prevu',
};

StudentDay day(List<Map<String, dynamic>> seances) {
  final c = CampusData.fromJson(
    jsonDecode(
          campusFromDb(File('assets/data/campus.json').readAsStringSync(), (
            groupes: [
              {'id': 'SI1'},
            ],
            salles: [
              {'id': 'Salle 1'},
            ],
            seances: seances,
            examens: [],
            annonces: [],
          )),
        )
        as Map<String, dynamic>,
  );
  return StudentDay(c, 'SI1', ownDays: {1});
}

void main() {
  final monday = [
    seance('Atelier prog 1', '08:30', '10:00'),
    seance('Logique formelle', '10:10', '11:40'),
    seance('Systèmes Logiques', '13:30', '15:00'),
  ];

  test('starts at 08:30, shows every course and the gap', () {
    final d = day(monday);
    // Monday 7 Dec previewed from its gap
    final m = dayline(
      d,
      Wall(Day.parse('2026-12-07'), 11 * 60 + 40),
      'Salle 1',
      preview: true,
    );
    expect([for (final s in m.segs) s.label], [
      'Atelier prog 1',
      'Logique formelle',
      'Salle 1',
      'Systèmes Logiques',
      null, // free until the end of the day
    ]);
    expect([for (final x in m.times) x.t].take(3), [
      '08:30',
      '10:10',
      '11:40',
    ]);
    expect(m.times.map((x) => x.t), contains('13:30'));
    expect(m.times.map((x) => x.t).toSet().length, m.times.length);
  });

  test('the now dot is inside the course the clock is in', () {
    final d = day(monday);
    final m = dayline(d, Wall(Day.parse('2026-12-07'), 10 * 60 + 55), null);
    expect(m.segs[1].cur, isTrue);
    expect(m.past, closeTo(50, .1));
    expect(m.nowX, greaterThan(m.segs[0].w));
    expect(m.nowX, lessThan(m.segs[0].w + m.segs[1].w));
  });

  test('a day ending at 18:20 writes that hour once at most', () {
    final d = day([
      seance('A', '15:10', '16:40'),
      seance('B', '16:50', '18:20'),
    ]);
    final m = dayline(d, Wall(Day.parse('2026-12-07'), 17 * 60), null);
    expect(m.times.where((x) => x.t == '18:20').length, lessThanOrEqualTo(1));
    expect(m.times.first.t, '15:10');
  });
}
