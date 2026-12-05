import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/slots.dart';
import '../logic/status.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/form_bits.dart' show DragDismiss, PickChip, Seg;
import '../widgets/motion.dart';
import '../widgets/room_picker.dart';
import '../widgets/rough.dart';
import '../widgets/stamp.dart';

/// Screen 5 · Salles (s6 + room sheet).
class SallesScreen extends StatelessWidget {
  const SallesScreen(this.app, {super.key});
  final AppState app;

  static String _lab(RoomStatus s) => L.tile[s.name]!;

  @override
  Widget build(BuildContext context) {
    final t = app.now, st = app.st, sv = app.survey;
    final at = app.salleAt;
    final sel = app.selRoom;
    RoomStatus of(String n) => at == null
        ? st.status(n, t)
        : st.taking(n, at.day, at.slot).isEmpty
        ? RoomStatus.ok
        : RoomStatus.occ;
    final free = at == null
        ? 0
        : app.campus.studyRoomIds
              .where((r) => of(r) == RoomStatus.ok)
              .length;
    final c = at == null
        ? app.counts
        : Counts(free, app.campus.studyRoomIds.length - free, 0);
    var i = 0;
    Widget tile(String n) {
      final s = of(n);
      final isSel = n == sel;
      final booking = s == RoomStatus.soon ? st.bookingNext(n, t) : null;
      final (bg, fg) = switch (s) {
        RoomStatus.ok || RoomStatus.me => (K.green, K.white),
        _ => (K.paper, K.ink),
      };
      final idx = i++;
      final tileW = RoomTile(
        id: n,
        onTap: () => app.pick(n),
        label:
            '$n, ${_lab(s)}${booking != null ? ' ${F.hm(app.campus.slots[booking.slot].start)}' : ''}',
        selected: isSel,
        color: bg,
        fg: fg,
        border: s == RoomStatus.soon
            ? K.green
            : (s == RoomStatus.nv ? K.slate : K.ink),
        dashed: s == RoomStatus.nv,
        shadow: s == RoomStatus.nv ? 0 : (isSel ? 6 : 3),
        decorationImage: s == RoomStatus.occ
            ? HatchPainter(color: K.inkA(.14), period: 9, radius: K.r10)
            : s == RoomStatus.rep
            ? HatchPainter(color: K.inkA(.22), period: 6, radius: K.r10)
            : null,
        badges: [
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
                child: Text(S.toi, style: T.mono(12, w: FontWeight.w700, h: 1)),
              ),
            ),
        ],
      );
      return Enter(
        delay: Duration(milliseconds: idx * 25),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        fx: Kf.tileIn,
        child: AspectRatio(aspectRatio: 1, child: tileW),
      );
    }

    // the revision rooms only (the admin marks them)
    final study = app.campus.studyRoomIds.toSet();
    final groups = [
      for (final g in app.campus.roomGroups)
        if (g.value.any(study.contains))
          MapEntry(g.key, g.value.where(study.contains).toList()),
    ];
    final grid = <Widget>[for (final g in groups) roomGroup(g, tile)];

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
                if (at != null)
                  PickChip(
                    S.salleMaintenant,
                    on: false,
                    onTap: () => app.pickSalleDay(null),
                  )
                else if (sv != null)
                  SurveyChip(Tpl.releve(sv.at.day, sv.at.min)),
              ],
            ),
            Seg(
              items: S.jours,
              labels: S.joursFull,
              active: at == null ? -1 : at.day.weekday - 1,
              onTap: (i) => app.pickSalleDay(i + 1),
            ),
            if (at != null)
              Seg(
                items: [
                  for (final x in app.campus.slots) F.hm(x.start),
                ],
                labels: [for (final x in app.campus.slots) F.slot(x)],
                active: at.slot,
                onTap: app.pickSalleSlot,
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
      bottom: [
        if (sel != null && !app.roomSheetHidden)
          DragDismiss(
            onDismiss: app.hideRoomSheet,
            child: at == null ? RoomSheet(app, sel) : _SlotSheet(app, sel),
          ),
      ],
      overlay: [ToastView(app, bottom: 88)],
      body: Body(
        gap: 24,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            S.salleRegle,
            style: T.mono(12, w: FontWeight.w600, c: K.muted, h: 1.4),
          ),
          if (study.isEmpty)
            Text(S.aucuneSalle, style: T.body(16, w: FontWeight.w600)),
          ...grid,
          legend,
          Text(
            Tpl.sfoot(
              sv == null
                  ? 0
                  : [
                      ...sv.occupied,
                      ...sv.free,
                      ...sv.unverified,
                    ].where(study.contains).length,
            ),
            textAlign: TextAlign.center,
            style: T.mono(12, c: K.muted),
          ),
        ],
      ),
    );
  }
}

/// A room on a chosen day and slot: what takes it, else nothing does.
class _SlotSheet extends StatelessWidget {
  const _SlotSheet(this.app, this.n);
  final AppState app;
  final String n;
  @override
  Widget build(BuildContext context) {
    final at = app.salleAt!;
    final slot = app.campus.slots[at.slot];
    final taking = app.st.taking(n, at.day, at.slot);
    final free = taking.isEmpty;
    return SheetBox(
      key: ValueKey('slot-$n'),
      label: S.detailSalle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(n, style: T.title(28)),
          Row(
            spacing: 8,
            children: [
              TrustBadge(free ? RoomStatus.ok : RoomStatus.occ),
              Expanded(
                child: Text(
                  '${free ? S.libre : S.occupeeMot} · ${F.dayCaps(at.day)} · ${F.slot(slot)}',
                  style: T.mono(14, w: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (free)
            Text(S.niCoursNiExamen, style: T.body(16))
          else
            for (final e in taking)
              Text(
                [
                  e.type == 'DS' ? '${S.examsTitre} : ${e.mat}' : e.mat,
                  if (e.group.isNotEmpty) e.group,
                ].join(' · '),
                style: T.body(16),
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
    final rel = st.releveFor(n, t);
    final relT = rel == null ? '' : F.hm(rel.min);
    final (String head, String body) = switch (s) {
      RoomStatus.ok when st.okSource(n, t) == OkSource.crowd => (
        Tpl.sheetEtudiant(F.hm(st.crowdUsed(n, t)!.min)),
        Tpl.releveEtudiant(F.hm(st.crowdUsed(n, t)!.min)),
      ),
      RoomStatus.ok when st.okSource(n, t) == OkSource.releve => (
        Tpl.sheetReleve(relT),
        Tpl.releveParToi(relT),
      ),
      RoomStatus.ok when st.okSource(n, t) == OkSource.timetable => (
        Tpl.sheetEdt,
        Tpl.libreEdt,
      ),
      RoomStatus.ok when st.okSource(n, t) == OkSource.known => (
        Tpl.sheetConnus,
        Tpl.corpsConnus,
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
      RoomStatus.occ when st.occByCrowd(n, t) => (
        Tpl.sheetEtudiantOcc(F.hm(st.crowdUsed(n, t)!.min)),
        Tpl.releveEtudiantOcc(F.hm(st.crowdUsed(n, t)!.min)),
      ),
      RoomStatus.occ when st.occByReleve(n, t) => (
        Tpl.sheetReleveOcc(relT),
        Tpl.releveOcc(relT),
      ),
      RoomStatus.occ when st.occByUser(n, t) => (
        Tpl.sheetOccUser,
        Tpl.occBodyUser,
      ),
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
          if (st.releveConflict(n, t))
            Tx(AC(L.acReleveConflit), style: T.body(14)),
          // relevé: the current slot only
          if (slotAt(slots, t.min) != null)
            Semantics(
              container: true,
              label: S.releveLabel,
              child: Row(
                spacing: 8,
                children: [
                  for (final free in const [true, false])
                    Expanded(
                      child: Press(
                        onTap: () => app.releve(n, free),
                        label: '${free ? S.libreMaintenant : S.occupee}, $n',
                        selected: rel != null && rel.free == free,
                        excludeSemantics: true,
                        noBorder: true,
                        shadow: 0,
                        color: null,
                        minHeight: 56,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Stamp(
                            text: free ? S.libreMaintenant : S.occupee,
                            kind: free ? StampKind.green : StampKind.ink,
                            fontSize: 16,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                        ),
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
