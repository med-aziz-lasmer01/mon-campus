import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/balanced.dart';
import '../widgets/basics.dart';
import '../widgets/campy_bits.dart' show AppLogo;
import '../widgets/chrome.dart';
import '../widgets/stamp.dart';

/// Screen 1 · Accueil (s1).
class AccueilScreen extends StatelessWidget {
  const AccueilScreen(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    // the preview and the staff link belong to a build without accounts
    final plain = app.account == null;
    final d = !plain || app.sp == null ? null : app.cardDecision;
    final room = d?.room;
    return SplashPage(
      refresh: true,
      onStart: !plain || app.sp == null
          ? app.startOnboarding
          : () => app.goTo('now'),
      preview: [
        // The preview needs a profile: hidden until the student registers.
        if (d != null && room != null)
          Center(
            child: Transform.rotate(
              angle: K.paperAngle,
              child: SizedBox(
                width: 270,
                child: ExcludeSemantics(
                  child: NoteCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 16,
                      children: [
                        Label(Tpl.des(F.hm(d.freeFrom.min))),
                        Stamp(
                          fontSize: 28,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${S.vaEn} $room'.toUpperCase(),
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
      links: [
        // with accounts, the one sign-in screen serves every role
        if (app.adminRepo.configured && plain)
          Center(child: TextBtn(S.compteAdmin, onTap: app.openAdmin)),
      ],
    );
  }
}

/// The splash page: logo, tagline, "C'est parti", the footer. It needs no
/// data, so it is drawn from the very first frame.
class SplashPage extends StatelessWidget {
  const SplashPage({
    super.key,
    required this.onStart,
    this.preview = const [],
    this.links = const [],
    this.refresh = false,
  });

  /// Pull to refresh (once the app is there).
  final bool refresh;
  final VoidCallback onStart;
  final List<Widget> preview, links;

  @override
  Widget build(BuildContext context) => Scr(
    body: Body(
      fill: true,
      refresh: refresh,
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
      children: [
        const Spacer(),
        const Center(child: AppLogo(size: 140)),
        const SizedBox(height: 24),
        Center(
          child: Stamp(
            kind: StampKind.ink,
            hit: true,
            fontSize: 54,
            height: .9,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            semantics: '${S.logo1} ${S.logo2}',
            child: const Text(
              '${S.logo1}\n${S.logo2}',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        Center(
          child: Balanced(
            TextSpan(
              text: '${S.tagline1}${S.taglineU}${S.tagline2}',
              style: T.body(20, w: FontWeight.w600, h: 1.35),
            ),
            maxWidth: (MediaQuery.sizeOf(context).width - 32)
                .clamp(0, 300)
                .toDouble(),
            align: TextAlign.center,
            pen: (S.tagline1.length, S.tagline1.length + S.taglineU.length),
          ),
        ),
        Btn(S.cestParti, wide: true, onTap: onStart),
        ...preview,
        const Spacer(),
        ...links,
        Center(child: Text(S.foot, style: T.mono(12, c: K.muted))),
      ],
    ),
  );
}
