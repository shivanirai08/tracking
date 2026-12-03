import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';

enum VehicleKind { loco, power, coach }

const coachLetters = [
  'ক',
  'খ',
  'গ',
  'ঘ',
  'ঙ',
  'চ',
  'ছ',
  'জ',
  'ঝ',
  'ঞ',
  'ট',
  'ঠ',
  'ড',
  'ঢ',
  'ণ',
  'ত',
];

class VehiclePlacement {
  final VehicleKind kind;
  final int index;
  final String? letter;
  final double along;
  final LatLng pos;
  final double bearing;
  const VehiclePlacement(this.kind, this.index, this.letter, this.along, this.pos, this.bearing);
}

class Consist {
  final List<VehicleKind> rake;
  final bool kAtFront;
  final double gapUnits;
  const Consist(this.rake, {this.kAtFront = true, this.gapUnits = defaultGapUnits});

  static const defaultGapUnits = 0.10;
  static const minGapUnits = 0.0, maxGapUnits = 2.0;

  Consist flipped() => Consist(rake, kAtFront: !kAtFront, gapUnits: gapUnits);

  Consist withGap(double units) => Consist(rake, kAtFront: kAtFront, gapUnits: units);

  List<({VehicleKind kind, String? letter})> get vehicles {
    final lettered = [
      for (var i = 0; i < rake.length; i++)
        (kind: rake[i], letter: coachLetters[i % coachLetters.length]),
    ];
    return [(kind: VehicleKind.loco, letter: null), ...(kAtFront ? lettered : lettered.reversed)];
  }

  /// Must match gen_consist_atlas.py (VEHICLE_LEN = 4.0, loco 4.0 - 0.3).
  static const lengthUnits = {
    VehicleKind.loco: 3.7,
    VehicleKind.power: 4.0,
    VehicleKind.coach: 4.0,
  };

  List<VehiclePlacement> layout(RailRoute route, double headAlong, double unitM) {
    final out = <VehiclePlacement>[];
    final vehicles = this.vehicles;
    var along = headAlong;
    for (var i = 0; i < vehicles.length; i++) {
      final kind = vehicles[i].kind;
      if (i > 0) {
        final prevLen = lengthUnits[vehicles[i - 1].kind]! * unitM;
        final len = lengthUnits[kind]! * unitM;
        along -= prevLen / 2 + gapUnits * unitM + len / 2;
      }
      if (along < 0) break;
      final pos = route.at(along).pos;
      out.add(
        VehiclePlacement(
          kind,
          i,
          vehicles[i].letter,
          along,
          pos,
          _headingAt(route, along, kind, unitM),
        ),
      );
    }
    return out;
  }

  List<VehiclePlacement> layoutOnScreen(
    RailRoute route,
    double headAlong,
    double unitM, {
    required Offset Function(LatLng p) toScreen,
    required double Function(VehicleKind kind, LatLng p, double bearing) halfLenPx,
  }) {
    final out = <VehiclePlacement>[];
    final vehicles = this.vehicles;
    var along = headAlong;
    var prevPx = Offset.zero;
    var prevHalfPx = 0.0;
    for (var i = 0; i < vehicles.length; i++) {
      final kind = vehicles[i].kind;
      if (i > 0) {
        final prev = out.last;
        final halfPx = halfLenPx(kind, prev.pos, prev.bearing);
        final pxPerUnit = halfPx / (lengthUnits[kind]! / 2);
        final distancePx = prevHalfPx + gapUnits * pxPerUnit + halfPx;
        final next = _alongAtScreenDistance(route, along, unitM, prevPx, distancePx, toScreen);
        if (next == null) break;
        along = next;
      }
      if (along < 0) break;
      final pos = route.at(along).pos;
      final heading = _headingAt(route, along, kind, unitM);
      out.add(VehiclePlacement(kind, i, vehicles[i].letter, along, pos, heading));
      prevPx = toScreen(pos);
      prevHalfPx = halfLenPx(kind, pos, heading);
    }
    return out;
  }

  /// Chord between the bogies (±45% of the vehicle): steadier than the segment under the vehicle.
  static double _headingAt(RailRoute route, double along, VehicleKind kind, double unitM) {
    final len = lengthUnits[kind]! * unitM;
    final rear = route.at(along - len * 0.45).pos;
    final front = route.at(along + len * 0.45).pos;
    return haversineMeters(rear, front) < 0.5 ? route.at(along).bearing : bearingDeg(rear, front);
  }

  static double? _alongAtScreenDistance(
    RailRoute route,
    double from,
    double unitM,
    Offset fromPx,
    double distancePx,
    Offset Function(LatLng p) toScreen,
  ) {
    bool farEnough(double along) => (toScreen(route.at(along).pos) - fromPx).distance >= distancePx;

    final step = math.max(0.5, unitM * 0.25);
    var near = from, far = from;
    var found = false;
    for (var n = 0; n < 400 && far > 0; n++) {
      near = far;
      far = math.max(0, far - step);
      if (farEnough(far)) {
        found = true;
        break;
      }
    }
    if (!found) return null;
    for (var n = 0; n < 20; n++) {
      final mid = (near + far) / 2;
      if (farEnough(mid)) {
        far = mid;
      } else {
        near = mid;
      }
    }
    return far;
  }
}

double metresPerPixel(double lat, double zoom) =>
    156543.03392 * math.cos(lat.toRad) / math.pow(2, zoom);

Offset mercatorDelta(LatLng p, LatLng center, double zoom) {
  final scale = 256 * math.pow(2, zoom).toDouble();
  double x(LatLng q) => (q.lng + 180) / 360 * scale;
  double y(LatLng q) {
    final lat = q.lat.toRad;
    return (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2 * scale;
  }

  return Offset(x(p) - x(center), y(p) - y(center));
}

double screenHeadingDeg(double groundDeg, double tiltRad) {
  final ground = groundDeg.toRad;
  return math.atan2(math.sin(ground), math.cos(ground) * math.cos(tiltRad)).toDeg;
}

double residualScreenRotationDeg(
  double wantYawDeg,
  double frameYawDeg,
  double spanDeg,
  double tiltRad,
) {
  var yawDiff = ((wantYawDeg - frameYawDeg) % spanDeg + spanDeg) % spanDeg;
  if (yawDiff > spanDeg / 2) yawDiff -= spanDeg;
  return angleDiffDeg(
    screenHeadingDeg(frameYawDeg, tiltRad),
    screenHeadingDeg(frameYawDeg + yawDiff, tiltRad),
  );
}

Offset rotateOffset(Offset o, double deg) {
  final cos = math.cos(deg.toRad), sin = math.sin(deg.toRad);
  return Offset(o.dx * cos - o.dy * sin, o.dx * sin + o.dy * cos);
}

double approachAngle(double from, double to, double t) =>
    ((from + angleDiffDeg(from, to) * t) % 360 + 360) % 360;
