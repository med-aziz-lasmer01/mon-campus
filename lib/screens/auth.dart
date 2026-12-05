import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;

import '../l10n/strings_fr.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/form_bits.dart';

/// Screen 14 · the one way in: e-mail and password. The account's role opens
/// the student's app or the admin / club space.
class AuthScreen extends StatelessWidget {
  const AuthScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final a = app.auth;
    if (a == null) return const Scr(body: SizedBox());
    final askProfile = a.create || a.profileOnly;
    final title = a.profileOnly
        ? S.toiTitre
        : (a.create ? S.creerCompte : S.seConnecter);
    return Scr(
      bottom: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              if (a.error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    a.error!,
                    style: T.body(14, w: FontWeight.w600),
                  ),
                ),
              Btn(
                a.busy
                    ? '…'
                    : (a.profileOnly ? S.suivantCompte : title),
                wide: true,
                minHeight: 56,
                onTap: app.authSubmit,
              ),
              if (!a.profileOnly)
                TextBtn(
                  a.create ? S.dejaCompte : S.creerCompte,
                  onTap: () => app.authMode(!a.create),
                ),
            ],
          ),
        ),
      ],
      body: Body(
        refresh: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          H1(title),
          if (!a.profileOnly) ...[
            NoteField(
              key: const ValueKey('auth-mail'),
              label: S.email,
              hint: S.emailHint,
              value: a.mail,
              onChanged: (v) => app.authSet(mail: v),
              capitalization: TextCapitalization.none,
              keyboard: TextInputType.emailAddress,
              action: TextInputAction.next,
            ),
            NoteField(
              key: const ValueKey('auth-password'),
              label: S.motDePasse,
              hint: S.motDePasseHint,
              value: a.password,
              onChanged: (v) => app.authSet(password: v),
              capitalization: TextCapitalization.none,
              obscure: !a.show,
              action: askProfile ? TextInputAction.next : TextInputAction.done,
              suffix: Press(
                key: const ValueKey('auth-eye'),
                onTap: app.authEye,
                label: a.show ? S.cacher : S.montrer,
                excludeSemantics: true,
                color: null,
                noBorder: true,
                shadow: 0,
                child: Icon(
                  a.show ? Icons.visibility_off : Icons.visibility,
                  size: 24,
                  color: K.ink,
                ),
              ),
            ),
          ],
          if (askProfile) ...[
            NoteField(
              key: const ValueKey('auth-nom'),
              label: S.nomComplet,
              hint: S.nomHint,
              value: a.nom,
              onChanged: (v) => app.authSet(nom: v),
              capitalization: TextCapitalization.words,
              action: TextInputAction.next,
            ),
            const Label(S.classe),
            if (app.campus.groups.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in app.campus.groups)
                    PickChip(
                      g,
                      label: '${S.classe} $g',
                      on: a.groupe == g,
                      onTap: () => app.authSet(groupe: g),
                    ),
                ],
              ),
            NoteField(
              key: const ValueKey('auth-groupe'),
              label: S.autreClasse,
              hint: '',
              value: app.campus.groups.contains(a.groupe) ? '' : a.groupe,
              onChanged: (v) => app.authSet(groupe: v),
              capitalization: TextCapitalization.none,
            ),
          ],
        ],
      ),
    );
  }
}
