// The student's course materials (photos and PDFs), kept per subject. A view
// over what the student already put in the app: Capture pages, Campy's « + »
// files and what they add in a subject's gallery. On the phone only
// (shared_preferences); the files themselves are copies in app storage.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../logic/photo_quiz.dart';

/// One course material.
class Support {
  Support({
    required this.id,
    required this.subject,
    required this.path,
    required this.ext,
    required this.at,
    this.text = '',
    this.from = 'gallery',
    this.questions = const [],
  });
  final String id, subject, path, ext;

  /// ISO-8601, when it was added.
  final String at;

  /// The text read in it (doc-extract); empty = not read yet.
  String text;

  /// 'capture' | 'campy' | 'gallery'.
  final String from;

  /// Questions proposed from this material (the « 2 min quiz »).
  List<PhotoQuestion> questions;

  bool get isPdf => ext == 'pdf';

  Map<String, dynamic> toJson() => {
    'id': id,
    'subject': subject,
    'path': path,
    'ext': ext,
    'at': at,
    if (text.isNotEmpty) 'text': text,
    'from': from,
    if (questions.isNotEmpty)
      'questions': [for (final q in questions) q.toJson()],
  };
  static Support fromJson(Map<String, dynamic> j) => Support(
    id: j['id'] as String,
    subject: j['subject'] as String,
    path: j['path'] as String,
    ext: j['ext'] as String,
    at: j['at'] as String,
    text: j['text'] as String? ?? '',
    from: j['from'] as String? ?? 'gallery',
    questions: [
      for (final q in j['questions'] as List? ?? const [])
        PhotoQuestion.fromJson(q as Map<String, dynamic>),
    ],
  );
}

class SupportStore {
  static const key = 'mc.supports.v1';

  final List<Support> all = [];

  /// Subjects the student deleted: not listed again (their name may still be
  /// in the timetable).
  final Set<String> hidden = {};
  static const hiddenKey = 'mc.supports.hidden';

  Future<void> load() async {
    all.clear();
    hidden.clear();
    final prefs = await SharedPreferences.getInstance();
    hidden.addAll(prefs.getStringList(hiddenKey) ?? const []);
    final raw = prefs.getString(key);
    if (raw == null) return;
    try {
      all.addAll([
        for (final x in jsonDecode(raw) as List)
          Support.fromJson(x as Map<String, dynamic>),
      ]);
    } catch (_) {
      all.clear();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(hiddenKey, hidden.toList());
    await prefs.setString(key, jsonEncode([for (final s in all) s.toJson()]));
  }

  /// One material goes; the others of its subject are numbered again from 1
  /// (their number is their place).
  Future<void> remove(String id) async {
    all.removeWhere((s) => s.id == id);
    await save();
  }

  /// The gallery of [subject] is emptied; the subject stays.
  Future<void> clearGallery(String subject) async {
    all.removeWhere((s) => s.subject == subject);
    await save();
  }

  /// The subject and its gallery go.
  Future<void> removeSubject(String subject) async {
    all.removeWhere((s) => s.subject == subject);
    hidden.add(subject);
    await save();
  }

  /// The materials of [subject], oldest first. Their position + 1 is the
  /// number shown on each one.
  List<Support> of(String subject) {
    final mine = [
      for (final (i, s) in all.indexed)
        if (s.subject == subject) (i, s),
    ];
    // the order they were added in (the list is already in that order)
    mine.sort((a, b) {
      final c = a.$2.at.compareTo(b.$2.at);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final x in mine) x.$2];
  }

  int count(String subject) => all.where((s) => s.subject == subject).length;

  Future<void> add(Support s) async {
    hidden.remove(s.subject);
    all.add(s);
    await save();
  }

  Future<void> clear() async {
    all.clear();
    hidden.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
    await prefs.remove(hiddenKey);
  }
}
