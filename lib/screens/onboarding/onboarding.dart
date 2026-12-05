import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../state/app_state.dart';
import '../../widgets/campy_bits.dart';
import '../../widgets/chrome.dart';
import '../../widgets/course_sheet.dart';
import '../../widgets/doc_import_bar.dart';
import '../../widgets/exam_sheet.dart';
import 'step_cours.dart';
import 'step_examens.dart';
import 'step_note.dart';
import 'step_review.dart';
import 'step_toi.dart';

/// Screen 10 · Inscription (steps 1–4) and "Mes données" (review step).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final o = app.ob!;
    final step = o.step;
    final (List<Widget> body, Widget footer) = o.review != null
        ? (stepReview(app), footerReview(app))
        : switch (step) {
      1 => (stepToi(app), footerToi(app)),
      2 => (stepCours(app), footerCours(app)),
      3 => (stepExamens(app), footerExamens(app)),
      _ => (stepNote(app), footerNote(app)),
    };
    final Widget? sheet = o.course != null
        ? CourseSheet(app)
        : o.exam != null
        ? ExamSheet(app)
        : o.field != null
        ? ReviewFieldSheet(app)
        : o.erase
        ? EraseSheet(app)
        : o.eraseCloud
        ? EraseSheet(app, cloud: true)
        : o.docSheet
        ? DocSheet(app)
        : o.mismatch != null
        ? MismatchSheet(app)
        : o.account != null
        ? AccountSheet(app)
        : null;
    // "Mes données" itself: the app's bottom nav instead of a footer
    final hub = o.editing && o.review == null && step == 4;
    return Scr(
      nav: hub ? Nav(app, '4') : null,
      top: [
        // the four-step trail belongs to the setup without accounts
        if (!hub && app.studentEntry)
          Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Trail(
            labels: S.obTrail,
            index: step - 1,
            semantics: S.obTrailLabel,
          ),
        ),
      ],
      overlay: [ToastView(app, bottom: 24)],
      body: Body(
        refresh: false,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: body,
      ),
      bottom: [
        if (sheet != null)
          sheet
        else if (!hub)
          Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: footer,
            ),
      ],
    );
  }
}
