import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../l10n/templates.dart';
import '../../state/app_state.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../widgets/form_bits.dart';
import '../../widgets/slot_row.dart';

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
    Seg(
      items: S.jours,
      labels: S.joursFull,
      active: o.day - 1,
      onTap: (i) => app.obDay(i + 1),
    ),
    for (var i = 0; i < slots.length && i < 6; i++)
      () {
        final e = app.entryAt(o.day, i);
        return SlotRow(
          slot: F.slot(slots[i]),
          type: e?.type,
          mat: e?.mat,
          room: e?.room,
          imported: e?.source == 'imported',
          onTap: () => app.obCourse(o.day, i),
        );
      }(),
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
