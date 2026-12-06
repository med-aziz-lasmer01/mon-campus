// The shared database read as campus data (Phase 3).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/db_campus.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/logic/status.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';

final base = File('assets/data/campus.json').readAsStringSync();

DbRows rows({String statut = 'prevu'}) => (
  groupes: [
    {'id': 'SI2-Gr1'},
    {'id': 'SI3'},
  ],
  salles: [
    for (final r in (jsonDecode(base) as Map)['rooms'] as List)
      {'id': r['id'], 'type': r['group']},
    {'id': 'Salle Z', 'type': 'SALLES'},
  ],
  seances: [
    {
      'groupe_id': 'SI3',
      'jour': 3,
      'debut': '10:10:00',
      'fin': '11:40:00',
      'type': 'Cr',
      'matiere': 'Réseaux',
      'matiere_court': null,
      'salle_id': 'Salle Z',
      'statut': statut,
    },
  ],
  examens: [
    {
      'id': 'x',
      'ref': 'ds',
      'groupe_id': 'SI3',
      'matiere': 'Algo',
      'matiere_court': null,
      'date': '2026-12-02',
      'debut': '14:00:00',
      'fin': null,
      'salle_id': 'Salle Z',
      'statut': 'prevu',
    },
  ],
  annonces: [
    {
      'id': 'n',
      'ref': null,
      'titre': 'Club robotique',
      'texte': 'Réunion jeudi',
      'categorie': 'Club',
      'cible': 'SI3',
      'date': '2026-12-02T09:00:00+00:00',
      'date_limite': null,
    },
  ],
);

CampusData parse(String s) =>
    CampusData.fromJson(jsonDecode(s) as Map<String, dynamic>);

void main() {
  test('rooms, sessions, exams and announcements come from the database', () {
    final c = parse(campusFromDb(base, rows()));
    expect(c.groups, ['SI2-Gr1', 'SI3']);
    expect(c.roomIds, contains('Salle Z'));
    expect(c.timetable.single.room, 'Salle Z');
    expect(c.exams.single.groups, ['SI3']);
    final a = c.announcements.single;
    expect([a.kind, a.cible, a.body], ['Club', 'SI3', 'Réunion jeudi']);
    // Tunis wall time of a UTC server time
    expect(a.at.min, 10 * 60);
    // the hours and surveys stay from the bundled file
    expect(c.slots, hasLength(parse(base).slots.length));
  });

  test('a room is taken by a session and by an exam, on their slot only', () {
    final c = parse(campusFromDb(base, rows()));
    final st = StatusEngine(c);
    final wed = Day.parse('2026-12-02'), next = Day.parse('2026-12-09');
    expect(st.taking('Salle Z', wed, 1), hasLength(1)); // the session
    expect(st.taking('Salle Z', wed, 0), isEmpty);
    expect(st.taking('Salle Z', wed, 4).single.type, 'DS'); // 14:00 exam
    expect(st.taking('Salle Z', next, 4), isEmpty); // that date only
  });

  test('moved is marked; cancelled is listed apart and frees the room', () {
    final moved = parse(campusFromDb(base, rows(statut: 'deplace')));
    expect(moved.timetable.single.statut, 'deplace');
    final gone = parse(campusFromDb(base, rows(statut: 'annule')));
    expect(gone.timetable, isEmpty);
    expect(gone.cancelled.single.mat, 'Réseaux');
    expect(
      StatusEngine(gone).taking('Salle Z', Day.parse('2026-12-02'), 1),
      isEmpty,
    );
  });

  test('a wiped database means no room, group, class or announcement', () {
    final c = parse(campusFromDb(base, noRows));
    expect([c.roomIds, c.groups, c.timetable, c.exams], [[], [], [], []]);
    expect(c.announcements, isEmpty);
    expect(c.slots, isNotEmpty);
  });

  test('bad database rows are skipped without discarding valid rows', () {
    final input = rows();
    final c = parse(
      campusFromDb(base, (
        groupes: [
          ...input.groupes,
          {'id': null},
        ],
        salles: [
          ...input.salles,
          {'id': null},
        ],
        seances: [
          ...input.seances,
          {'groupe_id': 'SI3', 'jour': '3'},
        ],
        examens: [
          ...input.examens,
          {'groupe_id': 'SI3', 'date': 'bad'},
        ],
        annonces: [
          ...input.annonces,
          {'titre': 'Annonce invalide'},
        ],
      )),
    );
    expect(c.groups, ['SI2-Gr1', 'SI3']);
    expect(c.roomIds, contains('Salle Z'));
    expect(c.timetable, hasLength(1));
    expect(c.exams, hasLength(1));
    expect(c.announcements, hasLength(1));
  });

  test('the app runs on a wiped database', () async {
    final app = await makeApp(
      profiles: MemProfiles(profileOf('Gg', 'SI2-Gr1')),
      campusJson: () async => campusFromDb(base, noRows),
    );
    expect(app.initError, isNull);
    expect(app.campus.rooms, isEmpty);
    expect(app.campus.exams, isEmpty);
    for (final n in [2, 4, 5, 6, 7]) {
      app.show(n);
    }
    expect(app.selRoom, isNull);
    expect(app.factPack, isNotNull);
    expect(app.publishedAnswer('Quelle salle est libre à 11:50 ?'), isNotNull);
    app.dispose();
  });

  test('the admin decides which rooms are offered for revision', () {
    final c = parse(
      campusFromDb(base, (
        groupes: [],
        salles: [
          {'id': 'Salle 1', 'revision': true},
          {'id': 'Info 1', 'revision': false},
        ],
        seances: [],
        examens: [],
        annonces: [],
      )),
    );
    expect(c.roomIds, containsAll(['Salle 1', 'Info 1']));
    expect(c.studyRoomIds, ['Salle 1']);
  });
}
