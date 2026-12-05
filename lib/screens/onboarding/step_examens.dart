import 'package:flutter/widgets.dart';

import '../../data/models.dart';
import '../../data/models/profile.dart';
import '../../l10n/strings_fr.dart';
import '../../l10n/templates.dart';
import '../../state/app_state.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../widgets/doc_import_bar.dart';
import '../../widgets/form_bits.dart';

const _fields = [('date', S.fDate), ('time', S.fHeure), ('room', S.fSalle)];

String? _campusValue(Exam e, String f) => switch (f) {
  'date' => e.date == null ? null : F.dayCaps(e.date!),
  'time' => e.time == null ? null : F.hm(e.time!),
  _ => e.where,
};

String? _fillValue(ProfileExam? p, String f) => switch (f) {
  'date' => p?.date == null ? null : F.dayCaps(Day.parse(p!.date!)),
  'time' => p?.time,
  _ => p?.room ?? p?.roomText,
};

/// Step 3 · Examens (optional): complete the null fields of the group's
/// verified exams, add the student's own exams.
List<Widget> stepExamens(AppState app) {
  // the exams published for the class: null fields are the student's to fill
  final todo = app.groupExams;
  final own = [
    for (final e in app.draft.exams)
      if (e.fills == null) e,
  ];
  final m = T.mono(12, w: FontWeight.w600, c: K.muted, h: 1.4);
  return [
    const H1(S.examsTitre),
    DocImportBar(app),
    if (todo.isNotEmpty) ...[
      Label(S.aCompleter),
      for (final e in todo)
        NoteCard(
          shadow: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(e.mat, style: T.title(16, h: 1.2)),
              // verified fields: read-only
              if (_fields.any((f) => _campusValue(e, f.$1) != null))
                Text(
                  [
                    for (final f in _fields)
                      if (_campusValue(e, f.$1) != null) _campusValue(e, f.$1)!,
                  ].join(' · '),
                  style: m,
                ),
              for (final f in _fields)
                if (_campusValue(e, f.$1) == null)
                  () {
                    final v = _fillValue(app.fillOf(e.id), f.$1);
                    return v == null
                        ? DashLine(
                            Tpl.aCompleter(e.mat, f.$2),
                            onTap: () => app.obFill(e.id, f.$1),
                          )
                        : Press(
                            onTap: () => app.obFill(e.id, f.$1),
                            label: Tpl.complete(e.mat, f.$2, v),
                            excludeSemantics: true,
                            shadow: 0,
                            bw: 1.5,
                            radius: K.r6,
                            align: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Text(
                              Tpl.complete(e.mat, f.$2, v),
                              style: T.mono(14, w: FontWeight.w600, h: 1.4),
                            ),
                          );
                  }(),
              // removes what the student added to it, never the exam itself
              if (app.fillOf(e.id) != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextBtn(S.supprimer, onTap: () => app.obUnadopt(e.id)),
                ),
            ],
          ),
        ),
    ],
    const Label(S.examsTitre),
    for (final e in own)
      Press(
        onTap: () => app.obExam(e.id),
        label: e.mat,
        align: Alignment.centerLeft,
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.mat, style: T.title(16, h: 1.2)),
              Text(
                [
                  e.date == null
                      ? '${S.date} : —'
                      : F.dayCaps(Day.parse(e.date!)),
                  e.time ?? '${S.heure} : —',
                  e.room ?? e.roomText ?? '${S.salle} : —',
                ].join(' · '),
                style: T.mono(12, w: FontWeight.w600, h: 1.4),
              ),
              if (e.source == 'document')
                Text(
                  app.ob!.editing ? S.importeDocument : S.luDocument,
                  style: T.mono(12, w: FontWeight.w600, c: K.muted),
                ),
            ],
          ),
        ),
      ),
    Press(
      onTap: () => app.obExam(),
      label: S.ajouterExamen,
      excludeSemantics: true,
      dashed: true,
      border: K.muted,
      bw: 1.5,
      shadow: 0,
      color: null,
      minHeight: 56,
      align: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        S.ajouterExamen,
        style: T.body(14, w: FontWeight.w600, c: K.muted),
      ),
    ),
  ];
}

Widget footerExamens(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    Btn(S.suivant, wide: true, minHeight: 56, fontSize: 16, onTap: app.obNext),
    Row(children: [TextBtn(S.plusTard, onTap: app.obLater)]),
  ],
);
