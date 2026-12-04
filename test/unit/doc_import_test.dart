import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/doc_extractor.dart';
import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/logic/doc_import.dart';
import 'package:mon_campus/logic/data_merge.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';

final campus = FileCampusRepository.parse(
  File('assets/data/campus.json').readAsStringSync(),
);
const today = Day(2026, 12, 2);

class FakeDocs implements DocExtractor {
  FakeDocs(this.json, {this.active = true});
  Map<String, dynamic> json;
  @override
  bool active;
  int calls = 0;
  String? kind;
  @override
  Future<Map<String, dynamic>> extract(
    PickedDoc doc, {
    required String kind,
    required String group,
    required List<String> rooms,
    required List<List<String>> slots,
  }) async {
    calls++;
    this.kind = kind;
    expect(rooms, hasLength(26));
    expect(slots.first, ['08:30', '10:00']);
    return json;
  }
}

class FakeSource implements DocSource {
  int picks = 0;
  @override
  Future<PickedDoc?> pick() async {
    picks++;
    return (path: 'edt.jpg', ext: 'jpg', mime: 'image/jpeg');
  }
}

Map<String, dynamic> edt(List<Map<String, dynamic>> entries) => {
  'unreadable': false,
  'entries': entries,
};

Future<AppState> atCours(FakeDocs docs, {String groupe = 'SI2-Gr1'}) async {
  final profiles = MemProfiles();
  final app = await makeApp(
    profiles: profiles,
    docs: docs,
    docSource: FakeSource(),
  );
  app.startOnboarding();
  app.obPrenom('Aziz');
  app.obGroupe(groupe);
  app.obNext();
  return app;
}

Future<void> importDoc(AppState app, String kind) async {
  app.obDocSheet(kind);
  expect(app.ob!.docKind, kind);
  await app.obDocGallery(); // the sheet's only choice
  expect(app.ob!.sheetOpen, isFalse);
}

void main() {
  group('validation (lib/logic/doc_import.dart)', () {
    test('"Salle 9" → salle null; "salle 7" → Salle 7', () {
      final r = readTimetable(
        edt([
          {
            'weekday': 2,
            'start': '08:30',
            'matiere': 'Réseaux',
            'type': 'Cr',
            'salle': 'Salle 9',
          },
          {
            'weekday': 2,
            'start': '10:10',
            'matiere': 'JEE',
            'type': 'TP',
            'salle': 'salle 7',
          },
        ]),
        campus,
      );
      expect(r.items.map((e) => e.room), [null, 'Salle 7']);
    });
    test('start "09:00" → slot null + flagged', () {
      final e = readTimetable(
        edt([
          {
            'weekday': 1,
            'start': '09:00',
            'matiere': 'Algo',
            'type': 'TD',
            'salle': null,
          },
        ]),
        campus,
      ).items.single;
      expect(
        [e.slot, e.flags, e.placed],
        [
          null,
          {'creneau'},
          false,
        ],
      );
    });
    test('duplicate slot → both flagged conflit', () {
      final r = readTimetable(
        edt([
          {'weekday': 3, 'start': '11:50', 'matiere': 'Algo', 'type': 'Cr'},
          {'weekday': 3, 'start': '11:50', 'matiere': 'Archi', 'type': 'TD'},
        ]),
        campus,
      );
      expect(r.items.every((e) => e.flags.contains('conflit')), isTrue);
    });
    test(
      'type outside Cr/TD/TP → null; no matière → dropped; weekday 7 → dropped',
      () {
        final r = readTimetable(
          edt([
            {'weekday': 4, 'start': '13:30', 'matiere': 'Maths', 'type': 'CM'},
            {'weekday': 4, 'start': '15:10', 'matiere': '  ', 'type': 'TD'},
            {'weekday': 7, 'start': '08:30', 'matiere': 'Sport', 'type': 'TP'},
          ]),
          campus,
        );
        expect(r.items.single.type, isNull);
      },
    );
    test('exam date "2026-15-40" → null; out of the academic year → null', () {
      final r = readExams(
        {
          'unreadable': false,
          'exams': [
            {
              'matiere': 'Anglais',
              'date': '2026-15-40',
              'heure': '9h',
              'salle': 'Amphi',
            },
            {'matiere': 'Maths', 'date': '2027-09-02', 'heure': '08:30'},
            {'matiere': 'Physique', 'date': '2026-11-30'},
            {'matiere': 'Chimie', 'date': '2026-12-01'},
          ],
        },
        campus,
        today,
      );
      expect(r.items.map((e) => e.date), [null, null, null, '2026-12-01']);
      expect(r.items.map((e) => e.time), [null, '08:30', null, null]);
      expect(r.items.first.room, 'Amphi');
    });
  });

  test('unreadable → message, the manual form stays, nothing added', () async {
    final app = await atCours(FakeDocs({'unreadable': true, 'error': 'scan'}));
    await importDoc(app, 'timetable');
    expect(app.ob!.docMsg, S.docIllisible);
    expect(app.draft.timetable, isEmpty);
    expect(app.ob!.step, 2);
    app.dispose();
  });

  test('0 valid entries → same message', () async {
    final app = await atCours(
      FakeDocs(
        edt([
          {'weekday': 9, 'matiere': null},
        ]),
      ),
    );
    await importDoc(app, 'timetable');
    expect(app.ob!.docMsg, S.docIllisible);
    app.dispose();
  });

  test('quota → "Limite atteinte"', () async {
    final app = await atCours(FakeDocs({'unreadable': true, 'error': 'quota'}));
    await importDoc(app, 'timetable');
    expect(app.ob!.docMsg, S.docQuota);
    app.dispose();
  });

  test(
    'offline / no config → import disabled, verified import still offered',
    () async {
      final docs = FakeDocs(edt(const []), active: false);
      final app = await atCours(docs);
      expect(app.canImportDoc, isFalse);
      app.obDocSheet('timetable');
      expect(app.ob!.docKind, isNull);
      expect(docs.calls, 0);
      expect(app.importables, isNotEmpty, reason: 'SI2-Gr1 has verified data');
      app.obImport();
      // 27 verified entries; split slots of one subject come without a room,
      // Thu slots 1 and 3 (two subjects) are not imported
      expect(app.draft.timetable, hasLength(20));
      app.dispose();
      final off = await makeApp(profiles: MemProfiles());
      expect(off.canImportDoc, isFalse, reason: 'NoDocExtractor by default');
      off.dispose();
    },
  );

  test(
    'nothing saved before confirm; after confirm: source "document"',
    () async {
      final docs = FakeDocs(
        edt([
          {
            'weekday': 1,
            'start': '08:30',
            'matiere': 'Réseaux',
            'type': 'Cr',
            'salle': 'Salle 9',
          },
          {
            'weekday': 1,
            'start': '09:00',
            'matiere': 'Algo',
            'type': 'TD',
            'salle': 'Info 2',
          },
        ]),
      );
      final app = await atCours(docs);
      final profiles = app.profiles as MemProfiles;
      await importDoc(app, 'timetable');
      expect(docs.kind, 'timetable');
      expect(profiles.saves, 0);
      expect(app.sp, isNull);
      final placed = app.draft.timetable.single;
      expect(
        [placed.weekday, placed.slot, placed.mat, placed.room, placed.source],
        [1, 0, 'Réseaux', null, 'document'],
      );
      expect(app.ob!.pending.single.mat, 'Algo');
      // the student checks the pending row: picks the 10:10 slot
      app.obPending(app.ob!.pending.single);
      app.obCourseSlot(1);
      app.obCourseSave();
      expect(app.ob!.pending, isEmpty);
      expect(app.draft.timetable.map((e) => e.slot), [0, 1]);
      expect(profiles.saves, 0);
      app.obNext();
      app.obNext();
      await app.obFinish();
      expect(profiles.saves, 1);
      expect(app.sp!.timetable.map((e) => e.source), ['document', 'document']);
      expect(app.merged.edtSource, EdtSource.profile);
      app.dispose();
    },
  );

  test(
    'exams from a document: verified data still wins, conflict shown',
    () async {
      final docs = FakeDocs({
        'unreadable': false,
        'exams': [
          {
            'matiere': 'Architecture des systèmes',
            'date': '2026-12-16',
            'heure': '11:00',
            'salle': 'Salle B',
          },
          {
            'matiere': 'Anglais',
            'date': '2026-15-40',
            'heure': '09:00',
            'salle': null,
          },
        ],
      });
      final app = await atCours(docs);
      app.obNext(); // → Examens
      await importDoc(app, 'exams');
      final fill = app.draft.exams.firstWhere((e) => e.fills == 'archi');
      expect(
        [fill.room, fill.time, fill.source],
        ['Salle B', '11:00', 'document'],
      );
      final own = app.draft.exams.firstWhere((e) => e.fills == null);
      expect([own.mat, own.date, own.time], ['Anglais', null, '09:00']);
      final m = app.draftMerged;
      final archi = m.exams.firstWhere((e) => e.id == 'archi');
      expect(archi.room, 'Salle B');
      expect(archi.time, 10 * 60, reason: 'the verified 10:00 wins');
      expect(m.conflicts.single.line, contains('donnée vérifiée : 10:00'));
      app.dispose();
    },
  );
}
