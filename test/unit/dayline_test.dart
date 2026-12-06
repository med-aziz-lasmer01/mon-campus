// The Accueil line follows the clock: course in progress, break, next course.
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
  examRoomsTest();
  final monday = [
    seance('Atelier prog 1', '08:30', '10:00'),
    seance('Logique formelle', '10:10', '11:40'),
    seance('Systèmes Logiques', '13:30', '15:00'),
  ];

  Wall at(int h, int m) => Wall(Day.parse('2026-12-07'), h * 60 + m);

  test('at 08:30 the course of 08:30 is the one in progress', () {
    final m = dayline(day(monday), at(8, 30), 'Salle 1');
    expect([for (final s in m.segs) s.name ?? s.label], [
      'Atelier prog 1',
      'Salle 1',
      'Logique formelle',
    ]);
    expect(m.segs[0].cur, isTrue);
    expect(m.nowMin, 8 * 60 + 30);
  });

  test('at 10:10 the line moves on to the next course', () {
    final m = dayline(day(monday), at(10, 10), 'Salle 1');
    expect(m.segs.first.name, 'Logique formelle');
    expect(m.segs.first.cur, isTrue);
    expect(m.times.first.t, '10:10');
  });

  test('the now dot is inside the course the clock is in', () {
    final m = dayline(day(monday), at(9, 15), null);
    expect(m.segs[0].cur, isTrue);
    expect(m.past, closeTo(50, .1));
    expect(m.nowX, greaterThan(0));
    expect(m.nowX, lessThan(m.segs[0].w));
  });

  test('in the break the dot is in the green gap', () {
    final m = dayline(day(monday), at(12, 0), 'Salle 1');
    expect(m.segs.first.gap, isTrue);
    expect(m.segs.last.name, 'Systèmes Logiques');
    expect(m.nowX, closeTo(0, .1));
  });

  test('a day shown ahead opens on its first course, no dot', () {
    final m = dayline(day(monday), at(18, 0), 'Salle 1', preview: true);
    expect(m.segs.first.name, 'Atelier prog 1');
    expect(m.nowMin, isNull);
  });
}

void examRoomsTest() {
  test('an exam with no single room lists every TP room, labelled', () {
    final c = CampusData.fromJson(
      jsonDecode(
            campusFromDb(File('assets/data/campus.json').readAsStringSync(), (
              groupes: [
                {'id': 'SI1'},
              ],
              salles: [],
              seances: [],
              examens: [
                {
                  'id': 'x1',
                  'groupe_id': 'SI1',
                  'matiere': 'Java',
                  'date': '2027-01-04',
                  'debut': '09:00:00',
                  'salle_id': null,
                  'salles': {'TP2': 'Salle 2', 'TP1': 'Salle 1'},
                },
              ],
              annonces: [],
            )),
          )
          as Map<String, dynamic>,
    );
    expect(c.exams.single.where, 'TP1 : Salle 1 · TP2 : Salle 2');
  });
}
