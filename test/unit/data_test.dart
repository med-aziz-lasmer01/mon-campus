import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';

String read(String p) => File(p).readAsStringSync();

Iterable<File> textFiles(String dir, Set<String> ext) =>
    Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => ext.any((e) => f.path.endsWith(e)));

void main() {
  final campus = FileCampusRepository.parse(read('assets/data/campus.json'));

  test('exactly 26 rooms, in 4 groups', () {
    expect(campus.rooms.length, 26);
    expect(campus.roomGroups.map((g) => '${g.key}:${g.value.length}'), [
      'SALLES:14',
      'INFO:6',
      'LABOS:5',
      'AMPHI:1',
    ]);
    expect(campus.roomIds.toSet().length, 26);
  });

  test(
    'survey covers every room once (14 free + 11 occupied + 1 unverified)',
    () {
      final s = campus.surveys.single;
      expect(
        [s.free.length, s.occupied.length, s.unverified.length],
        [14, 11, 1],
      );
      expect({
        ...s.free,
        ...s.occupied,
        ...s.unverified,
      }, campus.roomIds.toSet());
      expect(s.freeUntil.keys, ['Salle 7']);
    },
  );

  test('student.json is valid and verbatim', () {
    final st = StudentData.fromJson(
      jsonDecode(read('assets/data/student.json')) as Map<String, dynamic>,
    );
    expect([st.owner.name, st.owner.group], ['Aziz', 'SI2-Gr1']);
    expect(st.page('reseaux-ch1-p19').lignes.map((l) => l.n), [6, 7, 8]);
    expect(st.quiz['reseaux-ch1-p19']!.length, 3);
  });

  group('schema validation', () {
    Map<String, dynamic> base() =>
        jsonDecode(read('assets/data/campus.json')) as Map<String, dynamic>;
    test('unknown room in a survey is rejected', () {
      final j = base();
      (j['surveys'] as List).first['free'].add('Salle 6');
      expect(() => CampusData.fromJson(j), throwsA(isA<SchemaError>()));
    });
    test('bad time is rejected', () {
      final j = base();
      (j['exams'] as List).first['time'] = '8h30';
      expect(() => CampusData.fromJson(j), throwsA(isA<SchemaError>()));
    });
    test('invalid sync keeps the last valid copy', () async {
      final repo = FileCampusRepository(
        bundled: () async => read('assets/data/campus.json'),
      );
      await repo.load();
      await expectLater(
        repo.applyJson('{"version":1}'),
        throwsA(isA<SchemaError>()),
      );
      expect(repo.data.rooms.length, 26);
    });
  });

  test('forbidden strings: lib/l10n and assets', () {
    const bad = [
      'Salle 6',
      'Amphi A',
      'B12',
      'C04',
      'A04',
      'Labo 2',
      '12:40',
      '14:10',
      '70 min',
      '15/12',
      'Déposez',
      'Participez au hackathon',
      '/10',
      ' %',
      'score',
      'note :',
      'Démo',
      'DÉMO',
      'demo',
    ];
    final files = [
      ...textFiles('lib/l10n', {'.dart'}),
      ...textFiles('assets', {'.json', '.txt', '.md'}),
    ];
    expect(files, isNotEmpty);
    for (final f in files) {
      final s = f.readAsStringSync();
      for (final b in bad) {
        expect(s.contains(b), isFalse, reason: '"$b" in ${f.path}');
      }
    }
  });

  test('lib/ never knows about demo, FixedClock or preset', () {
    for (final f in textFiles('lib', {'.dart'})) {
      final s = f.readAsStringSync();
      for (final b in ['Demo', 'FixedClock', 'preset(']) {
        expect(s.contains(b), isFalse, reason: '"$b" in ${f.path}');
      }
    }
  });

  test('lib/ never hard-codes the seed profile', () {
    for (final f in textFiles('lib', {'.dart'})) {
      final s = f.readAsStringSync();
      for (final b in ['Aziz', 'SI2-Gr1']) {
        expect(s.contains(b), isFalse, reason: '"$b" in ${f.path}');
      }
    }
    // only the seed notes' owner names them
    final st = read('assets/data/student.json');
    expect(
      st.contains('"owner": {"prenom": "Aziz", "groupe": "SI2-Gr1"}'),
      isTrue,
    );
  });

  test('campus exams are scoped to the group of the verified data', () {
    expect(campus.exams.map((e) => e.groups), [
      for (var i = 0; i < 3; i++) ['SI2-Gr1'],
    ]);
  });

  test('SI2-Gr1: the full S1 week (official photo), 6 complete days', () {
    final g = campus.timetable.where((e) => e.group == 'SI2-Gr1').toList();
    expect(g, hasLength(27));
    expect(campus.groupDaysComplete['SI2-Gr1'], {1, 2, 3, 4, 5, 6});
    // all-group completeness stays false: one group's week proves no room free
    expect(campus.timetablesComplete.values.every((v) => !v), isTrue);
    String row(TimetableEntry e) =>
        '${e.weekday}${e.slot} ${e.type} ${e.mat} · ${e.room}';
    expect(
      [
        for (final e in g)
          if (e.weekday == 5) row(e),
      ],
      [
        '50 TP Ingénierie des bases de données · Info 6',
        '51 TP Ingénierie des bases de données · Info 2',
        '53 TD Anglais 3 · Salle 1',
        '55 Cr JEE · Amphi',
      ],
    );
    expect(
      [
        for (final e in g)
          if (e.weekday == 6) row(e),
      ],
      [
        '60 Cr Graphe et optimisat · Amphi',
        '61 Cr Proba et statistique · Amphi',
        '62 Cr Services des réseaux · Amphi',
      ],
    );
    expect(
      [
        for (final e in g)
          if (e.weekday == 4 && e.slot == 1) row(e),
      ],
      ['41 TP Services des réseaux · Info 3', '41 TP JEE · Info 4'],
    );
    expect(
      g.every((e) => e.room != null && campus.roomIds.contains(e.room)),
      isTrue,
    );
  });

  test('locked reference data (never edited)', () {
    expect(campus.rooms.length, 26);
    final sv = campus.surveys.single;
    expect([sv.at.day.iso, sv.at.min], ['2026-12-02', 11 * 60 + 30]);
    expect([sv.occupied.length, sv.free.length], [11, 14]);
    expect(sv.unverified, ['Salle 5']);
    expect(sv.freeUntil, {'Salle 7': 18 * 60 + 20});
    final trap = campus.timetable.singleWhere((e) => e.group == 'SI1-Gr5');
    expect(
      [trap.weekday, trap.slot, trap.type, trap.mat, trap.room],
      [3, 2, 'TD', 'Analyse 1', 'Salle 4'],
    );
    String? hm(int? m) => m == null
        ? null
        : '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    expect(
      [
        for (final e in campus.exams) [e.id, e.date?.iso, hm(e.time), e.room],
      ],
      [
        ['algo', '2026-12-08', '08:30', 'AMPHI'],
        ['archi', '2026-12-16', '10:00', null],
        ['reseaux', null, null, null],
      ],
    );
    expect(campus.announcements.length, 2);
    expect(campus.announcements.every((a) => a.body == null), isTrue);
    final st = StudentData.fromJson(
      jsonDecode(read('assets/data/student.json')) as Map<String, dynamic>,
    );
    final p19 = st.page('reseaux-ch1-p19');
    expect(p19.lignes.map((l) => l.n), [6, 7, 8]);
    expect(p19.lignes.every((l) => (l.txt ?? '').isNotEmpty), isTrue);
    for (final f in ['assets/data/campus.json', 'assets/data/student.json']) {
      expect(read(f).contains('15/12'), isFalse, reason: f);
    }
  });

  test('only the locked palette appears in lib/', () {
    const allowed = {
      'F4EFE6',
      '1B1F2A',
      '2E6B4F',
      'E8702A',
      'A84A16',
      '5C5F66',
      'E8E1D4',
      'FFFFFF',
      'FFFDF8',
      'C98A12',
      '5B7083',
      'B3261E',
      '66C98A12',
    };
    final hex = RegExp(r'Color\(0x([0-9A-Fa-f]{8})\)');
    for (final f in textFiles('lib', {'.dart'})) {
      for (final m in hex.allMatches(f.readAsStringSync())) {
        final v = m[1]!.toUpperCase();
        final ok =
            v == '00000000' ||
            allowed.contains(v.substring(2)) ||
            allowed.contains(v);
        expect(ok, isTrue, reason: 'Color(0x$v) in ${f.path}');
      }
    }
  });
}
