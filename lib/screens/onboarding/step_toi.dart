import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../state/app_state.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../widgets/form_bits.dart';
import '../../widgets/group_grid.dart';

/// Step 1 · Toi (optional): prénom + groupe.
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
  Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      const FieldLabel(S.groupe),
      GroupGrid(
        groups: app.campus.groups,
        selected: app.draft.groupe,
        onPick: app.obGroupe,
      ),
    ],
  ),
];

Widget footerToi(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    Btn(
      S.suivant,
      wide: true,
      minHeight: 56,
      fontSize: 16,
      enabled: app.step1Ok,
      onTap: app.obNext,
    ),
    Row(children: [TextBtn(S.plusTard, onTap: app.obLater)]),
  ],
);
