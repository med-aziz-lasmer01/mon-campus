import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../state/app_state.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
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
  NoteField(
    label: S.classe,
    // an example class taken from the campus data
    hint: app.campus.timetable.firstOrNull?.group ?? '',
    value: app.draft.groupe ?? '',
    onChanged: app.obGroupe,
    capitalization: TextCapitalization.none,
  ),
];

Widget footerToi(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    // never disabled: a badly written prénom says why under its field
    Btn(S.suivant, wide: true, minHeight: 56, fontSize: 16, onTap: app.obNext),
    Wrap(
      spacing: 16,
      children: [
        TextBtn(S.plusTard, onTap: app.obLater),
        if (app.firstRun && app.account != null) ...[
          TextBtn(
            S.dejaCompte,
            onTap: () => app.obAccount(create: false),
          ),
          if (app.accountEmail == null)
            TextBtn(S.creerCompte, onTap: () => app.obAccount(create: true)),
        ],
      ],
    ),
  ],
);
