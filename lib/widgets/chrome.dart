import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'pull_refresh.dart';
import 'motion.dart';
import 'rough.dart';

/// Screen frame: real status bar above (SafeArea, min 32px), body, extras, nav.
class Scr extends StatelessWidget {
  const Scr({
    super.key,
    required this.body,
    this.top = const [],
    this.bottom = const [],
    this.nav,
    this.overlay = const [],
  });
  final Widget body;
  final List<Widget> top, bottom, overlay;
  final Widget? nav;

  /// The keyboard never covers the bottom bar (composer, answer field,
  /// form footer): the body shrinks, [bottom] sits right above the
  /// keyboard and the nav bar is hidden while the keyboard is open.
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    return ColoredBox(
      color: K.paper,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: pad.top < 32 ? 32 : pad.top),
              ...top,
              Expanded(child: body),
              ...bottom,
              if (kb == 0) ?nav,
              SizedBox(height: kb > pad.bottom ? kb : pad.bottom),
            ],
          ),
          ...overlay,
        ],
      ),
    );
  }
}

/// Scrollable `.body`: padding 8 16 24, column with [gap].
class Body extends StatelessWidget {
  const Body({
    super.key,
    required this.children,
    this.gap = 16,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 24),
    this.controller,
    this.fill = false,
    this.refresh = true,
  });
  final List<Widget> children;
  final double gap;
  final EdgeInsets padding;
  final ScrollController? controller;

  /// Column fills the viewport so Spacers work (CSS margin-top:auto).
  final bool fill;

  /// Pulling down from the top refreshes the data (every screen but the forms).
  final bool refresh;
  @override
  Widget build(BuildContext context) {
    AppState? app;
    if (refresh) {
      try {
        app = Provider.of<AppState>(context, listen: false);
      } on ProviderNotFoundException {
        app = null;
      }
    }
    final scroll = _scroll(app != null);
    return app == null
        ? scroll
        : PullRefresh(
            busy: app.refreshing,
            onRefresh: () => app!.refresh(),
            child: scroll,
          );
  }

  Widget _scroll(bool pull) {
    final physics = pull ? const AlwaysScrollableScrollPhysics() : null;
    final col = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: children,
    );
    if (fill) {
      // Spacers split the children into groups spread with spaceBetween over
      // at least the viewport height. No intrinsic measurement: exact at any
      // text scale, and it scrolls when the content is taller.
      final groups = <List<Widget>>[[]];
      for (final c in children) {
        c is Spacer ? groups.add([]) : groups.last.add(c);
      }
      return LayoutBuilder(
        builder: (context, bc) => SingleChildScrollView(
          controller: controller,
          physics: physics,
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (bc.maxHeight - padding.vertical).clamp(
                0,
                double.infinity,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (final g in groups)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: g,
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      controller: controller,
      physics: physics,
      padding: padding,
      child: col,
    );
  }
}

/// Bottom navigation: Maintenant · Cours · Salles · Infos · Campy.
class Nav extends StatelessWidget {
  const Nav(this.app, this.active, {super.key});
  final AppState app;
  final String active;
  @override
  Widget build(BuildContext context) {
    final tabs = [
      ('now', S.navNow, Ico.now),
      ('4', S.navCours, Ico.cours),
      ('5', S.navSalles, Ico.salles),
      ('6', S.navInfos, Ico.infos),
      ('7', S.navCampy, Ico.campy),
    ];
    final dot = app.hasUnread;
    return Semantics(
      container: true,
      label: L.navigation,
      child: Container(
        height: 72,
        decoration: const BoxDecoration(
          color: K.paper,
          border: Border(top: BorderSide(color: K.ink, width: 2)),
        ),
        child: Row(
          children: [
            for (final (k, l, ic) in tabs)
              Expanded(
                child: _NavBtn(
                  label: l,
                  icon: ic,
                  current: k == active,
                  dot: k == '6' && dot,
                  onTap: () => app.goTo(k),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavBtn extends StatefulWidget {
  const _NavBtn({
    required this.label,
    required this.icon,
    required this.current,
    required this.dot,
    required this.onTap,
  });
  final String label;
  final (List<String>, List<(double, double, double)>) icon;
  final bool current, dot;
  final VoidCallback onTap;
  @override
  State<_NavBtn> createState() => _NavBtnState();
}

class _NavBtnState extends State<_NavBtn> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.current;
    final color = c ? K.ink : K.muted;
    return Semantics(
      button: true,
      selected: c,
      label: widget.label + (widget.dot ? ', ${S.nonLu}' : ''),
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              width: 40,
              height: 32,
              transform: Matrix4.translationValues(
                c && _down ? 2 : 0,
                c && _down ? 2 : 0,
                0,
              ),
              decoration: BoxDecoration(
                color: c ? K.paper : null,
                border: Border.all(
                  color: c ? K.ink : const Color(0x00000000),
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(K.r10),
                boxShadow: c && !_down ? K.shadow2 : null,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Ico.icon(widget.icon, color: color),
                  if (widget.dot)
                    Positioned(
                      top: -6,
                      right: -7,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: K.orange,
                          border: Border.all(color: K.ink, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.label,
                maxLines: 1,
                style: T.body(
                  12,
                  w: c ? FontWeight.w700 : FontWeight.w500,
                  c: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.toast` — ink slip above the nav, with an optional action.
class ToastView extends StatelessWidget {
  const ToastView(this.app, {super.key, this.bottom = 88, this.top = false});
  final AppState app;
  final double bottom;

  /// Campy: drop from the top so the composer stays usable.
  final bool top;
  @override
  Widget build(BuildContext context) {
    final t = app.toast;
    if (t == null) return const SizedBox.shrink();
    return Positioned(
      left: 20,
      right: 20,
      bottom: top ? null : bottom + MediaQuery.paddingOf(context).bottom,
      top: top
          ? (MediaQuery.paddingOf(context).top < 32
                    ? 32
                    : MediaQuery.paddingOf(context).top) +
                8
          : null,
      child: Enter(
        key: ValueKey(app.toastKey),
        always: true,
        duration: const Duration(milliseconds: 400),
        curve: K.spring,
        fx: top ? Kf.slipIn : Kf.toastUp,
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              16,
              t.action == null ? 16 : 0,
              t.action == null ? 16 : 8,
              t.action == null ? 16 : 0,
            ),
            decoration: BoxDecoration(
              color: K.ink,
              borderRadius: BorderRadius.circular(K.r10),
            ),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    t.msg,
                    style: T.mono(14, w: FontWeight.w600, c: K.paper),
                  ),
                ),
                if (t.action != null)
                  TextBtn(
                    t.action!.$1,
                    color: K.paper,
                    onTap: () => app.runAct(t.action!.$2),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.sheet` — paper sheet with grab handle.
class SheetBox extends StatelessWidget {
  const SheetBox({
    super.key,
    required this.child,
    this.label,
    this.flexible = false,
  });
  final Widget child;
  final String? label;

  /// The content may shrink (it scrolls inside) when space is short.
  final bool flexible;
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: Container(
      decoration: const BoxDecoration(
        color: K.paper,
        border: Border(
          top: BorderSide(color: K.ink, width: 2),
          left: BorderSide(color: K.ink, width: 2),
          right: BorderSide(color: K.ink, width: 2),
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(K.r10)),
        boxShadow: [BoxShadow(color: K.ink, offset: Offset(0, -4))],
      ),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: K.ink,
                borderRadius: BorderRadius.circular(K.r6),
              ),
            ),
          ),
          if (flexible) Flexible(child: _enter) else _enter,
        ],
      ),
    ),
  );
}

extension on SheetBox {
  Widget get _enter => Enter(
    always: true,
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOut,
    fx: Kf.sheetSwap,
    child: child,
  );
}

/// `.offline` banner.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: K.ink,
      child: Row(
        spacing: 8,
        children: [
          Ico.wifiOff(),
          Expanded(
            child: Text(
              S.offline,
              style: T.mono(12, w: FontWeight.w600, c: K.paper, ls: .24),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Heading row: h1 + trailing.
class TopH extends StatelessWidget {
  const TopH({super.key, required this.left, this.right});
  final Widget left;
  final Widget? right;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 16,
    children: [
      Expanded(child: left),
      ?right,
    ],
  );
}

class H1 extends StatelessWidget {
  const H1(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: T.h1()));
}

