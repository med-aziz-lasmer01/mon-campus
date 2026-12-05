import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/profile_validator.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import 'basics.dart';
import 'form_bits.dart';
import 'room_picker.dart';

/// Course sheet of the registration form (one weekday × one slot).
class CourseSheet extends StatelessWidget {
  const CourseSheet(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = app.ob!.course!;
    final slot = c.slot == null ? null : app.campus.slots[c.slot!];
    final typed = app.typedSubjects;
    return FormSheet(
      key: ValueKey('course-${c.weekday}-${c.slot}'),
      label: S.coursSheet,
      onDismiss: app.obCloseSheet,
      footer: [
        Row(
          spacing: 16,
          children: [
            Expanded(
              child: Btn(
                S.enregistrer,
                minHeight: 56,
                enabled: app.courseReady,
                onTap: app.obCourseSave,
              ),
            ),
            if (c.orig != null || c.doc != null)
              TextBtn(S.supprimer, onTap: app.obCourseDelete),
          ],
        ),
      ],
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  slot == null
                      ? S.jours[c.weekday - 1]
                      : Tpl.sheetCours(S.jours[c.weekday - 1], F.slot(slot)),
                  style: T.title(20, h: 1.2),
                ),
              ),
            ),
            TextBtn(S.annuler, onTap: app.obCloseSheet),
          ],
        ),
        if (app.ob!.review != null) ...[
          Text(S.luDocument, style: T.mono(12, w: FontWeight.w600)),
          if (c.doc != null && c.doc!.start != null && !c.slotPicked)
            if (c.doc!.slotIn(app.campus.slots) == null)
              Text(
                [
                  F.hm(c.doc!.start!),
                  if (c.doc!.end != null) F.hm(c.doc!.end!),
                ].join('–'),
                style: T.mono(14, w: FontWeight.w600),
              ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              const FieldLabel(S.creneau),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < app.campus.slots.length && i < 6; i++)
                    PickChip(
                      F.slot(app.campus.slots[i]),
                      on: c.slot == i,
                      onTap: () => app.obCourseSlot(i),
                    ),
                ],
              ),
            ],
          ),
        ],
        NoteField(
          label: S.matiere,
          hint: S.matHint,
          value: c.mat,
          onChanged: app.obCourseMat,
          error: c.mat.trim().isEmpty ? null : PV.mat(c.mat),
          action: TextInputAction.next,
        ),
        if (typed.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              const FieldLabel(S.dejaSaisies),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in typed)
                    ChipBtn(
                      text: e.mat,
                      fontSize: 14,
                      onTap: () => app.obCourseSuggest(e),
                    ),
                ],
              ),
            ],
          ),
        NoteField(
          label: S.abrev,
          hint: S.abrevHint,
          value: c.court,
          onChanged: app.obCourseCourt,
          error: PV.court(c.court),
          capitalization: TextCapitalization.characters,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            const FieldLabel(S.type),
            Row(
              spacing: 8,
              children: [
                for (final t in types)
                  Expanded(
                    child: PickChip(
                      t,
                      on: c.type == t,
                      onTap: () => app.obCourseType(t),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            const FieldLabel(S.salle),
            if (c.roomText != null)
              Text(
                '${c.roomText} · ${S.salleDeTonEmploi}',
                style: T.mono(14, w: FontWeight.w600),
              ),
            RoomPicker(
              groups: app.campus.roomGroups,
              selected: c.room,
              unknown: c.roomUnknown,
              onPick: app.obCourseRoom,
            ),
          ],
        ),
        if (c.error != null)
          Text(c.error!, style: T.body(14, w: FontWeight.w600)),
      ],
    );
  }
}
