import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// Pre-baked flipbook: one tilted-camera render per yaw in a [cols] x [rows] grid. Drawing a
/// heading just blits the nearest frame, so there is no 3D cost at runtime.
class TrainAtlas {
  final ui.Image image;
  final int frames;
  final int cols;
  final int rows;
  final int frameW;
  final int frameH;
  final double degPerFrame;
  // Yaw range the frames cover: 360 for asymmetric cars (locomotive), 180 for
  // cars that look the same from both ends (coaches) — half the frames.
  final double spanDeg;
  final double pxPerUnit;
  final double carLength;
  final double carGap;
  final double headingOffsetDeg; // atlas yaw-0 orientation vs geographic north
  final double anchorX; // 0..1 within a cell: train ground-contact point
  final double anchorY;

  TrainAtlas._({
    required this.image,
    required this.frames,
    required this.cols,
    required this.rows,
    required this.frameW,
    required this.frameH,
    required this.degPerFrame,
    required this.spanDeg,
    required this.pxPerUnit,
    required this.carLength,
    required this.carGap,
    required this.headingOffsetDeg,
    required this.anchorX,
    required this.anchorY,
  });

  static Future<TrainAtlas> load({required String png, required String meta}) async {
    final m = jsonDecode(await rootBundle.loadString(meta)) as Map;
    final bytes = await rootBundle.load(png);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    return TrainAtlas._(
      image: frame.image,
      frames: (m['frames'] as num).toInt(),
      cols: (m['cols'] as num).toInt(),
      rows: (m['rows'] as num).toInt(),
      frameW: (m['frameW'] as num).toInt(),
      frameH: (m['frameH'] as num).toInt(),
      degPerFrame: (m['degPerFrame'] as num).toDouble(),
      spanDeg: (m['spanDeg'] as num?)?.toDouble() ?? 360.0,
      pxPerUnit: (m['pxPerUnit'] as num?)?.toDouble() ?? 1.0,
      carLength: (m['carLength'] as num?)?.toDouble() ?? 0.0,
      carGap: (m['carGap'] as num?)?.toDouble() ?? 0.0,
      headingOffsetDeg: (m['headingOffsetDeg'] as num?)?.toDouble() ?? 90.0,
      anchorX: (m['anchorX'] as num?)?.toDouble() ?? 0.5,
      anchorY: (m['anchorY'] as num?)?.toDouble() ?? 0.5,
    );
  }

  int frameFor(double bearingDeg) => frameIndex(
    bearingDeg: bearingDeg,
    headingOffsetDeg: headingOffsetDeg,
    spanDeg: spanDeg,
    frames: frames,
  );

  /// Keeps [previous] while within [stickiness] of a frame step, so a car doesn't flicker
  /// between neighbouring frames near a boundary.
  int frameForSticky(double bearingDeg, int? previous, {double stickiness = 0.8}) =>
      stickyFrameIndex(
        bearingDeg: bearingDeg,
        headingOffsetDeg: headingOffsetDeg,
        spanDeg: spanDeg,
        frames: frames,
        previous: previous,
        stickiness: stickiness,
      );

  static int stickyFrameIndex({
    required double bearingDeg,
    required double headingOffsetDeg,
    required double spanDeg,
    required int frames,
    required int? previous,
    double stickiness = 0.8,
  }) {
    final next = frameIndex(
      bearingDeg: bearingDeg,
      headingOffsetDeg: headingOffsetDeg,
      spanDeg: spanDeg,
      frames: frames,
    );
    if (previous == null || previous == next) return next;
    final step = spanDeg / frames;
    final b = (((bearingDeg + headingOffsetDeg) % spanDeg) + spanDeg) % spanDeg;
    var d = (b / step - previous) % frames;
    if (d < 0) d += frames;
    if (d > frames / 2) d = frames - d;
    return d < stickiness ? previous : next;
  }

  static int frameIndex({
    required double bearingDeg,
    required double headingOffsetDeg,
    required double spanDeg,
    required int frames,
  }) {
    // Wrap into the atlas's span: for a 180-degree coach atlas, bearing 270
    // shows the same frame as 90 (the coach looks identical end to end).
    final b = (((bearingDeg + headingOffsetDeg) % spanDeg) + spanDeg) % spanDeg;
    return (b / (spanDeg / frames)).round() % frames;
  }

  double frameYaw(int frame) => frame * (spanDeg / frames) - headingOffsetDeg;

  ui.Rect rectFor(int frame) {
    final f = frame % frames;
    final c = f % cols;
    final r = f ~/ cols;
    return ui.Rect.fromLTWH(
      (c * frameW).toDouble(),
      (r * frameH).toDouble(),
      frameW.toDouble(),
      frameH.toDouble(),
    );
  }
}
