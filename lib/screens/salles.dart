import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/status.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/motion.dart';
import '../widgets/rough.dart';

/// Screen 5 · Salles (s6 + room sheet).
class SallesScreen extends StatelessWidget {
  const SallesScreen(this.app, {super.key});
  final AppState app;

  static String _lab(RoomStatus s) => L.tile[s.name]!;

  @override
  Widget build(BuildContext context) {
    final t = app.now, st = app.st, c = app.counts, sv = app.survey;
    final sel = app.selRoom;
    var i = 0;
    Widget tile(String n) {
      final s = st.status(n, t);
      final isSel = n == sel;
      final booking = s == RoomStatus.soon ? st.bookingNext(n, t) : null;
      final (bg, fg) = switch (s) {
        RoomStatus.ok || RoomStatus.me => (K.green, K.white),
        _ => (K.paper, K.ink),
      };
      final idx = i++;
      final label = n.replaceFirst('Labo ', 'Labo\n');
      final tileW = Press(
        onTap: () => app.pick(n),
        label:
            '$n, ${_lab(s)}${booking != null ? ' ${F.hm(app.campus.slots[booking.slot].start)}' : ''}',
        selected: isSel,
        excludeSemantics: true,
        color: bg,
        border: s == RoomStatus.soon
            ? K.green
            : (s == RoomStatus.nv ? K.slate : K.ink),
        dashed: s == RoomStatus.nv,
        shadow: s == RoomStatus.nv ? 0 : (isSel ? 6 : 3),
        padding: EdgeInsets.zero,
        minHeight: 0,
        minWidth: 0,
        decorationImage: s == RoomStatus.occ
            ? HatchPainter(color: K.inkA(.14), period: 9, radius: K.r10)
            : s == RoomStatus.rep
            ? HatchPainter(color: K.inkA(.22), period: 6, radius: K.r10)
            : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: T.mono(14, w: FontWeight.w600, c: fg, h: 1.15),
                  ),
                ),
              ),
            ),
            if (isSel)
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: K.paper,
                    border: Border.all(color: K.ink, width: 1.5),
                    borderRadius: BorderRadius.circular(K.r6),
                  ),
                  child: Text(S.ici, style: T.title(12, h: 1)),
                ),
              ),
            if (booking != null)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: K.orange,
                    border: Border.all(color: K.ink, width: 1.5),
                    borderRadius: BorderRadius.circular(K.r6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Ico.clock(),
                      Text(
                        F.hm(app.campus.slots[booking.slot].start),
                        style: T.mono(12, w: FontWeight.w700, h: 1),
                      ),
                    ],
                  ),
                ),
              ),
            if (s == RoomStatus.me)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: K.paper,
                    border: Border.all(color: K.ink, width: 1.5),
                    borderRadius: BorderRadius.circular(K.r6),
                  ),
                  child: Text(
                    S.toi,
                    style: T.mono(12, w: FontWeight.w700, h: 1),
                  ),
                ),
              ),
          ],
        ),
      );
      return Enter(
        delay: Duration(milliseconds: idx * 25),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        fx: Kf.tileIn,
        child: AspectRatio(aspectRatio: 1, child: tileW),
      );
    }

    final groups = app.campus.roomGroups;
    final grid = <Widget>[
      for (final g in groups)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              children: [
                Text(
                  g.key,
                  style: T.mono(12, w: FontWeight.w600, c: K.muted, ls: .96),
                ),
                Expanded(child: Container(height: 1.5, color: K.inkA(.2))),
              ],
            ),
            const SizedBox(height: 16),
            for (var r = 0; r < g.value.length; r += 4)
              Padding(
                padding: EdgeInsets.only(
                  bottom: r + 4 < g.value.length ? 8 : 0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    for (var k = r; k < r + 4; k++)
                      Expanded(
                        child: k < g.value.length
                            ? tile(g.value[k])
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        ),
    ];

    Widget leg(RoomStatus s, String l) => Row(
      spacing: 8,
      children: [
        TrustBadge(s, size: 18),
        Expanded(
          child: Text(l, style: T.body(12, w: FontWeight.w500)),
        ),
      ],
    );
    final legend = Container(
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: K.inkA(.2), width: 1.5)),
      ),
      child: Column(
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(child: leg(RoomStatus.ok, S.legVerif)),
              Expanded(child: leg(RoomStatus.soon, S.legSoon)),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(child: leg(RoomStatus.occ, S.legOcc)),
              Expanded(child: leg(RoomStatus.nv, S.legNv)),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(child: leg(RoomStatus.rep, S.legRep)),
              Expanded(child: leg(RoomStatus.me, S.legMe)),
            ],
          ),
        ],
      ),
    );

    final head = Container(
      color: K.paper,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Container(
        padding: const EdgeInsets.only(bottom: 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: K.ink, width: 2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                const H1(S.salles),
                if (sv != null) SurveyChip(Tpl.releve(sv.at.day, sv.at.min)),
              ],
            ),
            Semantics(
              label: Tpl.counts(c.libres, c.occ, c.nv),
              child: ExcludeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    CountUp(
                      c.libres,
                      style: T.mono(20, w: FontWeight.w600, c: K.green),
                    ),
                    Flexible(
                      child: Text(
                        L.countsTail(c.occ, c.nv),
                        style: T.mono(14, w: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Scr(
      top: [head],
      nav: Nav(app, '5'),
      bottom: [if (sel != null) RoomSheet(app, sel)],
      overlay: [ToastView(app, bottom: 88)],
      body: Body(
        gap: 24,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          ...grid,
          legend,
          Text(
            Tpl.sfoot(
              sv == null
                  ? 0
                  : sv.occupied.length + sv.free.length + sv.unverified.length,
            ),
            textAlign: TextAlign.center,
            style: T.mono(12, c: K.muted),
          ),
        ],
      ),
    );
  }
}

/// `.survey` chip — "RELEVÉ MER. 2 DÉC · 11:30".
class SurveyChip extends StatelessWidget {
  const SurveyChip(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: K.paper,
      border: Border.all(color: K.ink, width: 1.5),
      borderRadius: BorderRadius.circular(K.r6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: K.green,
          ),
        ),
        Flexible(
          child: Text(text, style: T.mono(12, w: FontWeight.w600, ls: .48)),
        ),
      ],
    ),
  );
}

/// Room detail sheet.
class RoomSheet extends StatelessWidget {
  const RoomSheet(this.app, this.n, {super.key});
  final AppState app;
  final String n;
  @override
  Widget build(BuildContext context) {
    final t = app.now, st = app.st, s = st.status(n, t), sv = st.surveyFor(t);
    final svt = sv == null ? '' : F.hm(sv.at.min);
    final slots = app.campus.slots;
    final eod = st.freeUntil(n, t) == slots.last.end;
    final (String head, String body) = switch (s) {
      RoomStatus.ok when st.okSource(n, t) == OkSource.timetable => (
        Tpl.sheetEdt,
        Tpl.libreEdt,
      ),
      RoomStatus.ok => (
        Tpl.sheetVerif(svt),
        eod
            ? Tpl.libreToutJour(F.jourFull(t.day))
            : (app.planB && n == app.decRoom
                  ? Tpl.planBTrust(svt)
                  : Tpl.libreAuReleve(svt)),
      ),
      RoomStatus.me => (
        Tpl.sheetMe(F.hm(st.checkinFor(n, t)!.min)),
        S.merciReleve,
      ),
      RoomStatus.rep => (Tpl.sheetRep, S.signaleeParToi),
      RoomStatus.soon => () {
        final b = st.bookingNext(n, t)!;
        final at = F.hm(slots[b.slot].start);
        return (Tpl.sheetSoon(at), Tpl.soonBody(at, '${b.mat}, ${b.group}'));
      }(),
      RoomStatus.occ =>
        sv != null && sv.occupied.contains(n)
            ? (Tpl.sheetOcc(svt), Tpl.occBody(svt))
            : (Tpl.sheetOccEdt, Tpl.occBodyEdt),
      RoomStatus.nv => (Tpl.sheetNv, S.pasReleve),
    };
    final alt = app.decRoom;
    final ok = s == RoomStatus.ok || s == RoomStatus.me;
    return SheetBox(
      key: ValueKey(n),
      label: S.detailSalle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 16,
            children: [
              Expanded(child: Text(n, style: T.title(28))),
              if (ok)
                Btn(S.jyVais, onTap: () => app.go(n))
              else if (alt != null && alt != n)
                Btn(
                  Tpl.voir(alt),
                  kind: BtnKind.sec,
                  onTap: () => app.pick(alt),
                ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              TrustBadge(s),
              Expanded(
                child: Text(head, style: T.mono(14, w: FontWeight.w600)),
              ),
            ],
          ),
          Text(body, style: T.body(16)),
        ],
      ),
    );
  }
}
