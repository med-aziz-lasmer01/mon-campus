import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/local_profile_repository.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';

final campus = FileCampusRepository.parse(
  File('assets/data/campus.json').readAsStringSync(),
);

void main() {
  late Directory dir;
  LocalProfileRepository repo() => LocalProfileRepository(dir: () async => dir);
  String path(String n) => '${dir.path}/$n';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('mc_profile');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  final full = profileOf(
    'Aziz',
    'SI2-Gr1',
    timetable: const [
      ProfileEntry(
        weekday: 3,
        slot: 0,
        type: 'Cr',
        mat: "Conception des systèmes d'information",
        court: 'Conception',
        room: 'Amphi',
        source: 'imported',
      ),
      ProfileEntry(weekday: 5, slot: 3, type: 'TD', mat: 'Anglais'),
    ],
    exams: const [
      ProfileExam(
        id: 'f-archi',
        fills: 'archi',
        mat: 'Architecture des systèmes',
        room: 'Salle B',
      ),
      ProfileExam(id: 'e1', mat: 'Anglais', date: '2026-12-21', time: '09:05'),
    ],
    skipped: const Skipped(exams: true),
  );

  test('save → reload: equal, atomic, pointer + onboarded', () async {
    await repo().save(full);
    final r = repo();
    await r.load(campus);
    expect(r.onboarded, isTrue);
    expect(r.profile, full);
    expect(r.dropped, isEmpty);
    expect(File(path('profile.json')).existsSync(), isTrue);
    expect(File(path('profile.json.tmp')).existsSync(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(LocalProfileRepository.pathKey),
      path('profile.json'),
    );
    expect(prefs.getBool(LocalProfileRepository.onboardedKey), isTrue);
  });

  test('corrupt profile.json → onboarding + profile.bad.json', () async {
    File(path('profile.json')).writeAsStringSync('{"prenom": "Az');
    SharedPreferences.setMockInitialValues({
      LocalProfileRepository.onboardedKey: true,
      LocalProfileRepository.pathKey: path('profile.json'),
    });
    final r = repo();
    await r.load(campus);
    expect(r.onboarded, isFalse);
    expect(r.profile, isNull);
    expect(File(path('profile.bad.json')).readAsStringSync(), '{"prenom": "Az');
    expect(File(path('profile.json')).existsSync(), isFalse);

    // the app opens on Accueil, never crashes
    File(path('profile.json')).writeAsStringSync('[]');
    final app = await makeApp(
      profiles: repo(),
      prefs: {
        LocalProfileRepository.onboardedKey: true,
        LocalProfileRepository.pathKey: path('profile.json'),
      },
    );
    expect(app.screen, 1);
    expect(app.sp, isNull);
    app.dispose();
  });

  test('an invalid entry is dropped and logged', () async {
    final j = full.toJson();
    (j['timetable'] as List).add(
      const ProfileEntry(
        weekday: 2,
        slot: 1,
        type: 'TD',
        mat: 'Physique',
        room: 'Salle 6',
      ).toJson(),
    );
    File(path('profile.json')).writeAsStringSync(jsonEncode(j));
    SharedPreferences.setMockInitialValues({
      LocalProfileRepository.onboardedKey: true,
    });
    final r = repo();
    await r.load(campus);
    expect(r.profile!.timetable.length, 2);
    expect(r.dropped, [S.errSalle]);
    expect(
      Tpl.ignorees(r.dropped.length, r.dropped.first),
      '1 entrée ignorée : salle inconnue',
    );
  });

  test('the draft survives a restart', () async {
    final d = ProfileDraft(
      step: 2,
      prenom: 'Az',
      groupe: 'SI2-Gr1',
      timetable: [full.timetable.last],
    );
    await repo().saveDraft(d);
    final back = await repo().loadDraft();
    expect(back!.toJson(), d.toJson());

    final app = await makeApp(profiles: repo());
    expect(app.screen, 10, reason: 'reopens the form where it was');
    expect([app.draft.step, app.draft.prenom], [2, 'Az']);
    app.obPrenom('Aziz');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await repo().loadDraft())!.prenom, 'Aziz');
    app.dispose();
  });

  test('clear: profile deleted, not onboarded', () async {
    final r = repo();
    await r.save(full);
    await r.clear();
    expect(File(path('profile.json')).existsSync(), isFalse);
    final r2 = repo();
    await r2.load(campus);
    expect([r2.onboarded, r2.profile], [false, null]);
  });
}
