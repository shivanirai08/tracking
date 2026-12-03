import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'package:train_tracking/src/core/geo.dart';

class MapGestures extends StatefulWidget {
  final double zoom;
  final double minZoom;
  final double maxZoom;
  final ValueChanged<double> onZoom;
  final ValueChanged<Offset> onPan;
  final ValueChanged<double>? onRotate;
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
  double _zoomAtStart = 0;
  bool _rotating = false;
  double _lastRotation = 0;

  double _clamp(double z) => z.clamp(widget.minZoom, widget.maxZoom).toDouble();

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      widget.onZoom(_clamp(widget.zoom - e.scrollDelta.dy / 250));
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final twoFingers = d.pointerCount > 1;
    final onRotate = widget.onRotate;
    if (onRotate != null && twoFingers) {
      if (!_rotating && d.rotation.abs().toDeg > widget.rotateSlopDeg) {
        _rotating = true;
        _lastRotation = d.rotation;
      } else if (_rotating && d.rotation != _lastRotation) {
        onRotate((d.rotation - _lastRotation).toDeg);
        _lastRotation = d.rotation;
      }
    }
    if (twoFingers && d.scale > 0 && d.scale != 1) {
      final zoomLevels = math.log(d.scale) / math.ln2;
      widget.onZoom(_clamp(_zoomAtStart + zoomLevels));
    }
    if (d.focalPointDelta != Offset.zero) widget.onPan(d.focalPointDelta);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => widget.onZoom(_clamp(widget.zoom + 1)),
        onScaleStart: (_) {
          _zoomAtStart = widget.zoom;
          _rotating = false;
          _lastRotation = 0;
        },
        onScaleUpdate: _onScaleUpdate,
        // flutter_map's own scale recognizer swallows pinches: hide pointers from it.
        child: IgnorePointer(child: widget.child),
      ),
    );
  }
}
