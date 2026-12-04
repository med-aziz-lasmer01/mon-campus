import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/logic/profile_validator.dart';

final campus = FileCampusRepository.parse(
  File('assets/data/campus.json').readAsStringSync(),
);
const today = Day(2026, 12, 2);

ProfileEntry entry({
  int weekday = 3,
  int slot = 2,
  String type = 'TD',
  String mat = 'Analyse',
  String? court,
  String? room,
}) => ProfileEntry(
  weekday: weekday,
  slot: slot,
  type: type,
  mat: mat,
  court: court,
  room: room,
);

ProfileExam exam({String? date, String? time, String? room, String? fills}) =>
    ProfileExam(
      id: 'e1',
      fills: fills,
      mat: 'Anglais',
      date: date,
      time: time,
      room: room,
    );

void main() {
  group('prénom', () {
    test('letters, Arabic script, hyphen, apostrophe', () {
      for (final p in ['Aziz', 'Marie-Anne', "N'dour", 'عزيز', ' Aziz ']) {
        expect(PV.prenom(p), isNull, reason: p);
      }
    });
    test('digits rejected', () {
      expect(PV.prenom('Az1z'), S.errPrenomLettres);
    });
    test('empty / too long rejected', () {
      expect(PV.prenom('  '), S.errPrenomVide);
      expect(PV.prenom('a' * 31), S.errPrenomLong);
    });
  });

  test('groupe: exactly one of the 12', () {
    expect(PV.groupe('SI2-Gr1', campus.groups), isNull);
    expect(PV.groupe('SI4', campus.groups), S.errGroupe);
    expect(PV.groupe(null, campus.groups), S.errGroupe);
  });

  group('timetable entry', () {
    test('valid with null room ("Je ne sais pas")', () {
      expect(PV.entry(entry(), campus), isNull);
    });
    test('empty matière rejected', () {
      expect(PV.entry(entry(mat: '  '), campus), S.errMatVide);
    });
    test('weekday 7 rejected', () {
      expect(PV.entry(entry(weekday: 7), campus), S.errJour);
    });
    test('slot 6 rejected', () {
      expect(PV.entry(entry(slot: 6), campus), S.errCreneau);
    });
    test('room "Salle 6" rejected; unknown rooms rejected', () {
      expect(PV.entry(entry(room: 'Salle 6'), campus), S.errSalle);
      expect(PV.entry(entry(room: 'B12'), campus), S.errSalle);
      expect(PV.entry(entry(room: 'Salle 7'), campus), isNull);
    });
    test('type and abbreviation', () {
      expect(PV.entry(entry(type: 'CM'), campus), S.errType);
      expect(PV.entry(entry(court: 'x' * 13), campus), S.errCourtLong);
    });
    test('forbidden strings can never be stored', () {
      for (final m in ['TD Labo 2', 'Amphi A', 'à 12:40', 'C04']) {
        expect(PV.entry(entry(mat: m), campus), S.errInterdit, reason: m);
      }
    });
    test('duplicate (weekday, slot) rejected', () {
      expect(PV.timetable([entry(), entry(mat: 'Algèbre')], campus), [
        null,
        S.errDoublon,
      ]);
    });
  });

  group('exam', () {
    test('time 25:00 and 10:03 rejected; 07:00–19:00 by 5 min', () {
      expect(PV.exam(exam(time: '25:00'), campus, 'SI2-Gr1'), S.errHeure);
      expect(PV.exam(exam(time: '10:03'), campus, 'SI2-Gr1'), S.errHeure);
      expect(PV.exam(exam(time: '06:55'), campus, 'SI2-Gr1'), S.errHeure);
      expect(PV.exam(exam(time: '19:05'), campus, 'SI2-Gr1'), S.errHeure);
      expect(PV.exam(exam(time: '19:00'), campus, 'SI2-Gr1'), isNull);
    });
    test('date before today rejected, after 2027-07-31 rejected', () {
      expect(
        PV.exam(exam(date: '2026-12-01'), campus, 'SI2-Gr1', today: today),
        S.errDatePassee,
      );
      expect(
        PV.exam(exam(date: '2027-08-01'), campus, 'SI2-Gr1', today: today),
        S.errDateMax,
      );
      expect(
        PV.exam(exam(date: '2026-12-02'), campus, 'SI2-Gr1', today: today),
        isNull,
      );
    });
    test('null room / date / time accepted', () {
      expect(PV.exam(exam(), campus, 'SI2-Gr1', today: today), isNull);
    });
    test('fills only an exam of the student\'s group', () {
      expect(PV.exam(exam(fills: 'archi'), campus, 'SI2-Gr1'), isNull);
      expect(PV.exam(exam(fills: 'archi'), campus, 'SI1-Gr2'), S.errExamen);
      expect(PV.exam(exam(fills: 'nope'), campus, 'SI2-Gr1'), S.errExamen);
    });
  });

  test('load drops invalid entries and says why', () {
    final r = PV.load({
      'prenom': 'Aziz',
      'groupe': 'SI2-Gr1',
      'timetable': [
        entry(room: 'Salle 6').toJson(),
        entry(slot: 1).toJson(),
        entry(slot: 1, mat: 'Doublon').toJson(),
      ],
      'exams': [exam(time: '25:00').toJson()],
    }, campus);
    expect(r.profile.timetable.map((e) => e.slot), [1]);
    expect(r.dropped, [S.errSalle, S.errDoublon, S.errHeure]);
  });

  test('load refuses a profile without a valid prénom or groupe', () {
    expect(
      () => PV.load({'prenom': 'R2D2', 'groupe': 'SI2-Gr1'}, campus),
      throwsFormatException,
    );
    expect(
      () => PV.load({'prenom': 'Aziz', 'groupe': 'X' * 31}, campus),
      throwsFormatException,
    );
    // the class is typed freely
    expect(
      PV.load({'prenom': 'Aziz', 'groupe': 'X'}, campus).profile.groupe,
      'X',
    );
  });
}
