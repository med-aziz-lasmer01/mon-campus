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
  app.draft.step = 2; // "Importer ton emploi"
  if (import) app.obImport();
  // the SI2-Gr1 student imported their own week (photo → review → C'est noté)
  app.draft.timetable.addAll(
    courses.isEmpty && !import && groupe == 'SI2-Gr1' ? si2Week() : courses,
  );
  skipTimetable ? app.obLater() : app.obNext();
  // the SI2-Gr1 student adds the campus exams they sit, then their own
  if (groupe == 'SI2-Gr1') {
    app.draft.exams.addAll([
      for (final s in sitting)
        if (!exams.any((e) => e.fills == s.fills)) s,
    ]);
  }
  app.draft.exams.addAll(exams);
  app.obNext();
  await app.obFinish();
  if (app.screen == 11) app.finishGuide(); // a new student sees the guide
  return app;
}
