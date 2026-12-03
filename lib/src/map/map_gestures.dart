import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// flutter_map's own gestures are off (they'd act on the untilted plane); this layer reports
/// zoom/pan/rotate intent and the screen maps it through the tilt.
class MapGestures extends StatefulWidget {
  final double zoom;
  final double minZoom;
  final double maxZoom;
  final ValueChanged<double> onZoom; // new absolute zoom
  final ValueChanged<Offset> onPan;
  final ValueChanged<double>? onRotate; // twist delta, degrees clockwise on screen
  final double rotateSlopDeg;
  final Widget child;

  const MapGestures({
    super.key,
    required this.zoom,
    required this.onZoom,
    required this.onPan,
    required this.child,
    this.onRotate,
    this.rotateSlopDeg = 12,
    this.minZoom = 14,
    this.maxZoom = 19,
  });

  @override
  State<MapGestures> createState() => _MapGesturesState();
}

class _MapGesturesState extends State<MapGestures> {
  // Zoom when the current pinch began. The scale recognizer restarts when a
  // finger is added or lifted, so this always pairs with that gesture's scale.
  double _zoom0 = 0;
  bool _rotating = false;
  double _rot0 = 0;

  double _clamp(double z) => z.clamp(widget.minZoom, widget.maxZoom).toDouble();

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      widget.onZoom(_clamp(widget.zoom - e.scrollDelta.dy / 250));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => widget.onZoom(_clamp(widget.zoom + 1)),
        onScaleStart: (_) {
          _zoom0 = widget.zoom;
          _rotating = false;
          _rot0 = 0;
        },
        onScaleUpdate: (d) {
          final onRotate = widget.onRotate;
          if (onRotate != null && d.pointerCount > 1) {
            if (!_rotating && d.rotation.abs() * 180 / math.pi > widget.rotateSlopDeg) {
              _rotating = true;
              _rot0 = d.rotation; // start from here: no jump by the slop
            } else if (_rotating && d.rotation != _rot0) {
              onRotate((d.rotation - _rot0) * 180 / math.pi);
              _rot0 = d.rotation;
            }
          }
          if (d.pointerCount > 1 && d.scale > 0 && d.scale != 1) {
            widget.onZoom(_clamp(_zoom0 + math.log(d.scale) / math.ln2));
          }
          if (d.focalPointDelta != Offset.zero) widget.onPan(d.focalPointDelta);
        },
        // flutter_map registers its own ScaleGestureRecognizer even with InteractiveFlag.none, and
        // it wins the arena for two-finger input (swallowing pinches), so hide pointers from it.
        child: IgnorePointer(child: widget.child),
      ),
    );
  }
}
