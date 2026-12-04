import 'dart:math' as math;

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
import 'step_toi.dart';

/// Screen 10 · Inscription (steps 1–4) and "Mes données" (review step).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final o = app.ob!;
    final mq = MediaQuery.of(context);
    final step = o.step;
    final (List<Widget> body, Widget footer) = switch (step) {
      1 => (stepToi(app), footerToi(app)),
      2 => (stepCours(app), footerCours(app)),
      3 => (stepExamens(app), footerExamens(app)),
      _ => (stepNote(app), footerNote(app)),
    };
    final Widget? sheet = o.course != null
        ? CourseSheet(app)
        : o.exam != null
        ? ExamSheet(app)
        : o.erase
        ? EraseSheet(app)
        : o.eraseCloud
        ? EraseSheet(app, cloud: true)
        : o.docKind != null
        ? DocSheet(app)
        : null;
    return Scr(
      top: [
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: body,
      ),
      bottom: [
        sheet ??
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: footer,
            ),
        // the keyboard never covers the focused field
        SizedBox(height: math.max(0, mq.viewInsets.bottom - mq.padding.bottom)),
      ],
    );
  }
}
