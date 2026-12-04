// Text contrast >= 4.5:1 (WCAG AA), computed from the real colour pairs: each
// text span against the nearest opaque surface painted behind it. (Flutter's
// textContrastGuideline samples anti-aliased pixels and is not reliable for
// 12px text.)
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/theme/tokens.dart';

double _lum(Color c) {
  double ch(double v) => v <= .03928
      ? v / 12.92
      : math.pow((v + .055) / 1.055, 2.4).toDouble();
  return .2126 * ch(c.r) + .7152 * ch(c.g) + .0722 * ch(c.b);
}

double contrastOf(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

Color _surface(Element e) {
  Color? found;
  e.visitAncestorElements((a) {
    final w = a.widget;
    final c = switch (w) {
      DecoratedBox(decoration: final BoxDecoration d) => d.color,
      ColoredBox(:final color) => color,
      _ => null,
    };
    if (c != null && c.a > .99) {
      found = c;
      return false;
    }
    return true;
  });
  return found ?? K.paper;
}

/// Every visible text of the screen against its surface.
void checkContrast(WidgetTester t, String where) {
  for (final e in find.byType(RichText).evaluate()) {
    final bg = _surface(e);
    void walk(InlineSpan span, Color color) {
      if (span is! TextSpan) return;
      final c = span.style?.color ?? color;
      final text = span.text;
      if (text != null && text.trim().isNotEmpty && c.a > .99) {
        expect(
          contrastOf(c, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$where: "$text" $c on $bg',
        );
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child, c);
      }
    }

    walk((e.widget as RichText).text, K.ink);
  }
}
