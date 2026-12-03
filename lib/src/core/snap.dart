import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/local_frame.dart';

class Snap {
  final LatLng point;
  final double offsetMeters;
  final int segmentIndex;
  const Snap(this.point, this.offsetMeters, this.segmentIndex);
}

Snap? snapToLine(LatLng p, List<LatLng> line) {
  if (line.length < 2) return null;
  final frame = LocalFrame(p);

  var best = double.infinity;
  var bestFoot = const Vec2(0, 0);
  var bestSeg = 0;
  for (var i = 0; i < line.length - 1; i++) {
    final a = frame.toXY(line[i]);
    final ab = frame.toXY(line[i + 1]) - a;
    final len2 = ab.dot(ab);
    final t = len2 == 0 ? 0.0 : (-a.dot(ab) / len2).clamp(0.0, 1.0);
    final foot = a + ab * t;
    final dist = foot.length;
    if (dist < best) {
      best = dist;
      bestFoot = foot;
      bestSeg = i;
    }
  }
  return Snap(frame.toLatLng(bestFoot), best, bestSeg);
}

extension SnapAlong on Snap {
  /// Metres from the start of [line] to [point]; [cum] is `cumulativeMeters(line)`.
  double alongOn(List<LatLng> line, List<double> cum) =>
      cum[segmentIndex] + haversineMeters(line[segmentIndex], point);
}
