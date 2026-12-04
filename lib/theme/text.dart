import 'package:flutter/painting.dart';

import 'tokens.dart';

/// Type scale ONLY 12 / 14 / 16 / 20 / 28 / 54.
abstract final class T {
  static const sizes = <double>[12, 14, 16, 20, 28, 54];

  static TextStyle title(
    double size, {
    FontWeight w = FontWeight.w800,
    Color c = K.ink,
    double? h,
    double ls = 0,
  }) => TextStyle(
    fontFamily: 'Bricolage',
    fontFamilyFallback: const ['Inter'],
    fontSize: size,
    fontWeight: w,
    color: c,
    height: h,
    letterSpacing: ls,
  );

  static TextStyle body(
    double size, {
    FontWeight w = FontWeight.w400,
    Color c = K.ink,
    double? h,
    double ls = 0,
  }) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: w,
    color: c,
    height: h,
    letterSpacing: ls,
  );

  static TextStyle mono(
    double size, {
    FontWeight w = FontWeight.w500,
    Color c = K.ink,
    double? h,
    double ls = 0,
  }) => TextStyle(
    fontFamily: 'PlexMono',
    fontFamilyFallback: const ['Inter'],
    fontSize: size,
    fontWeight: w,
    color: c,
    height: h,
    letterSpacing: ls,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// `.label` — 12 mono 600, .08em, uppercase (caller upper-cases).
  static TextStyle label({Color c = K.ink}) =>
      mono(12, w: FontWeight.w600, c: c, ls: 12 * .08);
  static TextStyle sub() => mono(14, c: K.muted, ls: 14 * .02);
  static TextStyle h1() => title(28, h: 1.05, ls: -.28);
}
