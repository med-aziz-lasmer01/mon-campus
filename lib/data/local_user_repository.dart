import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/status.dart';
import 'models.dart';
import 'user_repository.dart';

/// shared_preferences + files in the app documents directory.
class LocalUserRepository extends UserRepository {
  LocalUserRepository({
    Future<String> Function()? bundled,
    this.docs = getApplicationDocumentsDirectory,
  }) : _bundled =
           bundled ?? (() => rootBundle.loadString('assets/data/student.json'));

  static const _key = 'mc.user.v1';
  final Future<String> Function() _bundled;
  final Future<Directory> Function()? docs;

  late StudentData _student;
  final List<Mark> _reports = [], _checkins = [];
  final List<Releve> _releves = [];
  final List<Attempt> _attempts = [];
  final Map<String, Map<String, bool>> _toggles = {};
  bool _notif = true;
  final Set<String> _read = {}, _notified = {}, _dismissed = {};
  final Map<String, int> _counts = {};
  final Map<String, List<String?>> _lu = {};

  @override
  StudentData get student => _student;
  @override
  List<Mark> get reports => _reports;
  @override
  List<Mark> get checkins => _checkins;
  @override
  List<Releve> get releves => _releves;
  @override
  List<Attempt> get attempts => _attempts;
  @override
  Map<String, Map<String, bool>> get toggles => _toggles;
  @override
  bool get notif => _notif;
  @override
  set notif(bool v) => _notif = v;
  @override
  Set<String> get readIds => _read;
  @override
  Set<String> get dismissedIds => _dismissed;
  @override
  Set<String> get notifiedIds => _notified;
  @override
  bool firstLaunch = true;
  @override
  Map<String, int> get pageCounts => _counts;
  @override
  Map<String, List<String?>> get lu => _lu;

  @override
  Future<void> load() async {
    final j = jsonDecode(await _bundled());
    if (j is! Map<String, dynamic>) throw SchemaError('student: objet attendu');
    _student = StudentData.fromJson(j);
    for (final p in _student.pages) {
      _lu[p.id] = [for (final l in p.lignes) l.txt];
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    firstLaunch = raw == null;
    if (raw == null) return;
    try {
      final s = jsonDecode(raw) as Map<String, dynamic>;
      _reports.addAll([
        for (final x in s['reports'] as List)
          Mark.fromJson(x as Map<String, dynamic>),
      ]);
      _checkins.addAll([
        for (final x in s['checkins'] as List)
          Mark.fromJson(x as Map<String, dynamic>),
      ]);
      for (final x in s['releves'] as List? ?? const []) {
        try {
          _releves.add(Releve.fromJson(x as Map<String, dynamic>));
        } catch (_) {}
      }
      _attempts.addAll([
        for (final x in s['attempts'] as List)
          Attempt.fromJson(x as Map<String, dynamic>),
      ]);
      (s['toggles'] as Map<String, dynamic>).forEach(
        (k, v) => _toggles[k] = (v as Map<String, dynamic>).map(
          (a, b) => MapEntry(a, b as bool),
        ),
      );
      _notif = s['notif'] as bool;
      _read.addAll((s['read'] as List).cast<String>());
      _notified.addAll((s['notified'] as List).cast<String>());
      _dismissed.addAll((s['dismissed'] as List? ?? const []).cast<String>());
      ((s['captured'] as Map<String, dynamic>?) ?? const {}).forEach(
        (k, v) => _counts[k] = v as int,
      );
      (s['lu'] as Map<String, dynamic>).forEach((k, v) {
        if (_lu.containsKey(k)) _lu[k] = (v as List).cast<String?>();
      });
    } catch (_) {
      // corrupted local state: start from the bundled data
    }
  }

  @override
  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'reports': [for (final m in _reports) m.toJson()],
        'checkins': [for (final m in _checkins) m.toJson()],
        'releves': [for (final r in _releves) r.toJson()],
        'attempts': [for (final a in _attempts) a.toJson()],
        'toggles': _toggles,
        'notif': _notif,
        'read': _read.toList(),
        'notified': _notified.toList(),
        'dismissed': _dismissed.toList(),
        'captured': _counts,
        'lu': _lu,
      }),
    );
  }

  @override
  Future<String?> storeImport(String path, String ext) async {
    final d = await docs?.call();
    if (d == null) return null;
    final dir = Directory('${d.path}/imports');
    await dir.create(recursive: true);
    final out = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(path).copy(out);
    return out;
  }

  @override
  Future<String?> storePhoto(String path, String matiere) async {
    final d = await docs?.call();
    if (d == null) return null;
    final dir = Directory(
      '${d.path}/pages/${matiere.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}',
    );
    await dir.create(recursive: true);
    final out = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(path).copy(out);
    return out;
  }
}
