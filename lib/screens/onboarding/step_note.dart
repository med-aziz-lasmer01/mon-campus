import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../l10n/templates.dart';
import '../../state/app_state.dart';
import '../../theme/text.dart';
import '../../widgets/basics.dart';
import '../../widgets/doc_import_bar.dart';
import '../../widgets/form_bits.dart';
import '../../widgets/stamp.dart';

/// Step 4 · C'est noté (and the review step of "Mes données").
List<Widget> stepNote(AppState app) {
  final o = app.ob!, d = app.draft;
  final mg = app.draftMerged;
  final own = d.exams.where((e) => e.fills == null).length;
  final line = T.mono(14, w: FontWeight.w600, h: 1.4);
  final dropped = <String, int>{};
  if (o.editing) {
    for (final r in app.profiles.dropped) {
      dropped[r] = (dropped[r] ?? 0) + 1;
    }
  }
  return [
    Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Stamp(
          text: S.cestNote,
          fontSize: 54,
          hit: true,
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          semantics: S.cestNote,
        ),
      ),
    ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(Tpl.resumeId(d.prenom.trim(), d.groupe ?? ''), style: line),
        Text(Tpl.resumeN(d.timetable.length, own), style: line),
        Text(Tpl.champs(mg.filled), style: line),
      ],
    ),
    for (final c in mg.conflicts) DashLine(c.line),
    for (final r in dropped.entries) DashLine(Tpl.ignorees(r.value, r.key)),
    if (o.editing) ...[
      Label(S.mesDonnees),
      DocImportBar(app),
      if (app.linkLine != null)
        Text(app.linkLine!, style: T.mono(14, w: FontWeight.w600, h: 1.4)),
      Text(app.cloudLine, style: T.mono(14, w: FontWeight.w600, h: 1.4)),
      if (app.outbox.enabled)
        Wrap(
          spacing: 16,
          children: [
            TextBtn(S.restaurer, onTap: app.cloudRestore),
            TextBtn(S.effacerCloud, onTap: app.obEraseCloud),
          ],
        ),
      Row(
        spacing: 8,
        children: [
          for (var i = 0; i < S.sections.length; i++)
            Expanded(
              child: ChipBtn(
                text: S.sections[i],
                onTap: () => app.obGoto(i + 1),
              ),
            ),
        ],
      ),
    ],
  ];
}

Widget footerNote(AppState app) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    Btn(
      S.voirDecision,
      wide: true,
      minHeight: 56,
      fontSize: 16,
      onTap: app.obFinish,
    ),
    if (app.ob!.editing)
      Row(children: [TextBtn(S.effacerDonnees, onTap: app.obErase)]),
  ],
);

/// "Effacer mes données" confirmation.
class EraseSheet extends StatelessWidget {
  const EraseSheet(this.app, {super.key, this.cloud = false});
  final AppState app;

  /// "Effacer mes données du cloud" (the server copy only).
  final bool cloud;
  @override
  Widget build(BuildContext context) => FormSheet(
    label: cloud ? S.effacerCloud : S.effacerDonnees,
    footer: [
      Btn(
        S.effacer,
        wide: true,
        minHeight: 56,
        onTap: cloud ? app.obEraseCloudConfirm : app.obEraseConfirm,
      ),
      Row(children: [TextBtn(S.annuler, onTap: app.obCloseSheet)]),
    ],
    children: [
      Text(cloud ? S.effacerCloudQ : S.effacerQ, style: T.title(20, h: 1.2)),
    ],
  );
}
