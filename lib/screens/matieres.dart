import 'dart:io';

import 'package:flutter/widgets.dart';

import '../data/supports.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/campy_bits.dart';
import '../widgets/chrome.dart';
import '../widgets/form_bits.dart';
import '../widgets/support_viewer.dart';

/// Screen 12 · Matières: the subjects of the student's timetable, and for
/// each one its course materials, in order and numbered from 1.
class MatieresScreen extends StatelessWidget {
  const MatieresScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final s = app.matiere;
    return Scr(
      nav: Nav(app, '4'),
      overlay: [
        ToastView(app),
        if (s != null && app.viewAt != null)
          Positioned.fill(
            child: SupportViewer(
              items: app.supports.of(s),
              start: app.viewAt!.clamp(0, app.supports.of(s).length - 1),
              onClose: app.closeViewer,
            ),
          ),
      ],
      bottom: [
        if (app.matAsk != null && s != null)
          _Ask(app, s)
        else if (app.matSheet && s != null)
          _AddSheet(app, s),
      ],
      body: Body(children: s == null ? _list() : _gallery(s)),
    );
  }

  List<Widget> _list() {
    final subjects = app.subjects;
    return [
      TopH(
        left: const H1(S.matieres),
        right: TextBtn(S.retour, onTap: () => app.show(4)),
      ),
      if (subjects.isEmpty) ...[
        Text(S.aucuneMatiere, style: T.body(16, w: FontWeight.w600)),
        if (app.studentEntry)
          Btn(S.importerEdt, wide: true, onTap: app.setupEdt),
      ],
      for (final m in subjects)
        Press(
          key: ValueKey('matiere-$m'),
          onTap: () => app.openMatiere(m),
          label: '$m, ${Tpl.nSupports(app.supports.count(m))}',
          excludeSemantics: true,
          align: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SizedBox(
            width: double.infinity,
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(m, style: T.body(16, w: FontWeight.w600, h: 1.3)),
                ),
                Text(
                  [
                    Tpl.nSupports(app.supports.count(m)),
                    if (!app.inTimetable(m)) S.archivee,
                  ].join(' · '),
                  style: T.mono(14, c: K.muted),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _gallery(String s) {
    final list = app.supports.of(s);
    return [
      TopH(
        left: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(s, style: T.h1()),
            ),
            Text(Tpl.nSupports(list.length), style: T.sub()),
          ],
        ),
        right: TextBtn(S.matieres, onTap: app.openMatieres),
      ),
      Btn(
        S.ajouterSupport,
        wide: true,
        enabled: !app.matBusy,
        onTap: app.openSupportSheet,
      ),
      if (app.matBusy)
        Row(
          spacing: 16,
          children: [
            const Think(),
            Text(S.lecture, style: T.mono(14, w: FontWeight.w600)),
          ],
        ),
      if (app.matMsg != null)
        Text(app.matMsg!, style: T.body(14, w: FontWeight.w600)),
      if (list.isEmpty && !app.matBusy)
        Text(S.aucunSupport, style: T.body(16, w: FontWeight.w600)),
      for (final (i, x) in list.indexed) _card(i + 1, x),
      Row(
        spacing: 16,
        children: [
          if (list.isNotEmpty)
            TextBtn(
              S.supprimerGalerie,
              color: K.red,
              onTap: () => app.askMatDelete('gallery'),
            ),
          TextBtn(
            S.supprimerMatiere,
            color: K.red,
            onTap: () => app.askMatDelete('subject'),
          ),
        ],
      ),
    ];
  }

  Widget _card(int n, Support x) => Semantics(
    container: true,
    label: Tpl.supportLabel(n, x.isPdf),
    child: GestureDetector(
      onTap: () => app.openViewer(n - 1),
      onLongPress: () => app.askMatDelete('one', n),
      child: NoteCard(
      key: ValueKey('support-$n'),
      shadow: false,
      padding: const EdgeInsets.all(12),
      child: Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: K.ink,
              borderRadius: BorderRadius.circular(K.r6),
            ),
            child: Text(
              '$n',
              style: T.title(24, c: K.paper, h: 1),
            ),
          ),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              border: Border.all(color: K.ink, width: 1.5),
              borderRadius: BorderRadius.circular(K.r6),
            ),
            clipBehavior: Clip.antiAlias,
            child: x.isPdf
                ? Center(child: Text('PDF', style: T.mono(14, w: FontWeight.w700)))
                : Image.file(
                    File(x.path),
                    fit: BoxFit.cover,
                    cacheWidth: 216, // a thumbnail; the viewer shows the file
                    errorBuilder: (_, _, _) => Center(
                      child: Text('Photo', style: T.mono(12, c: K.muted)),
                    ),
                  ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(Tpl.supportDate(x.at), style: T.mono(12, c: K.muted)),
                Text(
                  x.text.isEmpty ? S.supportPasLu : x.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(14, h: 1.3, c: x.text.isEmpty ? K.muted : K.ink),
                ),
                TextBtn(
                  S.supprimerPhoto,
                  color: K.red,
                  label: '${S.supprimerPhoto} ${Tpl.supportLabel(n, x.isPdf)}',
                  onTap: () => app.askMatDelete('one', n),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    ),
  );
}

/// "+": a photo of the camera, a photo of the gallery, or a PDF.
class _AddSheet extends StatelessWidget {
  const _AddSheet(this.app, this.subject);
  final AppState app;
  final String subject;
  @override
  Widget build(BuildContext context) => FormSheet(
    label: S.ajouterSupport,
    onDismiss: app.closeSupportSheet,
    footer: [Row(children: [TextBtn(S.annuler, onTap: app.closeSupportSheet)])],
    children: [
      Semantics(
        header: true,
        child: Text(subject, style: T.title(20, h: 1.2)),
      ),
      Btn(
        S.appareilPhoto,
        kind: BtnKind.sec,
        wide: true,
        minHeight: 56,
        onTap: () => app.addSupport('camera'),
      ),
      Btn(
        S.photoGalerie,
        kind: BtnKind.sec,
        wide: true,
        minHeight: 56,
        onTap: () => app.addSupport('gallery'),
      ),
      Btn(
        S.fichierPdf,
        kind: BtnKind.sec,
        wide: true,
        minHeight: 56,
        onTap: () => app.addSupport('pdf'),
      ),
    ],
  );
}

/// "Es-tu sûr ?": nothing is deleted before "Oui".
class _Ask extends StatelessWidget {
  const _Ask(this.app, this.subject);
  final AppState app;
  final String subject;
  @override
  Widget build(BuildContext context) {
    final list = app.supports.of(subject);
    final kind = app.matAsk!;
    final q = switch (kind) {
      'one' => Tpl.supprimerUn(
        app.matIndex >= 1 && app.matIndex <= list.length
            ? list[app.matIndex - 1].isPdf
            : false,
      ),
      'gallery' => Tpl.supprimerGalerieQ(list.length),
      _ => Tpl.supprimerMatiereQ(list.length),
    };
    return FormSheet(
      label: q,
      onDismiss: app.cancelMatDelete,
      footer: [
        Btn(S.oui, wide: true, minHeight: 56, onTap: app.confirmMatDelete),
        Btn(
          S.non,
          kind: BtnKind.sec,
          wide: true,
          minHeight: 56,
          onTap: app.cancelMatDelete,
        ),
      ],
      children: [Text(q, style: T.title(20, h: 1.2))],
    );
  }
}
