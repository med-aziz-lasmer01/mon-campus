import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Field Notebook — LOCKED palette. No other colour may appear in the app.
abstract final class K {
  static const paper = Color(0xFFF4EFE6);
  static const ink = Color(0xFF1B1F2A);
  static const green = Color(0xFF2E6B4F);
  static const orange = Color(0xFFE8702A); // fills only
  static const orangeText = Color(
    0xFFA84A16,
  ); // quiz composer border, focus ring
  static const muted = Color(0xFF5C5F66);
  static const desk = Color(0xFFE8E1D4);
  static const white = Color(0xFFFFFFFF);
  static const stampWhite = Color(0xFFFFFDF8);
  static const amber = Color(0xFFC98A12); // highlight ONLY, at 40 %
  static const amberHl = Color(0x66C98A12);
  static const slate = Color(0xFF5B7083); // dashed "unconfirmed" borders ONLY
  static const red = Color(
    0xFFB3261E,
  ); // Ekteb "Pas tout à fait" + MANQUE borders ONLY

  /// Translucent ink, as used by the HTML for hatching, tracks and hairlines.
  static Color inkA(double a) => ink.withValues(alpha: a);

  // Shape
  static const r10 = 10.0;
  static const r6 = 6.0;
  static const stampAngle = -0.0349066; // −2°
  static const paperAngle = -0.0174533; // −1°

  static const spring = Cubic(.34, 1.56, .64, 1);

  static const shadow = [
    BoxShadow(color: ink, offset: Offset(3, 3), blurRadius: 0),
  ];
  static const shadow2 = [
    BoxShadow(color: ink, offset: Offset(2, 2), blurRadius: 0),
  ];
  static const shadow6 = [
    BoxShadow(color: ink, offset: Offset(6, 6), blurRadius: 0),
  ];

  static const all = <Color>[
    paper,
    ink,
    green,
    orange,
    orangeText,
    muted,
    desk,
    white,
    stampWhite,
    amber,
    slate,
    red,
  ];
}
