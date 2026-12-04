import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'motion.dart';
import 'rough.dart';

/// Pencil underline (max one per screen): one orange stroke drawn left → right
/// in 400 ms (penDraw), starting [delay] after mount.
class PenUnderline extends StatelessWidget {
  const PenUnderline({
    super.key,
    required this.child,
    required this.fontSize,
    this.delay = const Duration(milliseconds: 370),
    this.bottom = -.22,
  });
  final Widget child;
  final double fontSize;
  final Duration delay;
  final double bottom; // em
  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        left: 0,
        right: 0,
        bottom: bottom * fontSize,
        height: .32 * fontSize,
        child: Enter(
          delay: delay,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOut,
          fx: (t, c) => CustomPaint(painter: PenPainter(t)),
          child: const SizedBox.shrink(),
        ),
      ),
    ],
  );
}

class PenPainter extends CustomPainter {
  PenPainter(this.t);
  final double t;
  static final _path = svgPath(
    'M2 6 C 18 3.5, 34 7.5, 52 5.2 S 84 3.8, 98 5.6',
  );
  @override
  void paint(Canvas canvas, Size size) {
    // viewBox 100×10, preserveAspectRatio none; box = left −3 %, width 106 %
    final w = size.width * 1.06, x0 = -size.width * .03;
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(x0 - 4, -size.height, x0 + w * t + 4, size.height * 2),
    );
    final m = Matrix4.identity()
      ..translateByDouble(x0, 0, 0, 1)
      ..scaleByDouble(w / 100, size.height / 10, 1, 1);
    canvas.drawPath(
      _path.transform(m.storage),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = K.orange,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(PenPainter o) => o.t != t;
}
