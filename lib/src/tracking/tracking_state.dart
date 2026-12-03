import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_motion.dart';

enum Drive { demo, gps }

class TrackingState {
  final bool ready;
  final Drive drive;
  final int gen;
  final int layoutEpoch;
  final int fixSeq;
  final String status;

  final RailRoute? route;
  final double along;
  final double bearing;
  final double speedKmh;
  final bool onRail;
  final LatLng? trainPos;
  final Consist consist;
  final MotionState motion;

  final TimetableCurve? curve;
  final double dwellLeft;
  final double speedFactor;

  final DateTime? lastFixAt;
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

  static const defaultConsist = Consist([
    VehicleKind.power,
    VehicleKind.coach,
    VehicleKind.coach,
    VehicleKind.coach,
    VehicleKind.coach,
    VehicleKind.coach,
    VehicleKind.coach,
    VehicleKind.coach,
  ]);

  bool get live => drive == Drive.gps;

  RouteStop? get nextStop => route?.nextStop(along) ?? route?.destination;

  double get gapToNext {
    final next = nextStop;
    return next == null ? 0 : (next.along - along).abs();
  }

  double get progress {
    final route = this.route;
    return route == null || route.length == 0 ? 0 : along / route.length;
  }

  String updatedAgo(DateTime now) {
    if (!live) return 'just now';
    if (lastFixAt == null) return '—';
    final seconds = now.difference(lastFixAt!).inSeconds;
    if (seconds < 2) return 'just now';
    if (seconds < 60) return '${seconds}s ago';
    return '${seconds ~/ 60}m ago';
  }

  double? secondsAhead(double meters) {
    final curve = this.curve;
    if (!live && curve != null) {
      return curve.secondsBetween(along, along + meters) + math.max(0, dwellLeft);
    }
    if (speedKmh < 1) return null;
    return meters / (speedKmh / 3.6);
  }
}
