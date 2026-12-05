import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../theme/text.dart';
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
    final armed = _pull >= PullRefresh.trigger;
    final show = widget.busy || _pull > 8;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          if (show)
            Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Semantics(
                  liveRegion: true,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: K.paper,
                        border: Border.all(color: K.ink, width: 2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.busy
                            ? S.actualisation
                            : armed
                            ? S.relacher
                            : S.tirer,
                        style: T.mono(12, w: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
