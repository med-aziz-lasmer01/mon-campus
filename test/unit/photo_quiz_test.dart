// Campy "+": a photo is read, then revised in the chat with deterministic
// grading. Fake clients only.
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/doc_extractor.dart';
import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/logic/photo_quiz.dart';
import 'package:mon_campus/state/app_state.dart';

import '../helpers.dart';
import 'llm_test.dart' show FakeLlm, rep, idle;

const page = {
  'unreadable': false,
  'text': 'Le commutateur utilise une table pour acheminer la trame.',
  'questions': [
    {
      'q': 'Chnowa yesta3mel el commutateur?',
      'attendu': 'Une table de commutation.',
      'cles': ['table'],
    },
    {
      'q': 'Chnowa yacheminih?',
      'attendu': 'La trame.',
      'cles': ['trame', 'routeur'], // "routeur" is not in the page
    },
    {
      'q': 'Question inventée',
      'attendu': 'x',
      'cles': ['satellite'],
    },
  ],
};

class FakeDocs implements DocExtractor {
  FakeDocs(this.reply, {this.active = true});
  Map<String, dynamic> reply;
  @override
  bool active;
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
    return reply;
  }
}

class Gallery implements DocSource {
  @override
  Future<List<PickedDoc>> pickFiles() async => [docOf('page.jpg')];
  @override
  Future<PickedDoc?> camera() async => null;
  @override
  Future<PickedDoc?> gallery() async => docOf('page.jpg');
  @override
  Future<PickedDoc?> pdf() async => docOf('cours.pdf');
  @override
  Future<List<PickedDoc>> lost() async => lostDocs;
  List<PickedDoc> lostDocs = const [];
}

Future<(AppState, FakeDocs, FakeLlm)> appWith(
  Map<String, dynamic> reply, {
  bool active = true,
}) async {
  final docs = FakeDocs(reply, active: active);
  final llm = FakeLlm((_) => rep('general', 'x'));
  final app = await makeApp(docs: docs, docSource: Gallery(), llm: llm);
  app.reduceMotion = true;
  return (app, docs, llm);
}

List<String> said(AppState app) => [
  for (final m in app.chat.thread) m.custom?.dj ?? m.text!,
];

/// "+", pick, then "Envoyer" with [message].
Future<void> send(AppState app, [String message = 'quiz me']) async {
  await app.attach();
  await app.sendAttached(message);
}

const sent = 'quiz me\n📎 1 photo';

void main() {
  test('only what the photo proves is kept', () {
    final q = readNotes(page);
    expect(q.map((x) => x.cles), [
      ['table'],
      ['trame'],
    ]);
    expect(readNotes({...page, 'unreadable': true}), isEmpty);
    expect(readNotes({...page, 'text': ' '}), isEmpty);
  });

  test('photo → question → Juste / Pas tout à fait, no model call', () async {
    final (app, docs, llm) = await appWith(page);
    await send(app);
    expect(docs.kinds, ['notes']);
    expect(said(app), [sent, 'Chnowa yesta3mel el commutateur?']);
    app.submit('yesta3mel table');
    await idle();
    expect(said(app).sublist(3), [S.juste, 'Chnowa yacheminih?']);
    app.submit('el paquet');
    await idle();
    expect(said(app).sublist(6), [
      '${S.pasToutAFait}\nRéponse attendue : La trame.',
      S.photoFini,
    ]);
    expect(llm.calls, 0);
    for (final line in said(app)) {
      expect(line, isNot(matches(RegExp(r'\d+\s*/\s*\d+'))), reason: line);
    }
    // the revision is over: a message goes to Campy again
    app.submit('merci barcha');
    await idle();
    expect(llm.calls, 1);
    app.dispose();
  });

  test('unreadable photo → only the message', () async {
    final (app, _, _) = await appWith({'unreadable': true});
    final seed = app.user.pageCounts.toString();
    await send(app);
    expect(said(app), [sent, S.imageIllisible]);
    expect(app.chat.photoQuiz, isFalse);
    expect(app.user.pageCounts.toString(), seed);
    app.dispose();
  });

  for (final (error, message) in [
    ('quota', S.campyLimite),
    ('busy', S.campyOccupe),
    ('network', S.campyHorsLigne),
  ]) {
    test('$error → said as it is, not "unreadable"', () async {
      final (app, _, _) = await appWith({'unreadable': true, 'error': error});
      await send(app);
      expect(said(app).last, message);
      app.dispose();
    });
  }

  test('"Nouvelle conversation" ends the revision', () async {
    final (app, _, _) = await appWith(page);
    await send(app);
    app.newConversation();
    expect([app.chat.photoQuiz, app.chat.thread], [false, isEmpty]);
    app.dispose();
  });
}
