import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';

enum CarKind { loco, power, coach }

/// Bangladesh Railway coach letters. Coaches are labelled ক, খ, গ, ... in rake
/// order; the map pin shows where coach ক is.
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

class CarPlacement {
  final CarKind kind;
  final int index; // 0 = the car at the front (the locomotive)
  final String? letter;
  final double along;
  final LatLng pos;
  final double bearing;
  const CarPlacement(this.kind, this.index, this.letter, this.along, this.pos, this.bearing);
}

/// [kAtFront]: which end of the rake coach ক is at. The loco always leads; at a terminus it
/// runs round but the rake isn't turned, so ক moves from behind the loco to last.
class Consist {
  final List<CarKind> rake; // as built from the ক end, e.g. [power, coach, ...]
  final bool kAtFront;
  const Consist(this.rake, {this.kAtFront = true});

  Consist flipped() => Consist(rake, kAtFront: !kAtFront);

  List<({CarKind kind, String? letter})> get cars {
    final lettered = [
      for (var i = 0; i < rake.length; i++)
        (kind: rake[i], letter: coachLetters[i % coachLetters.length]),
    ];
    return [(kind: CarKind.loco, letter: null), ...(kAtFront ? lettered : lettered.reversed)];
  }

  /// Body length of each car type and the coupling gap, in sprite model
  /// units (must match gen_consist_atlas.py: CAR_LEN = 4.0, loco 4.0 - 0.3).
  static const lengthUnits = {CarKind.loco: 3.7, CarKind.power: 4.0, CarKind.coach: 4.0};
  static const gapUnits = 0.0;

  /// [unitM] = track metres per model unit. A car's heading is the chord between its bogies
  /// (±45% of its length); the single segment under it would twitch at every zig-zag vertex.
  List<CarPlacement> layout(RailRoute route, double headAlong, double unitM) {
    final out = <CarPlacement>[];
    final cs = cars;
    var a = headAlong;
    for (var i = 0; i < cs.length; i++) {
      final len = lengthUnits[cs[i].kind]! * unitM;
      if (i > 0) {
        final prev = lengthUnits[cs[i - 1].kind]! * unitM;
        a -= prev / 2 + gapUnits * unitM + len / 2;
      }
      if (a < 0) break;
      final s = route.at(a);
      final rear = route.at(a - len * 0.45).pos;
      final front = route.at(a + len * 0.45).pos;
      final heading = haversineMeters(rear, front) < 0.5 ? s.bearing : bearingDeg(rear, front);
      out.add(CarPlacement(cs[i].kind, i, cs[i].letter, a, s.pos, heading));
    }
    return out;
  }

  /// Like [layout], but chains cars by on-screen footprint: the map squeezes depth (≈1/w²)
  /// faster than a sprite shrinks (1/w), so metre spacing would overlap far cars and gap near ones.
  List<CarPlacement> layoutOnScreen(
    RailRoute route,
    double headAlong,
    double unitM, {
    required Offset Function(LatLng p) toScreen,
    required double Function(CarKind kind, LatLng p, double bearing) halfLenPx,
  }) {
    final out = <CarPlacement>[];
    final cs = cars;
    double headingAt(double a, CarKind k) {
      final len = lengthUnits[k]! * unitM;
      final rear = route.at(a - len * 0.45).pos;
      final front = route.at(a + len * 0.45).pos;
      return haversineMeters(rear, front) < 0.5 ? route.at(a).bearing : bearingDeg(rear, front);
    }

    var a = headAlong;
    Offset? prevPx;
    var prevHalf = 0.0;
    for (var i = 0; i < cs.length; i++) {
      final kind = cs[i].kind;
      if (i > 0) {
        // Estimate this car's half-length from the previous one (same scale/heading), then walk
        // back until the centres' screen distance covers both halves.
        final prev = out.last;
        final target = prevHalf + halfLenPx(kind, prev.pos, prev.bearing);
        final step = math.max(0.5, unitM * 0.25);
        var lo = a, hi = a;
        var found = false;
        for (var n = 0; n < 400 && hi > 0; n++) {
          lo = hi;
          hi = math.max(0, hi - step);
          if ((toScreen(route.at(hi).pos) - prevPx!).distance >= target) {
            found = true;
            break;
          }
        }
        if (!found) break;
        for (var n = 0; n < 20; n++) {
          final mid = (lo + hi) / 2;
          if ((toScreen(route.at(mid).pos) - prevPx!).distance >= target) {
            hi = mid;
          } else {
            lo = mid;
          }
        }
        a = hi;
      }
      if (a < 0) break;
      final pos = route.at(a).pos;
      final heading = headingAt(a, kind);
      out.add(CarPlacement(kind, i, cs[i].letter, a, pos, heading));
      prevPx = toScreen(pos);
      prevHalf = halfLenPx(kind, pos, heading);
    }
    return out;
  }
}

// Web-Mercator helpers (same EPSG:3857 as flutter_map), usable before the map is attached.

double metresPerPixel(double lat, double zoom) =>
    156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

Offset mercatorDelta(LatLng p, LatLng center, double zoom) {
  final scale = 256 * math.pow(2, zoom).toDouble();
  double x(LatLng q) => (q.lng + 180) / 360 * scale;
  double y(LatLng q) {
    final r = q.lat * math.pi / 180;
    return (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * scale;
  }

  return Offset(x(p) - x(center), y(p) - y(center));
}

/// Screen heading (degrees clockwise from up) of ground heading [groundDeg] on a plane tilted
/// by [tiltRad]: the up/down component shrinks by cos(tilt).
double screenHeadingDeg(double groundDeg, double tiltRad) {
  final r = groundDeg * math.pi / 180;
  return math.atan2(math.sin(r), math.cos(r) * math.cos(tiltRad)) * 180 / math.pi;
}

/// Small rotation turning the nearest baked frame [frameYawDeg] into [wantYawDeg] so headings
/// stay continuous; [spanDeg] = 180 for end-symmetric cars.
double residualScreenRotationDeg(
  double wantYawDeg,
  double frameYawDeg,
  double spanDeg,
  double tiltRad,
) {
  var d = ((wantYawDeg - frameYawDeg) % spanDeg + spanDeg) % spanDeg;
  if (d > spanDeg / 2) d -= spanDeg;
  var r = screenHeadingDeg(frameYawDeg + d, tiltRad) - screenHeadingDeg(frameYawDeg, tiltRad);
  r = (r % 360 + 360) % 360;
  if (r > 180) r -= 360;
  return r;
}

/// Rotates [o] by [deg] clockwise on screen (y down). The camera rotates the world by −bearing,
/// so ground → screen is `rotateOffset(d, -cameraBearing)`, screen → ground `+cameraBearing`.
Offset rotateOffset(Offset o, double deg) {
  final r = deg * math.pi / 180;
  final c = math.cos(r), s = math.sin(r);
  return Offset(o.dx * c - o.dy * s, o.dx * s + o.dy * c);
}

double approachAngle(double from, double to, double t) {
  var d = ((to - from) % 360 + 360) % 360;
  if (d > 180) d -= 360;
  return ((from + d * t) % 360 + 360) % 360;
}
