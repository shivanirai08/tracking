import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_motion.dart';

enum Drive { demo, gps }

/// One published snapshot of where the train is and what it is doing.
class TrackingState {
  final bool ready; // the rail graph is loaded
  final Drive drive;
  final int gen; // bumps on every source switch: the camera recentres
  final int layoutEpoch; // bumps when car order or route direction flips: drop sprite frames
  final int fixSeq; // bumps on every accepted live fix: the camera turns faster
  final String status;

  final RailRoute? route;
  final double along;
  final double bearing;
  final double speedKmh;
  final bool onRail;
  final LatLng? trainPos;
  final Consist consist;
  final MotionState motion;

  final TimetableCurve? curve; // demo only
  final double dwellLeft; // demo: seconds left at the current halt
  final double speedFactor; // demo top speed multiplier

  final DateTime? lastFixAt; // wall time of the last live fix
  final DateTime? posUpdatedAt;
  final String? rejectNote;
  final DateTime? rejectAt;

  const TrackingState({
    required this.ready,
    required this.drive,
    required this.gen,
    required this.layoutEpoch,
    required this.fixSeq,
    required this.status,
    required this.route,
    required this.along,
    required this.bearing,
    required this.speedKmh,
    required this.onRail,
    required this.trainPos,
    required this.consist,
    required this.motion,
    required this.curve,
    required this.dwellLeft,
    required this.speedFactor,
    required this.lastFixAt,
    required this.posUpdatedAt,
    required this.rejectNote,
    required this.rejectAt,
  });

  TrackingState.message(this.status)
    : ready = false,
      drive = Drive.demo,
      gen = 0,
      layoutEpoch = 0,
      fixSeq = 0,
      route = null,
      along = 0,
      bearing = 0,
      speedKmh = 0,
      onRail = true,
      trainPos = null,
      consist = defaultConsist,
      motion = const MotionState(MotionKind.unknown),
      curve = null,
      dwellLeft = 0,
      speedFactor = 1,
      lastFixAt = null,
      posUpdatedAt = null,
      rejectNote = null,
      rejectAt = null;

  // Power car (coach ক) + 7 coaches behind the loco. kAtFront flips at each terminus.
  static const defaultConsist = Consist([
    CarKind.power,
    CarKind.coach,
    CarKind.coach,
    CarKind.coach,
    CarKind.coach,
    CarKind.coach,
    CarKind.coach,
    CarKind.coach,
  ]);

  bool get live => drive == Drive.gps;

  RouteStop? get nextStop => route?.nextStop(along) ?? route?.destination;

  double get gapToNext {
    final n = nextStop;
    return n == null ? 0 : (n.along - along).abs();
  }

  double get progress {
    final r = route;
    return r == null || r.length == 0 ? 0 : along / r.length;
  }

  String updatedAgo(DateTime now) {
    if (!live) return 'just now';
    if (lastFixAt == null) return '—';
    final s = now.difference(lastFixAt!).inSeconds;
    if (s < 2) return 'just now';
    if (s < 60) return '${s}s ago';
    return '${s ~/ 60}m ago';
  }

  /// Seconds to cover [meters] ahead: the demo uses its speed curve, live mode the last speed.
  double? secondsAhead(double meters) {
    final c = curve;
    if (!live && c != null) return c.secondsBetween(along, along + meters) + math.max(0, dwellLeft);
    if (speedKmh < 1) return null;
    return meters / (speedKmh / 3.6);
  }
}
