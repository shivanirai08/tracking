import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_network.dart';

/// Station-to-station graph derived from the route polylines. Edges are keyed by unordered
/// station pair, so overlapping routes dedupe into unique segments meeting at junctions.
class RailGraph {
  final Map<int, Station> nodes; // station id -> station (only stations on track)
  final List<GraphEdge> edges;
  final Map<int, List<GraphEdge>> _adj; // station id -> incident edges

  RailGraph._(this.nodes, this.edges, this._adj);

  List<GraphEdge> edgesAt(int stationId) => _adj[stationId] ?? const [];

  /// 1 = terminus, 2 = through-station, 3+ = junction.
  int degree(int stationId) => edgesAt(stationId).length;

  Station? stationByCode(String code) {
    for (final s in nodes.values) {
      if (s.code == code) return s;
    }
    return null;
  }

  factory RailGraph.build(RailNetwork net, {double stationSnapM = 250}) {
    final nodes = <int, Station>{};
    final edges = <GraphEdge>[];
    final byKey = <int, GraphEdge>{};
    final adj = <int, List<GraphEdge>>{};

    for (final line in net.lines) {
      if (line.points.length < 2) continue;
      final cum = cumulativeMeters(line.points);

      final on = <({Station st, double along})>[];
      for (final st in net.stations) {
        final s = snapToLine(st.pos, line.points);
        if (s == null || s.offsetMeters > stationSnapM) continue;
        final along = cum[s.segmentIndex] + haversineMeters(line.points[s.segmentIndex], s.point);
        on.add((st: st, along: along));
      }
      on.sort((a, b) => a.along.compareTo(b.along));

      for (var i = 0; i + 1 < on.length; i++) {
        final a = on[i], b = on[i + 1];
        if (a.st.id == b.st.id) continue;
        // Two stations snapping to the same spot (e.g. twin platforms) would
        // make a zero-length edge; skip it.
        if (b.along - a.along < 1) continue;
        final key = _pairKey(a.st.id, b.st.id);
        if (byKey.containsKey(key)) continue;

        final geom = slicePolyline(line.points, cum, a.along, b.along);
        final e = GraphEdge(edges.length, a.st.id, b.st.id, geom);
        edges.add(e);
        byKey[key] = e;
        nodes[a.st.id] = a.st;
        nodes[b.st.id] = b.st;
        adj.putIfAbsent(a.st.id, () => []).add(e);
        adj.putIfAbsent(b.st.id, () => []).add(e);
      }
    }
    return RailGraph._(nodes, edges, adj);
  }

  static int _pairKey(int a, int b) {
    final lo = math.min(a, b), hi = math.max(a, b);
    return lo * 100003 + hi;
  }

  EdgeSnap? snap(LatLng p, {double maxMeters = 3000}) {
    final padLat = maxMeters / 111320.0;
    final padLng = maxMeters / (111320.0 * math.cos(p.lat * math.pi / 180));
    EdgeSnap? best;
    for (final e in edges) {
      if (p.lat < e.minLat - padLat ||
          p.lat > e.maxLat + padLat ||
          p.lng < e.minLng - padLng ||
          p.lng > e.maxLng + padLng) {
        continue;
      }
      final s = snapToLine(p, e.points);
      if (s == null || s.offsetMeters > maxMeters) continue;
      if (best == null || s.offsetMeters < best.offsetMeters) {
        final along = e.cum[s.segmentIndex] + haversineMeters(e.points[s.segmentIndex], s.point);
        best = EdgeSnap(e, s.point, s.offsetMeters, along);
      }
    }
    return best;
  }

  /// Station ids from [from] to [to] by track metres, or null. Plain O(V²) Dijkstra: with ~400
  /// nodes no heap is needed.
  List<int>? shortestPath(int from, int to) {
    if (!nodes.containsKey(from) || !nodes.containsKey(to)) return null;
    if (from == to) return [from];
    final dist = <int, double>{from: 0};
    final prev = <int, int>{};
    final open = <int>{from};
    final done = <int>{};
    while (open.isNotEmpty) {
      var u = open.first;
      for (final n in open) {
        if (dist[n]! < dist[u]!) u = n;
      }
      if (u == to) break;
      open.remove(u);
      done.add(u);
      for (final e in edgesAt(u)) {
        final v = e.other(u);
        if (done.contains(v)) continue;
        final nd = dist[u]! + e.length;
        if (nd < (dist[v] ?? double.infinity)) {
          dist[v] = nd;
          prev[v] = u;
          open.add(v);
        }
      }
    }
    if (!prev.containsKey(to)) return null;
    final path = <int>[to];
    while (path.last != from) {
      path.add(prev[path.last]!);
    }
    return path.reversed.toList();
  }

  GraphEdge? edgeBetween(int a, int b) {
    for (final e in edgesAt(a)) {
      if (e.other(a) == b) return e;
    }
    return null;
  }

  RailRoute? routeFor(List<int> stationPath) {
    if (stationPath.length < 2) return null;
    final pts = <LatLng>[];
    final stopIds = <int>[stationPath.first];
    for (var i = 0; i + 1 < stationPath.length; i++) {
      final e = edgeBetween(stationPath[i], stationPath[i + 1]);
      if (e == null) return null;
      final seg = e.a == stationPath[i] ? e.points : e.points.reversed.toList();
      pts.addAll(pts.isEmpty ? seg : seg.skip(1)); // shared vertex at the join
      stopIds.add(stationPath[i + 1]);
    }
    return RailRoute._fromStops(pts, [for (final id in stopIds) nodes[id]!]);
  }

  RailRoute? route(int from, int to) {
    final p = shortestPath(from, to);
    return p == null ? null : routeFor(p);
  }

  /// Grows a through line from [edge] both ways, taking the least-turning branch at junctions
  /// and stopping where every option turns more than [maxTurnDeg] (spur/reversal).
  RailRoute corridor(GraphEdge edge, {double maxTurnDeg = 60, int maxEdges = 400}) {
    final used = <int>{edge.id};

    List<int> grow(int fromNode, GraphEdge via) {
      final out = <int>[];
      var node = fromNode;
      var cur = via;
      while (out.length < maxEdges) {
        final inPts = cur.a == node ? cur.points.reversed.toList() : cur.points;
        final inBearing = bearingDeg(inPts[inPts.length - 2], inPts.last);
        GraphEdge? next;
        double bestTurn = maxTurnDeg;
        for (final e in edgesAt(node)) {
          if (used.contains(e.id)) continue;
          final outPts = e.a == node ? e.points : e.points.reversed.toList();
          final turn = angleDiffDeg(inBearing, bearingDeg(outPts[0], outPts[1])).abs();
          if (turn <= bestTurn) {
            bestTurn = turn;
            next = e;
          }
        }
        if (next == null) break;
        used.add(next.id);
        node = next.other(node);
        out.add(node);
        cur = next;
      }
      return out;
    }

    final forward = grow(edge.b, edge);
    final backward = grow(edge.a, edge);
    final path = [...backward.reversed, edge.a, edge.b, ...forward];
    return routeFor(path)!;
  }
}

class GraphEdge {
  final int id;
  final int a; // station id at points.first
  final int b; // station id at points.last
  final List<LatLng> points;
  final List<double> cum;
  late final double minLat, maxLat, minLng, maxLng;

  GraphEdge(this.id, this.a, this.b, this.points) : cum = cumulativeMeters(points) {
    var a0 = double.infinity, a1 = -double.infinity;
    var o0 = double.infinity, o1 = -double.infinity;
    for (final p in points) {
      a0 = math.min(a0, p.lat);
      a1 = math.max(a1, p.lat);
      o0 = math.min(o0, p.lng);
      o1 = math.max(o1, p.lng);
    }
    minLat = a0;
    maxLat = a1;
    minLng = o0;
    maxLng = o1;
  }

  double get length => cum.last;
  int other(int station) => station == a ? b : a;
}

class EdgeSnap {
  final GraphEdge edge;
  final LatLng point;
  final double offsetMeters;
  final double along; // metres from edge.a
  const EdgeSnap(this.edge, this.point, this.offsetMeters, this.along);
}

class RouteStop {
  final Station station;
  final double along; // metres from the route start
  const RouteStop(this.station, this.along);
}

class RailRoute {
  final List<LatLng> points;
  final List<double> cum;
  final List<RouteStop> stops;

  RailRoute._(this.points, this.cum, this.stops);

  factory RailRoute._fromStops(List<LatLng> pts, List<Station> stations) {
    final cum = cumulativeMeters(pts);
    // Re-project each stop so its `along` matches this exact polyline.
    final stops = <RouteStop>[];
    var from = 0.0;
    for (final st in stations) {
      final a = _projectAlong(pts, cum, st.pos, minAlong: from);
      stops.add(RouteStop(st, a));
      from = a;
    }
    return RailRoute._(pts, cum, stops);
  }

  double get length => cum.last;
  RouteStop get origin => stops.first;
  RouteStop get destination => stops.last;

  RailRoute reversed() {
    final pts = points.reversed.toList();
    final len = length;
    return RailRoute._(pts, cumulativeMeters(pts), [
      for (final s in stops.reversed) RouteStop(s.station, len - s.along),
    ]);
  }

  ({LatLng pos, double bearing}) at(double along) {
    along = along.clamp(0.0, length);
    final i = _segmentAt(along);
    final segLen = cum[i + 1] - cum[i];
    final t = segLen == 0 ? 0.0 : (along - cum[i]) / segLen;
    return (
      pos: lerpLatLng(points[i], points[i + 1], t),
      bearing: bearingDeg(points[i], points[i + 1]),
    );
  }

  /// Track direction as the chord over ±[span] metres: smooth through small zig-zags.
  double bearingAround(double along, {double span = 150}) {
    final a = at(along - span).pos, b = at(along + span).pos;
    if (haversineMeters(a, b) < 1) return at(along).bearing;
    return bearingDeg(a, b);
  }

  ({LatLng point, double along, double offset, double bearing})? project(LatLng p) {
    final s = snapToLine(p, points);
    if (s == null) return null;
    final along = cum[s.segmentIndex] + haversineMeters(points[s.segmentIndex], s.point);
    return (
      point: s.point,
      along: along,
      offset: s.offsetMeters,
      bearing: bearingDeg(points[s.segmentIndex], points[s.segmentIndex + 1]),
    );
  }

  /// First stop strictly ahead of [along] (with a small dead-band so the stop
  /// you are standing at doesn't count), or null past the last one.
  RouteStop? nextStop(double along, {double deadBandM = 20}) {
    for (final s in stops) {
      if (s.along > along + deadBandM) return s;
    }
    return null;
  }

  int _segmentAt(double along) {
    var lo = 0, hi = cum.length - 2;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (cum[mid] <= along) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  // Along-distance of the foot of [p], searching only from [minAlong] on so a
  // route that passes near the same station twice keeps stops in order.
  static double _projectAlong(List<LatLng> pts, List<double> cum, LatLng p, {double minAlong = 0}) {
    var start = 0;
    while (start < cum.length - 2 && cum[start + 1] < minAlong) {
      start++;
    }
    final sub = pts.sublist(start);
    final s = snapToLine(p, sub);
    if (s == null) return minAlong;
    final i = start + s.segmentIndex;
    return math.max(minAlong, cum[i] + haversineMeters(pts[i], s.point));
  }
}

List<double> cumulativeMeters(List<LatLng> pts) {
  final c = <double>[0];
  for (var i = 0; i + 1 < pts.length; i++) {
    c.add(c.last + haversineMeters(pts[i], pts[i + 1]));
  }
  return c;
}

/// Slice of [pts] between distances [from] and [to] with interpolated ends; reversed if
/// [from] > [to].
List<LatLng> slicePolyline(List<LatLng> pts, List<double> cum, double from, double to) {
  if (from > to) return slicePolyline(pts, cum, to, from).reversed.toList();
  LatLng pointAt(double d) {
    var i = 0;
    while (i < cum.length - 2 && cum[i + 1] < d) {
      i++;
    }
    final len = cum[i + 1] - cum[i];
    return lerpLatLng(pts[i], pts[i + 1], len == 0 ? 0 : (d - cum[i]) / len);
  }

  final out = <LatLng>[pointAt(from)];
  for (var i = 0; i < pts.length; i++) {
    if (cum[i] > from && cum[i] < to) out.add(pts[i]);
  }
  out.add(pointAt(to));
  return out;
}

/// Signed smallest difference b − a in degrees, in (−180, 180].
double angleDiffDeg(double a, double b) {
  var d = ((b - a) % 360 + 360) % 360;
  if (d > 180) d -= 360;
  return d;
}
