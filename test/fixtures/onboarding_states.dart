// Registration form states — test fixtures ONLY.
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/logic/doc_import.dart';
import 'package:mon_campus/state/app_state.dart';

import 'profiles.dart';

const obStates = [
  'toi',
  'toi-err',
  'toi-ok',
  'cours',
  'cours-sheet',
  'cours-edit',
  'cours-doc',
  'doc-sheet',
  'cours-pending-sheet',
  'examens',
  'exam-sheet',
  'fill-room',
  'fill-time',
  'fill-date',
  'note',
  'review',
  'erase',
];

/// A conflicting answer for a verified field (archi time is 10:00).
const conflictFill = ProfileExam(
  id: 'f-archi',
  fills: 'archi',
  mat: 'Architecture des systèmes',
  time: '11:00',
);

/// Puts the registration form of a fresh (unregistered) app in state [v].
void obEntry(AppState app, String v) {
  app.ob = null;
  app.startOnboarding();
  final d = app.draft;
  void out() => app.show(10, anim: false);
  if (v == 'toi') return out();
  if (v == 'toi-err') {
    app.obPrenom('Az1z');
    return out();
  }
  app.obPrenom('Aziz');
  app.obGroupe('SI2-Gr1');
  if (v == 'toi-ok') return out();
  d.step = 2;
  app.obDay(3);
  app.obImport();
  if (v == 'cours') return out();
  if (v == 'cours-sheet') {
    app.obCourse(3, 2);
    return out();
  }
  if (v == 'cours-edit') {
    app.obCourse(3, 0);
    return out();
  }
  if (v == 'doc-sheet') {
    app.ob!.docMsg = S.docQuota;
    app.ob!.docSheet = true;
    return out();
  }
  if (v == 'cours-doc' || v == 'cours-pending-sheet') {
    // the review grid of an imported week
    app.ob!.review = DocReview(
      [
        DocEntry(
          weekday: 1,
          start: 510,
          end: 600,
          mat: 'Algorithmes II',
          type: 'Cr',
          room: 'Salle 1',
        ),
        DocEntry(
          weekday: 1,
          start: 540,
          end: 630,
          mat: 'Anglais',
          type: 'TD',
          roomText: 'B12',
          flags: {'horaire', 'conflit'},
        ),
        DocEntry(weekday: 3, start: 710, end: 800, mat: 'Archi'),
        DocEntry(weekday: 5, mat: 'JEE', type: 'TP', flags: {'creneau'}),
      ],
      const [DocExam(mat: 'Anglais', date: '2026-12-21', time: '09:00')],
    );
    if (v == 'cours-pending-sheet') {
      final e = app.ob!.review!.entries[1];
      app.obReviewEdit(1, 0, e);
    }
    return out();
  }
  d.step = 3;
  d.exams.addAll([sitting[0], sitting[2]]);
  d.exams.add(
    const ProfileExam(
      id: 'f-archi',
      fills: 'archi',
      mat: 'Architecture des systèmes',
      room: 'Salle B',
    ),
  );
  d.exams.add(
    const ProfileExam(id: 'e1', mat: 'Anglais technique', date: '2026-12-21'),
  );
  if (v == 'examens') return out();
  if (v == 'exam-sheet') {
    app.obExam();
    return out();
  }
  if (v == 'fill-room') {
    app.obFill('archi', 'room');
    return out();
  }
  if (v == 'fill-time') {
    app.obFill('reseaux', 'time');
    return out();
  }
  if (v == 'fill-date') {
    app.obFill('reseaux', 'date');
    return out();
  }
  d.step = 4;
  if (v == 'note') return out();
  // "Mes données": saved values + a conflict with verified data
  app.ob = ObState(
    ProfileDraft(
      step: 4,
      prenom: 'Aziz',
      groupe: 'SI2-Gr1',
      timetable: [...d.timetable],
      exams: [...d.exams, conflictFill],
    ),
    editing: true,
  );
  if (v == 'erase') app.obErase();
  out();
}
