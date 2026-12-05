import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/models.dart';
import '../../l10n/strings_fr.dart';
import '../../l10n/templates.dart';
import '../../logic/doc_import.dart';
import '../../state/app_state.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../widgets/exam_sheet.dart';
import '../../widgets/form_bits.dart';

const _cellW = 132.0, _dayW = 40.0;

/// The review of what the documents held: one week grid (Lun → Sam × the 6
/// official slots), the exams under it. Nothing is saved before "C'est noté".
List<Widget> stepReview(AppState app) {
  final r = app.ob!.review!;
  final slots = app.campus.slots.take(6).toList();
  final timeless = [
    for (final e in r.entries)
      if (e.start == null) e,
  ];
  final unsaved = r.entries.where((e) => !e.complete).length;
  final head = T.mono(12, w: FontWeight.w600, c: K.muted);
  // the week belongs to the Cours step; the Examens step shows its exams only
  final o = app.ob!;
  final grid = o.step == 2 || (o.step != 3 && r.entries.isNotEmpty);
  return [
    if (grid) const H1(S.maSemaine),
    if (r.detected != null)
      Text(
        Tpl.groupeDetecte(r.detected!),
        style: T.body(14, w: FontWeight.w600),
      ),
    if (r.failed > 0)
      Text(Tpl.docEnEchec(r.failed), style: T.body(14, w: FontWeight.w600)),
    if (grid)
      SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 4,
            children: [
              const SizedBox(width: _dayW),
              for (final s in slots)
                SizedBox(
                  width: _cellW,
                  child: Text(F.slot(s), style: head),
                ),
            ],
          ),
          for (var wd = 1; wd <= 6; wd++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  SizedBox(
                    width: _dayW,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(S.jours[wd - 1], style: head),
                    ),
                  ),
                  for (var i = 0; i < slots.length; i++)
                    SizedBox(
                      width: _cellW,
                      child: _cell(app, wd, i, [
                        for (final e in r.entries)
                          if (e.weekday == wd &&
                              e.column(app.campus.slots) == i)
                            e,
                      ]),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
    for (final e in timeless)
      DashLine(
        Tpl.docPending(
          S.jours[e.weekday - 1],
          e.mat ?? Tx.plain(AC(L.acMatiere)),
          null,
          e.type,
          false,
        ),
        onTap: () => app.obReviewEdit(e.weekday, null, e),
      ),
    if (unsaved > 0)
      Text(Tpl.nonEnregistres(unsaved), style: T.body(14, h: 1.4)),
    if (r.exams.isNotEmpty) ...[
      const Label(S.examensLus),
      for (final (i, x) in r.exams.indexed) _ReviewExam(app, i, x),
    ],
  ];
}

/// One exam read: every field can be filled or corrected; a field left empty
/// is saved empty.
class _ReviewExam extends StatelessWidget {
  const _ReviewExam(this.app, this.index, this.x);
  final AppState app;
  final int index;
  final DocExam x;

  Widget _row(BuildContext context, String field, String label, String? value) {
    final add = Tpl.ajouterChamp(field);
    return Press(
      onTap: () async {
        if (field != S.fDate) return app.obReviewField(index, field);
        final r = app.ob!.review;
        final d = await notebookDate(context, app.today, x.date);
        if (d != null && app.ob?.review == r) app.obReviewDate(index, d);
      },
      label: value == null ? '${x.mat}, $add' : '${x.mat}, $label $value',
      excludeSemantics: true,
      bw: 1.5,
      radius: K.r6,
      shadow: 0,
      color: null,
      border: value == null ? K.slate : K.ink,
      dashed: value == null,
      align: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text(
              '$label : ${value ?? '—'}',
              style: T.mono(14, w: FontWeight.w600),
            ),
          ),
          Text(
            value == null ? '✎ $add' : '✎',
            style: T.body(14, w: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: K.paper,
      border: Border.all(color: K.ink, width: 1.5),
      borderRadius: BorderRadius.circular(K.r10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(x.mat, style: T.body(16, w: FontWeight.w600, h: 1.3)),
        _row(
          context,
          S.fDate,
          S.date,
          x.date == null ? null : F.dayCaps(Day.parse(x.date!)),
        ),
        _row(context, S.fHeure, S.heure, x.time),
        _row(
          context,
          S.fSalle,
          S.salle,
          x.room ??
              (x.roomText == null
                  ? null
                  : '${x.roomText} · ${S.salleDeTonEmploi}'),
        ),
      ],
    ),
  );
}

/// "Ajouter la salle" (typed) / "Ajouter l'heure" (wheels) of a read exam.
class ReviewFieldSheet extends StatelessWidget {
  const ReviewFieldSheet(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final f = app.ob!.field!;
    final room = f.field == S.fSalle;
    final title = Tpl.ajouterChamp(f.field);
    return FormSheet(
      label: title,
      onDismiss: app.obCloseSheet,
      footer: [
        Btn(
          S.enregistrer,
          wide: true,
          minHeight: 56,
          onTap: app.obReviewFieldSave,
        ),
        Row(children: [TextBtn(S.annuler, onTap: app.obCloseSheet)]),
      ],
      children: [
        Semantics(header: true, child: Text(title, style: T.title(20, h: 1.2))),
        if (room)
          NoteField(
            label: S.salle,
            hint: 'Amphi',
            value: f.text,
            onChanged: app.obReviewText,
            error: f.error,
            capitalization: TextCapitalization.words,
          )
        else
          TimeWheels(value: f.minutes, onChanged: app.obReviewTime),
      ],
    );
  }
}

Widget _cell(AppState app, int wd, int column, List<DocEntry> es) {
  if (es.isEmpty) {
    return Press(
      onTap: () => app.obReviewEdit(wd, column),
      label:
          '${S.jours[wd - 1]} ${F.slot(app.campus.slots[column])}, ${S.ajouterCours}',
      excludeSemantics: true,
      border: K.inkA(.2),
      bw: 1.5,
      radius: K.r6,
      shadow: 0,
      color: null,
      minHeight: 64,
      child: const SizedBox.shrink(),
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [for (final e in es) _card(app, column, e)],
  );
}

/// A course of the grid. Something to check: slate dashed + an orange dot.
Widget _card(AppState app, int column, DocEntry e) {
  final room =
      e.room ??
      (e.roomText != null
          ? '${e.roomText} · ${S.salleDeTonEmploi}'
          : AC(L.acSalle));
  final hours = e.slotIn(app.campus.slots) != null
      ? null
      : e.end == null
      ? F.hm(e.start!)
      : '${F.hm(e.start!)}–${F.hm(e.end!)}';
  final mat = e.mat ?? AC(L.acMatiere);
  final type = e.type ?? AC(S.type);
  final small = T.mono(12, w: FontWeight.w500, h: 1.3);
  return Press(
    key: ValueKey(e.key),
    onTap: () => app.obReviewEdit(e.weekday, column, e),
    label: [
      S.jours[e.weekday - 1],
      hours ?? F.slot(app.campus.slots[column]),
      Tx.plain(type),
      Tx.plain(mat),
      Tx.plain(room),
      if (e.toCheck) S.aVerifier,
    ].join(', '),
    excludeSemantics: true,
    dashed: e.toCheck,
    border: e.toCheck ? K.slate : K.ink,
    bw: 1.5,
    radius: K.r6,
    shadow: 0,
    color: null,
    minHeight: 64,
    align: Alignment.topLeft,
    padding: const EdgeInsets.all(8),
    child: SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Tx(mat, style: T.body(14, w: FontWeight.w600, h: 1.25)),
              ),
              Tx(type, style: small),
              Tx(room, style: small),
              if (hours != null) Text(hours, style: small),
            ],
          ),
          if (e.toCheck)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: K.orange,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

Widget footerReview(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    Btn(
      S.cestNote,
      wide: true,
      minHeight: 56,
      fontSize: 16,
      onTap: app.obReviewConfirm,
    ),
    Row(children: [TextBtn(S.annuler, onTap: app.obReviewCancel)]),
  ],
);

/// "Had el document mta3 X, mouch Y. Nkammel ?" — asked once.
class MismatchSheet extends StatelessWidget {
  const MismatchSheet(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final q = Tpl.autreGroupe(app.ob!.mismatch!.group!, app.draft.groupe ?? '');
    return FormSheet(
      label: q,
      onDismiss: () => app.obMismatch(false),
      footer: [
        Btn(
          S.oui,
          wide: true,
          minHeight: 56,
          onTap: () => app.obMismatch(true),
        ),
        Row(children: [TextBtn(S.non, onTap: () => app.obMismatch(false))]),
      ],
      children: [Text(q, style: T.title(20, h: 1.2))],
    );
  }
}
