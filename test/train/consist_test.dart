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

  const consist = Consist([VehicleKind.power, VehicleKind.coach, VehicleKind.coach]);

  test('loco leads; A1 sits behind it, or last after a run-round', () {
    expect(consist.vehicles.map((c) => c.kind).toList(), [
      VehicleKind.loco,
      VehicleKind.power,
      VehicleKind.coach,
      VehicleKind.coach,
    ]);
    expect(consist.vehicles.map((c) => c.coachId).toList(), [null, 'A1', 'B1', 'B2']);

    final back = consist.flipped();
    expect(back.vehicles.first.kind, VehicleKind.loco);
    expect(back.vehicles.map((c) => c.coachId).toList(), [null, 'B2', 'B1', 'A1']);
    expect(back.vehicles.last.kind, VehicleKind.power);
  });

  test('vehicles trail the loco and each takes the rail bearing under it', () {
    final r = lRoute();
    final bend = r.stops[1].along;
    final vehicles = consist.layout(r, bend + 50, 25);
    expect(vehicles.length, 4);
    expect(vehicles[0].bearing, closeTo(0, 0.5));
    expect(vehicles[1].bearing, closeTo(90, 0.5));
    final gapM = consist.gapUnits * 25;
    // loco->coach: 46.25 + 50; coach->coach: 50 + 50 (twice).
    expect(vehicles[1].along, closeTo(bend + 50 - 96.25 - gapM, 1e-6));
    expect(vehicles[3].along, closeTo(bend + 50 - 96.25 - 2 * 100 - 3 * gapM, 1e-6));
  });

  test('heading uses the bogie chord, smooth across polyline zig-zags', () {
    Station st(int id, double lng) => Station(id, '$id', '$id', '$id', LatLng(0, lng));
    final pts = <LatLng>[
      for (var i = 0; i <= 200; i++) LatLng(i.isOdd ? 2 / 111320 : 0, i * 10 / 111320),
    ];
    final net = RailNetwork([st(1, 0), st(2, 2000 / 111320)], [RailLine(1, pts)]);
    final r = RailGraph.build(net, stationSnapM: 50).route(1, 2)!;
    final vehicles = consist.layout(r, 1500, 15);
    for (final c in vehicles) {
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
    expect(pick(92.6, 18), 18);
    expect(pick(94.5, 18), 19);
    expect(pick(92.6, null), 19);
  });

  test('vehicles before the route start are dropped, not stacked', () {
    final vehicles = consist.layout(lRoute(), 150, 25);
    expect(vehicles.length, 2); // at 150 m and 53.75 m; the next would be < 0
  });

  test('residual rotation bridges frames continuously', () {
    const tilt = 0.92;
    expect(residualScreenRotationDeg(90, 90, 180, tilt), closeTo(0, 1e-9));
    final r = residualScreenRotationDeg(92, 90, 180, tilt);
    expect(r, greaterThan(0));
    expect(r, lessThan(5));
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
    const c = LatLng(28.64, 77.22);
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

  test('screen chaining keeps the coupling gap under perspective', () {
    final r = lRoute();
    Offset toScreen(LatLng p) {
      final x = p.lng * 111320, y = p.lat * 111320;
      final w = 1 + y / 5000;
      return Offset(x / w, -y / (w * w));
    }

    double half(VehicleKind k, LatLng p, double b) => 40 / (1 + p.lat * 111320 / 5000);
    final vehicles = consist.layoutOnScreen(
      r,
      r.length - 100,
      25,
      toScreen: toScreen,
      halfLenPx: half,
    );
    expect(vehicles.length, 4);
    for (var i = 1; i < vehicles.length; i++) {
      final gap = (toScreen(vehicles[i].pos) - toScreen(vehicles[i - 1].pos)).distance;
      final halfPx = half(vehicles[i].kind, vehicles[i - 1].pos, 0);
      final pxPerUnit = halfPx / (Consist.lengthUnits[vehicles[i].kind]! / 2);
      final want =
          halfPx +
          consist.gapUnits * pxPerUnit +
          half(vehicles[i - 1].kind, vehicles[i - 1].pos, 0);
      expect(gap, closeTo(want, 0.5));
      expect(vehicles[i].along, lessThan(vehicles[i - 1].along));
    }
  });
}
