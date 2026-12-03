import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/local_frame.dart';

class FilletStyle {
  final double radiusM;
  final double minTurnDeg;
  final double maxTurnDeg;
  final double stepDeg;
  const FilletStyle({
    this.radiusM = 600,
    this.minTurnDeg = 0.5,
    this.maxTurnDeg = 120,
    this.stepDeg = 2,
  });
}

typedef _Fillet = ({List<LatLng> into, LatLng mid, List<LatLng> outOf});

/// Rounds corners with Bézier fillets; [before]/[after] also round the end corners.
List<LatLng> roundCorners(
  List<LatLng> pts, {
  LatLng? before,
  LatLng? after,
  FilletStyle style = const FilletStyle(),
}) {
  if (pts.length < 2 || (pts.length < 3 && before == null && after == null)) return List.of(pts);

  final out = <LatLng>[];
  void add(LatLng p) {
    if (out.isEmpty || haversineMeters(out.last, p) > 0.05) out.add(p);
  }

  final head = before == null ? null : _fillet(before, pts.first, pts[1], style);
  if (head == null) {
    add(pts.first);
  } else {
    add(head.mid);
    head.outOf.forEach(add);
  }

  for (var i = 1; i < pts.length - 1; i++) {
    final f = _fillet(pts[i - 1], pts[i], pts[i + 1], style);
    if (f == null) {
      add(pts[i]);
    } else {
      f.into.forEach(add);
      add(f.mid);
      f.outOf.forEach(add);
    }
  }

  final tail = after == null ? null : _fillet(pts[pts.length - 2], pts.last, after, style);
  if (tail == null) {
    add(pts.last);
  } else {
    tail.into.forEach(add);
    out.add(tail.mid); // always, so both edges end on the same point
  }
  return out;
}

_Fillet? _fillet(LatLng prev, LatLng corner, LatLng next, FilletStyle style) {
  final frame = LocalFrame(corner);
  final toPrev = frame.toXY(prev), toNext = frame.toXY(next);
  final lenPrev = toPrev.length, lenNext = toNext.length;
  if (lenPrev < 1 || lenNext < 1) return null;

  final dirPrev = toPrev.unit, dirNext = toNext.unit;
  final turn = math.pi - math.acos(dirPrev.dot(dirNext).clamp(-1.0, 1.0));
  final turnDeg = turn.toDeg;
  if (turnDeg < style.minTurnDeg || turnDeg > style.maxTurnDeg) return null;

  final tangentLen = math.min(style.radiusM * math.tan(turn / 2), math.min(lenPrev, lenNext) * 0.5);
  final start = dirPrev * tangentLen, end = dirNext * tangentLen;
  var steps = math.max(2, (turnDeg / style.stepDeg).ceil());
  if (steps.isOdd) steps++;
  final half = steps ~/ 2;

  LatLng at(int j) {
    final t = j / steps, u = 1 - t;
    return frame.toLatLng(start * (u * u) + end * (t * t));
  }

  return (
    into: [for (var j = 0; j < half; j++) at(j)],
    // Written symmetrically so both edges through the corner get the same bits.
    mid: frame.toLatLng((start + end) * 0.25),
    outOf: [for (var j = half + 1; j <= steps; j++) at(j)],
  );
}
