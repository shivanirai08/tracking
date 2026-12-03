import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class BackPill extends StatelessWidget {
  final VoidCallback? onTap;
  const BackPill({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return _circle(
      child: const Icon(Icons.arrow_back_ios_new_rounded, size: 19, color: Color(0xFF1D2125)),
      onTap: onTap,
      size: 42,
    );
  }
}

class SettingsPill extends StatelessWidget {
  final VoidCallback? onTap;
  const SettingsPill({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return _circle(
      child: const Icon(Icons.tune_rounded, size: 21, color: Color(0xFF1D2125)),
      onTap: onTap,
      size: 42,
    );
  }
}

class MapControls extends StatelessWidget {
  final bool is3d;
  final VoidCallback onToggle3d;
  final bool satellite;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onToggleBasemap;
  final double compassDeg; // where north points on screen, clockwise from up
  final VoidCallback? onCompass; // null hides the compass

  const MapControls({
    super.key,
    required this.is3d,
    required this.onToggle3d,
    required this.satellite,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onToggleBasemap,
    this.compassDeg = 0,
    this.onCompass,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onCompass != null) ...[
          _circle(
            size: 42,
            onTap: onCompass,
            child: Transform.rotate(
              angle: compassDeg * math.pi / 180,
              child: const CustomPaint(size: Size(16, 26), painter: _NeedlePainter()),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _circle(
          size: 42,
          onTap: onToggle3d,
          child: Text(
            is3d ? '2D' : '3D',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1D2125),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _pillPair(),
        const SizedBox(height: 10),
        _basemapToggle(),
      ],
    );
  }

  Widget _pillPair() => Container(
    decoration: _pillDeco(),
    child: Column(
      children: [
        _tap(onZoomIn, const Icon(Icons.add, size: 22, color: Color(0xFF1D2125))),
        const SizedBox(width: 30, child: Divider(height: 1, color: Color(0xFFE6E6E6))),
        _tap(onZoomOut, const Icon(Icons.remove, size: 22, color: Color(0xFF1D2125))),
      ],
    ),
  );

  static const _thumbMap = 'https://tile.openstreetmap.org/15/24613/14142.png';
  static const _thumbSat =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/15/14142/24613';

  Widget _basemapToggle() => GestureDetector(
    onTap: onToggleBasemap,
    child: Container(
      width: 54,
      height: 54,
      padding: const EdgeInsets.all(1.5),
      decoration: _pillDeco(radius: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12.5),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              satellite ? _thumbMap : _thumbSat,
              fit: BoxFit.cover,
              // OSM's tile policy requires an identifying User-Agent.
              headers: const {'User-Agent': 'io.github.chayanforyou.traintracking'},
              errorBuilder: (_, _, _) => CustomPaint(painter: _MiniMapPainter(satellite)),
              frameBuilder: (_, child, frame, _) =>
                  frame == null ? CustomPaint(painter: _MiniMapPainter(satellite)) : child,
            ),
            CustomPaint(painter: _RailHintPainter()),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 1.0],
                  colors: [Color(0x00000000), Color(0x99000000)],
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  satellite ? 'Map' : 'Satellite',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: satellite ? 11.5 : 9.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tap(VoidCallback onTap, Widget child) => InkWell(
    onTap: onTap,
    child: SizedBox(width: 42, height: 42, child: Center(child: child)),
  );
}

BoxDecoration _pillDeco({double radius = 28}) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(radius),
  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 3))],
);

Widget _circle({required Widget child, VoidCallback? onTap, double size = 52}) => GestureDetector(
  onTap: onTap,
  child: Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 3))],
    ),
    child: Center(child: child),
  ),
);

class _NeedlePainter extends CustomPainter {
  const _NeedlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, c = Offset(w / 2, h / 2);
    final north = Path()
      ..moveTo(c.dx, 0)
      ..lineTo(w, c.dy)
      ..lineTo(0, c.dy)
      ..close();
    final south = Path()
      ..moveTo(c.dx, h)
      ..lineTo(w, c.dy)
      ..lineTo(0, c.dy)
      ..close();
    canvas.drawPath(north, Paint()..color = const Color(0xFFE53935));
    canvas.drawPath(south, Paint()..color = const Color(0xFFB0B4B8));
  }

  @override
  bool shouldRepaint(_NeedlePainter old) => false;
}

class _RailHintPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(size.width * 0.28, size.height),
      Offset(size.width * 0.72, 0),
      Paint()
        ..color = const Color(0xFF1B7A3D)
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_RailHintPainter old) => false;
}

class _MiniMapPainter extends CustomPainter {
  final bool satellite;
  _MiniMapPainter(this.satellite);

  @override
  void paint(Canvas canvas, Size size) {
    // Preview shows the *other* basemap you'd switch to.
    final bg = satellite ? const Color(0xFFEDEFE6) : const Color(0xFF3B4A2F);
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    if (satellite) {
      canvas.drawRect(
        Rect.fromLTWH(size.width * 0.62, 0, size.width * 0.38, size.height * 0.3),
        Paint()..color = const Color(0xFFCFE7C7),
      );
      canvas.drawLine(
        Offset(0, size.height * 0.55),
        Offset(size.width, size.height * 0.35),
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..strokeWidth = 4,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniMapPainter old) => old.satellite != satellite;
}
