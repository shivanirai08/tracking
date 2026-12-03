import 'package:train_tracking/src/core/geo.dart';

/// Decodes a Google encoded polyline (the `p` field of `rail_lines_v1.json`).
List<LatLng> decodePolyline(String encoded, {int precision = 5}) {
  final factor = _pow10(precision).toDouble();
  final points = <LatLng>[];
  int index = 0, lat = 0, lng = 0;
  final len = encoded.length;

  while (index < len) {
    lat += _decodeDelta(encoded, () => index, (v) => index = v);
    lng += _decodeDelta(encoded, () => index, (v) => index = v);
    points.add(LatLng(lat / factor, lng / factor));
  }
  return points;
}

int _pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

int _decodeDelta(String s, int Function() getIndex, void Function(int) setIndex) {
  var index = getIndex();
  int shift = 0, result = 0, b;
  do {
    b = s.codeUnitAt(index++) - 63;
    result |= (b & 0x1f) << shift;
    shift += 5;
  } while (b >= 0x20);
  setIndex(index);
  return (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
}
