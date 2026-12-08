import 'package:train_tracking/src/core/geo.dart';

class Station {
  final int id;
  final String code;
  final String en;
  final String hi;
  final LatLng pos;
  final bool isStation;

  Station(this.id, this.code, this.en, this.hi, this.pos, {this.isStation = true});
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
}
