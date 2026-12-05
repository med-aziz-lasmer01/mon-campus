import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../state/app_state.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../theme/text.dart';
import '../../widgets/form_bits.dart';

/// Step 1 · Toi (optional): prénom + class, both typed.
List<Widget> stepToi(AppState app) => [
  const H1(S.toiTitre),
  NoteField(
    label: S.prenom,
    hint: S.prenomHint,
    value: app.draft.prenom,
    onChanged: app.obPrenom,
    error: app.prenomError,
    capitalization: TextCapitalization.words,
    action: TextInputAction.next,
  ),
  // typed only in a build without accounts; else picked from the list
  if (app.studentEntry)
    NoteField(
      label: S.classe,
      // an example class taken from the campus data
      hint: app.campus.timetable.firstOrNull?.group ?? '',
      value: app.draft.groupe ?? '',
      onChanged: app.obGroupe,
      capitalization: TextCapitalization.none,
    )
  else
    const Label(S.classe),
  // picked from the groups the admin published; typing stays for another one
  Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final g in app.campus.groups)
        PickChip(
          g,
          label: '${S.classe} $g',
          on: app.draftGroup == g,
          onTap: () => app.obGroupe(g),
        ),
    ],
  ),
  if (app.firstRun && app.account != null) _account(app),
];

/// Optional, and never in the way: « Plus tard » stays under « Suivant ».
Widget _account(AppState app) => NoteCard(
  shadow: false,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Semantics(header: true, child: Text(S.compte, style: T.title(18, h: 1.2))),
      Text(
        app.accountEmail == null ? S.compteToi : '${S.linkOk} · ${app.accountEmail}',
        style: T.body(14, h: 1.4),
      ),
      if (app.accountEmail == null)
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Btn(
                S.creerCompte,
                kind: BtnKind.sec,
                onTap: () => app.obAccount(create: true),
              ),
            ),
            Expanded(
              child: Btn(
                S.dejaCompte,
                kind: BtnKind.sec,
                onTap: () => app.obAccount(create: false),
              ),
            ),
          ],
        ),
    ],
  ),
);

Widget footerToi(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    // never disabled: a badly written prénom says why under its field
    Btn(S.suivant, wide: true, minHeight: 56, fontSize: 16, onTap: app.obNext),
    if (app.studentEntry)
      Row(children: [TextBtn(S.plusTard, onTap: app.obLater)]),
  ],
);
