import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

class GravelTexture {
  static const int size = 256;
  static const double mapPx = 48;

  static const _stoneTones = [
    Color(0xFFB9B3A6),
    Color(0xFFA39C8F),
    Color(0xFF8B857A),
    Color(0xFF6F6A61),
    Color(0xFFC8C1B2),
    Color(0xFF9A8E7C),
    Color(0xFF7D766B),
    Color(0xFFADA79B),
  ];

  static Future<ui.Image> build({int seed = 11}) async {
    final rnd = math.Random(seed);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const side = size * 1.0;
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, side, side),
      Paint()..color = const Color(0xFF8E887D),
    );
    _drawGrit(canvas, rnd, side);
    _drawStones(canvas, rnd, side);
    return recorder.endRecording().toImage(size, size);
  }

  static void _drawGrit(Canvas canvas, math.Random rnd, double side) {
    final grit = Paint();
    for (var i = 0; i < 2600; i++) {
      final shade = 110 + rnd.nextInt(80);
      grit.color = Color.fromARGB(255, shade, shade - 4, shade - 12);
      _wrapped(
        side,
        rnd.nextDouble() * side,
        rnd.nextDouble() * side,
        1.6,
        (x, y) => canvas.drawCircle(Offset(x, y), 0.8 + rnd.nextDouble() * 0.8, grit),
      );
    }
  }

  static void _drawStones(Canvas canvas, math.Random rnd, double side) {
    final body = Paint();
    final highlight = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0x66FFFFFF);
    final shadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0x66000000);
    for (var i = 0; i < 520; i++) {
      final radius = 2.6 + math.pow(rnd.nextDouble(), 2) * 5.5;
      final w = radius * (0.8 + rnd.nextDouble() * 0.5);
      final h = radius * (0.6 + rnd.nextDouble() * 0.4);
      final angle = rnd.nextDouble() * math.pi;
      body.color = _stoneTones[rnd.nextInt(_stoneTones.length)];
      final stone = _stoneOutline(rnd, w, h);
      _wrapped(side, rnd.nextDouble() * side, rnd.nextDouble() * side, radius * 1.6, (x, y) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.drawPath(
          stone.shift(const Offset(0.8, 1.2)),
          Paint()..color = const Color(0x55000000),
        );
        canvas.drawPath(stone, body);
        canvas.save();
        canvas.clipPath(stone);
        canvas.drawPath(stone.shift(const Offset(0, 1.0)), shadow);
        canvas.drawPath(stone.shift(const Offset(0, -0.8)), highlight);
        canvas.restore();
        canvas.restore();
      });
    }
  }

  static Path _stoneOutline(math.Random rnd, double w, double h) {
    final corners = 6 + rnd.nextInt(3);
    final path = Path();
    for (var i = 0; i < corners; i++) {
      final angle = i / corners * 2 * math.pi;
      final jitter = 0.75 + rnd.nextDouble() * 0.3;
      final x = math.cos(angle) * w * jitter, y = math.sin(angle) * h * jitter;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path..close();
  }

  /// Draws at (x, y) and again across each edge it overlaps, so the texture tiles seamlessly.
  static void _wrapped(
    double side,
    double x,
    double y,
    double radius,
    void Function(double, double) draw,
  ) {
    for (final dx in [0.0, if (x < radius) side, if (x > side - radius) -side]) {
      for (final dy in [0.0, if (y < radius) side, if (y > side - radius) -side]) {
        draw(x + dx, y + dy);
      }
    }
  }
}

typedef BedStroke = ({double width, Color? color, List<double>? dash});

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
  final List<double> pxAtZoom0 = [0]; // cumulative Mercator px; × 2^zoom = canvas px
  double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;

  _TrackLine(this.points) {
    const crs = Epsg3857();
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (i > 0) {
        final step = (crs.latLngToOffset(p, 0) - crs.latLngToOffset(points[i - 1], 0)).distance;
        pxAtZoom0.add(pxAtZoom0.last + step);
      }
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
  }

  bool outside(LatLngBounds bounds, double margin) =>
      maxLat < bounds.south - margin ||
      minLat > bounds.north + margin ||
      maxLng < bounds.west - margin ||
      minLng > bounds.east + margin;
}

typedef _Run = ({Path path, double startPx});

class TrackBedLayer extends StatelessWidget {
  final TrackGeometry geometry;
  final List<BedStroke> strokes;
  final ui.Image? gravel;
  final double widthScale;
  final double textureScale;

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

    final dashedCache = <String, List<Path>>{};
    List<Path> dashed(List<double> dash) => dashedCache.putIfAbsent(dash.join(','), () {
      final pattern = [for (final d in dash) d * layer.widthScale];
      return [for (final run in runs) _dash(run, pattern)];
    });
    final solid = [for (final run in runs) run.path];

    for (final stroke in layer.strokes) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke.width * layer.widthScale
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.butt;
      final color = stroke.color;
      if (color != null) {
        paint.color = color;
      } else if (gravel != null) {
        paint.shader = gravel;
      } else {
        paint.color = const Color(0xFFA8A194);
      }
      final dash = stroke.dash;
      for (final path in dash == null ? solid : dashed(dash)) {
        canvas.drawPath(path, paint);
      }
    }
  }

  List<_Run> _visibleRuns(Size size) {
    final bounds = camera.visibleBounds;
    final view = (Offset.zero & size).inflate(64);
    final zoomScale = math.pow(2, camera.zoom).toDouble();
    Offset lerp(Offset a, Offset b, double t) =>
        Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t);

    final runs = <_Run>[];
    for (final line in layer.geometry._lines) {
      if (line.outside(bounds, 0.01)) continue;
      Path? path;
      var a = camera.getOffsetFromOrigin(line.points.first);
      for (var i = 0; i + 1 < line.points.length; i++) {
        final b = camera.getOffsetFromOrigin(line.points[i + 1]);
        final clipped = _clip(a, b, view);
        if (clipped == null) {
          path = null;
        } else {
          final (t0, t1) = clipped;
          if (path == null || t0 > 0) {
            final start = lerp(a, b, t0);
            path = Path()..moveTo(start.dx, start.dy);
            runs.add((path: path, startPx: line.pxAtZoom0[i] * zoomScale + t0 * (b - a).distance));
          }
          final end = lerp(a, b, t1);
          path.lineTo(end.dx, end.dy);
          if (t1 < 1) path = null;
        }
        a = b;
      }
    }
    return runs;
  }

  /// Liang–Barsky: the part of segment [a]→[b] inside [rect] as (t0, t1), or null.
  static (double, double)? _clip(Offset a, Offset b, Rect rect) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    var t0 = 0.0, t1 = 1.0;
    for (final (p, q) in [
      (-dx, a.dx - rect.left),
      (dx, rect.right - a.dx),
      (-dy, a.dy - rect.top),
      (dy, rect.bottom - a.dy),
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
    final image = layer.gravel;
    if (image == null) return null;
    final scale = layer.textureScale;
    // Raw origin (~10^7 px) is too big for float shader maths: wrap it to one tile.
    final period = image.width * scale;
    final shiftX = camera.pixelOrigin.dx % period, shiftY = camera.pixelOrigin.dy % period;
    final matrix = Float64List.fromList([
      scale, 0, 0, 0, //
      0, scale, 0, 0,
      0, 0, 1, 0,
      -shiftX, -shiftY, 0, 1,
    ]);
    return ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      matrix,
      filterQuality: FilterQuality.medium,
    );
  }

  /// Dashes phased by the run's start on the line, so they stay put as the view edge moves.
  static Path _dash(_Run run, List<double> pattern) {
    final period = pattern.fold(0.0, (sum, len) => sum + len);
    final out = Path();
    for (final metric in run.path.computeMetrics()) {
      var pos = -(run.startPx % period);
      for (var i = 0; pos < metric.length; i++) {
        final len = pattern[i % pattern.length];
        if (i.isEven && pos + len > 0) {
          out.addPath(
            metric.extractPath(math.max(0, pos), math.min(pos + len, metric.length)),
            Offset.zero,
          );
        }
        pos += len;
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(_BedPainter old) => true;
}
