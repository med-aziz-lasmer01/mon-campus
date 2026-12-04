import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/balanced.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/stamp.dart';

/// Screen 1 · Accueil (s1).
class AccueilScreen extends StatelessWidget {
  const AccueilScreen(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final d = app.decision;
    final room = d?.room;
    return Scr(
      body: Body(
        fill: true,
        padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
        children: [
          const Spacer(),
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
          Btn(
            S.cestParti,
            wide: true,
            onTap: app.sp == null ? app.startOnboarding : () => app.goTo('now'),
          ),
          // The preview needs a profile: hidden until the student registers.
          if (app.sp != null)
            Center(
              child: Transform.rotate(
                angle: K.paperAngle,
                child: SizedBox(
                  width: 270,
                  child: ExcludeSemantics(
                    child: NoteCard(
                      shadow: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          Label(
                            Tpl.des(
                              d == null
                                  ? acText('heure')
                                  : F.hm(d.freeFrom.min),
                            ),
                          ),
                          Stamp(
                            fontSize: 28,
                            child: room == null
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: 8,
                                    children: [
                                      Text(S.vaEn.toUpperCase()),
                                      const TbcBox(L.acSalle),
                                    ],
                                  )
                                : FittedBox(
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
          const Spacer(),
          Center(
            child: Text(S.foot, style: T.mono(12, c: K.muted)),
          ),
        ],
      ),
    );
  }
}
