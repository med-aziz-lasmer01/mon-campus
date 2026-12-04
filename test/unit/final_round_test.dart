// The last round: history delete, exams owned by the student, explain then
// quiz, attachments confirmed before sending, first-launch guide.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';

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

  test('a new student has no exam until they add one', () async {
    final app = await makeApp(
      profiles: MemProfiles(profileOf('Sana', 'SI2-Gr1')),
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

  test('the guide: new student only, and only once', () async {
    final app = await makeApp(profiles: MemProfiles());
    app.startOnboarding();
    app.obGroupe('SI2-Gr1');
    app.obNext();
    await idle();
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
    again.obNext();
    await idle();
    expect(again.screen, isNot(11));
    again.dispose();

    // a student already registered (an update of the app) never sees it
    final old = await makeApp();
    expect(old.screen, isNot(11));
    old.dispose();
  });
}
