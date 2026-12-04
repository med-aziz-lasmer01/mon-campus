import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'campy_bits.dart';
import 'form_bits.dart';

/// "Importer (photos ou PDF)" (+ its state), in the Cours step and in Mes
/// données: the timetable and the exams, up to 4 files.
class DocImportBar extends StatelessWidget {
  const DocImportBar(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final o = app.ob!;
    final on = app.canImportDoc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (o.docBusy)
          Semantics(
            liveRegion: true,
            label: S.lecture,
            child: Row(
              spacing: 16,
              children: [
                const Think(),
                Text(S.lecture, style: T.mono(14, w: FontWeight.w600)),
              ],
            ),
          )
        else
          Btn(
            S.importerDoc,
            kind: BtnKind.sec,
            wide: true,
            enabled: on,
            onTap: app.obDocSheet,
          ),
        if (!on) Text(S.docReseau, style: T.mono(12, c: K.muted, h: 1.4)),
        if (o.docMsg != null)
          Semantics(
            liveRegion: true,
            child: Text(o.docMsg!, style: T.body(14, w: FontWeight.w600)),
          ),
      ],
    );
  }
}

/// The source of the documents: files (photos or PDF) or the camera. Pull it
/// down by its handle, or "Annuler", to close it.
class DocSheet extends StatelessWidget {
  const DocSheet(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) => FormSheet(
    label: S.importerDoc,
    onDismiss: app.obCloseSheet,
    footer: [
      Row(children: [TextBtn(S.annuler, onTap: app.obCloseSheet)]),
    ],
    children: [
      Semantics(
        header: true,
        child: Text(S.importerDoc, style: T.title(20, h: 1.2)),
      ),
      Btn(
        S.fichiers,
        kind: BtnKind.sec,
        wide: true,
        minHeight: 56,
        onTap: () => app.obDocPick(),
      ),
      Btn(
        S.appareilPhoto,
        kind: BtnKind.sec,
        wide: true,
        minHeight: 56,
        onTap: () => app.obDocPick(camera: true),
      ),
    ],
  );
}
