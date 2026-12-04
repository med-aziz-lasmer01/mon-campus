import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Whether the current render plays its entrance animations (HTML `.anim`),
/// and whether the system asked to reduce motion.
class Motion extends InheritedWidget {
  const Motion({
    super.key,
    required this.play,
    required this.reduce,
    required super.child,
  });
  final bool play;
  final bool reduce;

  static Motion? _of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Motion>();
  static bool reduceOf(BuildContext c) =>
      (_of(c)?.reduce ?? false) ||
      MediaQuery.maybeDisableAnimationsOf(c) == true;
  static bool playOf(BuildContext c) => (_of(c)?.play ?? true) && !reduceOf(c);

  @override
  bool updateShouldNotify(Motion old) =>
      old.play != play || old.reduce != reduce;
}

typedef Fx = Widget Function(double t, Widget child);

/// Plays one keyframe once, on mount (CSS `animation … both`).
/// [always] plays even when the render is not animated (CSS classes such as
/// `.score` or `.play` that animate on their own); reduce-motion still wins.
class Enter extends StatefulWidget {
  const Enter({
    super.key,
    required this.child,
    required this.fx,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 240),
    this.curve = Curves.linear,
    this.always = false,
  });
  final Widget child;
  final Fx fx;
  final Duration delay, duration;
  final Curve curve;
  final bool always;

  /// Entrance animations started so far (tests: they replay per screen).
  @visibleForTesting
  static int debugStarts = 0;

  @override
  State<Enter> createState() => _EnterState();
}

class _EnterState extends State<Enter> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final play = widget.always
        ? !Motion.reduceOf(context)
        : Motion.playOf(context);
    if (!play) {
      _c.value = 1;
      return;
    }
    Enter.debugStarts++;
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => widget.fx(widget.curve.transform(_c.value), child!),
  );
}

double _l(double a, double b, double t) => a + (b - a) * t;

/// Keyframes of the HTML, as transforms of `t` ∈ [0, 1].
abstract final class Kf {
  static Widget fade(double t, Widget c) =>
      Opacity(opacity: t.clamp(0, 1), child: c);

  /// stampHit: scale 1.2 → 1, rotate 0 → −2° (the stamp's own angle is applied by the stamp).
  static Widget stampHit(double t, Widget c) => Transform.rotate(
    angle: _l(-K.stampAngle, 0, t),
    child: Transform.scale(scale: _l(1.2, 1, t), child: c),
  );

  /// slipIn / slipDrop: translateY(−120 %) → 0, opacity 0 → 1.
  static Widget slipIn(double t, Widget c) => FractionalTranslation(
    translation: Offset(0, _l(-1.2, 0, t)),
    child: Opacity(opacity: t.clamp(0, 1), child: c),
  );

  /// noteIn: opacity 0 → 1, translateX(−12px) rotate(−.5°) → none.
  static Widget noteIn(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.translate(
      offset: Offset(_l(-12, 0, t), 0),
      child: Transform.rotate(angle: _l(-0.0087, 0, t), child: c),
    ),
  );

  /// pop: scale .4 → 1, opacity 0 → 1.
  static Widget pop(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.scale(scale: _l(.4, 1, t), child: c),
  );

  /// cardIn: translateY(8px) → 0, opacity.
  static Widget cardIn(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.translate(offset: Offset(0, _l(8, 0, t)), child: c),
  );

  /// tileIn: opacity 0 → 1, scale .8 → 1.
  static Widget tileIn(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.scale(scale: _l(.8, 1, t), child: c),
  );

  /// toastUp: translateY(30px) → 0, opacity.
  static Widget toastUp(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.translate(offset: Offset(0, _l(30, 0, t)), child: c),
  );

  /// sheetSwap: opacity, translateY(6px) → 0.
  static Widget sheetSwap(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.translate(offset: Offset(0, _l(6, 0, t)), child: c),
  );

  /// stripIn: scale 1.06 → 1, opacity.
  static Widget stripIn(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.scale(scale: _l(1.06, 1, t), child: c),
  );

  /// tabDrop: translateY(−10px) → 0, opacity.
  static Widget tabDrop(double t, Widget c) => Opacity(
    opacity: t.clamp(0, 1),
    child: Transform.translate(offset: Offset(0, _l(-10, 0, t)), child: c),
  );
}

/// Count-up 0 → [value] (Salles header), 26 × 25 + 200 ms.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.style});
  final int value;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    if (!Motion.playOf(context)) return Text('$value', style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 26 * 25 + 200),
      builder: (_, v, _) => Text('${v.round()}', style: style),
    );
  }
}
