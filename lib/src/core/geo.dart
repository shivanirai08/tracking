import 'dart:math' as math;

class LatLng {
  final double lat;
  final double lng;
  const LatLng(this.lat, this.lng);

  @override
  String toString() => '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

extension AngleUnits on num {
  double get toRad => this * math.pi / 180;
  double get toDeg => this * 180 / math.pi;
}

double haversineMeters(LatLng a, LatLng b) {
  const earthRadius = 6371000.0;
  final dLat = (b.lat - a.lat).toRad;
  final dLng = (b.lng - a.lng).toRad;
  final s =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(a.lat.toRad) * math.cos(b.lat.toRad) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * earthRadius * math.asin(math.min(1.0, math.sqrt(s)));
}

double bearingDeg(LatLng a, LatLng b) {
  final lat1 = a.lat.toRad, lat2 = b.lat.toRad;
  final dLng = (b.lng - a.lng).toRad;
  final y = math.sin(dLng) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  return (math.atan2(y, x).toDeg + 360.0) % 360.0;
}

/// Signed smallest difference b − a in degrees, in (−180, 180].
double angleDiffDeg(double a, double b) {
  var d = ((b - a) % 360 + 360) % 360;
  if (d > 180) d -= 360;
  return d;
}

LatLng lerpLatLng(LatLng a, LatLng b, double t) =>
    LatLng(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);

List<double> cumulativeMeters(List<LatLng> pts) {
  final cum = <double>[0];
  for (var i = 0; i + 1 < pts.length; i++) {
    cum.add(cum.last + haversineMeters(pts[i], pts[i + 1]));
  }
  return cum;
}

List<LatLng> slicePolyline(List<LatLng> pts, List<double> cum, double from, double to) {
  if (from > to) return slicePolyline(pts, cum, to, from).reversed.toList();
  LatLng pointAt(double d) {
    var i = 0;
    while (i < cum.length - 2 && cum[i + 1] < d) {
      i++;
    }
    final segLen = cum[i + 1] - cum[i];
    return lerpLatLng(pts[i], pts[i + 1], segLen == 0 ? 0 : (d - cum[i]) / segLen);
  }

  return [
    pointAt(from),
    for (var i = 0; i < pts.length; i++)
      if (cum[i] > from && cum[i] < to) pts[i],
    pointAt(to),
  ];
}
