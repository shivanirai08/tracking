import 'package:flutter/widgets.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_atlas.dart';

class VehicleSprite {
  final TrainAtlas atlas;
  final int frame;
  final Offset center;
  final double scale;
  final VehicleKind kind;
  final double bearing;
  final double residualDeg;
  const VehicleSprite(
    this.atlas,
    this.frame,
    this.center,
    this.scale, {
    this.kind = VehicleKind.coach,
    this.bearing = 0,
    this.residualDeg = 0,
  });
}

class ConsistPainter extends CustomPainter {
  final List<VehicleSprite> vehicles;
  final bool flat;
  ConsistPainter(this.vehicles, {this.flat = false});

  static const _flatColors = {
    VehicleKind.loco: (Color(0xFF2654C4), Color(0xFF183280)),
    VehicleKind.power: (Color(0xFF18783C), Color(0xFF0E5028)),
    VehicleKind.coach: (Color(0xFF18783C), Color(0xFFF0F0EC)),
  };

  void _paintFlatVehicle(Canvas canvas, VehicleSprite vehicle) {
    final unit = vehicle.atlas.pxPerUnit * vehicle.scale;
    final length = Consist.lengthUnits[vehicle.kind]! * unit;
    final width = 0.82 * unit;
    final (bodyColor, roofColor) = _flatColors[vehicle.kind]!;
    final body = Rect.fromCenter(center: Offset.zero, width: length, height: width);
    final corner = Radius.circular(width * 0.3);

    canvas.save();
    canvas.translate(vehicle.center.dx, vehicle.center.dy);
    canvas.rotate((vehicle.bearing - 90).toRad);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body.shift(const Offset(1.5, 1.5)), corner),
      Paint()..color = const Color(0x55000000),
    );
    canvas.drawRRect(RRect.fromRectAndRadius(body, corner), Paint()..color = bodyColor);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body.deflate(width * 0.22), Radius.circular(width * 0.2)),
      Paint()..color = roofColor,
    );
    if (vehicle.kind == VehicleKind.loco) {
      canvas.drawRect(
        Rect.fromLTWH(length / 2 - width * 0.45, -width / 2, width * 0.3, width),
        Paint()..color = const Color(0xFFF0C428),
      );
    }
    canvas.restore();
  }

  void _paintSprite(Canvas canvas, VehicleSprite vehicle, Paint paint) {
    final atlas = vehicle.atlas;
    final w = atlas.frameW * vehicle.scale, h = atlas.frameH * vehicle.scale;
    final dst = Rect.fromLTWH(-w * atlas.anchorX, -h * atlas.anchorY, w, h);
    canvas.save();
    canvas.translate(vehicle.center.dx, vehicle.center.dy);
    if (vehicle.residualDeg != 0) canvas.rotate(vehicle.residualDeg.toRad);
    canvas.drawImageRect(atlas.image, atlas.rectFor(vehicle.frame), dst, paint);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (flat) {
      for (final vehicle in vehicles) {
        _paintFlatVehicle(canvas, vehicle);
      }
      return;
    }
    final farToNear = [...vehicles]..sort((a, b) => a.center.dy.compareTo(b.center.dy));
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final vehicle in farToNear) {
      _paintSprite(canvas, vehicle, paint);
    }
  }

  @override
  bool shouldRepaint(ConsistPainter old) => true;
}
