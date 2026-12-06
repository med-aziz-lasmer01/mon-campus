import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../data/models.dart' show Day;
import '../logic/day_view.dart';
import '../logic/status.dart';
import '../notifications/reminders.dart' show reminderTags;
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/campy_bits.dart' show AppLogo;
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

  /// No revision room: what comes now instead.
  List<Widget> _noRoom(DayView view) {
    final slots = app.campus.slots;
    final big = T.title(20, h: 1.2);
    final small = T.mono(14, w: FontWeight.w600, h: 1.4);
    List<Widget> firstClass(Day day) {
      final e = app.sday.classes(day).firstOrNull;
      return e == null
          ? const []
          : [
              Text(Tpl.aVenir(e.startMin(slots), e.mat), style: big),
              Text(
                Tpl.salleJusqua(e.where, e.endMin(slots)),
                style: small,
              ),
            ];
    }

    switch (view.kind) {
      case DayKind.noWeek:
        return [
          Text(
            app.studentEntry ? Tpl.importePourSavoir : S.aucunCoursPublie,
            style: big,
          ),
          if (app.studentEntry)
            Btn(S.importerEdt, wide: true, onTap: app.setupEdt),
        ];
      case DayKind.trou:
        return [Text(Tpl.aucuneSalle, style: big)];
      case DayKind.day:
        final cur = app.sday.inProgress(app.now);
        final next = app.sday.laterToday(app.now).later.firstOrNull;
        return [
          if (cur != null) ...[
            Text(Tpl.enCours(cur.mat), style: big),
            Text(
              Tpl.salleJusqua(cur.where, cur.endMin(slots)),
              style: small,
            ),
          ] else if (next != null) ...[
            Text(Tpl.aVenir(next.startMin(slots), next.mat), style: big),
            Text(
              Tpl.salleJusqua(next.where, next.endMin(slots)),
              style: small,
            ),
          ],
          Text(
            view.trou == null
                ? S.pasDeTrou
                : Tpl.trouPlusTard(view.trou!.start, view.trou!.end),
            style: small,
          ),
        ];
      case DayKind.preview:
        return view.day == null
            ? [Text(Tpl.aucuneSalle, style: big)]
            : firstClass(view.day!);
      case DayKind.holiday:
        final exam = app.nearestExam;
        return [
          Text(Tpl.reprise(view.day!), style: big),
          if (exam != null) ...[
            Text(
              [
                exam.mat,
                F.dayCaps(exam.date!),
                if (exam.time != null) F.hm(exam.time!),
                ?exam.where,
              ].join(' · '),
              style: small,
            ),
            if (exam.time != null)
              Text(
                Tpl.rappelsListe([
                  for (final t in reminderTags)
                    if (app.togOn(exam.id, t)) t,
                ]),
                style: small,
              ),
          ] else
            ...firstClass(view.day!),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = app.view;
    final kind = view.kind;
    final day = app.previewDay; // not null: about the next teaching day
    final d = app.cardDecision;
    // a room is only ever proposed for a trou (today's, or the next day's)
    final trou = kind == DayKind.trou;
    final b = v == HomeVariant.planB && trou;
    final room = d?.room;
    final slip = v != HomeVariant.horsLigne && app.slipVisible;
    final page = app.revPage;
    final sv = app.survey;
    final svt = sv == null ? null : F.hm(sv.at.min);
    final source = room == null || day != null
        ? null
        : app.st.okSource(room, d!.freeFrom);
    final rel = source == OkSource.releve
        ? app.st.releveFor(room!, d!.freeFrom)
        : null;
    final trust = room == null
        ? Tpl.nvTrust
        : day != null
        ? Tpl.libreConnus
        : rel != null
        ? Tpl.releveParToi(F.hm(rel.min))
        : (svt != null && source == OkSource.survey
              ? Tpl.verifieeTrust(svt)
              : source == OkSource.known
              ? Tpl.libreConnus
              : Tpl.libreEdt);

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
                label: trust,
              ),
              Expanded(
                child: Label(switch (kind) {
                  DayKind.trou when d != null => Tpl.taDecisionDes(
                    F.hm(d.freeFrom.min),
                  ),
                  DayKind.preview when day != null => Tpl.prochainJourCours(
                    day,
                  ),
                  DayKind.holiday => S.vacances,
                  _ => Tpl.taDecisionTitre,
                }, ls: 12 * .04),
              ),
            ],
          ),
          if (room != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Stamp(
                hit: true,
                fontSize: 54,
                padding: const EdgeInsets.all(16),
                delay: Duration(milliseconds: b ? 300 : 0),
                semantics: '${S.vaEn} $room ${S.pourReviser}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      S.vaEn.toUpperCase(),
                      style: T.title(20, c: K.stampWhite, ls: 20 * .08, h: .95),
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: PenUnderline(
                        fontSize: 54,
                        bottom: -.14,
                        delay: Duration(milliseconds: b ? 670 : 370),
                        child: Text(room.toUpperCase(), maxLines: 1),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      S.pourReviser.toUpperCase(),
                      style: T.title(20, c: K.stampWhite, ls: 20 * .08, h: 1),
                    ),
                  ],
                ),
              ),
            ),
            if (day != null)
              Text(
                '${Tpl.trouPlusTard(view.trou!.start, view.trou!.end)}\n$trust',
                style: T.mono(12, w: FontWeight.w600, h: 1.4),
              ),
          ] else
            ..._noRoom(view),
          if (trou)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  Tpl.trouJusqua(view.trou!.end),
                  style: T.mono(14, w: FontWeight.w600),
                ),
                if (b)
                  Tx(
                    svt != null ? Tpl.planBReleve(svt) : Tpl.planBEdt,
                    style: T.body(16, w: FontWeight.w500, h: 1.4),
                  )
                else if (page == null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextBtn(
                      Tpl.photographie(app.revisionMinutes),
                      onTap: app.cam,
                    ),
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
          if (trou || kind == DayKind.day)
            DayLine(app.dayLine(room))
          else if (app.nextDayLine case final line?) ...[
            Label(Tpl.ligneProchain(line.preview!)),
            DayLine(line),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextBtn(S.bark, onTap: app.bark),
              if (room != null && trou)
                TextBtn(S.pasLibre, onTap: b ? app.notfree2 : app.notfree),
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
            height: 64,
            child: TopH(
              left: Row(
                spacing: 12,
                children: [
                  const AppLogo(size: 64),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: H1(
                        Tpl.salut(app.profile.name, app.now.min >= 12 * 60),
                      ),
                    ),
                  ),
                ],
              ),
              right: _UserIcon(app),
            ),
          ),
          flipped,
          _NextClass(app),
          _Chips(app),
        ],
      ),
    );
  }
}

/// The profile: an outline user icon; a tap opens the panel (greeting,
/// class, options); a tap outside closes it.
class _UserIcon extends StatelessWidget {
  const _UserIcon(this.app);
  final AppState app;

  void _open(BuildContext context) {
    final p = app.profile;
    final role = app.staffRole == 'admin'
        ? 'Admin'
        : app.staffRole == 'club'
        ? 'Club'
        : 'Étudiant';
    final soir = app.now.min >= 12 * 60;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer',
      barrierColor: const Color(0x00000000),
      pageBuilder: (ctx, _, _) {
        void go(VoidCallback f) {
          Navigator.of(ctx).pop();
          f();
        }

        Widget row(String t, VoidCallback f) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => go(f),
          child: Container(
            height: 48,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: K.inkA(.2))),
            ),
            child: Text(t, style: T.body(16, w: FontWeight.w600)),
          ),
        );
        return SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 64, 16, 0),
              child: Container(
                width: 280,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                decoration: BoxDecoration(
                  color: K.stampWhite,
                  border: Border.all(color: K.ink, width: 2),
                  borderRadius: BorderRadius.circular(K.r10),
                  boxShadow: const [
                    BoxShadow(color: K.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: DefaultTextStyle(
                  style: T.body(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Tpl.salut(p.name, soir), style: T.title(20)),
                      const SizedBox(height: 4),
                      Text(
                        p.group.isEmpty ? role : '${p.group} · $role',
                        style: T.sub(),
                      ),
                      const SizedBox(height: 12),
                      row('Modifier le nom', app.mesDonnees),
                      row('Changer de groupe', app.mesDonnees),
                      row(S.mesDonnees, app.mesDonnees),
                      row(S.seDeconnecter, () => app.signOut()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Profil',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: const SizedBox(
        width: 48,
        height: 48,
        child: CustomPaint(painter: _UserPainter()),
      ),
    ),
  );
}

class _UserPainter extends CustomPainter {
  const _UserPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = K.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final m = s.center(Offset.zero);
    c.drawCircle(m.translate(0, -5), 6, p);
    c.drawArc(
      Rect.fromCenter(center: m.translate(0, 15), width: 24, height: 22),
      3.14159,
      3.14159,
      false,
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// The next class of the student's week, and today's cancelled ones.
class _NextClass extends StatelessWidget {
  const _NextClass(this.app);
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cancelled = [
      for (final e in app.merged.cancelled)
        if (e.weekday == app.today.weekday) e,
    ];
    // no week at all: the card above already says what to do
    if (app.merged.own.isEmpty && cancelled.isEmpty) {
      return const SizedBox.shrink();
    }
    final slots = app.campus.slots;
    final next = app.nextListedClass;
    final small = T.mono(14, w: FontWeight.w600, h: 1.4);
    final alert = T.mono(12, w: FontWeight.w700, c: K.orangeText, h: 1.4);
    return Press(
      key: const ValueKey('next-class'),
      onTap: () => app.show(4),
      align: Alignment.centerLeft,
      shadow: 0,
      bw: 1.5,
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            const Label(S.prochainCoursTitre),
            if (next == null)
              Text(S.aucunCoursPublie, style: small)
            else ...[
              Text(next.e.mat, style: T.title(16, h: 1.2)),
              Text(
                [
                  next.day == app.today
                      ? S.aujourdhui
                      : F.dayCaps(next.day),
                  Tpl.when(next.e, slots),
                  ?next.e.where,
                ].join(' · '),
                style: small,
              ),
              if (next.e.statut == 'deplace')
                Text(S.coursDeplace, style: alert),
            ],
            for (final e in cancelled)
              Text(
                '${S.coursAnnule} : ${e.mat} · ${Tpl.when(e, slots)}',
                style: alert,
              ),
          ],
        ),
      ),
    );
  }
}

/// Next exam · free rooms · announcements. A long subject never shrinks: its
/// card takes the full width and wraps on two lines.
class _Chips extends StatelessWidget {
  const _Chips(this.app);
  final AppState app;

  static const _pad = EdgeInsets.symmetric(horizontal: 4, vertical: 8);

  @override
  Widget build(BuildContext context) {
    final ex = app.nearestExam;
    final name = ex == null ? '' : ex.court ?? ex.mat;
    final wide = name.length > 8;
    final j = ex == null ? '' : 'J-${ex.date!.diff(app.today)}';
    final pages = ex == null ? '' : F.pages(app.pagesOf(ex.mat));
    final exam = ChipBtn(
      key: const ValueKey('exam-chip'),
      or: true,
      onTap: ex == null
          ? (app.studentEntry ? () => app.coursExam() : () => app.show(4))
          : app.capalgo,
      padding: wide
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
          : _pad,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: wide
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.center,
        children: [
          if (ex == null)
            Text(
              app.studentEntry ? S.ajouterUnExamen : S.aucunExamenCourt,
              textAlign: TextAlign.center,
              style: T.body(14, w: FontWeight.w700, h: 1.2),
            )
          else ...[
            Text(
              wide ? name : Tpl.examChip(name, ex.date!.diff(app.today)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: wide ? TextAlign.start : TextAlign.center,
              style: T.body(wide ? 16 : 14, w: FontWeight.w700, h: 1.25),
            ),
            Text(
              wide ? '$j · $pages' : pages,
              style: T.mono(wide ? 14 : 12, w: FontWeight.w600, h: 1.3),
            ),
          ],
        ],
      ),
    );
    final others = [
      Expanded(
        child: ChipBtn(
          text: Tpl.sallesLibres(app.counts.libres),
          padding: _pad,
          onTap: () => app.show(5),
        ),
      ),
      Expanded(
        child: ChipBtn(
          text: Tpl.annoncesN(app.annsSorted.length),
          padding: _pad,
          onTap: () => app.show(6),
        ),
      ),
    ];
    Widget row(List<Widget> children) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: children,
      ),
    );
    return wide
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [exam, row(others)],
          )
        : row([Expanded(child: exam), ...others]);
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
