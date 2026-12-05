// Test fixtures ONLY: profiles and an in-memory ProfileRepository.
import 'dart:convert';
import 'dart:io';

import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/data/profile_repository.dart';
import 'package:mon_campus/logic/profile_validator.dart';

const stamp = '2026-12-01T10:00:00';

/// The three campus exams, added to the student's own list.
const sitting = [
  ProfileExam(id: 'f-algo', fills: 'algo', mat: 'Algorithmes II'),
  ProfileExam(
    id: 'f-archi',
    fills: 'archi',
    mat: 'Architecture des systèmes',
  ),
  ProfileExam(id: 'f-reseaux', fills: 'reseaux', mat: 'Services des réseaux'),
];

/// The week of SI2-Gr1 as the student's own timetable (what they would have
/// imported from a photo). campus.json itself is never a student's week.
List<ProfileEntry> si2Week() => [
  for (final e in CampusData.fromJson(
    jsonDecode(File('assets/data/campus.json').readAsStringSync())
        as Map<String, dynamic>,
  ).timetable)
    if (e.group == 'SI2-Gr1')
      ProfileEntry(
        weekday: e.weekday,
        slot: e.slot,
        type: e.type,
        mat: e.mat,
        court: e.court,
        room: e.room,
        source: 'document',
      ),
];

/// The reference student on a day with a trou at 11:30: Wednesday 08:30 and
/// 13:30 only, so 10:00–13:30 is free to revise.
StudentProfile azizTrou() {
  final week = si2Week()..removeWhere((e) => e.weekday == 3 && e.slot == 1);
  return profileOf(
    'Aziz',
    'SI2-Gr1',
    timetable: [
      ...week,
      const ProfileEntry(
        weekday: 3,
        slot: 3,
        type: 'TD',
        mat: 'Anglais 3',
        room: 'Salle 1',
        source: 'document',
      ),
    ],
    exams: sitting,
  );
}

/// The reference student, with SI2-Gr1's week and the three campus exams.
StudentProfile azizSkipped() => StudentProfile(
  createdAt: stamp,
  updatedAt: stamp,
  prenom: 'Aziz',
  groupe: 'SI2-Gr1',
  timetable: si2Week(),
  exams: sitting,
  skipped: const Skipped(timetable: true, exams: true),
);

StudentProfile profileOf(
  String prenom,
  String groupe, {
  List<ProfileEntry> timetable = const [],
  List<ProfileExam> exams = const [],
  Skipped skipped = const Skipped(),
}) => StudentProfile(
  createdAt: stamp,
  updatedAt: stamp,
  prenom: prenom,
  groupe: groupe,
  timetable: timetable,
  exams: exams,
  skipped: skipped,
);

/// Same contract as LocalProfileRepository, kept in memory (JSON round
/// trips, so what is saved is what is read back).
class MemProfiles implements ProfileRepository {
  MemProfiles([StudentProfile? p])
    : _json = p == null ? null : jsonEncode(p.toJson()),
      _onboarded = p != null;
  String? _json, _draft;
  bool _onboarded;
  StudentProfile? _profile;
  List<String> _dropped = const [];
  int saves = 0;

  @override
  StudentProfile? get profile => _profile;
  @override
  bool get onboarded => _onboarded;
  @override
  List<String> get dropped => _dropped;

  @override
  Future<void> load(CampusData campus) async {
    _profile = null;
    _dropped = const [];
    if (!_onboarded || _json == null) {
      _onboarded = false;
      return;
    }
    try {
      final r = PV.load(jsonDecode(_json!) as Map<String, dynamic>, campus);
      _profile = r.profile;
      _dropped = r.dropped;
    } catch (_) {
      _onboarded = false;
    }
  }

  @override
  Future<void> save(StudentProfile p) async {
    saves++;
    _json = jsonEncode(p.toJson());
    _profile = p;
    _onboarded = true;
    _dropped = const [];
  }

  @override
  Future<void> clear() async {
    _json = null;
    _profile = null;
    _onboarded = false;
  }

  @override
  Future<ProfileDraft?> loadDraft() async => _draft == null
      ? null
      : ProfileDraft.fromJson(jsonDecode(_draft!) as Map<String, dynamic>);
  @override
  Future<void> saveDraft(ProfileDraft d) async =>
      _draft = jsonEncode(d.toJson());
  @override
  Future<void> clearDraft() async => _draft = null;
}
