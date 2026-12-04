// Android may kill the app while a picker is open: the pick is recovered.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/state/app_state.dart';

import '../helpers.dart';
import 'photo_quiz_test.dart' show FakeDocs, Gallery, page;

void main() {
  Future<AppState> restart(Map<String, Object?> pending, FakeDocs docs) async {
    final src = Gallery()..lostDocs = [docOf('recovered.jpg')];
    final app = await makeApp(
      docs: docs,
      docSource: src,
      prefs: {
        AppState.pickKey: jsonEncode({
          ...pending,
          'at': DateTime(2026, 12, 2, 11, 29).toIso8601String(),
        }),
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return app;
  }

  test('a Campy "+" pick comes back to the preview, not sent', () async {
    final docs = FakeDocs(page);
    final app = await restart({'for': 'campy', 'pdf': false}, docs);
    expect(app.screen, 7);
    expect(docs.kinds, isEmpty);
    expect(app.attached.single.path, 'recovered.jpg');
    app.dispose();
  });

  test('an import pick reopens its step and reads the document', () async {
    final docs = FakeDocs({
      'doc_type': 'timetable',
      'unreadable': false,
      'group_detected': 'SI2-Gr1',
      'entries': [
        {
          'weekday': 1,
          'start': '08:30',
          'end': '10:00',
          'matiere': 'JEE',
          'type': 'TP',
          'salle': 'Info 3',
        },
      ],
      'exams': <Object>[],
    });
    final app = await restart({
      'for': 'import',
      'editing': true,
      'step': 2,
    }, docs);
    expect([app.screen, docs.kinds], [
      10,
      ['auto'],
    ]);
    expect(app.ob!.review!.entries.single.mat, 'JEE');
    app.dispose();
  });
}
