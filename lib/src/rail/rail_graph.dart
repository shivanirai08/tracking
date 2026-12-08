import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import 'package:train_tracking/src/core/corners.dart';
import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/local_frame.dart';
import 'package:train_tracking/src/core/snap.dart';
import 'package:train_tracking/src/rail/rail_network.dart';

class RailGraph {
  final Map<int, Station> nodes;
  final List<GraphEdge> edges;
  final Map<int, List<GraphEdge>> _adj;

  RailGraph._(this.nodes, this.edges, this._adj);

  List<GraphEdge> edgesAt(int stationId) => _adj[stationId] ?? const [];

  int degree(int stationId) => edgesAt(stationId).length;

  Station? stationByCode(String code) {
    for (final station in nodes.values) {
      if (station.code == code) return station;
    }
    return null;
  }

  factory RailGraph.build(RailNetwork net, {double stationSnapM = 250}) {
    final nodes = <int, Station>{};
    final edges = <GraphEdge>[];
    final seenPairs = <int>{};
    final adj = <int, List<GraphEdge>>{};

    for (final line in net.lines) {
      if (line.points.length < 2) continue;
      final cum = cumulativeMeters(line.points);

      final onLine = <({Station station, double along})>[];
      for (final station in net.stations) {
        final snap = snapToLine(station.pos, line.points);
        if (snap == null || snap.offsetMeters > stationSnapM) continue;
        onLine.add((station: station, along: snap.alongOn(line.points, cum)));
      }
      onLine.sort((x, y) => x.along.compareTo(y.along));

      for (var i = 0; i + 1 < onLine.length; i++) {
        final from = onLine[i], to = onLine[i + 1];
        if (from.station.id == to.station.id) continue;
        if (to.along - from.along < 1) continue;
        if (!seenPairs.add(_pairKey(from.station.id, to.station.id))) continue;

        final geometry = slicePolyline(line.points, cum, from.along, to.along);
        final edge = GraphEdge(edges.length, from.station.id, to.station.id, geometry);
        edges.add(edge);
        nodes[from.station.id] = from.station;
        nodes[to.station.id] = to.station;
        adj.putIfAbsent(from.station.id, () => []).add(edge);
        adj.putIfAbsent(to.station.id, () => []).add(edge);
      }
    }
    return RailGraph._(nodes, edges, adj);
  }

  static int _pairKey(int a, int b) => math.min(a, b) * 100003 + math.max(a, b);

  static Future<RailGraph> loadGraph({String asset = 'assets/geo/rail_graph_v1.json'}) async {
    final doc = jsonDecode(await rootBundle.loadString(asset)) as Map;
    final nodes = {for (final n in doc['nodes'] as List) ..._parseNode(n as Map)};
    final raw = [for (final e in doc['edges'] as List) ?_parseEdge(e as Map)];

    final edgesAtNode = <int, List<int>>{};
    for (var i = 0; i < raw.length; i++) {
      edgesAtNode.putIfAbsent(raw[i].a, () => []).add(i);
      edgesAtNode.putIfAbsent(raw[i].b, () => []).add(i);
    }
    // Where exactly two edges meet, the point just past the node on the other edge.
    LatLng? beyond(int node, int self) {
      final at = edgesAtNode[node]!;
      if (at.length != 2) return null;
      final other = raw[at[0] == self ? at[1] : at[0]];
      return other.a == node ? other.pts[1] : other.pts[other.pts.length - 2];
    }

    final edges = <GraphEdge>[];
    final adj = <int, List<GraphEdge>>{};
    for (var i = 0; i < raw.length; i++) {
      final r = raw[i];
      final pts = roundCorners(r.pts, before: beyond(r.a, i), after: beyond(r.b, i));
      final edge = GraphEdge(edges.length, r.a, r.b, pts);
      edges.add(edge);
      adj.putIfAbsent(r.a, () => []).add(edge);
      adj.putIfAbsent(r.b, () => []).add(edge);
    }
    return RailGraph._(nodes, edges, adj);
  }

  static Map<int, Station> _parseNode(Map m) {
    final id = (m['id'] as num).toInt();
    return {
      id: Station(
        id,
        m['code'] as String? ?? '',
        m['en'] as String? ?? '',
        m['hi'] as String? ?? '',
        LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()),
        isStation: ((m['st'] as num?)?.toInt() ?? 1) == 1,
      ),
    };
  }

  static ({int a, int b, List<LatLng> pts})? _parseEdge(Map m) {
    final a = (m['a'] as num).toInt(), b = (m['b'] as num).toInt();
    final pts = [
      for (final c in m['p'] as List) LatLng((c[0] as num).toDouble(), (c[1] as num).toDouble()),
    ];
    return pts.length < 2 || a == b ? null : (a: a, b: b, pts: pts);
  }

  EdgeSnap? snap(LatLng p, {double maxMeters = 3000}) {
    final padLat = maxMeters / metersPerDegLat;
    final padLng = maxMeters / LocalFrame(p).metersPerDegLng;
    EdgeSnap? best;
    for (final edge in edges) {
      if (!edge.boxContains(p, padLat, padLng)) continue;
      final snap = snapToLine(p, edge.points);
      if (snap == null || snap.offsetMeters > maxMeters) continue;
      if (best == null || snap.offsetMeters < best.offsetMeters) {
        best = EdgeSnap(edge, snap.point, snap.offsetMeters, snap.alongOn(edge.points, edge.cum));
      }
    }
    return best;
  }

  /// Plain O(V²) Dijkstra: with ~500 nodes no heap is needed.
  List<int>? shortestPath(int from, int to) {
    if (!nodes.containsKey(from) || !nodes.containsKey(to)) return null;
    if (from == to) return [from];
    final dist = <int, double>{from: 0};
    final prev = <int, int>{};
    final open = <int>{from};
    final done = <int>{};
    while (open.isNotEmpty) {
      final current = open.reduce((x, y) => dist[y]! < dist[x]! ? y : x);
      if (current == to) break;
      open.remove(current);
      done.add(current);
      for (final edge in edgesAt(current)) {
        final neighbor = edge.other(current);
        if (done.contains(neighbor)) continue;
        final viaCurrent = dist[current]! + edge.length;
        if (viaCurrent < (dist[neighbor] ?? double.infinity)) {
          dist[neighbor] = viaCurrent;
          prev[neighbor] = current;
          open.add(neighbor);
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
    for (var i = 0; i + 1 < stationPath.length; i++) {
      final edge = edgeBetween(stationPath[i], stationPath[i + 1]);
      if (edge == null) return null;
      final piece = edge.pointsFrom(stationPath[i]);
      pts.addAll(pts.isEmpty ? piece : piece.skip(1));
    }
    final stations = [
      for (final id in stationPath)
        if (nodes[id]!.isStation) nodes[id]!,
    ];
    final ends = [nodes[stationPath.first]!, nodes[stationPath.last]!];
    return RailRoute._fromStops(pts, stations.length >= 2 ? stations : ends);
  }

  RailRoute? route(int from, int to) {
    final path = shortestPath(from, to);
    return path == null ? null : routeFor(path);
  }

  /// Joins shortest-path legs through required corridor waypoints.
  RailRoute? routeVia(List<int> waypoints) {
    if (waypoints.length < 2) return null;
    final joined = <int>[];
    for (var i = 0; i + 1 < waypoints.length; i++) {
      final leg = shortestPath(waypoints[i], waypoints[i + 1]);
      if (leg == null) return null;
      joined.addAll(joined.isEmpty ? leg : leg.skip(1));
    }
    return routeFor(joined);
  }

  RailRoute corridor(GraphEdge edge, {double maxTurnDeg = 60, int maxEdges = 400}) {
    final used = <int>{edge.id};

    // Follows the least-turning branch at each node; stops at spurs and reversals.
    List<int> grow(int fromNode, GraphEdge via) {
      final out = <int>[];
      var node = fromNode;
      var arrivedBy = via;
      while (out.length < maxEdges) {
        final arriving = arrivedBy.pointsFrom(arrivedBy.other(node));
        final inBearing = bearingDeg(arriving[arriving.length - 2], arriving.last);
        GraphEdge? next;
        var bestTurn = maxTurnDeg;
        for (final edge in edgesAt(node)) {
          if (used.contains(edge.id)) continue;
          final leaving = edge.pointsFrom(node);
          final turn = angleDiffDeg(inBearing, bearingDeg(leaving[0], leaving[1])).abs();
          if (turn <= bestTurn) {
            bestTurn = turn;
            next = edge;
          }
        }
        if (next == null) break;
        used.add(next.id);
        node = next.other(node);
        out.add(node);
        arrivedBy = next;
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
  final int a;
  final int b;
  final List<LatLng> points;
  final List<double> cum;
  late final double minLat, maxLat, minLng, maxLng;

  GraphEdge(this.id, this.a, this.b, this.points) : cum = cumulativeMeters(points) {
    final lats = points.map((p) => p.lat), lngs = points.map((p) => p.lng);
    minLat = lats.reduce(math.min);
    maxLat = lats.reduce(math.max);
    minLng = lngs.reduce(math.min);
    maxLng = lngs.reduce(math.max);
  }

  double get length => cum.last;
  int other(int station) => station == a ? b : a;
  List<LatLng> pointsFrom(int station) => station == a ? points : points.reversed.toList();

  bool boxContains(LatLng p, double padLat, double padLng) =>
      p.lat >= minLat - padLat &&
      p.lat <= maxLat + padLat &&
      p.lng >= minLng - padLng &&
      p.lng <= maxLng + padLng;
}

class EdgeSnap {
  final GraphEdge edge;
  final LatLng point;
  final double offsetMeters;
  final double along;
  const EdgeSnap(this.edge, this.point, this.offsetMeters, this.along);
}

class RouteStop {
  final Station station;
  final double along;
  const RouteStop(this.station, this.along);
}

class RailRoute {
  final List<LatLng> points;
  final List<double> cum;
  final List<RouteStop> stops;

  RailRoute._(this.points, this.cum, this.stops);

  factory RailRoute._fromStops(List<LatLng> pts, List<Station> stations) {
    final cum = cumulativeMeters(pts);
    final stops = <RouteStop>[];
    var minAlong = 0.0;
    for (final station in stations) {
      minAlong = _projectAlong(pts, cum, station.pos, minAlong: minAlong);
      stops.add(RouteStop(station, minAlong));
    }
    return RailRoute._(pts, cum, stops);
  }

  double get length => cum.last;
  RouteStop get origin => stops.first;
  RouteStop get destination => stops.last;

  RailRoute reversed() {
    final pts = points.reversed.toList();
    return RailRoute._(pts, cumulativeMeters(pts), [
      for (final stop in stops.reversed) RouteStop(stop.station, length - stop.along),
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

  double bearingAround(double along, {double span = 150}) {
    final behind = at(along - span).pos, ahead = at(along + span).pos;
    if (haversineMeters(behind, ahead) < 1) return at(along).bearing;
    return bearingDeg(behind, ahead);
  }

  ({LatLng point, double along, double offset, double bearing})? project(LatLng p) {
    final snap = snapToLine(p, points);
    if (snap == null) return null;
    final i = snap.segmentIndex;
    return (
      point: snap.point,
      along: snap.alongOn(points, cum),
      offset: snap.offsetMeters,
      bearing: bearingDeg(points[i], points[i + 1]),
    );
  }

  RouteStop? nextStop(double along, {double deadBandM = 20}) {
    for (final stop in stops) {
      if (stop.along > along + deadBandM) return stop;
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

  static double _projectAlong(List<LatLng> pts, List<double> cum, LatLng p, {double minAlong = 0}) {
    var start = 0;
    while (start < cum.length - 2 && cum[start + 1] < minAlong) {
      start++;
    }
    final snap = snapToLine(p, pts.sublist(start));
    if (snap == null) return minAlong;
    final i = start + snap.segmentIndex;
    return math.max(minAlong, cum[i] + haversineMeters(pts[i], snap.point));
  }
}
