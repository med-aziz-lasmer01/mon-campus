import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../l10n/templates.dart';
import '../logic/status.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';

// ------------------------------------------------------------------ painters

/// Dashed rounded-rect border (CSS `border-style: dashed`).
class DashedPainter extends CustomPainter {
  DashedPainter({
    this.color = K.ink,
    this.width = 2,
    this.radius = 10,
    this.dash = 6,
    this.gap = 4,
    this.inset = 0,
  });
  final Color color;
  final double width, radius, dash, gap, inset;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2 + inset),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    for (final m in (Path()..addRRect(r)).computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedPainter o) =>
      o.color != color || o.width != width || o.radius != radius;
}

/// repeating-linear-gradient(45deg, color 0 1.5px, transparent 1.5px [period]px).
class HatchPainter extends CustomPainter {
  HatchPainter({required this.color, this.period = 6, this.radius = 0});
  final Color color;
  final double period, radius;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final step = period * math.sqrt2;
    for (var c = -size.height; c < size.width + size.height; c += step) {
      canvas.drawLine(Offset(c, 0), Offset(c + size.height, size.height), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HatchPainter o) => o.color != color || o.period != period;
}

/// 3px orangeText focus ring, offset 2px (CSS :focus-visible).
class _FocusRing extends CustomPainter {
  _FocusRing(this.radius);
  final double radius;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      (Offset.zero & size).inflate(3.5),
      Radius.circular(radius + 3),
    ),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = K.orangeText,
  );
  @override
  bool shouldRepaint(_FocusRing o) => false;
}

// ------------------------------------------------------------------ press box

/// Everything tappable: border, radius, hard shadow; on press the box slides
/// (shadow, shadow) and its shadow drops to zero in 90 ms.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    this.onTap,
    this.color = K.paper,
    this.border = K.ink,
    this.bw = 1.5,
    this.radius = K.r10,
    this.shadow = 0,
    this.dashed = false,
    this.padding = EdgeInsets.zero,
    this.minHeight = 48,
    this.minWidth = 48,
    this.label,
    this.selected,
    this.toggled,
    this.enabled = true,
    this.align = Alignment.center,
    this.noBorder = false,
    this.foreground,
    this.excludeSemantics = false,
    this.decorationImage,
  });
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final Color border;
  final double bw, radius, shadow, minHeight, minWidth;
  final bool dashed, enabled, noBorder, excludeSemantics;
  final EdgeInsets padding;
  final String? label;
  final bool? selected, toggled;
  final AlignmentGeometry? align;
  final CustomPainter? foreground;
  final CustomPainter? decorationImage;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false, _focus = false;

  void _tap() {
    if (widget.enabled && widget.onTap != null) widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final pressed = _down && w.enabled && w.onTap != null;
    final sh = pressed ? 0.0 : w.shadow;
    Widget box = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(
        pressed ? w.shadow : 0,
        pressed ? w.shadow : 0,
        0,
      ),
      constraints: BoxConstraints(minHeight: w.minHeight, minWidth: w.minWidth),
      padding: w.padding,
      decoration: BoxDecoration(
        color: w.color,
        borderRadius: BorderRadius.circular(w.radius),
        border: (w.dashed || w.noBorder)
            ? null
            : Border.all(color: w.border, width: w.bw),
        boxShadow: sh > 0
            ? [BoxShadow(color: K.ink, offset: Offset(sh, sh))]
            : const [],
      ),
      // shrink-wraps the content (CSS inline-flex), centred within min size
      child: Align(
        alignment: w.align ?? Alignment.center,
        widthFactor: 1,
        heightFactor: 1,
        child: w.decorationImage == null
            ? w.child
            : CustomPaint(painter: w.decorationImage, child: w.child),
      ),
    );
    if (w.dashed) {
      box = CustomPaint(
        foregroundPainter: DashedPainter(
          color: w.border,
          width: w.bw,
          radius: w.radius,
        ),
        child: box,
      );
    }
    if (w.foreground != null) {
      box = CustomPaint(foregroundPainter: w.foreground, child: box);
    }
    if (_focus) {
      box = CustomPaint(foregroundPainter: _FocusRing(w.radius), child: box);
    }
    return Semantics(
      button: true,
      enabled: w.enabled,
      selected: w.selected,
      toggled: w.toggled,
      label: w.label,
      excludeSemantics: w.excludeSemantics,
      onTap: w.enabled && w.onTap != null ? _tap : null,
      child: FocusableActionDetector(
        enabled: w.enabled && w.onTap != null,
        mouseCursor: w.enabled && w.onTap != null
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _tap(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: _tap,
          child: box,
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ buttons

enum BtnKind { pri, sec, go, hot }

/// `.btn` — Inter 700 14, .06em, uppercase, min-height 48.
class Btn extends StatelessWidget {
  const Btn(
    this.text, {
    super.key,
    this.onTap,
    this.kind = BtnKind.pri,
    this.wide = false,
    this.minHeight = 48,
    this.fontSize = 14,
    this.enabled = true,
    this.child,
    this.label,
    this.width,
    this.raised,
  });
  final String text;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool wide, enabled;
  final double minHeight, fontSize;
  final Widget? child;
  final String? label;
  final double? width;

  /// 2px border + 3px hard shadow: by default only the primary button
  /// (secondary buttons are flat with a 1.5px border).
  final bool? raised;
  @override
  Widget build(BuildContext context) {
    final up = raised ?? kind != BtnKind.sec;
    final (bg, fg) = switch (kind) {
      BtnKind.pri => (K.ink, K.paper),
      BtnKind.sec => (K.paper, K.ink),
      BtnKind.go => (K.green, K.white),
      BtnKind.hot => (K.orange, K.ink),
    };
    final b = Press(
      onTap: onTap,
      enabled: enabled,
      label: label,
      color: enabled ? bg : null,
      border: enabled ? K.ink : K.muted,
      bw: up ? 2 : 1.5,
      shadow: enabled && up ? 3 : 0,
      minHeight: minHeight,
      padding: EdgeInsets.symmetric(horizontal: width == null ? 16 : 0),
      child:
          child ??
          Text(
            text.toUpperCase(),
            textAlign: TextAlign.center,
            style: T.body(
              fontSize,
              w: FontWeight.w700,
              c: enabled ? fg : K.muted,
              ls: fontSize * .06,
            ),
          ),
    );
    if (width != null) return SizedBox(width: width, child: b);
    return wide ? SizedBox(width: double.infinity, child: b) : b;
  }
}

/// `.tbtn` — underlined text button, min 48×48.
class TextBtn extends StatelessWidget {
  const TextBtn(
    this.text, {
    super.key,
    this.onTap,
    this.color = K.ink,
    this.fontSize = 14,
    this.label,
  });
  final String text;
  final VoidCallback? onTap;
  final Color color;
  final double fontSize;
  final String? label;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    color: null,
    noBorder: true,
    shadow: 0,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Text(
      text,
      style: T
          .body(fontSize, w: FontWeight.w500, c: color)
          .copyWith(
            decoration: TextDecoration.underline,
            decorationThickness: 1.5,
            decorationColor: color,
          ),
    ),
  );
}

/// `.chip` — flat secondary chip; [or] is the orange primary chip.
class ChipBtn extends StatelessWidget {
  const ChipBtn({
    super.key,
    this.text,
    this.child,
    this.onTap,
    this.or = false,
    this.fontSize = 14,
    this.padding = const EdgeInsets.all(8),
    this.label,
  });
  final String? text;
  final Widget? child;
  final VoidCallback? onTap;
  final bool or;
  final double fontSize;
  final EdgeInsets padding;
  final String? label;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    color: or ? K.orange : K.paper,
    bw: or ? 2 : 1.5,
    radius: K.r6,
    padding: padding,
    child:
        child ??
        Text(
          text!,
          textAlign: TextAlign.center,
          style: T.body(
            fontSize,
            w: or ? FontWeight.w700 : FontWeight.w600,
            h: 1.2,
          ),
        ),
  );
}

/// `.tog` — reminder toggle (J-7 · J-1 · H-2), min 64×48.
class Toggle extends StatelessWidget {
  const Toggle(
    this.text, {
    super.key,
    required this.on,
    this.onTap,
    this.enabled = true,
    this.fontSize = 12,
  });
  final String text;
  final bool on, enabled;
  final VoidCallback? onTap;
  final double fontSize;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    enabled: enabled,
    toggled: enabled ? on : false,
    color: null,
    noBorder: true,
    minWidth: 64,
    child: Container(
      height: 40,
      constraints: const BoxConstraints(minWidth: 64),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: on && enabled ? K.ink : null,
        border: Border.all(color: enabled ? K.ink : K.muted, width: 1.5),
        borderRadius: BorderRadius.circular(K.r10),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          style: T.mono(
            fontSize,
            w: FontWeight.w700,
            c: !enabled ? K.muted : (on ? K.paper : K.ink),
          ),
        ),
      ),
    ),
  );
}

/// `.switch` — 48×28 track in a 48×48 target.
class SwitchBtn extends StatelessWidget {
  const SwitchBtn({
    super.key,
    required this.on,
    required this.onTap,
    required this.label,
  });
  final bool on;
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    label: label,
    button: true,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 48,
            height: 28,
            decoration: BoxDecoration(
              color: on ? K.ink : K.paper,
              border: Border.all(color: K.ink, width: 2),
              borderRadius: BorderRadius.circular(28),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              alignment: on ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.all(2),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? K.paper : K.ink,
                  border: on ? Border.all(color: K.ink, width: 2) : null,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------------ cards

/// `.card` — paper, 2px ink, radius 10, hard 3px shadow.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.bw,
    this.shadow = false,
    this.dashed = false,
    this.border = K.ink,
    this.color = K.paper,
    this.radius = K.r10,
  });
  final Widget child;
  final EdgeInsets padding;
  /// Defaults to 2px for the screen's primary card ([shadow]), else 1.5px.
  final double? bw;
  final double radius;
  final bool shadow, dashed;
  final Color border, color;
  @override
  Widget build(BuildContext context) {
    final c = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: dashed
            ? null
            : Border.all(color: border, width: bw ?? (shadow ? 2 : 1.5)),
        boxShadow: shadow ? K.shadow : null,
      ),
      child: child,
    );
    return dashed
        ? CustomPaint(
            foregroundPainter: DashedPainter(
              color: border,
              width: bw ?? 1.5,
              radius: radius,
            ),
            child: c,
          )
        : c;
  }
}

/// Uppercase `.label`.
class Label extends StatelessWidget {
  const Label(this.text, {super.key, this.color = K.ink, this.ls});
  final String text;
  final Color color;
  final double? ls;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: T.label(c: color).copyWith(letterSpacing: ls),
  );
}

// ------------------------------------------------------------------ text

/// Rich text: `⟦label⟧` → "[À CONFIRMER · label]" (`.tbc`), `**x**` → [bold].
class Tx extends StatelessWidget {
  const Tx(
    this.text, {
    super.key,
    required this.style,
    this.bold,
    this.align,
    this.maxLines,
    this.overflow,
    this.mono,
  });
  final String text;
  final TextStyle style;
  final TextStyle? bold, mono;
  final TextAlign? align;
  final int? maxLines;
  final TextOverflow? overflow;

  static final _re = RegExp(r'⟦([^⟧]*)⟧|\*\*(.+?)\*\*|`(.+?)`|([▾▸])');

  static List<InlineSpan> spans(
    String text,
    TextStyle style, {
    TextStyle? bold,
    TextStyle? mono,
  }) {
    final out = <InlineSpan>[];
    var i = 0;
    for (final m in _re.allMatches(text)) {
      if (m.start > i) out.add(TextSpan(text: text.substring(i, m.start)));
      if (m[1] != null) {
        out.add(
          TextSpan(
            text: acText(m[1]!),
            style: T.mono(12, w: FontWeight.w500, c: K.muted, ls: .24),
          ),
        );
      } else if (m[2] != null) {
        out.add(
          TextSpan(
            text: m[2],
            style: bold ?? style.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (m[4] != null) {
        // ▾ ▸ are in none of the bundled fonts: drawn, never a missing glyph
        final fs = style.fontSize ?? 14;
        out.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: CustomPaint(
              size: Size(fs * .6, fs * .6),
              painter: _Tri(down: m[4] == '▾', color: style.color ?? K.ink),
            ),
          ),
        );
      } else {
        out.add(
          TextSpan(
            text: m[3],
            style:
                mono ??
                T.mono(
                  style.fontSize ?? 14,
                  w: FontWeight.w600,
                  c: style.color ?? K.ink,
                ),
          ),
        );
      }
      i = m.end;
    }
    if (i < text.length) out.add(TextSpan(text: text.substring(i)));
    return out;
  }

  /// Plain text for semantics.
  static String plain(String t) => t.replaceAllMapped(
    _re,
    (m) => m[1] != null ? acText(m[1]!) : (m[2] ?? m[3] ?? m[4]!),
  );

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: style,
      children: spans(text, style, bold: bold, mono: mono),
    ),
    textAlign: align,
    maxLines: maxLines,
    overflow: overflow,
  );
}

/// Dashed slate box with "[À CONFIRMER · label]".
class TbcBox extends StatelessWidget {
  const TbcBox(
    this.label, {
    super.key,
    this.center = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  });
  final String label;
  final bool center;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: DashedPainter(color: K.slate, width: 1.5, radius: K.r6),
    child: Container(
      padding: padding,
      decoration: BoxDecoration(
        color: K.paper,
        borderRadius: BorderRadius.circular(K.r6),
      ),
      child: Text(
        acText(label),
        textAlign: center ? TextAlign.center : null,
        style: T.mono(12, w: FontWeight.w500, c: K.muted),
      ),
    ),
  );
}

// ------------------------------------------------------------------ trust badge

/// `.tb` — the 6 trust states.
class TrustBadge extends StatelessWidget {
  const TrustBadge(this.s, {super.key, this.size = 22, this.label});
  final RoomStatus s;
  final double size;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final check = s == RoomStatus.ok || s == RoomStatus.me;
    Widget box = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: K.paper,
        borderRadius: BorderRadius.circular(K.r6),
        border: switch (s) {
          RoomStatus.soon ||
          RoomStatus.ok ||
          RoomStatus.me => Border.all(color: K.green, width: 2),
          RoomStatus.nv => null,
          _ => Border.all(color: K.ink, width: 2),
        },
      ),
      child: check
          ? Text(
              '✓',
              style: T.mono(
                size < 20 ? 12 : 14,
                w: FontWeight.w700,
                c: K.ink,
                h: 1,
              ),
            )
          : null,
    );
    if (s == RoomStatus.occ || s == RoomStatus.rep) {
      box = CustomPaint(
        foregroundPainter: HatchPainter(
          color: K.inkA(s == RoomStatus.occ ? .35 : .4),
          period: s == RoomStatus.occ ? 5 : 4,
          radius: K.r6,
        ),
        child: box,
      );
    }
    if (s == RoomStatus.nv) {
      box = CustomPaint(
        foregroundPainter: DashedPainter(
          color: K.slate,
          width: 2,
          radius: K.r6,
          dash: 3,
          gap: 2,
        ),
        child: box,
      );
    }
    if (s == RoomStatus.soon) {
      box = Stack(
        clipBehavior: Clip.none,
        children: [
          box,
          Positioned(
            right: -6,
            top: -6,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: K.paper,
                border: Border.all(color: K.orange, width: 2),
              ),
            ),
          ),
        ],
      );
    }
    return label == null
        ? ExcludeSemantics(child: box)
        : Semantics(
            label: label,
            image: true,
            child: ExcludeSemantics(child: box),
          );
  }
}

class _Tri extends CustomPainter {
  _Tri({required this.down, required this.color});
  final bool down;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = down
        ? (Path()
            ..moveTo(0, h * .2)
            ..lineTo(w, h * .2)
            ..lineTo(w / 2, h * .9)
            ..close())
        : (Path()
            ..moveTo(w * .2, 0)
            ..lineTo(w * .9, h / 2)
            ..lineTo(w * .2, h)
            ..close());
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Tri o) => o.down != down || o.color != color;
}
