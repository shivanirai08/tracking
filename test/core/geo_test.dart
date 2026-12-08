import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/snap.dart';

void main() {
  test('haversine ~ known distance', () {
    // New Delhi to Delhi airport is roughly 16 km.
    final d = haversineMeters(const LatLng(28.6419, 77.2217), const LatLng(28.5562, 77.1000));
    expect(d, closeTo(13000, 1500));
  });

  test('snapToLine finds the perpendicular foot', () {
    final line = [const LatLng(0, 0), const LatLng(0, 1)];
    final s = snapToLine(const LatLng(0.001, 0.5), line);
    expect(s, isNotNull);
    expect(s!.point.lng, closeTo(0.5, 1e-6));
    expect(s.offsetMeters, closeTo(111.0, 10));
  });
}
