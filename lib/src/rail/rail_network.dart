import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/polyline.dart';

class Station {
  final int id;
  final String code;
  final String en;
  final String bn;
  final LatLng pos;
  Station(this.id, this.code, this.en, this.bn, this.pos);
}

class RailLine {
  final int id;
  final List<LatLng> points;
  RailLine(this.id, this.points);
}

class RailNetwork {
  final List<Station> stations;
  final List<RailLine> lines;
  RailNetwork(this.stations, this.lines);

  static Future<RailNetwork> load({
    String stationsAsset = 'assets/geo/stations_v1.json',
    String linesAsset = 'assets/geo/rail_lines_v1.json',
  }) async {
    final sj = jsonDecode(await rootBundle.loadString(stationsAsset)) as Map;
    final stations = (sj['stations'] as List).map((e) {
      final m = e as Map;
      return Station(
        (m['id'] as num).toInt(),
        m['c'] as String? ?? '',
        m['en'] as String? ?? '',
        m['bn'] as String? ?? '',
        LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()),
      );
    }).toList();

    final lj = jsonDecode(await rootBundle.loadString(linesAsset)) as Map;
    final lines = (lj['lines'] as List).map((e) {
      final m = e as Map;
      return RailLine((m['id'] as num).toInt(), roundCorners(decodePolyline(m['p'] as String)));
    }).toList();

    return RailNetwork(stations, lines);
  }
}
