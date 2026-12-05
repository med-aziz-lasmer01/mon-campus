import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/strings_fr.dart';
import '../../l10n/templates.dart';
import '../../state/app_state.dart';
import '../../theme/text.dart';
import '../../theme/tokens.dart';
import '../../widgets/basics.dart';
import '../../widgets/chrome.dart';
import '../../widgets/doc_import_bar.dart';
import '../../widgets/form_bits.dart';
import '../../widgets/stamp.dart';

/// Step 4 · C'est noté (first setup), or the "Mes données" screen.
List<Widget> stepNote(AppState app) => app.ob!.editing
    ? _mesDonnees(app)
    : [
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
        ..._summary(app),
      ];

/// Who, how much, and what could not be kept.
List<Widget> _summary(AppState app) {
  final o = app.ob!, d = app.draft;
  final mg = app.draftMerged;
  final line = T.mono(14, w: FontWeight.w600, h: 1.4);
  final dropped = <String, int>{};
  if (o.editing) {
    for (final r in app.profiles.dropped) {
      dropped[r] = (dropped[r] ?? 0) + 1;
    }
  }
  final id = Tpl.resumeId(d.prenom.trim(), d.groupe?.trim() ?? '');
  return [
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (id.isNotEmpty) Text(id, style: line),
        // the published week of the class counts, one course per time
        Text(
          Tpl.resumeN(
            {
              for (final e in mg.own)
                (e.weekday, e.startMin(app.campus.slots)),
            }.length,
            mg.exams.length,
          ),
          style: line,
        ),
        Text(Tpl.champs(mg.filled), style: line),
      ],
    ),
    for (final c in mg.conflicts) DashLine(c.line),
    for (final r in dropped.entries) DashLine(Tpl.ignorees(r.value, r.key)),
  ];
}

/// One section: its header, then its content, in its own card.
Widget _section(String title, List<Widget> children, {bool danger = false}) =>
    Semantics(
      container: true,
      child: NoteCard(
        shadow: false,
        border: danger ? K.red : K.ink,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: T.title(20, h: 1.2, c: danger ? K.red : K.ink),
              ),
            ),
            Container(height: 1.5, color: danger ? K.red : K.ink),
            ...children,
          ],
        ),
      ),
    );

Widget _left(Widget w) => Align(alignment: Alignment.centerLeft, child: w);

/// Profile → data → account → danger.
List<Widget> _mesDonnees(AppState app) {
  final mono = T.mono(14, w: FontWeight.w600, h: 1.4);
  return [
    const H1(S.mesDonnees),
    _section(S.tonProfil, [
      ..._summary(app),
      Text(
        [S.roleEtudiant, ?app.accountEmail].join(' · '),
        style: mono,
      ),
      Row(
        spacing: 8,
        children: [
          for (var i = 0; i < (app.studentEntry ? S.sections.length : 1); i++)
            Expanded(
              child: ChipBtn(
                text: S.sections[i],
                onTap: () => app.obGoto(i + 1),
              ),
            ),
        ],
      ),
    ]),
    _section(S.mesDonnees, [
      if (app.studentEntry) DocImportBar(app),
      if (app.linkLine != null) Text(app.linkLine!, style: mono),
      Text(app.cloudLine, style: mono),
      if (app.outbox.enabled)
        _left(TextBtn(S.restaurer, onTap: app.cloudRestore)),
    ]),
    if (app.account != null)
      _section(S.compte, [
        if (app.accountEmail == null) ...[
          Text(S.compteAide, style: T.body(14, h: 1.4)),
          Wrap(
            spacing: 16,
            children: [
              TextBtn(S.creerCompte, onTap: () => app.obAccount(create: true)),
              TextBtn(S.seConnecter, onTap: () => app.obAccount(create: false)),
            ],
          ),
        ] else
          _left(TextBtn(S.seDeconnecter, onTap: app.obLogOut)),
      ]),
    if (app.adminRepo.configured && app.account == null)
      _left(TextBtn(S.compteAdmin, onTap: app.openAdmin)),
    _section(S.danger, danger: true, [
      _left(TextBtn(S.effacerDonnees, color: K.red, onTap: app.obErase)),
      if (app.outbox.enabled) ...[
        Container(height: 1.5, color: K.red),
        _left(TextBtn(S.effacerCloud, color: K.red, onTap: app.obEraseCloud)),
      ],
    ]),
  ];
}

Widget footerNote(AppState app) => app.ob!.editing
    ? const SizedBox.shrink()
    : Btn(
        S.voirDecision,
        wide: true,
        minHeight: 56,
        fontSize: 16,
        onTap: app.obFinish,
      );

/// "Créer un compte" / "Se connecter": e-mail and password.
class AccountSheet extends StatelessWidget {
  const AccountSheet(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final a = app.ob!.account!;
    final title = a.create ? S.creerCompte : S.seConnecter;
    return FormSheet(
      label: title,
      onDismiss: app.obCloseSheet,
      footer: [
        Btn(
          title,
          wide: true,
          minHeight: 56,
          enabled: !a.busy,
          onTap: app.obAccountSubmit,
        ),
        Row(children: [TextBtn(S.annuler, onTap: app.obCloseSheet)]),
      ],
      children: [
        Semantics(header: true, child: Text(title, style: T.title(20, h: 1.2))),
        NoteField(
          label: S.email,
          hint: S.emailHint,
          value: a.mail,
          onChanged: app.obAccountMail,
          capitalization: TextCapitalization.none,
          keyboard: TextInputType.emailAddress,
          action: TextInputAction.next,
        ),
        NoteField(
          label: S.motDePasse,
          hint: S.motDePasseHint,
          value: a.password,
          onChanged: app.obAccountPassword,
          capitalization: TextCapitalization.none,
          obscure: true,
          error: a.error,
        ),
      ],
    );
  }
}

/// "Effacer mes données" confirmation.
class EraseSheet extends StatelessWidget {
  const EraseSheet(this.app, {super.key, this.cloud = false});
  final AppState app;

  /// "Effacer mes données du cloud" (the server copy only).
  final bool cloud;
  @override
  Widget build(BuildContext context) => FormSheet(
    label: cloud ? S.effacerCloud : S.effacerDonnees,
    onDismiss: app.obCloseSheet,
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
