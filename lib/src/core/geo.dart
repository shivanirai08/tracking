import 'dart:math' as math;

class LatLng {
  final double lat;
  final double lng;
  const LatLng(this.lat, this.lng);

  @override
  String toString() => '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

double haversineMeters(LatLng a, LatLng b) {
  const r = 6371000.0;
  final dLat = _rad(b.lat - a.lat);
  final dLng = _rad(b.lng - a.lng);
  final s =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_rad(a.lat)) * math.cos(_rad(b.lat)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(s)));
}

double _rad(double deg) => deg * math.pi / 180.0;

/// Initial bearing from [a] to [b] in degrees clockwise from north (0 = N, 90 = E).
double bearingDeg(LatLng a, LatLng b) {
  final la1 = _rad(a.lat), la2 = _rad(b.lat);
  final dLng = _rad(b.lng - a.lng);
  final y = math.sin(dLng) * math.cos(la2);
  final x = math.cos(la1) * math.sin(la2) - math.sin(la1) * math.cos(la2) * math.cos(dLng);
  final deg = math.atan2(y, x) * 180.0 / math.pi;
  return (deg + 360.0) % 360.0;
}

LatLng lerpLatLng(LatLng a, LatLng b, double t) =>
    LatLng(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);

class Snap {
  final LatLng point;
  final double offsetMeters;
  final int segmentIndex;
  const Snap(this.point, this.offsetMeters, this.segmentIndex);
}

/// Nearest point on [line] to [p], via a local equirectangular projection in metres
/// (negligible error at rail scale, much cheaper than per-point haversine).
Snap? snapToLine(LatLng p, List<LatLng> line) {
  if (line.length < 2) return null;
  final latRad = _rad(p.lat);
  final mPerDegLat = 111320.0;
  final mPerDegLng = 111320.0 * math.cos(latRad);

  double x(LatLng q) => (q.lng - p.lng) * mPerDegLng;
  double y(LatLng q) => (q.lat - p.lat) * mPerDegLat;

  double best = double.infinity;
  LatLng bestPt = line.first;
  int bestSeg = 0;

  for (var i = 0; i < line.length - 1; i++) {
    final ax = x(line[i]), ay = y(line[i]);
    final bx = x(line[i + 1]), by = y(line[i + 1]);
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    double t = len2 == 0 ? 0.0 : -(ax * dx + ay * dy) / len2;
    t = t.clamp(0.0, 1.0);
    final fx = ax + t * dx, fy = ay + t * dy;
    final d = math.sqrt(fx * fx + fy * fy);
    if (d < best) {
      best = d;
      bestSeg = i;
      bestPt = LatLng(p.lat + fy / mPerDegLat, p.lng + fx / mPerDegLng);
    }
  }
  return Snap(bestPt, best, bestSeg);
}

/// Replaces corners with quadratic Bézier fillets (vertex as control point, ~arc of [radiusM]),
/// capped at half of each neighbouring segment; turns sharper than [maxTurnDeg] are kept.
List<LatLng> roundCorners(
  List<LatLng> pts, {
  double radiusM = 600,
  double minTurnDeg = 0.5,
  double maxTurnDeg = 120,
  double stepDeg = 2,
}) {
  if (pts.length < 3) return List.of(pts);
  const mPerDeg = 111320.0;
  final out = <LatLng>[pts.first];
  void add(LatLng p) {
    if (haversineMeters(out.last, p) > 0.05) out.add(p);
  }

  for (var i = 1; i < pts.length - 1; i++) {
    final p = pts[i];
    final k = math.cos(_rad(p.lat)) * mPerDeg; // metres per degree of lng here
    final ax = (pts[i - 1].lng - p.lng) * k, ay = (pts[i - 1].lat - p.lat) * mPerDeg;
    final cx = (pts[i + 1].lng - p.lng) * k, cy = (pts[i + 1].lat - p.lat) * mPerDeg;
    final l1 = math.sqrt(ax * ax + ay * ay), l2 = math.sqrt(cx * cx + cy * cy);
    if (l1 < 1 || l2 < 1) {
      add(p);
      continue;
    }
    final bx = ax / l1, by = ay / l1, fx = cx / l2, fy = cy / l2;
    final cosInterior = (bx * fx + by * fy).clamp(-1.0, 1.0);
    final turn = math.pi - math.acos(cosInterior); // 0 = straight on
    final turnDeg = turn * 180 / math.pi;
    if (turnDeg < minTurnDeg || turnDeg > maxTurnDeg) {
      add(p);
      continue;
    }
    final d = math.min(radiusM * math.tan(turn / 2), math.min(l1, l2) * 0.5);
    final sx = bx * d, sy = by * d;
    final ex = fx * d, ey = fy * d;
    final n = math.max(2, (turnDeg / stepDeg).ceil());
    for (var j = 0; j <= n; j++) {
      final t = j / n, u = 1 - t;
      final x = u * u * sx + t * t * ex, y = u * u * sy + t * t * ey;
      add(LatLng(p.lat + y / mPerDeg, p.lng + x / k));
    }
  }
  add(pts.last);
  return out;
}
