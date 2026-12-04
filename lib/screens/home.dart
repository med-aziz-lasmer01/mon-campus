import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/status.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/dayline.dart';
import '../widgets/motion.dart';
import '../widgets/pen.dart';
import '../widgets/stamp.dart';

enum HomeVariant { maintenant, planB, horsLigne }

/// Screens 2 · 3 · 9 — decide('a' | 'b' | 'off').
class HomeScreen extends StatelessWidget {
  const HomeScreen(this.app, this.v, {super.key});
  final AppState app;
  final HomeVariant v;

  @override
  Widget build(BuildContext context) {
    final d = app.decision;
    final b = v == HomeVariant.planB;
    final room = d?.room;
    final slip = v != HomeVariant.horsLigne && app.slipVisible;
    final page = app.revPage;
    final sv = app.survey;
    final svt = sv == null ? null : F.hm(sv.at.min);
    final source = room == null ? null : app.st.okSource(room, d!.freeFrom);
    final verified = source == OkSource.survey;
    final ex = app.nearestExam;
    final nextLine = d == null ? app.nextDayLine : null;
    final rel =
        room == null || app.st.okSource(room, d!.freeFrom) != OkSource.releve
        ? null
        : app.st.releveFor(room, d.freeFrom);

    final hero = NoteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            spacing: 8,
            children: [
              TrustBadge(
                room != null ? RoomStatus.ok : RoomStatus.nv,
                size: 18,
                label: room == null
                    ? Tpl.nvTrust
                    : app.st.okSource(room, d!.freeFrom) == OkSource.releve
                    ? Tpl.releveParToi(
                        F.hm(app.st.releveFor(room, d.freeFrom)!.min),
                      )
                    : (svt != null && verified
                          ? Tpl.verifieeTrust(svt)
                          : source == OkSource.known
                          ? Tpl.libreConnus
                          : Tpl.libreEdt),
              ),
              Expanded(
                child: Label(
                  Tpl.taDecisionDes(
                    d == null ? acText('heure') : F.hm(d.freeFrom.min),
                  ),
                  ls: 12 * .04,
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Stamp(
              hit: true,
              fontSize: 54,
              padding: const EdgeInsets.all(16),
              delay: Duration(milliseconds: b ? 300 : 0),
              semantics: '${S.vaEn} ${room ?? acText('salle')}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    S.vaEn.toUpperCase(),
                    style: T.title(20, c: K.stampWhite, ls: 20 * .08, h: .95),
                  ),
                  const SizedBox(height: 8),
                  room == null
                      ? const TbcBox(L.acSalle)
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: PenUnderline(
                            fontSize: 54,
                            bottom: -.14,
                            delay: Duration(milliseconds: b ? 670 : 370),
                            child: Text(room.toUpperCase(), maxLines: 1),
                          ),
                        ),
                ],
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (b)
                Tx(
                  svt != null ? Tpl.planBReleve(svt) : Tpl.planBEdt,
                  style: T.body(16, w: FontWeight.w500, h: 1.4),
                )
              else if (page == null)
                Tx(
                  Tpl.heroSansPage(app.revisionMinutes),
                  style: T.body(16, w: FontWeight.w500, h: 1.4),
                )
              else ...[
                Tx(
                  Tpl.why(
                    app.revisionMinutes,
                    page.matiere,
                    Tpl.chap(page.chap),
                  ),
                  style: T.body(16, w: FontWeight.w500, h: 1.4),
                ),
                Tx(
                  app.chat.trail == 'fini'
                      ? Tpl.rate(app.chat.missed.length, page.p)
                      : Tpl.whyQuestions(app.quizItems.length, page.p),
                  style: T.body(14, w: FontWeight.w500, h: 1.4),
                ),
              ],
              if (rel != null)
                Text(
                  Tpl.releveParToi(F.hm(rel.min)),
                  style: T.mono(14, w: FontWeight.w600),
                ),
              if (d?.avoided != null)
                Tx(
                  Tpl.evitee(d!.avoided!.room, F.hm(d.avoided!.at)),
                  style: T.body(14, h: 1.45, c: K.muted),
                  bold: T.mono(14, w: FontWeight.w600, c: K.ink),
                ),
            ],
          ),
          if (d != null)
            DayLine(app.dayLine(room))
          else if (nextLine != null) ...[
            Label(Tpl.ligneProchain(nextLine.preview!)),
            DayLine(nextLine),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextBtn(S.bark, onTap: app.bark),
                  if (room != null)
                    TextBtn(S.pasLibre, onTap: b ? app.notfree2 : app.notfree),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    final flipped = _Flip(
      out: app.flipOut,
      inn: app.flipIn,
      child: Semantics(container: true, label: S.taDecision, child: hero),
    );

    return Scr(
      top: [if (v == HomeVariant.horsLigne) const OfflineBanner()],
      nav: Nav(app, 'now'),
      overlay: [ToastView(app)],
      body: Body(
        gap: (slip || b) ? 8 : 16,
        padding: EdgeInsets.fromLTRB(
          16,
          v == HomeVariant.horsLigne ? 16 : 8,
          16,
          24,
        ),
        children: [
          if (b && d?.reportedFirst != null)
            _Slip(
              children: [
                const Stamp(
                  text: S.signale,
                  fontSize: 16,
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  hit: true,
                ),
                Expanded(
                  child: Text(
                    Tpl.merciSignale(app.profile.name, d!.reportedFirst!),
                    style: T.body(14, h: 1.35),
                  ),
                ),
                TextBtn(S.annuler, onTap: app.undo),
              ],
            ),
          if (slip)
            _Slip(
              compact: true,
              children: [
                const Stamp(
                  text: S.boucle,
                  fontSize: 16,
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  hit: true,
                ),
                Expanded(
                  child: Text(
                    S.boucleTxt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14),
                  ),
                ),
                TextBtn(S.ok, onTap: app.boucleok),
              ],
            ),
          // the header keeps its 48px, so nothing below it moves
          SizedBox(
            height: 48,
            child: TopH(left: H1(Tpl.bonjour(app.profile.name))),
          ),
          flipped,
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Expanded(
                  child: ChipBtn(
                    or: true,
                    onTap: app.capalgo,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ex == null
                            ? Tx(AC('examen'), style: T.body(14))
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Tx(
                                  Tpl.examChip(
                                    ex.court ?? ex.mat,
                                    ex.date!.diff(app.today),
                                  ),
                                  style: T.body(14, w: FontWeight.w700, h: 1.2),
                                ),
                              ),
                        if (ex != null)
                          Text(
                            F.pages(app.pagesOf(ex.mat)),
                            style: T.mono(12, w: FontWeight.w600, h: 1.2),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ChipBtn(
                    text: Tpl.sallesLibres(app.counts.libres),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    onTap: () => app.show(5),
                  ),
                ),
                Expanded(
                  child: ChipBtn(
                    text: Tpl.annoncesN(app.campus.announcements.length),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    onTap: () => app.show(6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.slip` — stamped paper slip, rotate −1°, slipIn (600 ms spring).
class _Slip extends StatelessWidget {
  const _Slip({required this.children, this.compact = false});
  final List<Widget> children;
  final bool compact;
  @override
  Widget build(BuildContext context) => Enter(
    duration: const Duration(milliseconds: 600),
    curve: K.spring,
    fx: Kf.slipIn,
    child: Semantics(
      liveRegion: true,
      container: true,
      child: Transform.rotate(
        angle: K.paperAngle,
        child: Container(
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
              : const EdgeInsets.fromLTRB(16, 8, 8, 8),
          decoration: BoxDecoration(
            color: K.paper,
            border: Border.all(color: K.ink, width: 2),
            borderRadius: BorderRadius.circular(K.r10),
            boxShadow: K.shadow,
          ),
          child: Row(spacing: 8, children: children),
        ),
      ),
    ),
  );
}

/// "Pas libre ?" — the card turns on Y (flipOut 150 ms ease-in, flipIn 150 ms ease-out).
class _Flip extends StatelessWidget {
  const _Flip({required this.out, required this.inn, required this.child});
  final bool out, inn;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!out && !inn) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(out),
      tween: Tween(begin: out ? 0 : -1, end: out ? 1 : 0),
      duration: const Duration(milliseconds: 150),
      curve: out ? Curves.easeIn : Curves.easeOut,
      builder: (_, t, c) => Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 1 / 900)
          ..rotateY(t * math.pi / 2),
        child: c,
      ),
      child: child,
    );
  }
}
