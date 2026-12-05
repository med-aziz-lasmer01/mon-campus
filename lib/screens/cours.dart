import 'package:flutter/widgets.dart';

import '../data/models.dart' show Slot;
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/slots.dart';
import '../logic/data_merge.dart' show EdtSource;
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/exam_list.dart';
import '../widgets/form_bits.dart' show Seg;
import '../widgets/motion.dart';
import '../widgets/slot_row.dart';

/// Screen 4 · Cours (s4).
class CoursScreen extends StatelessWidget {
  const CoursScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final today = app.today, now = app.now;
    final slots = app.campus.slots;
    final wd = app.coursWeekday;
    final day = app.dateOfWeekday(wd);
    final isToday = day == today;
    final nowSlot = isToday ? slotAt(slots, now.min) : null;
    final classes = app.sday.classes(day);
    final cancelled = [
      for (final e in app.merged.cancelled)
        if (e.weekday == wd) e,
    ];
    final complete = app.sday.complete(day);
    final cur = app.sday.inProgress(now);
    final later = app.sday.laterToday(now);
    // a published week answers beyond the days proven complete
    final next =
        app.sday.nextClass(now) ??
        (app.merged.edtSource == EdtSource.verified
            ? app.nextListedClass
            : null);

    return Scr(
      nav: Nav(app, '4'),
      overlay: [ToastView(app)],
      body: Body(
        children: [
          TopH(
            left: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const H1(S.cours),
                Text(Tpl.coursSub(today, app.profile.group), style: T.sub()),
              ],
            ),
            right: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                _Pill(S.matieres, onTap: app.openMatieres),
                _Pill(S.modifier, label: S.mesDonnees, onTap: app.mesDonnees),
              ],
            ),
          ),
          ExamList(app),
          Semantics(
            header: true,
            child: Text(
              isToday ? S.aujourdhui : F.dayCaps(day),
              style: T.title(20, h: 1.1),
            ),
          ),
          Seg(
            items: S.jours,
            labels: S.joursFull,
            active: wd - 1,
            onTap: (i) => app.pickCoursDay(i + 1),
          ),
          Semantics(
            label: S.creneaux,
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (var from = 0; from < slots.length; from += 3)
                  Padding(
                    // room for the "MAINTENANT" tab of this row
                    padding: EdgeInsets.only(
                      top: nowSlot != null && nowSlot ~/ 3 == from ~/ 3
                          ? 28
                          : 0,
                    ),
                    child: Row(
                      spacing: 8,
                      children: [
                        for (var i = from; i < from + 3; i++)
                          Expanded(
                            child: i < slots.length
                                ? _SlotBox(slots[i], now: i == nowSlot)
                                : const SizedBox(),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          for (final (i, k) in classes.indexed)
            Enter(
              delay: Duration(milliseconds: 120 + i * 40),
              curve: Curves.easeOut,
              fx: Kf.cardIn,
              child: CourseCard(
                type: k.type,
                mat: k.mat,
                slot:
                    '${Tpl.when(k, slots)}${isToday && cur == k ? ' · ${S.maintenant}' : ''}',
                room: Tpl.courseRoom(k),
                alert: k.statut == 'deplace' ? S.coursDeplace : null,
                tag: k.source == 'document' ? S.importeDocument : null,
              ),
            ),
          for (final k in cancelled)
            CourseCard(
              type: k.type,
              mat: k.mat,
              slot: Tpl.when(k, slots),
              room: Tpl.courseRoom(k),
              alert: S.coursAnnule,
            ),
          if (classes.isEmpty && !complete) ...[
            if (app.merged.edtSource == EdtSource.none) ...[
              Text(
                app.studentEntry ? S.aucunEdt : S.aucunCoursPublie,
                style: T.body(16, w: FontWeight.w600),
              ),
              if (app.studentEntry)
                Btn(
                  S.importerEdt,
                  kind: BtnKind.sec,
                  wide: true,
                  onTap: app.setupEdt,
                ),
            ] else
              const TbcBox(L.acEdt),
            if (app.sday.nextDayWithClasses(day) case final d?)
              Text(
                Tpl.prochainJour(F.dayCaps(d)),
                style: T.mono(14, w: FontWeight.w600),
              ),
          ],
          if (!isToday)
            const SizedBox.shrink()
          else if (later.later.isEmpty && complete)
            Tx(
              Tpl.plusDeCours(
                '**${F.hm(cur != null ? cur.endMin(slots) : now.min)}**',
              ),
              style: T.mono(14),
              bold: T.mono(14, c: K.green),
            )
          else if (later.later.isNotEmpty)
            Text(
              Tpl.prochainCreneau(Tpl.when(later.later.first, slots)),
              style: T.mono(14),
            ),
          // no timetable yet: the button above says what to do, no placeholder
          if (!isToday || app.merged.edtSource == EdtSource.none)
            const SizedBox.shrink()
          else
          next == null
              ? Tx(Tpl.prochainAC, style: T.mono(14, c: K.muted))
              : Tx(
                  Tpl.prochainCours(
                    '**${F.jour(next.day)}',
                    '${F.hm(next.e.startMin(slots))}**',
                    next.e.type,
                    next.e.mat,
                    V(next.e.where, L.acSalle),
                  ),
                  style: T.mono(14, c: K.muted),
                  bold: T.mono(14, w: FontWeight.w600),
                ),
        ],
      ),
    );
  }
}

/// One official slot: its hours, large enough to read.
class _SlotBox extends StatelessWidget {
  const _SlotBox(this.slot, {required this.now});
  final Slot slot;
  final bool now;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.topCenter,
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: now ? K.ink : K.paper,
          border: Border.all(color: K.ink, width: 2),
          borderRadius: BorderRadius.circular(K.r6),
        ),
        child: Column(
          spacing: 2,
          children: [
            Text(
              F.hm(slot.start),
              style: T.mono(
                20,
                w: FontWeight.w700,
                c: now ? K.paper : K.ink,
              ),
            ),
            Text(
              F.hm(slot.end),
              style: T.mono(14, c: now ? K.paper : K.muted),
            ),
          ],
        ),
      ),
      if (now)
        Positioned(
          top: -28,
          child: Enter(
            delay: const Duration(milliseconds: 60),
            curve: K.spring,
            fx: Kf.tabDrop,
            child: Transform.rotate(
              angle: K.paperAngle,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: K.paper,
                  border: Border.all(color: K.ink, width: 2),
                  borderRadius: BorderRadius.circular(K.r6),
                  boxShadow: K.shadow2,
                ),
                child: Text(
                  S.maintenantMk,
                  style: T.mono(12, w: FontWeight.w700, h: 1, ls: .48),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// A pill link: paper, ink text, 2 px ink outline. Flat: no rotation, no
/// shadow, no fill. The tap area is at least 48 px high.
class _Pill extends StatelessWidget {
  const _Pill(this.text, {required this.onTap, this.label});
  final String text;
  final String? label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label ?? text,
    excludeSemantics: true,
    color: null,
    noBorder: true,
    shadow: 0,
    minWidth: 48,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: K.stampWhite,
        border: Border.all(color: K.ink, width: 2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: T.body(15, w: FontWeight.w700, c: K.ink),
      ),
    ),
  );
}
