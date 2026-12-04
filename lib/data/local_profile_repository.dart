import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/profile_validator.dart';
import 'models.dart';
import 'models/profile.dart';
import 'profile_repository.dart';

/// profile.json in the app documents directory (atomic write: temp file then
/// rename) + a pointer and the "onboarded" flag in shared_preferences.
class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository({Future<Directory> Function()? dir})
    : _dir = dir ?? getApplicationDocumentsDirectory;

  static const pathKey = 'profile_v1_path';
  static const onboardedKey = 'onboarded';
  static const fileName = 'profile.json';
  static const badName = 'profile.bad.json';
  static const draftName = 'profile.draft.json';

  final Future<Directory> Function() _dir;
  StudentProfile? _profile;
  bool _onboarded = false;
  List<String> _dropped = const [];
  Future<void> _queue = Future.value();

  @override
  StudentProfile? get profile => _profile;
  @override
  bool get onboarded => _onboarded;
  @override
  List<String> get dropped => _dropped;

  Future<String> _path(String name) async => '${(await _dir()).path}/$name';

  /// Serialises writes (the draft is saved on every keystroke).
  Future<void> _serial(Future<void> Function() f) =>
      _queue = _queue.then((_) => f()).catchError((Object e) {
        debugPrint('profile: $e');
      });

  static Future<void> _atomic(String path, String text) async {
    final tmp = File('$path.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(path);
  }

  @override
  Future<void> load(CampusData campus) async {
    final prefs = await SharedPreferences.getInstance();
    _onboarded = prefs.getBool(onboardedKey) ?? false;
    _profile = null;
    _dropped = const [];
    if (!_onboarded) return;
    final path = prefs.getString(pathKey) ?? await _path(fileName);
    final f = File(path);
    try {
      final j = jsonDecode(await f.readAsString());
      if (j is! Map<String, dynamic>) throw const FormatException('objet');
      final r = PV.load(j, campus);
      _profile = r.profile;
      _dropped = r.dropped;
    } catch (e) {
      debugPrint('profile illisible: $e');
      try {
        if (await f.exists()) await f.rename(await _path(badName));
      } catch (_) {}
      _onboarded = false;
      await prefs.setBool(onboardedKey, false);
    }
  }

  @override
  Future<void> save(StudentProfile p) async {
    final path = await _path(fileName);
    await _serial(() => _atomic(path, jsonEncode(p.toJson())));
    await _queue;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(pathKey, path);
    await prefs.setBool(onboardedKey, true);
    _profile = p;
    _onboarded = true;
    _dropped = const [];
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(pathKey) ?? await _path(fileName);
    await _serial(() async {
      final f = File(path);
      if (await f.exists()) await f.delete();
    });
    await _queue;
    await prefs.remove(pathKey);
    await prefs.setBool(onboardedKey, false);
    _profile = null;
    _onboarded = false;
    _dropped = const [];
  }

  @override
  Future<ProfileDraft?> loadDraft() async {
    try {
      final f = File(await _path(draftName));
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      return j is Map<String, dynamic> ? ProfileDraft.fromJson(j) : null;
    } catch (e) {
      debugPrint('brouillon illisible: $e');
      return null;
    }
  }

  @override
  Future<void> saveDraft(ProfileDraft d) async {
    final path = await _path(draftName);
    final text = jsonEncode(d.toJson());
    return _serial(() => _atomic(path, text));
  }

  @override
  Future<void> clearDraft() async {
    final path = await _path(draftName);
    return _serial(() async {
      final f = File(path);
      if (await f.exists()) await f.delete();
    });
  }
}
