import 'package:flutter/widgets.dart';

import '../theme/text.dart';
import '../theme/tokens.dart';
import 'motion.dart';
import 'rough.dart';

enum StampKind { green, ink, red, onInk, paper, cur, done, nxt }

/// `.stamp` — Bricolage 800 uppercase, rotate −2°, rough 2px ink border.
/// [hit] plays stampHit (scale 1.2 → 1, rotate 0 → −2°, spring) on mount.
class Stamp extends StatelessWidget {
  const Stamp({
    super.key,
    this.text,
    this.child,
    this.kind = StampKind.green,
    this.fontSize = 20,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 16),
    this.hit = false,
    this.always = false,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 240),
    this.angle = K.stampAngle,
    this.rough = true,
    this.ls = .2,
    this.height = .95,
    this.semantics,
  });
  final String? text;
  final Widget? child;
  final StampKind kind;
  final double fontSize, angle, ls, height;
  final EdgeInsets padding;
  final bool hit, always, rough;
  final Duration delay, duration;
  final String? semantics;

  (Color, Color) get colors => switch (kind) {
    StampKind.green => (K.green, K.stampWhite),
    StampKind.red => (K.red, K.stampWhite),
    StampKind.ink => (const Color(0x00000000), K.ink),
    StampKind.paper => (K.paper, K.ink),
    StampKind.onInk => (K.ink, K.paper),
    StampKind.cur => (K.ink, K.paper),
    StampKind.done => (K.green, K.stampWhite),
    StampKind.nxt => (const Color(0x00000000), K.muted),
  };

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = colors;
    Widget s = DefaultTextStyle.merge(
      style: T.title(fontSize, c: fg, h: height, ls: ls),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(K.r6),
        ),
        child: child ?? Text(text!.toUpperCase()),
      ),
    );
    if (rough) {
      s = CustomPaint(foregroundPainter: RoughBorderPainter(), child: s);
    }
    s = Transform.rotate(angle: angle, child: s);
    if (hit) {
      s = Enter(
        always: always,
        delay: delay,
        duration: duration,
        curve: K.spring,
        fx: Kf.stampHit,
        child: s,
      );
    }
    return semantics == null
        ? s
        : Semantics(
            label: semantics,
            child: ExcludeSemantics(child: s),
          );
  }
}
