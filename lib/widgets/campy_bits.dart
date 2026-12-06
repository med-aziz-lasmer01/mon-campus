import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/chat_engine.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'motion.dart';
import 'rough.dart';

/// Trail PHOTO · CLASSÉE · QUIZ · EKTEB (4 stamps, always visible).
/// With [labels] + [index]: the same stamps for another sequence
/// (registration: TOI · COURS · EXAMENS · C'EST NOTÉ).
class Trail extends StatelessWidget {
  const Trail({
    super.key,
    this.trail = '',
    this.hit,
    this.gap = 8,
    this.tight = false,
    this.labels = S.trail,
    this.index,
    this.semantics = S.trailLabel,
  });
  final String trail;
  final int? hit;
  final double gap;
  final bool tight;
  final List<String> labels;
  final int? index;
  final String semantics;
  @override
  Widget build(BuildContext context) {
    final k = index ?? trailOrder.indexOf(trail);
    return Semantics(
      label: semantics,
      container: true,
      child: Row(
        spacing: gap,
        children: [for (var i = 0; i < 4; i++) Expanded(child: _tstamp(i, k))],
      ),
    );
  }

  Widget _tstamp(int i, int k) {
    final c = i < k ? 'done' : (i == k ? 'cur' : 'nxt');
    final (bg, fg, bd) = switch (c) {
      'done' => (K.green, K.stampWhite, K.ink),
      'cur' => (K.ink, K.paper, K.ink),
      _ => (const Color(0x00000000), K.muted, K.muted),
    };
    Widget s = Container(
      padding: EdgeInsets.symmetric(horizontal: tight ? 0 : 4, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: bd, width: 1.5),
        borderRadius: BorderRadius.circular(K.r6),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${i < k ? '✓ ' : ''}${labels[i]}'.toUpperCase(),
          maxLines: 1,
          style: T.mono(
            12,
            w: FontWeight.w700,
            c: fg,
            h: 1,
            ls: tight ? 0 : .48,
          ),
        ),
      ),
    );
    s = Transform.rotate(angle: K.stampAngle, child: s);
    if (hit == i) {
      s = Enter(
        always: true,
        duration: const Duration(milliseconds: 240),
        curve: K.spring,
        fx: Kf.stampHit,
        child: s,
      );
    }
    return Semantics(
      label: labels[i],
      selected: i == k,
      child: ExcludeSemantics(child: s),
    );
  }
}

/// 2-min ring: 64px, empties linearly over 120 s.
class Ring extends StatelessWidget {
  const Ring(this.left, {super.key, this.total = 120});
  final int left, total;
  @override
  Widget build(BuildContext context) {
    final txt = '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
    return Semantics(
      label: L.tempsRestant(left ~/ 60, left % 60),
      child: ExcludeSemantics(
        child: SizedBox(
          width: 64,
          height: 64,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: left / total),
            duration: Duration(
              milliseconds: Motion.reduceOf(context) ? 0 : 1000,
            ),
            builder: (_, f, _) => CustomPaint(
              painter: _RingP(f),
              child: Center(
                child: Text(txt, style: T.mono(14, w: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingP extends CustomPainter {
  _RingP(this.f);
  final double f;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64;
    final c = Offset(32 * s, 32 * s), r = 29 * s;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = K.inkA(.15),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * f,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = K.ink,
    );
  }

  @override
  bool shouldRepaint(_RingP o) => o.f != f;
}

/// Chouf bar (6px) + countdown 10 → 0 with a flip tick.
class ChoufTimer extends StatelessWidget {
  const ChoufTimer(this.left, {super.key});
  final int left;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      spacing: 16,
      children: [
        Expanded(
          child: Container(
            height: 6,
            color: K.inkA(.12),
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: left / 10, end: math.max(0, left - 1) / 10),
              duration: Duration(
                milliseconds: Motion.reduceOf(context) ? 0 : 1000,
              ),
              builder: (_, f, _) => FractionallySizedBox(
                widthFactor: f,
                heightFactor: 1,
                child: Container(color: K.ink),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: Enter(
            key: ValueKey(left),
            always: left < 10,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            fx: (t, c) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()..rotateX((1 - t) * math.pi / 2),
              child: c,
            ),
            child: Text(
              '$left',
              textAlign: TextAlign.right,
              style: T.mono(28, w: FontWeight.w700, h: 1),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Thinking scribble (`.think`), 900 ms loop.
class Think extends StatefulWidget {
  const Think({super.key});
  @override
  State<Think> createState() => _ThinkState();
}

class _ThinkState extends State<Think> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduceOf(context)) {
      _c.value = .6;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      label: S.campyReflechit,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: K.paper,
          border: Border.all(color: K.ink, width: 2),
          borderRadius: BorderRadius.circular(K.r10),
          boxShadow: K.shadow,
        ),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) =>
              CustomPaint(size: const Size(64, 20), painter: _Scrib(_c.value)),
        ),
      ),
    ),
  );
}

class _Scrib extends CustomPainter {
  _Scrib(this.v);
  final double v;
  static final _p = svgPath(
    'M3 12 C 8 2, 12 18, 18 9 S 26 3, 30 12 S 40 18, 44 8 S 54 4, 61 11',
  );
  @override
  void paint(Canvas canvas, Size size) {
    // scrib: dashoffset 1 → 0 (draw) over 60 %, then 0 → −1 (erase)
    final m = _p.computeMetrics().first;
    final a = v < .6 ? 0.0 : (v - .6) / .4, b = v < .6 ? v / .6 : 1.0;
    canvas.drawPath(
      m.extractPath(m.length * a, m.length * b),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = K.ink,
    );
  }

  @override
  bool shouldRepaint(_Scrib o) => o.v != v;
}

/// Campy's avatar: the app icon (green square, "MC"), Field Notebook style
/// (2 px ink border, 10 px radius). A custom logo asset, when one is added
/// to the app, goes in [logoAsset] and replaces the MC square.
/// The app's logo: the green square with the M, edge to edge.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * .22),
      child: Image.asset(
        'assets/brand/logo_mon_campus.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    ),
  );
}

class CampyAvatar extends StatelessWidget {
  const CampyAvatar({super.key, this.size = 32});
  final double size;

  /// e.g. 'assets/brand/campy.png' once the team adds a Campy logo.
  // ignore: unnecessary_nullable_for_final_variable_declarations
  static const String? logoAsset = 'assets/brand/campy.png';

  @override
  Widget build(BuildContext context) => logoAsset != null
      ? ExcludeSemantics(
          child: SizedBox(
            width: size,
            height: size,
            child: Image.asset(logoAsset!, fit: BoxFit.contain),
          ),
        )
      : _mc();

  Widget _mc() => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: K.green,
        border: Border.all(color: K.ink, width: 2),
        borderRadius: BorderRadius.circular(K.r10),
      ),
      child: logoAsset != null
          ? Image.asset(logoAsset!, fit: BoxFit.cover)
          : FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  'MC',
                  style: T.title(size * .42, c: K.stampWhite, h: 1),
                ),
              ),
            ),
    ),
  );
}
