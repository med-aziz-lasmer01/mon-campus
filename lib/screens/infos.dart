import 'package:flutter/widgets.dart';

import '../data/models.dart' show Announcement;

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/form_bits.dart' show PickChip;
import '../widgets/motion.dart';
import '../widgets/stamp.dart';

/// Screen 6 · Infos (s7).
class InfosScreen extends StatelessWidget {
  const InfosScreen(this.app, {super.key});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final now = app.now;
    final anns = app.annsSorted;
    final unread = app.unreadAtEntry;
    final cat = app.annCat;
    final shown = [
      for (final a in anns)
        if (cat == null || a.kind == cat) a,
    ];
    final latest =
        anns.where((a) => unread.contains(a.id)).firstOrNull ??
        anns.firstOrNull;
    final isNew = latest != null && unread.contains(latest.id);

    return Scr(
      nav: Nav(app, '6'),
      overlay: [ToastView(app)],
      body: Body(
        children: [
          const H1(S.infos),
          Semantics(
            label: S.notification,
            container: true,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: K.ink,
                borderRadius: BorderRadius.circular(K.r10),
              ),
              child: Column(
                spacing: 8,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      F.hm(now.min),
                      style: T.title(54, c: K.paper, h: 1, ls: -.54),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      F.dayLong(now.day),
                      style: T.body(14, w: FontWeight.w500, c: K.paper),
                    ),
                  ),
                  if (latest != null)
                    Enter(
                      duration: const Duration(milliseconds: 650),
                      curve: K.spring,
                      fx: Kf.slipIn,
                      child: Transform.rotate(
                        angle: K.paperAngle,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: K.paper,
                                border: Border.all(color: K.ink, width: 2),
                                borderRadius: BorderRadius.circular(K.r10),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 16,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: K.green,
                                      border: Border.all(
                                        color: K.ink,
                                        width: 2,
                                      ),
                                      borderRadius: BorderRadius.circular(K.r6),
                                    ),
                                    child: Text(
                                      'MC',
                                      style: T.title(12, c: K.white),
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          S.notifHead,
                                          style: T.mono(12, c: K.muted),
                                        ),
                                        Text(
                                          latest.title,
                                          style: T.body(
                                            14,
                                            w: FontWeight.w600,
                                            h: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isNew)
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
                                  delay: Duration(milliseconds: 950),
                                  duration: Duration(milliseconds: 220),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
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
                      text: '${shown.length}',
                      style: T.mono(20, w: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in <String?>[null, ...S.categories])
                PickChip(
                  k ?? S.toutes,
                  on: cat == k,
                  onTap: () => app.setAnnCat(k),
                ),
            ],
          ),
          if (shown.isEmpty)
            Text(S.aucuneAnnonce, style: T.body(16, w: FontWeight.w600)),
          for (final a in shown)
            // swipe left or ✕: off this phone's list only
            Dismissible(
              key: ValueKey('ann-${a.id}'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => app.dismiss(a.id),
              child: _AnnCard(app, a, unread: unread.contains(a.id)),
            ),
        ],
      ),
    );
  }
}

/// One announcement, compact: a tap opens its source post (or, without one,
/// its whole text).
class _AnnCard extends StatelessWidget {
  const _AnnCard(this.app, this.a, {required this.unread});
  final AppState app;
  final Announcement a;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final all = app.openAnnouncement == a.id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => app.openAnn(a),
      child: Container(
        decoration: BoxDecoration(
          color: K.paper,
          border: Border.all(color: K.ink, width: 1.5),
          borderRadius: BorderRadius.circular(K.r10),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 44, 8),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        if (unread)
                          Semantics(
                            label: L.nonLue,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: K.green,
                                border: Border.all(color: K.ink, width: 1.5),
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
                    Text(
                      a.title,
                      style: T.body(16, w: FontWeight.w700, h: 1.25),
                    ),
                    if (a.body != null)
                      Text(
                        a.body!,
                        maxLines: all ? null : 2,
                        overflow: all ? null : TextOverflow.ellipsis,
                        style: T.body(14, h: 1.35),
                      ),
                    if (a.hasDeadline && a.deadline == null)
                      const TbcBox(L.acDateLimite),
                    if (a.deadline != null)
                      Text(a.deadline!, style: T.mono(14)),
                    if (a.url != null)
                      Text(S.voirPost, style: T.mono(12, w: FontWeight.w700)),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: Press(
                key: ValueKey('dismiss-${a.id}'),
                onTap: () => app.dismiss(a.id),
                label: '${S.supprimer} ${a.title}',
                excludeSemantics: true,
                color: null,
                noBorder: true,
                shadow: 0,
                child: Text('✕', style: T.title(16, h: 1)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
