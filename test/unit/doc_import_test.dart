// Import of everything from photos / PDF: validation, the review grid, the
// profile, Cours / Salles / reminders. Fake clients only.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/doc_extractor.dart';
import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/logic/doc_import.dart';
import 'package:mon_campus/logic/profile_validator.dart';
import 'package:mon_campus/logic/status.dart';
import 'package:mon_campus/notifications/reminders.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';

final campus = FileCampusRepository.parse(
  File('assets/data/campus.json').readAsStringSync(),
);
const today = Day(2026, 12, 2);

class FakeDocs implements DocExtractor {
  FakeDocs(this.replies, {this.active = true});

  /// One reply per file (the last one repeats).
  final List<Map<String, dynamic>> replies;
  @override
  bool active;
  int calls = 0;
  final kinds = <String>[];
  @override
  Future<Map<String, dynamic>> extract(
    PickedDoc doc, {
    required String kind,
    required String group,
    required List<String> rooms,
    required List<List<String>> slots,
  }) async {
    kinds.add(kind);
    expect(rooms, hasLength(26));
    expect(slots.first, ['08:30', '10:00']);
    final i = calls++;
    return replies[i < replies.length ? i : replies.length - 1];
  }
}

class FakeSource implements DocSource {
  FakeSource([this.files = 1]);
  int files;
  @override
  Future<List<PickedDoc>> pickFiles() async => [
    for (var i = 0; i < files; i++) docOf('doc$i.jpg'),
  ];
  @override
  Future<PickedDoc?> camera() async => docOf('shot.jpg');
  @override
  Future<PickedDoc?> gallery() async => docOf('page.jpg');
  @override
  Future<PickedDoc?> pdf() async => docOf('cours.pdf');
  @override
  Future<List<PickedDoc>> lost() async => lostDocs;
  List<PickedDoc> lostDocs = const [];
}

/// Records what is scheduled for the exams.
class SpyReminders extends NoReminders {
  List<Exam> exams = const [];
  @override
  Future<void> rescheduleExams(
    List<Exam> exams,
    Map<String, Map<String, bool>> toggles,
    DateTime now,
  ) async => this.exams = exams;
}

Map<String, dynamic> doc({
  List<Map<String, dynamic>> entries = const [],
  List<Map<String, dynamic>> exams = const [],
  String type = 'timetable',
  String? group = 'SI2-Gr1',
}) => {
  'unreadable': false,
  'doc_type': type,
  'group_detected': group,
  'entries': entries,
  'exams': exams,
};

Map<String, dynamic> course(
  int wd,
  String? start,
  String? mat, {
  String? end,
  String? type = 'Cr',
  String? salle = 'Salle 1',
}) => {
  'weekday': wd,
  'start': start,
  'end': end,
  'matiere': mat,
  'type': type,
  'salle': salle,
};

Future<AppState> atCours(
  FakeDocs docs, {
  int files = 1,
  Reminders reminders = const NoReminders(),
  bool published = true,
}) async {
  final app = await makeApp(
    // no published week: the student's own import is the whole week
    campusJson: published ? null : unpublishedCampus,
    profiles: MemProfiles(),
    docs: docs,
    docSource: FakeSource(files),
    reminders: reminders,
  );
  app.reduceMotion = true;
  app.startOnboarding();
  app.obPrenom('Aziz');
  app.obGroupe('SI2-Gr1');
  app.obGoto(2);
  return app;
}

Future<void> import(AppState app) async {
  app.obDocSheet();
  expect(app.ob!.docSheet, isTrue);
  await app.obDocPick();
  expect(app.ob!.docSheet, isFalse);
}

void main() {
  group('validation', () {
    DocEntry one(Map<String, dynamic> e) =>
        readDocument(doc(entries: [e]), campus, today).entries.single;

    test('a room of the 26 → room; another name → roomText; junk → null', () {
      final a = one(course(1, '08:30', 'A', salle: 'salle 7'));
      expect([a.room, a.roomText], ['Salle 7', null]);
      final b = one(course(1, '08:30', 'A', salle: 'B12'));
      expect([b.room, b.roomText], [null, 'B12']);
      final c = one(course(1, '08:30', 'A', salle: '<script>'));
      expect([c.room, c.roomText], [null, null]);
      final d = one(course(1, '08:30', 'A', salle: 'x' * 31));
      expect(d.roomText, isNull);
    });
    test('slot start → slot; other valid time → real hours + horaire', () {
      final a = one(course(1, '10:10', 'A', end: '11:40'));
      expect([a.slotIn(campus.slots), a.flags], [1, isEmpty]);
      final b = one(course(1, '09:00', 'A', end: '10:30'));
      expect(
        [b.slotIn(campus.slots), b.start, b.end, b.flags],
        [
          null,
          540,
          630,
          {'horaire'},
        ],
      );
      expect(b.column(campus.slots), 0);
      for (final bad in ['06:00', '21:00', 'neuf', null]) {
        final e = one(course(1, bad, 'A'));
        expect([e.start, e.flags], [
          null,
          {'creneau'},
        ], reason: '$bad');
      }
      expect(one(course(1, '09:00', 'A', end: '08:00')).end, isNull);
    });
    test('overlapping real times → conflit', () {
      final es = readDocument(
        doc(
          entries: [
            course(3, '09:00', 'A', end: '10:30'),
            course(3, '10:10', 'B', end: '11:40'),
            course(3, '13:30', 'C'),
          ],
        ),
        campus,
        today,
      ).entries;
      markConflicts(es, campus.slots);
      expect(es.map((e) => e.flags.contains('conflit')), [true, true, false]);
    });
    test('null fields are kept null, never guessed', () {
      final e = one(course(2, '08:30', null, type: 'CM', salle: 'Info 2'));
      expect([e.mat, e.type, e.complete, e.toCheck], [null, null, false, true]);
    });
    test('exam dates stay in the academic year and from yesterday', () {
      final r = readDocument(
        doc(
          type: 'exams',
          exams: [
            {'matiere': 'A', 'date': '2026-15-40', 'heure': 'neuf'},
            {'matiere': 'B', 'date': '2027-09-02', 'heure': '08:30'},
            {'matiere': 'C', 'date': '2026-11-30', 'salle': 'B12'},
            {'matiere': 'D', 'date': '2026-12-01'},
          ],
        ),
        campus,
        today,
      );
      expect(r.exams.map((e) => e.date), [null, null, null, '2026-12-01']);
      expect(r.exams.map((e) => e.time), [null, '08:30', null, null]);
      expect(r.exams[2].roomText, 'B12');
    });
  });

  test('2 files (timetable + exams) merged into one review', () async {
    final docs = FakeDocs([
      doc(entries: [course(1, '08:30', 'Réseaux')]),
      doc(
        type: 'exams',
        exams: [
          {'matiere': 'Anglais', 'date': '2026-12-10', 'heure': '09:00'},
        ],
      ),
    ]);
    final app = await atCours(docs, files: 2);
    await import(app);
    expect(docs.kinds, ['auto', 'auto']);
    final r = app.ob!.review!;
    expect(r.entries.single.mat, 'Réseaux');
    expect(r.exams.single.mat, 'Anglais');
    app.dispose();
  });

  test('at most 4 files are read', () async {
    final docs = FakeDocs([
      doc(entries: [course(1, '08:30', 'A')]),
    ]);
    final app = await atCours(docs, files: 6);
    await import(app);
    expect(docs.calls, 4);
    app.dispose();
  });

  for (final (name, reply, msg) in [
    ('doc_type other', doc(type: 'other'), S.docIllisible),
    ('unreadable', {'unreadable': true, 'error': 'scan'}, S.docIllisible),
    ('quota', {'unreadable': true, 'error': 'quota'}, S.docQuota),
    ('overload', {'unreadable': true, 'error': 'busy'}, S.docOccupe),
  ]) {
    test('$name → message, nothing added, the manual form stays', () async {
      final app = await atCours(FakeDocs([reply]));
      await import(app);
      expect(app.ob!.docMsg, msg);
      expect(app.ob!.review, isNull);
      expect(app.draft.timetable, isEmpty);
      expect(app.ob!.step, 2);
      app.dispose();
    });
  }

  test('another group → asked once; Non → nothing added', () async {
    final app = await atCours(
      FakeDocs([
        doc(group: 'SI1-Gr2', entries: [course(1, '08:30', 'A')]),
      ]),
    );
    await import(app);
    expect(app.ob!.review, isNull);
    expect(
      Tpl.autreGroupe(app.ob!.mismatch!.group!, 'SI2-Gr1'),
      'Had el document mta3 SI1-Gr2, mouch SI2-Gr1. Nkammel ?',
    );
    app.obMismatch(false);
    expect([app.ob!.mismatch, app.ob!.review], [null, null]);
    expect(app.draft.timetable, isEmpty);
    await import(app);
    app.obMismatch(true);
    expect(app.ob!.review!.entries, hasLength(1));
    app.dispose();
  });

  test('"SI2-Gr1 ( TP1+TP2)" is the group SI2-Gr1', () {
    for (final header in [
      'SI2-Gr1 (TP1+TP2)',
      'SI2 - Gr 1 (TP1 + TP2)',
      'Emploi du temps SI2-Gr1 TP1/TP2',
      'SI2',
      'SI 2',
      '2ème année SI',
    ]) {
      expect(sameGroup(header, 'SI2-Gr1'), isTrue, reason: header);
    }
    for (var g = 1; g <= 5; g++) {
      expect(sameGroup('SI1', 'SI1-Gr$g'), isTrue);
    }
    for (final g in ['TIC1-Gr1', 'TIC1-Gr2', 'TIC1-Grp3']) {
      expect(sameGroup('TIC1', g), isTrue);
    }
    expect(sameGroup('TIC2', 'TIC2-Gr1'), isTrue);
    expect(sameGroup('SI3', 'SI3'), isTrue);
    expect(sameGroup('TIC3', 'TIC3'), isTrue);
    expect(sameGroup('SI1', 'SI2-Gr1'), isFalse);
    expect(sameGroup('TIC2', 'SI2-Gr1'), isFalse);
    final all = campus.groups;
    expect(detectedGroup('SI2-Gr1 (TP1+TP2)', all), 'SI2-Gr1');
    expect(detectedGroup('SI2', all), 'SI2-Gr1');
    expect(detectedGroup('TIC1-Grp3', all), 'TIC1-Grp3');
    expect(detectedGroup('SI1', all), isNull);
    expect(clockText('8h30'), '08:30');
    expect(clockText('14H'), '14:00');
    expect(dateText('14/01/2027'), '2027-01-14');
    expect(sameGroup('SI2-Gr1 ( TP1+TP2)', 'SI2-Gr1'), isTrue);
    expect(sameGroup('SI2-Gr1 TP1', 'SI2-Gr1'), isTrue);
    expect(sameGroup('SI1-Gr2 ( TP1+TP2)', 'SI2-Gr1'), isFalse);
    expect(sameGroup('TIC1-Grp3', 'TIC1-Gr2'), isFalse);
  });

  test('same group written differently → no question', () async {
    final app = await atCours(
      FakeDocs([
        doc(group: 'si2 gr1', entries: [course(1, '08:30', 'A')]),
      ]),
    );
    await import(app);
    expect(app.ob!.mismatch, isNull);
    app.dispose();
  });

  test('nothing saved before "C\'est noté"; then saved, "document", '
      'reminders scheduled', () async {
    final reminders = SpyReminders();
    final docs = FakeDocs([
      doc(
        entries: [
          course(3, '09:00', 'Algorithmes II', end: '10:30', salle: 'B12'),
          course(3, '13:30', 'JEE', type: null, salle: 'Info 2'),
          course(4, null, 'Sans heure'),
        ],
        exams: [
          {'matiere': 'Anglais', 'date': '2026-12-10', 'heure': '09:15'},
        ],
      ),
    ]);
    final app = await atCours(docs, reminders: reminders, published: false);
    final profiles = app.profiles as MemProfiles;
    await import(app);
    expect(profiles.saves, 0);
    expect(app.sp, isNull);
    expect(app.draft.timetable, isEmpty);
    final draft = await profiles.loadDraft();
    expect(draft?.timetable ?? const [], isEmpty);

    await app.obReviewConfirm();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(profiles.saves, 1);
    final tt = app.sp!.timetable;
    expect(tt.map((e) => e.source), ['document', 'document']);
    expect(
      [tt[0].slot, tt[0].start, tt[0].end, tt[0].room, tt[0].roomText],
      [null, '09:00', '10:30', null, 'B12'],
    );
    expect([tt[1].slot, tt[1].type, tt[1].room], [3, '', 'Info 2']);
    expect(app.sp!.exams.single.source, 'document');
    expect(app.sp!.version, profileVersion);

    // reminders at the exam's real date and hour
    final anglais = reminders.exams.firstWhere((e) => e.mat == 'Anglais');
    expect(reminderAt(anglais, 'H-2'), DateTime(2026, 12, 10, 7, 15));

    // Cours (Wednesday 2 Dec 11:30): real hours and the room name
    final today = app.sday.classes(app.today);
    expect(Tpl.when(today.first, app.campus.slots), '09:00–10:30');
    expect(Tpl.courseRoom(today.first), 'B12 · salle de ton emploi');
    expect(app.sday.laterToday(app.now).later.single.mat, 'JEE');

    // the room name is never a room of Salles, never recommended
    expect(app.campus.roomIds, isNot(contains('B12')));
    expect(app.merged.userOcc.map((e) => e.room), everyElement('Info 2'));
    expect(app.decRoom, isNot('B12'));
    expect(app.roomTexts, ['B12']);
    final moi = app.factPack.firstWhere((f) => f.id.startsWith('moi:cours:'));
    expect(moi.text, contains('09:00–10:30 · B12'));
    app.dispose();
  });

  test('a real-hour course occupies every slot it overlaps', () async {
    final app = await atCours(
      FakeDocs([
        doc(
          entries: [course(3, '10:30', 'X', end: '12:30', salle: 'Salle 7')],
        ),
      ]), published: false);
    await import(app);
    await app.obReviewConfirm();
    expect(app.merged.userOcc.map((e) => e.slot), [1, 2]);
    expect(app.st.status('Salle 7', app.now), RoomStatus.occ);
    app.dispose();
  });

  test('fixing a cell in the review keeps its real hours and name', () async {
    final app = await atCours(
      FakeDocs([
        doc(
          entries: [
            course(1, '09:00', null, end: '10:30', salle: 'B12', type: null),
          ],
        ),
      ]),
    );
    await import(app);
    final e = app.ob!.review!.entries.single;
    app.obReviewEdit(1, e.column(app.campus.slots), e);
    app.obCourseMat('Anglais');
    app.obCourseType('TD');
    app.obCourseSave();
    final fixed = app.ob!.review!.entries.single;
    expect(
      [fixed.mat, fixed.type, fixed.start, fixed.end, fixed.roomText],
      ['Anglais', 'TD', 540, 630, 'B12'],
    );
    expect(app.draft.timetable, isEmpty, reason: 'still not saved');
    app.dispose();
  });

  test('offline → import disabled, the verified import still works', () async {
    final docs = FakeDocs([doc()], active: false);
    final app = await atCours(docs);
    expect(app.canImportDoc, isFalse);
    app.obDocSheet();
    expect(app.ob!.docSheet, isFalse);
    expect(docs.calls, 0);
    app.obImport();
    // 27 verified entries; split slots of one subject come without a room,
    // Thu slots 1 and 3 (two subjects) are not imported
    expect(app.draft.timetable, hasLength(20));
    app.dispose();
  });

  test('an old profile (version 1) loads unchanged', () {
    final old = {
      'version': 1,
      'createdAt': '2026-12-01T10:00:00',
      'updatedAt': '2026-12-01T10:00:00',
      'prenom': 'Aziz',
      'groupe': 'SI2-Gr1',
      'timetable': [
        {
          'weekday': 1,
          'slot': 0,
          'type': 'Cr',
          'mat': 'Réseaux',
          'court': null,
          'room': 'Salle 1',
          'source': 'user',
        },
      ],
      'exams': [
        {
          'id': 'e1',
          'fills': null,
          'mat': 'Anglais',
          'date': null,
          'time': null,
          'room': null,
          'source': 'user',
        },
      ],
    };
    final r = PV.load(old, campus);
    expect(r.dropped, isEmpty);
    expect(r.profile.version, profileVersion);
    expect(r.profile.timetable.single.toJson(), (old['timetable'] as List)[0]);
    expect(r.profile.exams.single.toJson(), (old['exams'] as List)[0]);
  });

  test('exams from a document: verified data still wins', () async {
    final app = await atCours(
      FakeDocs([
        doc(
          type: 'exams',
          exams: [
            {
              'matiere': 'Architecture des systèmes',
              'date': '2026-12-16',
              'heure': '11:00',
              'salle': 'Salle B',
            },
          ],
        ),
      ]),
    );
    await import(app);
    await app.obReviewConfirm();
    final archi = app.merged.exams.firstWhere((e) => e.id == 'archi');
    expect(archi.room, 'Salle B');
    expect(archi.time, 10 * 60, reason: 'the verified 10:00 wins');
    expect(app.merged.conflicts.single.line, contains('10:00'));
    app.dispose();
  });
}
