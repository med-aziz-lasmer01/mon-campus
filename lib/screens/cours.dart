import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/slots.dart';
import '../notifications/reminders.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/motion.dart';
import '../widgets/paper.dart';
import '../widgets/stamp.dart';

/// Screen 4 · Cours (s4).
class CoursScreen extends StatelessWidget {
  const CoursScreen(this.app, {super.key});
  final AppState app;

  Widget _togs(Exam e) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final t in reminderTags)
        Toggle(t, on: app.togOn(e.id, t), onTap: () => app.tog(e.id, t)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final today = app.today, now = app.now;
    final slots = app.campus.slots;
    final nowSlot = slotAt(slots, now.min);
    final ex = app.upcomingExams;
    final first = app.nearestExam;
    final others = [
      for (final e in ex)
        if (e != first) e,
    ];
    final classes = app.sday.classes(today);
    final complete = app.sday.complete(today);
    final cur = app.sday.inProgress(now);
    final later = app.sday.laterToday(now);
    final next = app.sday.nextClass(now);
    final m = T.mono(12, w: FontWeight.w600, h: 1.4);

    Widget card(Exam e) {
      final full = e.date != null && e.time != null && e.room != null;
      return Semantics(
        container: true,
        child: NoteCard(
          dashed: !full,
          border: full ? K.ink : K.slate,
          bw: full ? 2 : 1.5,
          shadow: false,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                spacing: 16,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.mat, style: T.title(16, h: 1.2)),
                        e.date == null
                            ? Tx('date ${AC('date')}', style: m)
                            : Tx(
                                '${F.dayCaps(e.date!)} · ${V(e.time == null ? null : F.hm(e.time!), 'heure')} · J-${e.date!.diff(today)}',
                                style: m,
                              ),
                      ],
                    ),
                  ),
                  if (!full && e.date != null)
                    const Stamp(
                      kind: StampKind.ink,
                      text: S.aConfirmer,
                      fontSize: 12,
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                ],
              ),
              if (e.date != null && e.time != null)
                _togs(e)
              else
                Text(S.rappelsDes, style: T.mono(12, h: 1.4)),
            ],
          ),
        ),
      );
    }

    return Scr(
      nav: Nav(app, '4'),
      overlay: [ToastView(app)],
      body: Body(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const H1(S.cours),
              Text(Tpl.coursSub(today, app.profile.group), style: T.sub()),
            ],
          ),
          Semantics(
            label: S.examens,
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                if (first != null)
                  Semantics(
                    label: S.prochainExamen,
                    container: true,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      decoration: BoxDecoration(
                        color: K.orange,
                        border: Border.all(color: K.ink, width: 2),
                        borderRadius: BorderRadius.circular(K.r10),
                        boxShadow: K.shadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          Row(
                            spacing: 16,
                            children: [
                              MiniCal(first.date!.diff(today)),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(first.mat, style: T.title(16, h: 1.2)),
                                    Tx(
                                      '${F.dayCaps(first.date!)} · ${V(first.time == null ? null : F.hm(first.time!), 'heure')} · ${V(first.room, 'salle')}',
                                      style: m,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (first.time != null) _togs(first),
                          Tx(Tpl.tombe(first.tombe), style: T.mono(12, h: 1.4)),
                        ],
                      ),
                    ),
                  ),
                for (final e in others) card(e),
                if (ex.isEmpty) const TbcBox(L.acExamens),
              ],
            ),
          ),
          Semantics(
            header: true,
            child: Text(S.aujourdhui, style: T.title(20, h: 1.1)),
          ),
          Semantics(
            label: S.creneaux,
            container: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  for (var i = 0; i < slots.length; i++)
                    Expanded(
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.topCenter,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: i == nowSlot ? K.ink : K.paper,
                              border: Border.all(color: K.ink, width: 2),
                              borderRadius: BorderRadius.circular(K.r6),
                            ),
                            child: Column(
                              spacing: 4,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    F.hm(slots[i].start),
                                    style: T.mono(
                                      14,
                                      w: FontWeight.w700,
                                      c: i == nowSlot ? K.paper : K.ink,
                                    ),
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    F.hm(slots[i].end),
                                    style: T.mono(
                                      12,
                                      c: i == nowSlot ? K.paper : K.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (i == nowSlot)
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
                                      border: Border.all(
                                        color: K.ink,
                                        width: 2,
                                      ),
                                      borderRadius: BorderRadius.circular(K.r6),
                                      boxShadow: K.shadow2,
                                    ),
                                    child: Text(
                                      S.maintenantMk,
                                      style: T.mono(
                                        12,
                                        w: FontWeight.w700,
                                        h: 1,
                                        ls: .48,
                                      ),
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
            ),
          ),
          for (final (i, k) in classes.indexed)
            Enter(
              delay: Duration(milliseconds: 120 + i * 40),
              curve: Curves.easeOut,
              fx: Kf.cardIn,
              child: Container(
                constraints: const BoxConstraints(minHeight: 68),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: K.paper,
                  border: Border.all(color: K.ink, width: 2),
                  borderRadius: BorderRadius.circular(K.r10),
                ),
                child: Row(
                  spacing: 16,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border.all(color: K.ink, width: 2),
                        borderRadius: BorderRadius.circular(K.r6),
                      ),
                      child: Text(
                        k.type,
                        style: T.mono(14, w: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            k.mat,
                            style: T.body(16, w: FontWeight.w600, h: 1.3),
                          ),
                          Wrap(
                            spacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                '${F.slot(slots[k.slot])}${cur == k ? ' · ${S.maintenant}' : ''}',
                                style: T.mono(14, c: K.muted),
                              ),
                              Text(
                                k.room,
                                style: T.mono(14, w: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (classes.isEmpty && !complete) const TbcBox(L.acEdt),
          if (later.later.isEmpty && complete)
            Tx(
              Tpl.plusDeCours(
                '**${F.hm(cur != null ? slots[cur.slot].end : now.min)}**',
              ),
              style: T.mono(14),
              bold: T.mono(14, c: K.green),
            )
          else if (later.later.isNotEmpty)
            Text(
              Tpl.prochainCreneau(F.slot(slots[later.later.first.slot])),
              style: T.mono(14),
            ),
          next == null
              ? Tx(Tpl.prochainAC, style: T.mono(14, c: K.muted))
              : Tx(
                  Tpl.prochainCours(
                    '**${F.jour(next.day)}',
                    '${F.hm(slots[next.e.slot].start)}**',
                    next.e.type,
                    next.e.mat,
                    next.e.room,
                  ),
                  style: T.mono(14, c: K.muted),
                  bold: T.mono(14, w: FontWeight.w600),
                ),
        ],
      ),
    );
  }
}
