import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../l10n/templates.dart';
import '../../logic/profile_validator.dart';
import '../../state/app_state.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../widgets/doc_import_bar.dart';
import '../../widgets/form_bits.dart';
import '../../widgets/slot_row.dart';

/// The rows of one official slot: its course(s), else the empty row. A
/// real-hour course sits in the slot it overlaps most, with its hours.
List<Widget> _rows(AppState app, int day, int i, bool editing) {
  final slots = app.campus.slots;
  final here = [
    for (final e in app.entriesOf(day))
      if (slotOf(e, slots) == i) e,
  ];
  if (here.isEmpty) {
    return [SlotRow(slot: F.slot(slots[i]), onTap: () => app.obCourse(day, i))];
  }
  return [
    for (final e in here)
      SlotRow(
        slot: e.slot != null
            ? F.slot(slots[i])
            : [e.start!, ?e.end].join('–'),
        type: e.type,
        mat: e.mat,
        room: e.room ??
            (e.roomText != null
                ? '${e.roomText} · ${S.salleDeTonEmploi}'
                : null),
        imported: e.source == 'imported',
        note: e.source == 'document'
            ? (editing ? S.importeDocument : S.luDocument)
            : null,
        onTap: () => app.obCourse(day, i, e),
      ),
  ];
}

/// Step 2 · Cours (optional): the student's timetable, day × official slot.
List<Widget> stepCours(AppState app) {
  final o = app.ob!, d = app.draft;
  final imp = app.importables;
  final slots = app.campus.slots;
  return [
    const H1(S.edtTitre),
    if (imp.isNotEmpty)
      NoteCard(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text(
                Tpl.edtVerifie(d.groupe!, imp.length),
                style: T.mono(14, w: FontWeight.w600, h: 1.3),
              ),
            ),
            Btn(S.importer, kind: BtnKind.sec, onTap: app.obImport),
          ],
        ),
      ),
    DocImportBar(app),
    const Label(S.saisirMain),
    Seg(
      items: S.jours,
      labels: S.joursFull,
      active: o.day - 1,
      onTap: (i) => app.obDay(i + 1),
    ),
    for (var i = 0; i < slots.length && i < 6; i++)
      ..._rows(app, o.day, i, o.editing),
  ];
}

Widget footerCours(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    Btn(S.suivant, wide: true, minHeight: 56, fontSize: 16, onTap: app.obNext),
    Row(
      children: [
        TextBtn(S.plusTard, onTap: app.obLater),
        const Spacer(),
        Text(
          Tpl.coursSaisis(app.draft.timetable.length),
          style: T.mono(12, c: K.muted),
        ),
      ],
    ),
  ],
);
