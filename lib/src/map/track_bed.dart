import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

class GravelTexture {
  /// Texture size in pixels. It covers [GravelTexture.mapPx] map pixels at
  /// the follow zoom, so stones stay crisp after the 1.5× tilt zoom.
  static const int size = 256;
  static const double mapPx = 48;

  static Future<ui.Image> build({int seed = 11}) async {
    final rnd = math.Random(seed);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const s = size * 1.0;
    c.drawRect(const Rect.fromLTWH(0, 0, s, s), Paint()..color = const Color(0xFF8E887D));

    final grit = Paint();
    for (var i = 0; i < 2600; i++) {
      final v = 110 + rnd.nextInt(80);
      grit.color = Color.fromARGB(255, v, v - 4, v - 12);
      _wrapped(
        s,
        rnd.nextDouble() * s,
        rnd.nextDouble() * s,
        1.6,
        (x, y) => c.drawCircle(Offset(x, y), 0.8 + rnd.nextDouble() * 0.8, grit),
      );
    }
    const tones = [
      Color(0xFFB9B3A6),
      Color(0xFFA39C8F),
      Color(0xFF8B857A),
      Color(0xFF6F6A61),
      Color(0xFFC8C1B2),
      Color(0xFF9A8E7C),
      Color(0xFF7D766B),
      Color(0xFFADA79B),
    ];
    final body = Paint();
    final hi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0x66FFFFFF);
    final lo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0x66000000);
    for (var i = 0; i < 520; i++) {
      final r = 2.6 + math.pow(rnd.nextDouble(), 2) * 5.5;
      final w = r * (0.8 + rnd.nextDouble() * 0.5);
      final h = r * (0.6 + rnd.nextDouble() * 0.4);
      final a = rnd.nextDouble() * math.pi;
      body.color = tones[rnd.nextInt(tones.length)];
      final path = _chip(rnd, w, h);
      _wrapped(s, rnd.nextDouble() * s, rnd.nextDouble() * s, r * 1.6, (x, y) {
        c.save();
        c.translate(x, y);
        c.rotate(a);
        c.drawPath(path.shift(const Offset(0.8, 1.2)), Paint()..color = const Color(0x55000000));
        c.drawPath(path, body);
        c.save();
        c.clipPath(path);
        c.drawPath(path.shift(const Offset(0, 1.0)), lo);
        c.drawPath(path.shift(const Offset(0, -0.8)), hi);
        c.restore();
        c.restore();
      });
    }
    final pic = rec.endRecording();
    return pic.toImage(size, size);
  }

  static Path _chip(math.Random rnd, double w, double h) {
    final n = 6 + rnd.nextInt(3);
    final p = Path();
    for (var i = 0; i < n; i++) {
      final t = i / n * 2 * math.pi;
      final j = 0.75 + rnd.nextDouble() * 0.3;
      final x = math.cos(t) * w * j, y = math.sin(t) * h * j;
      i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    return p..close();
  }

  static void _wrapped(double s, double x, double y, double r, void Function(double, double) draw) {
    for (final dx in [0.0, if (x < r) s, if (x > s - r) -s]) {
      for (final dy in [0.0, if (y < r) s, if (y > s - r) -s]) {
        draw(x + dx, y + dy);
      }
    }
  }
}

/// [width] and [dash] (on/off lengths) are map px at the follow zoom; null [color] = gravel.
/// Wide butt-capped dashes are the sleepers.
typedef BedStroke = ({double width, Color? color, List<double>? dash});

/// Rail polylines prepared once: bounding boxes for culling and cumulative Web-Mercator length,
/// so dashes keep their phase on the ground however the line is clipped to the view.
class TrackGeometry {
  final List<_TrackLine> _lines;
  TrackGeometry(List<List<ll.LatLng>> lines)
    : _lines = [
        for (final l in lines)
          if (l.length > 1) _TrackLine(l),
      ];
}

class _TrackLine {
  final List<ll.LatLng> points;
  final List<double> cum0 = [0]; // length at zoom 0, in Mercator px (× 2^zoom = canvas px)
  double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;

  _TrackLine(this.points) {
    const crs = Epsg3857();
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (i > 0) {
        final d = (crs.latLngToOffset(p, 0) - crs.latLngToOffset(points[i - 1], 0)).distance;
        cum0.add(cum0.last + d);
      }
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
  }
}

typedef _Run = ({Path path, double startPx});

/// Strokes the rails with solid colours and/or the gravel texture. The texture is pinned to the
/// ground (offset by the camera's pixel origin) so it doesn't slide as the camera follows.
class TrackBedLayer extends StatelessWidget {
  final TrackGeometry geometry;
  final List<BedStroke> strokes;
  final ui.Image? gravel;
  final double widthScale; // track width factor for the current zoom
  final double textureScale; // texture px -> map px at the current zoom

  const TrackBedLayer({
    super.key,
    required this.geometry,
    required this.strokes,
    required this.gravel,
    required this.widthScale,
    required this.textureScale,
  });

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return MobileLayerTransformer(
      child: CustomPaint(size: camera.size, painter: _BedPainter(this, camera)),
    );
  }
}

class _BedPainter extends CustomPainter {
  final TrackBedLayer layer;
  final MapCamera camera;
  _BedPainter(this.layer, this.camera);

  @override
  void paint(Canvas canvas, Size size) {
    final runs = _visibleRuns(size);
    if (runs.isEmpty) return;
    final gravel = _gravelShader();

    final dashed = <String, List<Path>>{};
    List<Path> dashedFor(List<double> dash) => dashed.putIfAbsent(dash.join(','), () {
      final pattern = [for (final d in dash) d * layer.widthScale];
      return [for (final r in runs) _dash(r, pattern)];
    });
    final solid = [for (final r in runs) r.path];

    for (final s in layer.strokes) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * layer.widthScale
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.butt;
      if (s.color != null) {
        paint.color = s.color!;
      } else if (gravel != null) {
        paint.shader = gravel;
      } else {
        paint.color = const Color(0xFFA8A194);
      }
      for (final p in s.dash == null ? solid : dashedFor(s.dash!)) {
        canvas.drawPath(p, paint);
      }
    }
  }

  List<_Run> _visibleRuns(Size size) {
    final vb = camera.visibleBounds;
    const m = 0.01; // ~1 km, in degrees
    final view = (Offset.zero & size).inflate(64);
    final scale = math.pow(2, camera.zoom).toDouble();
    final runs = <_Run>[];
    for (final line in layer.geometry._lines) {
      if (line.maxLat < vb.south - m ||
          line.minLat > vb.north + m ||
          line.maxLng < vb.west - m ||
          line.minLng > vb.east + m) {
        continue;
      }
      Path? path;
      var a = camera.getOffsetFromOrigin(line.points.first);
      for (var i = 0; i + 1 < line.points.length; i++) {
        final b = camera.getOffsetFromOrigin(line.points[i + 1]);
        final t = _clip(a, b, view);
        if (t == null) {
          path = null;
        } else {
          final (t0, t1) = t;
          if (path == null || t0 > 0) {
            path = Path()..moveTo(a.dx + (b.dx - a.dx) * t0, a.dy + (b.dy - a.dy) * t0);
            runs.add((path: path, startPx: line.cum0[i] * scale + t0 * (b - a).distance));
          }
          path.lineTo(a.dx + (b.dx - a.dx) * t1, a.dy + (b.dy - a.dy) * t1);
          if (t1 < 1) path = null;
        }
        a = b;
      }
    }
    return runs;
  }

  /// Liang–Barsky: the part of segment [a]→[b] inside [r] as (t0, t1), or null.
  static (double, double)? _clip(Offset a, Offset b, Rect r) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    var t0 = 0.0, t1 = 1.0;
    for (final (p, q) in [
      (-dx, a.dx - r.left),
      (dx, r.right - a.dx),
      (-dy, a.dy - r.top),
      (dy, r.bottom - a.dy),
    ]) {
      if (p == 0) {
        if (q < 0) return null;
      } else {
        final t = q / p;
        if (p < 0) {
          if (t > t1) return null;
          if (t > t0) t0 = t;
        } else {
          if (t < t0) return null;
          if (t < t1) t1 = t;
        }
      }
    }
    return (t0, t1);
  }

  Shader? _gravelShader() {
    final img = layer.gravel;
    if (img == null) return null;
    // Shift by the world origin modulo the tile period: the raw origin (~10^7 px) is too big
    // for float shader maths.
    final k = layer.textureScale;
    final period = img.width * k;
    final ox = camera.pixelOrigin.dx % period, oy = camera.pixelOrigin.dy % period;
    final mtx = Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, -ox, -oy, 0, 1]);
    return ui.ImageShader(
      img,
      TileMode.repeated,
      TileMode.repeated,
      mtx,
      filterQuality: FilterQuality.medium,
    );
  }

  /// On/off pieces of [run], phased by where it starts on the line so dashes stay put on the
  /// ground when the clip edge moves.
  static Path _dash(_Run run, List<double> pattern) {
    final period = pattern.fold(0.0, (a, b) => a + b);
    final out = Path();
    for (final metric in run.path.computeMetrics()) {
      var d = -(run.startPx % period);
      for (var i = 0; d < metric.length; i++) {
        final len = pattern[i % pattern.length];
        if (i.isEven && d + len > 0) {
          out.addPath(
            metric.extractPath(math.max(0, d), math.min(d + len, metric.length)),
            Offset.zero,
          );
        }
        d += len;
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(_BedPainter old) => true;
}
