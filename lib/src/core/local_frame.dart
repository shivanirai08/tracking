import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';

const metersPerDegLat = 111320.0;

class Vec2 {
  final double x, y;
  const Vec2(this.x, this.y);

  Vec2 operator +(Vec2 o) => Vec2(x + o.x, y + o.y);
  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  Vec2 operator *(double k) => Vec2(x * k, y * k);

  double dot(Vec2 o) => x * o.x + y * o.y;
  double get length => math.sqrt(x * x + y * y);
  Vec2 get unit => Vec2(x / length, y / length);
}

/// x = east, y = north, in metres.
class LocalFrame {
  final LatLng origin;
  final double metersPerDegLng;

  LocalFrame(this.origin) : metersPerDegLng = metersPerDegLat * math.cos(origin.lat.toRad);

  Vec2 toXY(LatLng p) =>
      Vec2((p.lng - origin.lng) * metersPerDegLng, (p.lat - origin.lat) * metersPerDegLat);

  LatLng toLatLng(Vec2 v) =>
      LatLng(origin.lat + v.y / metersPerDegLat, origin.lng + v.x / metersPerDegLng);
}
