import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/stamp.dart';

/// Screen 6 · Infos (s7).
class InfosScreen extends StatelessWidget {
  const InfosScreen(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final anns = app.annsSorted;
    final unread = app.unreadAtEntry;
    // the newest unread announcement is the screen's primary card
    final fresh = anns.where((a) => unread.contains(a.id)).firstOrNull;

    Widget title(String t) {
      final i = t.lastIndexOf(' — ');
      final st = T.title(20, w: FontWeight.w700, h: 1.2);
      if (i < 0) return Text(t, style: st);
      return Text.rich(
        TextSpan(
          style: st,
          children: [
            TextSpan(text: t.substring(0, i + 3)),
            TextSpan(
              text: t.substring(i + 3),
              style: T.mono(20, w: FontWeight.w600, h: 1.2),
            ),
          ],
        ),
      );
    }

    return Scr(
      nav: Nav(app, '6'),
      overlay: [ToastView(app)],
      body: Body(
        children: [
          const H1(S.infos),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: K.inkA(.2), width: 1.5)),
            ),
            child: Row(
              spacing: 16,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(S.annNotif, style: T.body(14, w: FontWeight.w600)),
                      Text(S.annNotifSub, style: T.mono(12, c: K.muted)),
                    ],
                  ),
                ),
                SwitchBtn(on: app.notifOn, onTap: app.notif, label: S.annNotif),
              ],
            ),
          ),
          if (!app.exactOk)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(S.rappelsApprox, style: T.mono(12, c: K.muted, h: 1.4)),
                TextBtn(S.autoriserExact, onTap: app.openExactSettings),
              ],
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  style: T.title(20),
                  children: [
                    const TextSpan(text: S.annonces),
                    TextSpan(
                      text: '${anns.length}',
                      style: T.mono(20, w: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (final a in anns)
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: NoteCard(
                    shadow: a == fresh,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            if (unread.contains(a.id))
                              Semantics(
                                label: L.nonLue,
                                child: Container(
                                  width: 9,
                                  height: 9,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: K.ink,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Text(
                                Tpl.annTag(a.kind, a.at.day, a.at.min),
                                style: T.mono(12, w: FontWeight.w600, ls: .48),
                              ),
                            ),
                          ],
                        ),
                        title(a.title),
                        if (a.hasDeadline && a.deadline == null)
                          const TbcBox(L.acDateLimite),
                        if (a.deadline != null)
                          Text(a.deadline!, style: T.mono(14)),
                        if (a.body != null) Text(a.body!, style: T.body(16)),
                      ],
                    ),
                  ),
                ),
                if (a == fresh)
                  const Positioned(
                    top: -12,
                    right: 12,
                    child: Stamp(
                      kind: StampKind.paper,
                      text: S.nouveau,
                      fontSize: 14,
                      padding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      hit: true,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
