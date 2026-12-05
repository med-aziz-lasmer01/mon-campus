// The admin's import: what is read becomes rows to verify; nothing invented.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/admin/admin_controller.dart';
import 'package:mon_campus/admin/admin_import.dart';
import 'package:mon_campus/data/db_campus.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/logic/doc_import.dart';

import '../widget/admin_test.dart' show FakeAdmin;

final campus = CampusData.fromJson(
  jsonDecode(
        campusFromDb(File('assets/data/campus.json').readAsStringSync(), (
          groupes: [
            {'id': 'SI1-Gr1'},
            {'id': 'SI1-Gr2'},
          ],
          salles: [
            {'id': 'Salle 1'},
          ],
          seances: [],
          examens: [],
          annonces: [],
        )),
      )
      as Map<String, dynamic>,
);

DocFile read(Map<String, dynamic> j) =>
    readDocument(j, campus, Day.parse('2026-12-02'));

void main() {
  test('the header group is found; unread fields stay empty', () {
    final d = importDraft(
      [
        read({
          'doc_type': 'timetable',
          'group_detected': 'Emploi du temps SI1-Gr1',
          'entries': [
            {'weekday': 1, 'start': '08:30', 'end': '10:00', 'matiere': 'Java', 'type': 'Cr', 'salle': 'Salle 1'},
            {'weekday': 2, 'start': null, 'matiere': 'Proba', 'salle': 'B12'},
          ],
        }),
      ],
      campus,
      campus.groups,
      exams: false,
    );
    expect(d.groups, {'SI1-Gr1'});
    final b = d.rows[1];
    expect([b.debut, b.fin, b.type, b.salle, b.salleLue], [null, null, null, null, 'B12']);
    expect(d.ready, isFalse, reason: 'an hour is À CONFIRMER');
  });

  test('parallel sessions are sub-groups; an exam goes to each group', () {
    final tp = ImportDraft(
      exams: false,
      groups: {'SI1-Gr1'},
      rows: [
        for (final m in ['A', 'B'])
          ImportRow(mat: m, jour: 1, debut: '08:30', fin: '10:00'),
      ],
    );
    expect([for (final (_, w) in importWrites(tp)) w['sous_groupe']], ['1', '2']);
    final ex = ImportDraft(
      exams: true,
      groups: {'SI1-Gr1', 'SI1-Gr2'},
      rows: [ImportRow(mat: 'Algo')],
    );
    expect(ex.ready, isTrue);
    final w = importWrites(ex);
    expect([for (final (_, m) in w) m['groupe_id']], ['SI1-Gr1', 'SI1-Gr2']);
    expect([w.first.$2['date'], w.first.$2['debut']], [null, null]);
  });

  test('confirm writes; a refused row stays with the reason; club refused',
      () async {
    final repo = FakeAdmin('admin');
    final c = AdminController(repo)..resume('admin');
    c.reader = (exams, camera, groups, rooms) async => ImportDraft(
      exams: false,
      rows: [ImportRow(mat: 'Java', jour: 1, debut: '08:30', fin: '10:00')],
    );
    await Future<void>.delayed(Duration.zero); // the dashboard loads
    await c.pickImport(exams: false);
    expect(c.page, 'import');
    await c.confirmImport();
    expect(c.error, 'Confirme le groupe');
    c.import!.groups.add('G1');
    repo.refuse = 'Salle déjà prise : X';
    await c.confirmImport();
    expect(c.import!.rows.single.refused, 'Salle déjà prise : X');
    repo.refuse = null;
    await c.confirmImport();
    expect(c.import, isNull);
    expect(repo.tables['seances']!.last['matiere'], 'Java');

    final club = AdminController(FakeAdmin('club'))..resume('club');
    club.reader = c.reader;
    await Future<void>.delayed(Duration.zero);
    await club.pickImport(exams: false);
    expect(club.import, isNull);
  });
}
