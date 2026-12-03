import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_network.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/train/train_atlas.dart';

void main() {
  // East along the equator for 0.1 deg, then north for 0.1 deg (an L bend).
  RailRoute lRoute() {
    Station st(int id, double lat, double lng) =>
        Station(id, '$id', '$id', '$id', LatLng(lat, lng));
    final net = RailNetwork(
      [st(1, 0, 0), st(2, 0, 0.1), st(3, 0.1, 0.1)],
      [
        RailLine(1, const [LatLng(0, 0), LatLng(0, 0.1), LatLng(0.1, 0.1)]),
      ],
    );
    return RailGraph.build(net).route(1, 3)!;
  }

  const consist = Consist([CarKind.power, CarKind.coach, CarKind.coach]);

  test('loco leads; coach ক right behind it, or last after a run-round', () {
    expect(consist.cars.map((c) => c.kind).toList(), [
      CarKind.loco,
      CarKind.power,
      CarKind.coach,
      CarKind.coach,
    ]);
    expect(consist.cars.map((c) => c.letter).toList(), [null, 'ক', 'খ', 'গ']);

    final back = consist.flipped();
    expect(back.cars.first.kind, CarKind.loco);
    expect(back.cars.map((c) => c.letter).toList(), [null, 'গ', 'খ', 'ক']);
    expect(back.cars.last.kind, CarKind.power);
  });

  test('cars trail the loco and each takes the rail bearing under it', () {
    final r = lRoute();
    final bend = r.stops[1].along;
    // Loco 50 m past the bend (heading north); 25 m per unit -> loco 92.5 m,
    // coaches 100 m, no gap.
    final cars = consist.layout(r, bend + 50, 25);
    expect(cars.length, 4);
    expect(cars[0].bearing, closeTo(0, 0.5));
    expect(cars[1].bearing, closeTo(90, 0.5)); // already round the bend: east leg
    // loco->coach: 46.25 + 50; coach->coach: 50 + 50 (twice).
    expect(cars[1].along, closeTo(bend + 50 - 96.25, 1e-6));
    expect(cars[3].along, closeTo(bend + 50 - 96.25 - 2 * 100, 1e-6));
  });

  test('heading uses the bogie chord, smooth across polyline zig-zags', () {
    // A straight east line with a 2 m sideways kink every 10 m.
    Station st(int id, double lng) => Station(id, '$id', '$id', '$id', LatLng(0, lng));
    final pts = <LatLng>[
      for (var i = 0; i <= 200; i++) LatLng(i.isOdd ? 2 / 111320 : 0, i * 10 / 111320),
    ];
    final net = RailNetwork([st(1, 0), st(2, 2000 / 111320)], [RailLine(1, pts)]);
    final r = RailGraph.build(net, stationSnapM: 50).route(1, 2)!;
    final cars = consist.layout(r, 1500, 15);
    for (final c in cars) {
      expect(c.bearing, closeTo(90, 2));
    }
  });

  test('sticky frame holds near a boundary, moves on a clear change', () {
    int pick(double b, int? prev) => TrainAtlas.stickyFrameIndex(
      bearingDeg: b,
      headingOffsetDeg: 0,
      spanDeg: 180,
      frames: 36,
      previous: prev,
    );
    expect(pick(92.6, 18), 18); // 0.52 step past frame 18: rounds to 19, held
    expect(pick(94.5, 18), 19);
    expect(pick(92.6, null), 19);
  });

  test('cars before the route start are dropped, not stacked', () {
    final cars = consist.layout(lRoute(), 150, 25);
    expect(cars.length, 2); // at 150 m and 53.75 m; the next would be < 0
  });

  test('residual rotation bridges frames continuously', () {
    const tilt = 0.92;
    expect(residualScreenRotationDeg(90, 90, 180, tilt), closeTo(0, 1e-9));
    final r = residualScreenRotationDeg(92, 90, 180, tilt);
    expect(r, greaterThan(0));
    expect(r, lessThan(5));
    // Continuity across a frame switch: rendering 92.4 from frame 90 (+r1)
    // lands where 92.4 from frame 95 (-r2) does, so the switch doesn't pop.
    final a = screenHeadingDeg(90, tilt) + residualScreenRotationDeg(92.4, 90, 180, tilt);
    final b = screenHeadingDeg(95, tilt) + residualScreenRotationDeg(92.4, 95, 180, tilt);
    expect(a, closeTo(b, 1e-9));
    expect(residualScreenRotationDeg(272, 90, 180, tilt), closeTo(r, 1e-9));
  });

  test('coach atlas wraps 180 degrees, loco atlas 360', () {
    int coach(double b) =>
        TrainAtlas.frameIndex(bearingDeg: b, headingOffsetDeg: 0, spanDeg: 180, frames: 36);
    int loco(double b) =>
        TrainAtlas.frameIndex(bearingDeg: b, headingOffsetDeg: 0, spanDeg: 360, frames: 72);
    expect(coach(90), 18);
    expect(coach(270), 18);
    expect(coach(179), 0);
    expect(loco(270), 54);
    expect(loco(-90), 54);
  });

  test('mercator delta matches metres-per-pixel', () {
    const c = LatLng(23.9, 90.4);
    const zoom = 16.0;
    final mpp = metresPerPixel(c.lat, zoom);
    final east = LatLng(c.lat, c.lng + 200 / (111320 * 0.9143));
    final north = LatLng(c.lat + 200 / 111320, c.lng);
    final de = mercatorDelta(east, c, zoom);
    final dn = mercatorDelta(north, c, zoom);
    expect(de.dx * mpp, closeTo(200, 3));
    expect(de.dy, closeTo(0, 1e-6));
    expect(-dn.dy * mpp, closeTo(200, 3));
  });

  test('screen chaining keeps cars touching under perspective', () {
    final r = lRoute();
    // A fake perspective: the further north, the more squeezed (1/w²).
    Offset toScreen(LatLng p) {
      final x = p.lng * 111320, y = p.lat * 111320;
      final w = 1 + y / 5000;
      return Offset(x / w, -y / (w * w));
    }

    // Half-length shrinks with 1/w only (like a sprite) — the mismatch that
    // makes ground spacing overlap.
    double half(CarKind k, LatLng p, double b) => 40 / (1 + p.lat * 111320 / 5000);
    final cars = consist.layoutOnScreen(r, r.length - 100, 25, toScreen: toScreen, halfLenPx: half);
    expect(cars.length, 4);
    for (var i = 1; i < cars.length; i++) {
      final gap = (toScreen(cars[i].pos) - toScreen(cars[i - 1].pos)).distance;
      final want =
          half(cars[i].kind, cars[i - 1].pos, 0) + half(cars[i - 1].kind, cars[i - 1].pos, 0);
      expect(gap, closeTo(want, 0.5));
      expect(cars[i].along, lessThan(cars[i - 1].along));
    }
  });
}
