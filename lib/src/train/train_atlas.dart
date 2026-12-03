import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

class TrainAtlas {
  final ui.Image image;
  final int frames;
  final int cols;
  final int rows;
  final int frameW;
  final int frameH;
  final double degPerFrame;
  // 360 for the loco, 180 for coaches (identical end to end).
  final double spanDeg;
  final double pxPerUnit;
  final double vehicleLength;
  final double vehicleGap;
  final double headingOffsetDeg;
  final double anchorX;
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
    required this.vehicleLength,
    required this.vehicleGap,
    required this.headingOffsetDeg,
    required this.anchorX,
    required this.anchorY,
  });

  static Future<TrainAtlas> load({required String png, required String meta}) async {
    final m = jsonDecode(await rootBundle.loadString(meta)) as Map;
    final bytes = await rootBundle.load(png);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final decoded = await codec.getNextFrame();
    return TrainAtlas._(
      image: decoded.image,
      frames: (m['frames'] as num).toInt(),
      cols: (m['cols'] as num).toInt(),
      rows: (m['rows'] as num).toInt(),
      frameW: (m['frameW'] as num).toInt(),
      frameH: (m['frameH'] as num).toInt(),
      degPerFrame: (m['degPerFrame'] as num).toDouble(),
      spanDeg: (m['spanDeg'] as num?)?.toDouble() ?? 360.0,
      pxPerUnit: (m['pxPerUnit'] as num?)?.toDouble() ?? 1.0,
      vehicleLength: (m['vehicleLength'] as num?)?.toDouble() ?? 0.0,
      vehicleGap: (m['vehicleGap'] as num?)?.toDouble() ?? 0.0,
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
    final exact = _yawInSpan(bearingDeg, headingOffsetDeg, spanDeg) / (spanDeg / frames);
    var framesAway = (exact - previous) % frames;
    if (framesAway < 0) framesAway += frames;
    if (framesAway > frames / 2) framesAway = frames - framesAway;
    return framesAway < stickiness ? previous : next;
  }

  static int frameIndex({
    required double bearingDeg,
    required double headingOffsetDeg,
    required double spanDeg,
    required int frames,
  }) {
    final yaw = _yawInSpan(bearingDeg, headingOffsetDeg, spanDeg);
    return (yaw / (spanDeg / frames)).round() % frames;
  }

  static double _yawInSpan(double bearingDeg, double headingOffsetDeg, double spanDeg) =>
      (((bearingDeg + headingOffsetDeg) % spanDeg) + spanDeg) % spanDeg;

  double frameYaw(int frame) => frame * (spanDeg / frames) - headingOffsetDeg;

  ui.Rect rectFor(int frame) {
    final index = frame % frames;
    final col = index % cols, row = index ~/ cols;
    return ui.Rect.fromLTWH(
      (col * frameW).toDouble(),
      (row * frameH).toDouble(),
      frameW.toDouble(),
      frameH.toDouble(),
    );
  }
}
