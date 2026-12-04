import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'pen.dart';

/// CSS `text-wrap: balance`: the narrowest width (≤ [maxWidth]) that keeps the
/// same number of lines, so the last line is never an orphan.
/// [pen] optionally underlines a character range with the pencil stroke
/// (placed from the measured glyph box, exact at any text scale).
class Balanced extends StatelessWidget {
  const Balanced(
    this.span, {
    super.key,
    required this.maxWidth,
    this.align = TextAlign.start,
    this.pen,
    this.penDelay = const Duration(milliseconds: 370),
  });
  final TextSpan span;
  final double maxWidth;
  final TextAlign align;
  final (int, int)? pen;
  final Duration penDelay;

  static double width(
    TextSpan measure,
    double max,
    TextScaler scaler,
    TextDirection dir,
  ) {
    int lines(double w) {
      final p = TextPainter(
        text: measure,
        textDirection: dir,
        textScaler: scaler,
      )..layout(maxWidth: w);
      final n = p.computeLineMetrics().length;
      p.dispose();
      return n;
    }

    final n = lines(max);
    if (n <= 1) return max;
    var lo = max / n, hi = max;
    for (var i = 0; i < 12; i++) {
      final mid = (lo + hi) / 2;
      if (lines(mid) > n) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (hi + 2).clamp(0, max).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    final w = width(span, maxWidth, scaler, dir);
    final text = Text.rich(span, textAlign: align);
    if (pen == null) return _Width(w, child: text);
    final tp = TextPainter(
      text: span,
      textDirection: dir,
      textScaler: scaler,
      textAlign: align,
    )..layout(minWidth: w, maxWidth: w);
    final boxes = tp.getBoxesForSelection(
      TextSelection(baseOffset: pen!.$1, extentOffset: pen!.$2),
    );
    tp.dispose();
    final fs = scaler.scale(span.style?.fontSize ?? 16);
    return _Width(
      w,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          text,
          for (final b in boxes.take(1))
            Positioned(
              left: b.left,
              width: b.right - b.left,
              top: b.bottom - .1 * fs,
              height: .32 * fs,
              child: Enter(
                delay: penDelay,
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOut,
                fx: (t, _) => CustomPaint(painter: PenPainter(t)),
                child: const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
  }
}

/// Fixed width that is also honoured when measuring intrinsic height
/// (SizedBox measures its child at the parent's width, under-counting lines).
class _Width extends SingleChildRenderObjectWidget {
  const _Width(this.width, {super.child});
  final double width;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWidth(width);
  @override
  void updateRenderObject(BuildContext context, _RenderWidth r) => r.w = width;
}

class _RenderWidth extends RenderProxyBox {
  _RenderWidth(this._w);
  double _w;
  set w(double v) {
    if (v == _w) return;
    _w = v;
    markNeedsLayout();
  }

  double _clamp(double max) => max.isFinite ? (_w < max ? _w : max) : _w;
  @override
  double computeMinIntrinsicWidth(double height) => _w;
  @override
  double computeMaxIntrinsicWidth(double height) => _w;
  @override
  double computeMinIntrinsicHeight(double width) =>
      child?.getMinIntrinsicHeight(_clamp(width)) ?? 0;
  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(_clamp(width)) ?? 0;
  @override
  void performLayout() {
    final w = _clamp(constraints.maxWidth);
    child!.layout(
      BoxConstraints(
        minWidth: w,
        maxWidth: w,
        maxHeight: constraints.maxHeight,
      ),
      parentUsesSize: true,
    );
    size = constraints.constrain(child!.size);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final w = _clamp(constraints.maxWidth);
    return constraints.constrain(
      child!.getDryLayout(
        BoxConstraints(
          minWidth: w,
          maxWidth: w,
          maxHeight: constraints.maxHeight,
        ),
      ),
    );
  }
}
