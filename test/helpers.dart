import 'dart:convert';
import 'dart:io';

import 'package:mon_campus/admin/admin_repo.dart';
import 'package:mon_campus/ai/doc_extractor.dart';
import 'package:mon_campus/ai/llm_client.dart';
import 'package:mon_campus/data/doc_source.dart';
import 'package:mon_campus/ai/local_ai_client.dart';
import 'package:mon_campus/data/cloud_repository.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/local_user_repository.dart';
import 'package:mon_campus/data/photo_source.dart';
import 'package:mon_campus/data/sync.dart';
import 'package:mon_campus/data/profile_repository.dart';
import 'package:mon_campus/notifications/push.dart';
import 'package:mon_campus/notifications/reminders.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixed_clock.dart';
import 'fixtures/profiles.dart';

class FakePhotos implements PhotoSource {
  FakePhotos({this.lost});
  String? next = 'test-photo.jpg';

  /// What retrieveLostData would return after a restart.
  String? lost;
  int lostCalls = 0;
  @override
  Future<String?> take() async => next;
  @override
  Future<String?> retrieveLost() async {
    lostCalls++;
    return lost;
  }
}

/// OCR double: returns the three stored lines of p.19 (as the real photo would).
Future<List<String>> ocrP19(String _) async =>
    File('assets/data/student.json').existsSync()
    ? const [
        "La décision du commutateur est basée sur le port d'entrée et sur l'adresse de destination du message",
        "Un commutateur LAN gère une table qu'il utilise pour déterminer l'acheminement du trafic.",
        "Si un message entre par le port 1 du commutateur et possède l'adresse de destination EA, le commutateur transfère le trafic en sortie par le port 4",
      ]
    : const [];

/// campus.json with no published week (the student's own courses only).
Future<String> unpublishedCampus() async {
  final j =
      jsonDecode(File('assets/data/campus.json').readAsStringSync())
          as Map<String, dynamic>;
  return jsonEncode(j..['timetable'] = []);
}

/// Builds an AppState on the real bundled data with a FixedClock. Default
/// profile: [azizSkipped] (the verified data of SI2-Gr1, as before the
/// registration form existed).
Future<AppState> makeApp({
  FixedClock? clock,
  OcrFn? ocr,
  PhotoSource? photos,
  ProfileRepository? profiles,
  Map<String, Object> prefs = const {},
  Reminders reminders = const NoReminders(),
  CloudRepository cloud = const NoCloud(),
  LlmClient llm = const NoLlm(),
  DocExtractor docs = const NoDocExtractor(),
  DocSource? docSource,
  AdminRepo adminRepo = const NoAdmin(),
  Push push = const NoPush(),
  CampusSync Function(FileCampusRepository repo)? sync,
  Duration syncPeriod = const Duration(minutes: 2),
  Duration syncDebounce = const Duration(seconds: 30),
  Future<String> Function()? campusJson,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final campus = FileCampusRepository(
    bundled:
        campusJson ??
        () async => File('assets/data/campus.json').readAsString(),
  );
  final user = LocalUserRepository(
    bundled: () async => File('assets/data/student.json').readAsString(),
    docs: null,
  );
  final ai = LocalAiClient(() => user.student, ocr: ocr ?? ocrP19);
  final app = AppState(
    campusRepo: campus,
    user: user,
    profiles: profiles ?? MemProfiles(azizSkipped()),
    ai: ai,
    clock: clock ?? refClock(),
    reminders: reminders,
    cloud: cloud,
    llm: llm,
    docs: docs,
    docSource: docSource,
    adminRepo: adminRepo,
    push: push,
    sync: sync?.call(campus),
    syncPeriod: syncPeriod,
    syncDebounce: syncDebounce,
    photos: photos ?? FakePhotos(),
  );
  await app.init();
  return app;
}
