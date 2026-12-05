import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Pull down from the top of a screen and release: [onRefresh] runs and a
/// small label shows while it works. Works on any scroll view under it, even
/// one shorter than the screen (give it an always-scrollable physics).
class PullRefresh extends StatefulWidget {
  const PullRefresh({
    super.key,
    required this.child,
    required this.onRefresh,
    this.busy = false,
  });
  final Widget child;
  final VoidCallback onRefresh;

  /// A refresh is running (the label stays until it ends).
  final bool busy;

  /// How far the finger must go past the top (logical pixels).
  static const trigger = 72.0;

  @override
  State<PullRefresh> createState() => _PullRefreshState();
}

class _PullRefreshState extends State<PullRefresh> {
  double _pull = 0;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
      setState(() => _pull += -n.overscroll);
    } else if (n is ScrollUpdateNotification && n.metrics.pixels < 0) {
      setState(() => _pull = -n.metrics.pixels); // a bouncing scroll
    } else if (n is ScrollUpdateNotification && n.metrics.pixels > 0) {
      if (_pull != 0) setState(() => _pull = 0);
    } else if (n is ScrollEndNotification) {
      final go = _pull >= PullRefresh.trigger && !widget.busy;
      if (_pull != 0) setState(() => _pull = 0);
      if (go) widget.onRefresh();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final show = widget.busy || _pull > 8;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          if (show)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: _Spinner(
                    spinning: widget.busy,
                    pull: (_pull / PullRefresh.trigger).clamp(0, 1).toDouble(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The standard circle: a small ring that spins while it loads, and turns with
/// the finger while it is pulled.
class _Spinner extends StatefulWidget {
  const _Spinner({required this.spinning, required this.pull});
  final bool spinning;
  final double pull;
  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _c.repeat();
  }

  @override
  void didUpdateWidget(_Spinner old) {
    super.didUpdateWidget(old);
    if (widget.spinning && !_c.isAnimating) _c.repeat();
    if (!widget.spinning && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: widget.spinning ? 'Actualisation' : null,
    child: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: K.paper,
        shape: BoxShape.circle,
        border: Border.all(color: K.ink, width: 1.5),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          painter: _Ring(
            widget.spinning ? _c.value * 2 * 3.14159 : widget.pull * 3.14159,
          ),
        ),
      ),
    ),
  );
}

class _Ring extends CustomPainter {
  const _Ring(this.turn);
  final double turn;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: 11);
    canvas.drawArc(
      r,
      turn,
      4.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = K.ink,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.turn != turn;
}
