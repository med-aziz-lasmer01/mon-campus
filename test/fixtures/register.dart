// Registers a student through the AppState form actions (no widgets).
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../helpers.dart';
import 'profiles.dart';

Future<AppState> register(
  String prenom,
  String groupe, {
  bool import = false,
  bool skipTimetable = false,
  List<ProfileEntry> courses = const [],
  List<ProfileExam> exams = const [],
  FixedClock? clock,
}) async {
  final app = await makeApp(profiles: MemProfiles(), clock: clock);
  app.startOnboarding();
  app.obPrenom(prenom);
  app.obGroupe(groupe);
  app.obNext();
  if (import) app.obImport();
  app.draft.timetable.addAll(courses);
  skipTimetable ? app.obLater() : app.obNext();
  app.draft.exams.addAll(exams);
  app.obNext();
  await app.obFinish();
  return app;
}
