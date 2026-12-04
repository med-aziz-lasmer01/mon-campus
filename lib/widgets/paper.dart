import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'motion.dart';

/// `.mcal` — mini tear-off calendar "J-N"; the "J-(N+1)" page tears off upward
/// (tearOff: translateY −40px, rotate 8°, fade, 380 ms ease-in @160).
class MiniCal extends StatelessWidget {
  const MiniCal(this.j, {super.key});
  final int j;
  @override
  Widget build(BuildContext context) {
    final txt = T.mono(28, w: FontWeight.w700, h: 1);
    return Semantics(
      label: L.jMoins(j),
      child: ExcludeSemantics(
        child: Container(
          width: 72,
          decoration: BoxDecoration(
            color: K.paper,
            border: Border.all(color: K.ink, width: 2),
            borderRadius: BorderRadius.circular(K.r10),
          ),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    height: 12,
                    width: 68,
                    child: CustomPaint(painter: _CalTop()),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('J-$j', style: txt),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 12,
                bottom: 0,
                child: Enter(
                  delay: const Duration(milliseconds: 160),
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeIn,
                  fx: (t, c) => t >= 1
                      ? const SizedBox.shrink()
                      : Opacity(
                          opacity: 1 - t,
                          child: Transform(
                            alignment: Alignment.topLeft,
                            transform: Matrix4.translationValues(0, -40 * t, 0)
                              ..rotateZ(0.1396 * t),
                            child: c,
                          ),
                        ),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: K.paper,
                      border: Border(top: BorderSide(color: K.ink, width: 2)),
                    ),
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('J-${j + 1}', style: txt),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalTop extends CustomPainter {
  const _CalTop();
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 68;
    canvas.scale(s);
    final fill = Paint()..color = K.paper;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = K.ink;
    for (final x in [14.0, 54.0]) {
      canvas.drawCircle(Offset(x, 5), 2.5, fill);
      canvas.drawCircle(Offset(x, 5), 2.5, stroke);
    }
    for (var x = 0.0; x < 68; x += 8) {
      canvas.drawLine(Offset(x, 11), Offset(x + 4, 11), stroke);
    }
  }

  @override
  bool shouldRepaint(_CalTop o) => false;
}

/// Shared page drawing (`.pdraw`): Capture, source sheet, J+2 thumbnail.
/// [lines] tells which of the 3 read lines are known (amber) or not (dashed).
class PageDrawing extends StatelessWidget {
  const PageDrawing({
    super.key,
    required this.lines,
    this.thumb = false,
    this.small = false,
    this.sweep = false,
    this.scan = false,
    this.widthFactor = .56,
  });
  final List<bool> lines;
  final bool thumb, small, sweep, scan;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final lh = thumb ? 2.0 : 4.0,
        rlh = thumb ? 4.0 : 8.0,
        gap = thumb ? 4.0 : 8.0;
    Widget f(double w) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: w / 100,
      child: Container(
        height: lh,
        decoration: BoxDecoration(
          color: K.inkA(.18),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
    Widget rl(int k) {
      final known = k < lines.length && lines[k];
      if (!known) {
        return CustomPaint(
          foregroundPainter: DashedPainter(
            color: K.slate,
            width: 1.5,
            radius: 2,
            dash: 3,
            gap: 2,
          ),
          child: SizedBox(height: rlh),
        );
      }
      final base = Container(
        height: rlh,
        decoration: BoxDecoration(
          color: K.inkA(.12),
          borderRadius: BorderRadius.circular(2),
        ),
      );
      final hl = Container(
        height: rlh,
        decoration: BoxDecoration(
          color: K.amberHl,
          borderRadius: BorderRadius.circular(2),
        ),
      );
      return Stack(
        children: [
          base,
          sweep
              ? Enter(
                  always: true,
                  delay: Duration(milliseconds: 300 * k),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                  fx: (t, c) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: t,
                    child: c,
                  ),
                  child: hl,
                )
              : hl,
        ],
      );
    }

    final dgBox = Container(
      constraints: BoxConstraints(minHeight: thumb ? 8 : 24),
      child: CustomPaint(
        foregroundPainter: DashedPainter(
          color: K.slate,
          width: thumb ? 1 : 1.5,
          radius: K.r6,
        ),
        child: Center(
          child: thumb || small
              ? const SizedBox.expand()
              : Padding(
                  padding: const EdgeInsets.all(4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      S.schemaImage,
                      textAlign: TextAlign.center,
                      style: T.mono(12, w: FontWeight.w600, c: K.muted, h: 1.3),
                    ),
                  ),
                ),
        ),
      ),
    );
    final minDg = thumb ? 8.0 : 24.0;
    final fixed =
        6 * lh + 3 * rlh + 10 * gap; // lines + gaps around the diagram
    final page = Container(
      decoration: BoxDecoration(
        color: K.paper,
        border: Border.all(color: K.ink, width: 1.5),
        borderRadius: BorderRadius.circular(K.r6),
      ),
      padding: thumb
          ? const EdgeInsets.all(4)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          LayoutBuilder(
            builder: (_, bc) {
              // CSS overflow:hidden — when the diagram cannot keep its min height, clip.
              final fits = bc.maxHeight - fixed >= minDg;
              final Widget dg = fits
                  ? Expanded(child: dgBox)
                  : SizedBox(height: minDg, child: dgBox);
              final col = Column(
                mainAxisSize: fits ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  for (final w in const <double>[100, 82, 90, 70, 95]) f(w),
                  rl(0),
                  f(78),
                  dg,
                  rl(1),
                  rl(2),
                  f(64),
                ],
              );
              return fits
                  ? col
                  : OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: col,
                    );
            },
          ),
          if (scan)
            Positioned.fill(
              child: Enter(
                always: true,
                duration: const Duration(milliseconds: 1200),
                fx: (t, c) => t >= 1
                    ? const SizedBox.shrink()
                    : Align(alignment: Alignment(0, -1 + 2 * t), child: c),
                child: Container(height: 2, color: K.ink),
              ),
            ),
        ],
      ),
    );
    final sized = thumb
        ? SizedBox(width: 40, height: 52, child: page)
        : AspectRatio(aspectRatio: 3 / 4, child: page);
    final rot = Transform.rotate(angle: K.paperAngle, child: sized);
    return ExcludeSemantics(
      child: thumb
          ? rot
          : FractionallySizedBox(widthFactor: widthFactor, child: rot),
    );
  }
}

/// Viewfinder page (`.page`) with plain lines.
class PlainPage extends StatelessWidget {
  const PlainPage({
    super.key,
    required this.widths,
    this.widthFactor = .72,
    this.diagram = false,
  });
  final List<double> widths;
  final double widthFactor;
  final bool diagram;
  @override
  Widget build(BuildContext context) {
    Widget f(double w) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: w / 100,
      child: Container(
        height: 4,
        decoration: BoxDecoration(
          color: K.inkA(.18),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
    return ExcludeSemantics(
      child: FractionallySizedBox(
        widthFactor: widthFactor,
        child: Transform.rotate(
          angle: K.paperAngle,
          child: AspectRatio(
            aspectRatio: 3 / 4,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: K.paper,
                border: Border.all(color: K.ink, width: 1.5),
                borderRadius: BorderRadius.circular(K.r6),
              ),
              clipBehavior: Clip.hardEdge,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  for (final w in widths.take(diagram ? 3 : widths.length))
                    f(w),
                  if (diagram) ...[
                    Expanded(
                      child: CustomPaint(
                        foregroundPainter: DashedPainter(
                          color: K.slate,
                          width: 1.5,
                          radius: K.r6,
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                S.schemaImage,
                                style: T.mono(
                                  12,
                                  w: FontWeight.w600,
                                  c: K.muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    for (final w in widths.skip(3)) f(w),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
