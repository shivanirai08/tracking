import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/core/corners.dart';
import 'package:train_tracking/src/core/geo.dart';

void main() {
  test('roundCorners turns a right-angle kink into a smooth curve', () {
    const m = 1 / 111320;
    final pts = [const LatLng(0, 0), const LatLng(0, 2000 * m), const LatLng(2000 * m, 2000 * m)];
    final r = roundCorners(pts, style: const FilletStyle(radiusM: 600));
    expect(r.first.lat, 0);
    expect(r.last.lat, closeTo(2000 * m, 1e-12));
    expect(r.length, greaterThan(20));
    for (var i = 1; i < r.length - 1; i++) {
      var d = (bearingDeg(r[i], r[i + 1]) - bearingDeg(r[i - 1], r[i])).abs() % 360;
      if (d > 180) d = 360 - d;
      expect(d, lessThan(5));
    }
    // The curve starts 600 m before the corner (tan 45 deg * 600).
    expect(haversineMeters(pts[0], r[1]), closeTo(1400, 2));
  });

  test('straight lines, short segments and reversals are left alone', () {
    const m = 1 / 111320;
    final straight = [const LatLng(0, 0), const LatLng(0, 500 * m), const LatLng(0, 1000 * m)];
    expect(roundCorners(straight).length, 3);
    final back = [const LatLng(0, 0), const LatLng(0, 500 * m), const LatLng(0, 0)];
    expect(roundCorners(back).length, 3);
  });

  test('a corner at the end vertex is shared by both lines through it', () {
    const m = 1 / 111320;
    const v = LatLng(0, 2000 * m);
    final west = [const LatLng(0, 0), const LatLng(0, 1000 * m), v];
    final north = [v, const LatLng(1000 * m, 2000 * m), const LatLng(2000 * m, 2000 * m)];
    final a = roundCorners(west, after: north[1]);
    final b = roundCorners(north.reversed.toList(), after: west[1]);
    expect(a.last.lat, b.last.lat);
    expect(a.last.lng, b.last.lng);
    expect(haversineMeters(a.last, v), greaterThan(50));
    final c = roundCorners(north, before: west[1]);
    expect(c.first.lat, a.last.lat);
    expect(c.first.lng, a.last.lng);
    final joined = [...a, ...c.skip(1)];
    for (var i = 1; i < joined.length - 1; i++) {
      var d =
          (bearingDeg(joined[i], joined[i + 1]) - bearingDeg(joined[i - 1], joined[i])).abs() % 360;
      if (d > 180) d = 360 - d;
      expect(d, lessThan(5));
    }
  });
}
