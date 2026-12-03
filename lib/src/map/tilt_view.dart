import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Matrix4, Offset;

/// The fake 3D camera: the flat map tilted back with a mild perspective. Sprites are projected
/// through the same matrix, so they stay glued to the ground.
abstract final class TiltView {
  /// Must match TILT in tools/gen_consist_atlas.py, the angle the sprites are baked at.
  static const tiltRad = 0.92;

  /// w = 1 + persp·z: mild, so the orthographically baked cars still match on the far side.
  static const persp = 0.00035;
  static const zoomIn = 1.5;

  static final _k = persp * zoomIn * math.sin(tiltRad);

  /// Negative tilt tips the screen top away, as if the camera were south of the train.
  static final Matrix4 matrix = Matrix4.identity()
    ..setEntry(3, 2, persp)
    ..rotateX(-tiltRad)
    ..scaleByDouble(zoomIn, zoomIn, zoomIn, 1.0);

  /// Near the horizon the perspective divide flips sign; [d] is map px from the centre.
  static bool pastHorizon(Offset d) => -d.dy * _k > 0.9;

  /// Map px above/below centre for the far edge to reach screen half-height [halfH]: solves
  /// y = a·Y / (1 + k·Y) with a = zoomIn·cos(tilt), staying clear of Y = 1/k.
  static double mapHalfExtent(double halfH) {
    final a = zoomIn * math.cos(tiltRad);
    final target = halfH * 1.03;
    final denom = a - target * _k;
    return math.min(denom > 0 ? target / denom : double.infinity, 0.92 / _k);
  }
}
