import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/polyline.dart';

void main() {
  test('haversine ~ known distance', () {
    // Dhaka -> Dhaka Airport is roughly 12.9 km.
    final d = haversineMeters(const LatLng(23.73518, 90.42605), const LatLng(23.8519, 90.40813));
    expect(d, closeTo(13000, 1500));
  });

  test('polyline decodes and round-trips plausibly', () {
    final pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(pts.length, 3);
    expect(pts.first.lat, closeTo(38.5, 0.01));
    expect(pts.first.lng, closeTo(-120.2, 0.01));
  });

  test('snapToLine finds the perpendicular foot', () {
    final line = [const LatLng(0, 0), const LatLng(0, 1)];
    final s = snapToLine(const LatLng(0.001, 0.5), line);
    expect(s, isNotNull);
    expect(s!.point.lng, closeTo(0.5, 1e-6));
    expect(s.offsetMeters, closeTo(111.0, 10));
  });
}
