import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_network.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';

/// Tiny synthetic network along the equator (1e-1 deg ≈ 11.1 km):
///
///   A ---- B ---- C ---- E        line 1: A..E straight east
///                 |
///                 D               line 2: A..C then north to D
///
/// Line 3 re-draws the A..C trunk westwards, like the many overlapping Dhaka
/// routes in the real data — the graph must dedupe it.
RailNetwork _toy() {
  Station st(int id, String code, double lat, double lng) =>
      Station(id, code, code, code, LatLng(lat, lng));
  final stations = [
    st(1, 'A', 0, 0),
    st(2, 'B', 0, 0.1),
    st(3, 'C', 0, 0.2),
    st(4, 'D', 0.1, 0.2),
    st(5, 'E', 0, 0.3),
  ];
  final lines = [
    RailLine(1, const [LatLng(0, 0), LatLng(0, 0.15), LatLng(0, 0.3)]),
    RailLine(2, const [LatLng(0, 0), LatLng(0, 0.2), LatLng(0.1, 0.2)]),
    RailLine(3, const [LatLng(0, 0.2), LatLng(0, 0)]),
  ];
  return RailNetwork(stations, lines);
}

void main() {
  group('polyline helpers', () {
    test('slicePolyline keeps interior vertices and interpolates ends', () {
      const pts = [LatLng(0, 0), LatLng(0, 0.1), LatLng(0, 0.2)];
      final cum = cumulativeMeters(pts);
      final s = slicePolyline(pts, cum, cum[1] * 0.5, cum[1] * 1.5);
      expect(s.length, 3);
      expect(s.first.lng, closeTo(0.05, 1e-6));
      expect(s[1].lng, closeTo(0.1, 1e-9));
      expect(s.last.lng, closeTo(0.15, 1e-6));
      final r = slicePolyline(pts, cum, cum[1] * 1.5, cum[1] * 0.5);
      expect(r.first.lng, closeTo(0.15, 1e-6));
    });

    test('angleDiffDeg wraps across north', () {
      expect(angleDiffDeg(350, 10), closeTo(20, 1e-9));
      expect(angleDiffDeg(10, 350), closeTo(-20, 1e-9));
      expect(angleDiffDeg(0, 180), closeTo(180, 1e-9));
    });
  });

  group('RailGraph (synthetic)', () {
    final g = RailGraph.build(_toy());

    test('overlapping routes collapse to unique station-pair edges', () {
      expect(g.edges.length, 4); // A-B, B-C, C-E, C-D
      expect(g.nodes.keys.toSet(), {1, 2, 3, 4, 5});
      expect(g.degree(3), 3);
      expect(g.degree(1), 1);
    });

    test('Dijkstra crosses from one route to another at a junction', () {
      expect(g.shortestPath(1, 4), [1, 2, 3, 4]);
      expect(g.shortestPath(4, 5), [4, 3, 5]);
      final r = g.route(1, 4)!;
      expect(r.length, closeTo(3 * 11132, 300));
      expect(r.stops.map((s) => s.station.code), ['A', 'B', 'C', 'D']);
      expect(r.stops[2].along, closeTo(2 * 11132, 200));
    });

    test('snap lands on the right edge with along + offset', () {
      final s = g.snap(const LatLng(0.001, 0.15))!;
      expect({s.edge.a, s.edge.b}, {2, 3});
      expect(s.offsetMeters, closeTo(111, 5));
      expect(s.along, closeTo(5566, 100));
      expect(g.snap(const LatLng(1, 1), maxMeters: 3000), isNull);
    });

    test('corridor goes straight through a junction, not round the bend', () {
      final ab = g.edgeBetween(1, 2)!;
      final c = g.corridor(ab);
      expect(c.stops.map((s) => s.station.code), ['A', 'B', 'C', 'E']);
    });

    test('route at/project/nextStop/reversed are consistent', () {
      final r = g.route(1, 5)!;
      final mid = r.at(r.length / 2);
      expect(mid.bearing, closeTo(90, 0.5));
      final p = r.project(LatLng(mid.pos.lat + 0.0005, mid.pos.lng))!;
      expect(p.along, closeTo(r.length / 2, 5));
      expect(p.offset, closeTo(55, 5));
      expect(r.nextStop(r.stops[1].along)!.station.code, 'C');
      expect(r.nextStop(r.length), isNull);

      final back = r.reversed();
      expect(back.origin.station.code, 'E');
      expect(back.at(10).bearing, closeTo(270, 0.5));
      expect(back.stops[1].along, closeTo(r.length - r.stops[2].along, 1));
    });

    test('bearingAround smooths over a corner', () {
      final r = g.route(1, 4)!;
      final atC = r.stops[2].along;
      expect(r.bearingAround(atC - 5000), closeTo(90, 1));
      // At the corner the chord cuts it: halfway between east and north.
      expect(r.bearingAround(atC, span: 1000), closeTo(45, 2));
    });
  });

  group('RailGraph (bundled assets)', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('Dhaka -> Chattogram routes across the real network', () async {
      final net = await RailNetwork.load();
      final g = RailGraph.build(net);
      expect(g.edges.length, greaterThan(300));
      expect(g.edges.length, lessThan(600));

      final dhaka = g.stationByCode('DA')!;
      final ctg = g.stationByCode('CG')!;
      final r = g.route(dhaka.id, ctg.id)!;
      // ~321 km by rail (rail_lines_v1.json line 1 'km' field).
      expect(r.length / 1000, inInclusiveRange(290, 360));
      expect(r.origin.station.code, 'DA');
      expect(r.destination.station.code, 'CG');

      final s = g.snap(const LatLng(24.0505, 90.9790))!;
      expect(s.offsetMeters, lessThan(500));
    });
  });
}
