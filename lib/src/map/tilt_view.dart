import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Matrix4, Offset;

abstract final class TiltView {
  /// Must match TILT in tools/gen_consist_atlas.py, the angle the sprites are baked at.
  static const tiltRad = 0.92;

  static const persp = 0.00035;
  static const zoomIn = 1.5;

  static final _depthPerPx = persp * zoomIn * math.sin(tiltRad);

  static final Matrix4 matrix = Matrix4.identity()
    ..setEntry(3, 2, persp)
    ..rotateX(-tiltRad)
    ..scaleByDouble(zoomIn, zoomIn, zoomIn, 1.0);

  static bool pastHorizon(Offset fromCenter) => -fromCenter.dy * _depthPerPx > 0.9;

  /// Map px from the centre that reach screen half-height [halfH] at the far edge.
  static double mapHalfExtent(double halfH) {
    final screenPerMapPx = zoomIn * math.cos(tiltRad);
    final target = halfH * 1.03;
    final denom = screenPerMapPx - target * _depthPerPx;
    final reach = denom > 0 ? target / denom : double.infinity;
    return math.min(reach, 0.92 / _depthPerPx);
  }
}
