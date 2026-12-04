// Campy's saved conversations, on the phone (shared_preferences). The ASK
// messages only: quiz rounds belong to the revision loop.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../logic/photo_quiz.dart';

class ChatLine {
  const ChatLine(this.student, this.text, {this.ok, this.note});

  /// Written by the student (else by Campy).
  final bool student;
  final String text;

  /// A graded answer: Juste (true) or Pas tout à fait (false).
  final bool? ok;
  final String? note;

  Map<String, dynamic> toJson() => {
    's': student,
    't': text,
    'ok': ?ok,
    'n': ?note,
  };
  static ChatLine fromJson(Map<String, dynamic> j) => ChatLine(
    j['s'] as bool,
    j['t'] as String,
    ok: j['ok'] as bool?,
    note: j['n'] as String?,
  );
}

class Conversation {
  Conversation(
    this.id,
    this.at, {
    this.lines = const [],
    this.photo = const [],
    this.photoAt = 0,
    this.page = '',
    this.pageQuiz = const [],
    this.offer = false,
  });
  final String id;
  final String at; // ISO-8601, when it began
  List<ChatLine> lines;

  /// A revision in progress.
  List<PhotoQuestion> photo;
  int photoAt;

  /// The course page sent in this conversation: its text and its questions.
  String page;
  List<PhotoQuestion> pageQuiz;

  /// "T7eb nquizik 3lih ?" is waiting for its answer.
  bool offer;

  /// The first message of the student.
  String get title {
    final t =
        (lines.where((l) => l.student).firstOrNull ?? lines.firstOrNull)?.text ??
        '';
    final one = t.replaceAll('\n', ' ').trim();
    return one.length > 60 ? '${one.substring(0, 60)}…' : one;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'at': at,
    'lines': [for (final l in lines) l.toJson()],
    if (photoAt < photo.length) ...{
      'photo': [for (final q in photo) q.toJson()],
      'photoAt': photoAt,
    },
    if (page.isNotEmpty) 'page': page,
    if (pageQuiz.isNotEmpty)
      'pageQuiz': [for (final q in pageQuiz) q.toJson()],
    if (offer) 'offer': true,
  };
  static Conversation fromJson(Map<String, dynamic> j) => Conversation(
    j['id'] as String,
    j['at'] as String,
    lines: [
      for (final l in j['lines'] as List)
        ChatLine.fromJson(l as Map<String, dynamic>),
    ],
    photo: [
      for (final q in j['photo'] as List? ?? const [])
        PhotoQuestion.fromJson(q as Map<String, dynamic>),
    ],
    photoAt: j['photoAt'] as int? ?? 0,
    page: j['page'] as String? ?? '',
    pageQuiz: [
      for (final q in j['pageQuiz'] as List? ?? const [])
        PhotoQuestion.fromJson(q as Map<String, dynamic>),
    ],
    offer: j['offer'] as bool? ?? false,
  );
}

class ChatHistory {
  static const key = 'campy.history.v1';
  static const max = 50;

  /// Oldest first.
  final List<Conversation> all = [];

  /// Deleted by the student: the cloud copy never brings them back.
  final Set<String> deleted = {};

  /// The conversation on screen; null = a fresh one, not saved yet.
  String? currentId;
  String? _saved;

  Conversation? get current => all.where((c) => c.id == currentId).firstOrNull;

  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    all.clear();
    deleted.clear();
    currentId = null;
    _saved = raw;
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      all.addAll([
        for (final c in j['all'] as List)
          Conversation.fromJson(c as Map<String, dynamic>),
      ]);
      currentId = j['current'] as String?;
      deleted.addAll([
        for (final id in j['deleted'] as List? ?? const []) id as String,
      ]);
    } catch (_) {
      all.clear(); // unreadable: start again
    }
  }

  Future<void> save() async {
    while (all.length > max) {
      all.removeAt(0);
    }
    final raw = jsonEncode({
      'current': currentId,
      if (deleted.isNotEmpty) 'deleted': deleted.toList(),
      'all': [for (final c in all) c.toJson()],
    });
    if (raw == _saved) return;
    _saved = raw;
    await (await SharedPreferences.getInstance()).setString(key, raw);
  }

  /// One conversation goes; the others, and the one on screen, stay.
  Future<void> remove(String id) async {
    all.removeWhere((c) => c.id == id);
    if (currentId == id) currentId = null;
    deleted.add(id);
    await save();
  }

  Future<void> clear() async {
    deleted.clear();
    all.clear();
    currentId = null;
    _saved = null;
    await (await SharedPreferences.getInstance()).remove(key);
  }

  /// Conversations found in campy_messages (rows with meta.conv) that the
  /// phone does not have.
  void restore(List<Map<String, dynamic>> rows) {
    final found = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      final meta = r['meta'];
      final id = meta is Map ? meta['conv'] : null;
      if (id is String) found.putIfAbsent(id, () => []).add(r);
    }
    for (final e in found.entries) {
      if (all.any((c) => c.id == e.key) || deleted.contains(e.key)) continue;
      final list = e.value
        ..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
      all.add(
        Conversation(
          e.key,
          '${list.first['created_at'] ?? ''}',
          lines: [
            for (final r in list)
              ChatLine(r['role'] == 'student', '${r['body']}'),
          ],
        ),
      );
    }
    all.sort((a, b) => a.at.compareTo(b.at));
    currentId ??= all.lastOrNull?.id;
  }
}
