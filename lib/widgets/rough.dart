import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Minimal SVG path-data parser (M L H V C S A Z, absolute and relative).
Path svgPath(String d) {
  final tok = RegExp(
    r'[MmLlHhVvCcSsAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
  ).allMatches(d).map((m) => m[0]!).toList();
  final p = Path();
  var i = 0;
  var cmd = 'M';
  double x = 0, y = 0, sx = 0, sy = 0, cx = 0, cy = 0;
  var lastC = false;
  double n() => double.parse(tok[i++]);
  bool isNum() => i < tok.length && !RegExp(r'^[A-Za-z]$').hasMatch(tok[i]);
  while (i < tok.length) {
    if (!isNum()) cmd = tok[i++];
    final rel = cmd == cmd.toLowerCase();
    final c = cmd.toUpperCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    var curve = false;
    switch (c) {
      case 'M':
        x = ox + n();
        y = oy + n();
        p.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = ox + n();
        y = oy + n();
        p.lineTo(x, y);
      case 'H':
        x = ox + n();
        p.lineTo(x, y);
      case 'V':
        y = oy + n();
        p.lineTo(x, y);
      case 'C':
        final x1 = ox + n(), y1 = oy + n(), x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        p.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
        curve = true;
      case 'S':
        final x1 = lastC ? 2 * x - cx : x, y1 = lastC ? 2 * y - cy : y;
        final x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        p.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
        curve = true;
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n() != 0, sweep = n() != 0;
        x = ox + n();
        y = oy + n();
        p.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rot,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        p.close();
        x = sx;
        y = sy;
    }
    lastC = curve;
  }
  return p;
}

/// Deterministic jitter of a path (port of the `#rough` / `#rough-sm` SVG
/// filters: fractal noise, seed 3, displacement 3.4 / 1.2 px).
Path roughen(Path src, double scale, {int seed = 3, double step = 2.5}) {
  final rnd = math.Random(seed);
  final out = Path();
  for (final m in src.computeMetrics()) {
    final n = math.max(4, (m.length / step).ceil());
    final jx = List.generate(n + 1, (_) => rnd.nextDouble() - .5);
    final jy = List.generate(n + 1, (_) => rnd.nextDouble() - .5);
    for (var i = 0; i <= n; i++) {
      final k = m.isClosed && i == n ? 0 : i;
      final pos = m.getTangentForOffset(m.length * (i / n))!.position;
      // light smoothing of neighbouring noise values
      final a = (jx[k] * 2 + jx[(k + 1) % (n + 1)]) / 3,
          b = (jy[k] * 2 + jy[(k + 1) % (n + 1)]) / 3;
      final q = pos + Offset(a * scale, b * scale);
      i == 0 ? out.moveTo(q.dx, q.dy) : out.lineTo(q.dx, q.dy);
    }
    if (m.isClosed) out.close();
  }
  return out;
}

/// The stamp's rough 2px ink border (`.stamp::after`, inset −1px).
class RoughBorderPainter extends CustomPainter {
  RoughBorderPainter({
    this.color = K.ink,
    this.width = 2,
    this.radius = 6,
    this.scale = 3.4,
  });
  final Color color;
  final double width, radius, scale;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(-1, -1, size.width + 2, size.height + 2).deflate(width / 2),
      Radius.circular(radius),
    );
    canvas.drawPath(
      roughen(Path()..addRRect(r), scale),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(RoughBorderPainter o) =>
      o.color != color || o.width != width;
}

/// Stroke icon from SVG path data in a [box]×[box] viewBox.
class StrokeIcon extends StatelessWidget {
  const StrokeIcon(
    this.paths, {
    super.key,
    this.circles = const [],
    this.size = 22,
    this.box = 24,
    this.color = K.ink,
    this.stroke = 2,
    this.rough = true,
    this.round = false,
  });
  final List<String> paths;
  final List<(double, double, double)> circles;
  final double size, box, stroke;
  final Color color;
  final bool rough, round;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _IconPainter(this));
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.i);
  final StrokeIcon i;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / i.box);
    final p = Path();
    for (final d in i.paths) {
      p.addPath(svgPath(d), Offset.zero);
    }
    for (final (x, y, r) in i.circles) {
      p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    }
    canvas.drawPath(
      i.rough ? roughen(p, 1.2 * i.box / i.size, step: 1.2) : p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = i.stroke
        ..color = i.color
        ..strokeCap = i.round ? StrokeCap.round : StrokeCap.square
        ..strokeJoin = i.round ? StrokeJoin.round : StrokeJoin.miter,
    );
  }

  @override
  bool shouldRepaint(_IconPainter o) =>
      o.i.color != i.color || o.i.paths != i.paths;
}

abstract final class Ico {
  static const now = (
    ['M15.2 8.8l-1.9 4.5-4.5 1.9 1.9-4.5z', 'M12 1.8v1.4M12 20.8v1.4'],
    [(12.0, 12.0, 8.5)],
  );
  static const cours = (
    ['M4 5.5h16V20H4z', 'M4 10h16M8.5 3v4M15.5 3v4M8 14h3M8 17h6'],
    <(double, double, double)>[],
  );
  static const salles = (
    [
      'M4 4h6.5v6.5H4zM13.5 4H20v6.5h-6.5zM4 13.5h6.5V20H4z',
      'M13.5 13.5H20V20h-6.5z',
      'M15.5 16.8l1.3 1.3 2-2.6',
    ],
    <(double, double, double)>[],
  );
  static const infos = (
    ['M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 1.5H5z', 'M10 21h4M12 3v1.5'],
    <(double, double, double)>[],
  );
  static const campy = (
    ['M4 5h16v11h-8.5L7 19.5V16H4z', 'M8 9h8M8 12h5'],
    <(double, double, double)>[],
  );
  static const camera = (
    ['M3 7.5h4l1.5-2.5h7L17 7.5h4V19H3z'],
    [(12.0, 13.0, 3.5)],
  );

  /// Reminders of an exam.
  static const bell = (
    ['M6 16V10a6 6 0 0 1 12 0v6l2 2H4z', 'M10 21h4'],
    <(double, double, double)>[],
  );

  static Widget icon(
    (List<String>, List<(double, double, double)>) i, {
    Color color = K.ink,
    double size = 22,
  }) => StrokeIcon(i.$1, circles: i.$2, color: color, size: size);

  /// Small clock (10×10) of the "soon" badges and the J+2 chip.
  static Widget clock({Color color = K.ink}) => StrokeIcon(
    const ['M5 2.6V5l1.6 1'],
    circles: const [(5.0, 5.0, 4.0)],
    size: 10,
    box: 10,
    stroke: 1.4,
    rough: false,
    color: color,
  );

  /// Offline banner icon.
  static Widget wifiOff() => const StrokeIcon(
    ['M2 1l12 12M1 4.5a10 10 0 0 1 14 0M3.5 7.5a6.5 6.5 0 0 1 9 0'],
    size: 14,
    box: 16,
    stroke: 1.6,
    rough: false,
    color: K.paper,
  );

  /// Send arrow of the ASK composer.
  static Widget arrow() => const StrokeIcon(
    ['M4 12h14M13 6l6 6-6 6'],
    size: 18,
    box: 24,
    stroke: 2.4,
    rough: false,
    round: true,
    color: K.paper,
  );
}
