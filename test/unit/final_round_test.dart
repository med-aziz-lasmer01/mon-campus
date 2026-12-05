// The last round: history delete, exams owned by the student, explain then
// quiz, attachments confirmed before sending, first-launch guide.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/logic/day_view.dart';

import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../fixtures/profiles.dart';
import '../helpers.dart';
import 'llm_test.dart' show FakeLlm, rep;
import 'photo_quiz_test.dart' show FakeDocs, page;

class Three implements DocSource {
  @override
  Future<List<PickedDoc>> pickFiles() async => [
    docOf('a.pdf'),
    docOf('b.pdf'),
    docOf('c.jpg'),
  ];
  @override
  Future<PickedDoc?> camera() async => docOf('shot.jpg');
  @override
  Future<PickedDoc?> gallery() async => docOf('page.jpg');
  @override
  Future<PickedDoc?> pdf() async => docOf('cours.pdf');
  @override
  Future<List<PickedDoc>> lost() async => const [];
}

Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 80));

Future<(AppState, FakeDocs, FakeLlm)> campy() async {
  final docs = FakeDocs(page);
  final llm = FakeLlm((_) => rep('general', 'El objet houwa instance.'));
  final app = await makeApp(
    docs: docs,
    docSource: Three(),
    llm: llm,
    profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
  );
  app.reduceMotion = true;
  return (app, docs, llm);
}

String last(AppState app) =>
    app.chat.thread.last.custom?.dj ?? app.chat.thread.last.answer!.dj;

void main() {
  test('deleting one conversation keeps the others, after a restart', () async {
    final app = await makeApp();
    app.reduceMotion = true;
    Future<void> say(String q) async {
      app.submit(q);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }

    await say('aslema');
    await say('wyn n3adi taw');
    final a = app.history.currentId!;
    app.newConversation();
    await say('wa9tech el devoir');
    final b = app.history.currentId!;

    app.openHistory();
    app.askDelete(a);
    await app.deleteConversation();
    expect(app.history.all.map((c) => c.id), [b]);
    // the open chat was B: it stays on screen
    expect(app.history.currentId, b);
    expect(app.chat.askTurns.first.text, 'wa9tech el devoir');
    await idle();

    await app.history.load();
    expect(app.history.all.map((c) => c.id), [b]);
    // never brought back by the cloud copy
    app.history.restore([
      {'role': 'student', 'body': 'aslema', 'meta': {'conv': a}},
    ]);
    expect(app.history.all.map((c) => c.id), [b]);
    app.dispose();
  });

  test('a new student sees the exams published for their class only', () async {
    final si2 = await makeApp(
      profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
    );
    expect(si2.exams, hasLength(3));
    si2.dispose();
    final app = await makeApp(
      profiles: MemProfiles(profileOf('Sana', 'TIC3')),
    );
    expect(app.exams, isEmpty);
    expect(app.nearestExam, isNull);
    // the shared campus data is there
    expect(app.campus.roomIds, hasLength(26));
    expect(app.campus.announcements, hasLength(2));
    app.dispose();
  });

  test('"+" never sends before "Envoyer"; cancel sends nothing', () async {
    final (app, docs, llm) = await campy();
    await app.attach();
    expect(app.attached, hasLength(3));
    expect([docs.kinds, llm.calls, app.chat.thread], [isEmpty, 0, isEmpty]);
    app.cancelAttached();
    expect([app.attached, docs.kinds, llm.calls], [isEmpty, isEmpty, 0]);

    await app.attach();
    await app.sendAttached('Quiz me on this');
    expect(docs.kinds, ['notes', 'notes', 'notes']);
    expect(app.chat.thread.first.text, 'Quiz me on this\n📎 1 photo · 2 PDF');
    expect(app.chat.photoQuiz, isTrue);
    app.dispose();
  });

  test('explain first; the quiz starts only after yes', () async {
    final (app, _, llm) = await campy();
    app.submit("fassarli l'objet");
    await idle();
    expect(llm.calls, 1);
    expect(app.chat.thread.map((m) => m.answer?.dj).nonNulls, [
      'El objet houwa instance.',
    ]);
    expect(last(app), S.offreQuiz['aeb']);
    expect(app.chat.photoQuiz, isFalse);

    // a page was sent: it is explained, then offered, then quizzed on "ey"
    await app.attach();
    await app.sendAttached('');
    await idle();
    expect(last(app), S.offreQuiz.values.firstWhere((v) => v == last(app)));
    expect(app.chat.photoQuiz, isFalse);
    app.submit('ey');
    await idle();
    expect(app.chat.photoQuiz, isTrue);
    expect(last(app), 'Chnowa yesta3mel el commutateur?');

    // another subject stops the quiz at once
    app.submit('fassarli el routeur');
    await idle();
    expect(app.chat.photoQuiz, isFalse);
    expect(last(app), S.offreQuiz['aeb']);

    // "le": no quiz
    app.submit('le');
    await idle();
    expect(app.chat.photoQuiz, isFalse);
    expect(last(app), S.dacc['aeb']);
    app.dispose();
  });

  test('a revision plan: one concrete step, no method, no refusal', () async {
    final (app, _, llm) = await campy();
    for (final q in [
      'a3tini plan de revision',
      'donne-moi un planning de révision',
      'a3mli psf nadhhm feha wa9ty el revision',
    ]) {
      app.submit(q);
      await idle();
      final r = last(app);
      expect(r, contains('+'), reason: r);
      expect(r, matches(RegExp('Sobli|Envoie|ekteb|écris')), reason: r);
      expect(
        r,
        isNot(matches(RegExp('Pomodoro|par c|ma nna3tich|ne donne pas'))),
      );
      app.newConversation();
    }
    expect(llm.calls, 0);
    app.dispose();
  });

  test("the guide: after C'est noté, new student only, and only once", () async {
    final app = await makeApp(profiles: MemProfiles());
    app.startOnboarding();
    app.obGroupe('SI2-Gr1');
    app.obNext(); // Toi → Cours: not the guide
    expect([app.screen, app.draft.step], [10, 2]);
    app.obNext();
    app.obNext(); // → C'est noté
    expect([app.screen, app.draft.step], [10, 4]);
    await app.obFinish();
    expect([app.screen, app.sp!.groupe], [11, 'SI2-Gr1']);
    app.finishGuide();
    expect(app.screen, isNot(11));
    expect(app.guideSeen, isTrue);
    app.dispose();

    final again = await makeApp(
      profiles: MemProfiles(),
      prefs: {AppState.guideSeenKey: true},
    );
    again.startOnboarding();
    await again.obFinish();
    expect(again.screen, isNot(11));
    again.dispose();

    // a student already registered (an update of the app) never sees it
    final old = await makeApp();
    expect(old.screen, isNot(11));
    old.dispose();
  });

  test('Matières: numbered from 1 in the order added, Campy answers from them',
      () async {
    final docs = FakeDocs(page);
    final llm = FakeLlm((_) => rep('general', 'Le commutateur apprend les MAC.'));
    final app = await makeApp(
      docs: docs,
      docSource: Three(),
      llm: llm,
      profiles: MemProfiles(azizSkipped()),
    );
    app.reduceMotion = true;
    const s = 'Services des réseaux';
    const gestion = "Gestion d'entrepri";
    expect(app.subjects, contains(s));
    app.openMatiere(s);
    await app.addSupport('gallery');
    await app.addSupport('gallery');
    await app.addSupport('pdf');
    final list = app.supports.of(s);
    expect([for (final x in list) x.ext], ['jpg', 'jpg', 'pdf']);
    expect(list.every((x) => x.text.isNotEmpty), isTrue);
    expect(app.supports.count('Proba et statistique'), 0);
    // other subject: its own numbering starts again at 1
    app.openMatiere(gestion);
    await app.addSupport('camera');
    expect(app.supports.of(gestion), hasLength(1));

    app.submit('fassarli el commutateur fi Services des reseaux');
    await idle();
    expect(llm.page, contains('[Support 1]'));
    expect(llm.page, contains('[Support 3]'));
    // a question about another subject does not borrow them
    app.newConversation();
    app.submit('fassarli el graphe fi Proba et statistique');
    await idle();
    expect(llm.page, isEmpty);
    app.dispose();
  });

  test('a new student with a typed class has no timetable', () async {
    final app = await makeApp(
      profiles: MemProfiles(profileOf('Sana', 'TIC3')),
    );
    expect(app.sday.classes(app.today), isEmpty);
    expect(app.subjects, isEmpty);
    app.dispose();
  });

  test('Matières: deletions ask first; numbers close up; a new timetable keeps galleries',
      () async {
    final docs = FakeDocs(page);
    final app = await makeApp(
      docs: docs,
      docSource: Three(),
      profiles: MemProfiles(
        profileOf('Aziz', 'TIC3', timetable: si2Week()),
      ),
    );
    app.reduceMotion = true;
    const s = 'Services des réseaux';
    app.openMatiere(s);
    for (final src in ['gallery', 'gallery', 'pdf']) {
      await app.addSupport(src);
    }
    final ids = [for (final x in app.supports.of(s)) x.id];
    expect(ids, hasLength(3));

    // delete photo 2: asked first, "Non" deletes nothing
    app.askMatDelete('one', 2);
    expect(app.supports.of(s), hasLength(3));
    app.cancelMatDelete();
    expect(app.supports.of(s), hasLength(3));
    app.askMatDelete('one', 2);
    await app.confirmMatDelete();
    expect([for (final x in app.supports.of(s)) x.id], [ids[0], ids[2]]);

    // a new timetable: the gallery stays, archived when the subject left
    app.mesDonnees();
    app.draft.timetable.clear();
    await app.obSave();
    app.ob = null;
    expect(app.inTimetable(s), isFalse);
    expect(app.subjects, contains(s));
    expect(app.supports.of(s), hasLength(2));
    // the timetable comes back
    app.mesDonnees();
    app.draft.timetable.addAll(si2Week());
    await app.obSave();
    app.ob = null;
    expect(app.inTimetable(s), isTrue);

    // the whole gallery: asked, cancelled, then confirmed; the subject stays
    app.openMatiere(s);
    app.askMatDelete('gallery');
    app.cancelMatDelete();
    expect(app.supports.of(s), hasLength(2));
    app.askMatDelete('gallery');
    await app.confirmMatDelete();
    expect(app.supports.of(s), isEmpty);
    expect(app.subjects, contains(s));

    // the subject itself
    await app.addSupport('gallery');
    app.askMatDelete('subject');
    app.cancelMatDelete();
    expect(app.subjects, contains(s));
    app.askMatDelete('subject');
    await app.confirmMatDelete();
    expect(app.subjects, isNot(contains(s)));
    expect(app.supports.of(s), isEmpty);
    app.dispose();
  });

  Future<AppState> at(DateTime when) => makeApp(
    clock: FixedClock(when),
    profiles: MemProfiles(azizSkipped()),
  );

  test('only revision rooms: 15, never a computer room or a lab', () async {
    final app = await at(DateTime(2026, 12, 3, 12, 0));
    final ids = app.campus.studyRoomIds;
    expect(ids, hasLength(15));
    expect(ids.where((r) => r.startsWith('Info') || r.startsWith('Lab')), isEmpty);
    expect(ids, isNot(contains('LP3')));
    final c = app.counts;
    expect(c.libres + c.occ + c.nv, 15);
    expect(ids, contains(app.decRoom));
    app.dispose();
  });

  test('a room only during a trou, between two classes', () async {
    // Thursday: 08:30, 10:10, then 13:30 → trou 11:40–13:30
    final trou = await at(DateTime(2026, 12, 3, 12, 0));
    expect(trou.view.kind, DayKind.trou);
    expect(trou.cardDecision!.room, isNotNull);
    trou.dispose();
    for (final when in [
      DateTime(2026, 12, 3, 8, 45), // in class
      DateTime(2026, 12, 3, 10, 5), // a ten-minute break
      DateTime(2026, 12, 3, 8, 0), // before the first class
    ]) {
      final app = await at(when);
      expect(app.view.kind, DayKind.day, reason: '$when');
      expect(app.cardDecision, isNull, reason: '$when');
      app.dispose();
    }
  });

  test('after the last class: the next teaching day, Sunday skipped', () async {
    final app = await at(DateTime(2026, 12, 5, 13, 30)); // Saturday
    expect(app.view.kind, DayKind.preview);
    expect(app.previewDay!.iso, '2026-12-07'); // Monday
    // Monday has a trou: its decision is previewed
    expect(app.cardDecision!.freeFrom.day.iso, '2026-12-07');
    app.dispose();
  });

  test('holidays: no room, the reprise and the next exam', () async {
    for (final (day, back) in [
      (DateTime(2026, 12, 17, 11, 0), '2026-12-28'),
      (DateTime(2027, 3, 24, 11, 0), '2027-04-05'),
    ]) {
      final app = await at(day);
      expect(app.view.kind, DayKind.holiday, reason: '$day');
      expect(app.view.day!.iso, back);
      expect(app.cardDecision, isNull);
      app.dispose();
    }
    // an online campus.json without the key keeps the bundled holidays
    final app = await at(DateTime(2026, 12, 17, 11, 0));
    final old = jsonDecode(
      File('assets/data/campus.json').readAsStringSync(),
    ) as Map<String, dynamic>..remove('holidays');
    await app.campusRepo.applyJson(jsonEncode(old));
    expect(app.campus.holidays, hasLength(2));
    app.dispose();
  });

  test('"2 min quiz": one question of the own material, no score', () async {
    final app = await makeApp(
      docs: FakeDocs(page),
      docSource: Three(),
      profiles: MemProfiles(azizSkipped()),
    );
    app.reduceMotion = true;
    app.openMatiere('Services des réseaux');
    await app.addSupport('gallery');
    expect(S.bark, '2 min quiz');
    app.bark();
    expect([app.screen, app.quickLeft], [7, 120]);
    expect(app.chat.photoQuiz, isTrue);
    app.submit('yesta3mel table');
    expect(app.quickLeft, isNull);
    expect(app.chat.photoQuiz, isFalse, reason: 'one question only');
    expect(app.chat.thread.map((m) => m.custom?.dj), contains(S.juste));
    app.dispose();
  });

  test('an announcement removed from this list stays in the campus data',
      () async {
    final app = await at(DateTime(2026, 12, 2, 11, 30));
    final id = app.annsSorted.first.id;
    app.dismiss(id);
    expect(app.annsSorted.map((a) => a.id), isNot(contains(id)));
    expect(app.campus.announcements.map((a) => a.id), contains(id));
    await idle();
    expect(app.user.dismissedIds, contains(id));
    app.dispose();
  });
}
