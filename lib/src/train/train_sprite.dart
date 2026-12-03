import 'package:flutter/widgets.dart';

import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_atlas.dart';

class CarSprite {
  final TrainAtlas atlas;
  final int frame;
  final Offset center; // screen position of the car's ground centre
  final double scale; // logical px per atlas px
  final CarKind kind;
  final double bearing;
  final double residualDeg; // small screen rotation between baked frames
  const CarSprite(
    this.atlas,
    this.frame,
    this.center,
    this.scale, {
    this.kind = CarKind.coach,
    this.bearing = 0,
    this.residualDeg = 0,
  });
}

class ConsistPainter extends CustomPainter {
  final List<CarSprite> cars;
  final bool flat;
  ConsistPainter(this.cars, {this.flat = false});

  static const _flat = {
    CarKind.loco: (Color(0xFF2654C4), Color(0xFF183280)),
    CarKind.power: (Color(0xFF18783C), Color(0xFF0E5028)),
    CarKind.coach: (Color(0xFF18783C), Color(0xFFF0F0EC)),
  };

  void _paintFlat(Canvas canvas) {
    for (final c in cars) {
      final unit = c.atlas.pxPerUnit * c.scale;
      // Same length the chain spaces the car by (Consist.lengthUnits).
      final len = Consist.lengthUnits[c.kind]! * unit;
      final w = 0.82 * unit;
      final (body, roof) = _flat[c.kind]!;
      canvas.save();
      canvas.translate(c.center.dx, c.center.dy);
      // Car's long axis along screen-x, then turn to the bearing
      // (bearing 90 = east = +x, so rotate by bearing - 90).
      canvas.rotate((c.bearing - 90) * 3.141592653589793 / 180);
      final r = Rect.fromCenter(center: Offset.zero, width: len, height: w);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.shift(const Offset(1.5, 1.5)), Radius.circular(w * 0.3)),
        Paint()..color = const Color(0x55000000),
      );
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(w * 0.3)), Paint()..color = body);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.deflate(w * 0.22), Radius.circular(w * 0.2)),
        Paint()..color = roof,
      );
      if (c.kind == CarKind.loco) {
        canvas.drawRect(
          Rect.fromLTWH(len / 2 - w * 0.45, -w / 2, w * 0.3, w),
          Paint()..color = const Color(0xFFF0C428),
        );
      }
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (flat) return _paintFlat(canvas);
    final sorted = [...cars]..sort((a, b) => a.center.dy.compareTo(b.center.dy));
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final c in sorted) {
      final w = c.atlas.frameW * c.scale, h = c.atlas.frameH * c.scale;
      final dst = Rect.fromLTWH(-w * c.atlas.anchorX, -h * c.atlas.anchorY, w, h);
      canvas.save();
      canvas.translate(c.center.dx, c.center.dy);
      // Nudge the nearest baked frame by the leftover angle so heading changes look continuous.
      if (c.residualDeg != 0) canvas.rotate(c.residualDeg * 3.141592653589793 / 180);
      canvas.drawImageRect(c.atlas.image, c.atlas.rectFor(c.frame), dst, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ConsistPainter old) => true;
}
