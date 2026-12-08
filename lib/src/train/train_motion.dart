import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';

enum MotionKind { unknown, waiting, confirming, moving, approaching, stopped, atStation, offLine }

enum FixReject { mock, outsideIndia, tooOld, samePosition, jumpedTooFar }

extension FixRejectText on FixReject {
  String get text => switch (this) {
    FixReject.mock => 'mock location detected',
    FixReject.outsideIndia => 'position outside India',
    FixReject.tooOld => 'position was too old',
    FixReject.samePosition => 'same position as the last one',
    FixReject.jumpedTooFar => 'position jumped too far',
  };
}

class FixFilter {
  final double maxKmh;
  final Duration maxAge;
  final int reanchorAfter;
  FixFilter({this.maxKmh = 160, this.maxAge = const Duration(seconds: 60), this.reanchorAfter = 3});

  LatLng? _last;
  DateTime? _lastTime;
  LatLng? _jumpAt;
  int _jumps = 0;

  static bool inIndia(LatLng p) =>
      p.lat >= 6.5 && p.lat <= 35.5 && p.lng >= 68.0 && p.lng <= 97.5;

  void reset() {
    _last = null;
    _lastTime = null;
    _jumpAt = null;
    _jumps = 0;
  }

  FixReject? check(LatLng p, DateTime time, {bool mocked = false, DateTime? now}) {
    if (mocked) return FixReject.mock;
    if (!inIndia(p)) return FixReject.outsideIndia;
    if ((now ?? DateTime.now()).difference(time) > maxAge) return FixReject.tooOld;
    final last = _last, lastTime = _lastTime;
    if (last != null && lastTime != null) {
      if (last.lat == p.lat && last.lng == p.lng) return FixReject.samePosition;
      final seconds = time.difference(lastTime).inMilliseconds / 1000.0;
      final meters = haversineMeters(last, p);
      final tooFast = seconds <= 0 || meters / seconds * 3.6 > maxKmh;
      if (meters > 150 && tooFast) {
        // The same far spot several times in a row is a real move: re-anchor there.
        final lastJump = _jumpAt;
        final sameJump = lastJump != null && haversineMeters(lastJump, p) < 150;
        _jumps = sameJump ? _jumps + 1 : 1;
        _jumpAt = p;
        if (_jumps < reanchorAfter) return FixReject.jumpedTooFar;
      }
    }
    _last = p;
    _lastTime = time;
    _jumpAt = null;
    _jumps = 0;
    return null;
  }
}

class DwellDetector {
  final double stopKmh;
  final Duration settle;
  final double stationM;
  DwellDetector({this.stopKmh = 3, this.settle = const Duration(seconds: 8), this.stationM = 400});

  DateTime? _slowSince;

  DateTime? stoppedSince;

  void reset() {
    _slowSince = null;
    stoppedSince = null;
  }

  void update(DateTime t, double speedKmh) {
    if (speedKmh >= stopKmh) {
      _slowSince = null;
      stoppedSince = null;
      return;
    }
    _slowSince ??= t;
    if (stoppedSince == null && t.difference(_slowSince!) >= settle) {
      stoppedSince = _slowSince;
    }
  }

  bool get stopped => stoppedSince != null;
}

class MotionState {
  final MotionKind kind;
  final double speedKmh;
  final DateTime? stoppedSince;
  final String? station;
  final double crossTrackM;
  const MotionState(
    this.kind, {
    this.speedKmh = 0,
    this.stoppedSince,
    this.station,
    this.crossTrackM = 0,
  });

  String get label => switch (kind) {
    MotionKind.unknown => 'Checking your position',
    MotionKind.waiting => 'On the line, waiting to move',
    MotionKind.confirming => 'On the line, confirming direction',
    MotionKind.moving => 'Moving',
    MotionKind.approaching => station == null ? 'Approaching' : 'Approaching $station',
    MotionKind.stopped => 'Stopped',
    MotionKind.atStation => station == null ? 'Stopped at station' : 'Stopped at $station',
    MotionKind.offLine => _offLine(crossTrackM),
  };

  String get short => switch (kind) {
    MotionKind.unknown => 'Locating',
    MotionKind.waiting => 'Waiting',
    MotionKind.confirming => 'Confirming',
    MotionKind.moving => 'Moving',
    MotionKind.approaching => 'Approaching',
    MotionKind.stopped => 'Stopped',
    MotionKind.atStation => 'At station',
    MotionKind.offLine => 'Off the line',
  };

  static String _offLine(double m) => m >= 1000
      ? '${(m / 1000).toStringAsFixed(1)} km from the track'
      : '${m.round()} m from the track';

  static MotionState classify({
    required bool onRail,
    required bool directionKnown,
    required DwellDetector dwell,
    required double speedKmh,
    required double crossTrackM,
    RouteStop? nearest,
    double nearestM = double.infinity,
    RouteStop? next,
    double gapToNext = double.infinity,
    double approachM = 1500,
  }) {
    if (!onRail) {
      return MotionState(MotionKind.offLine, speedKmh: speedKmh, crossTrackM: crossTrackM);
    }
    if (dwell.stopped) {
      final at = nearestM <= dwell.stationM;
      return MotionState(
        at ? MotionKind.atStation : MotionKind.stopped,
        speedKmh: 0,
        stoppedSince: dwell.stoppedSince,
        station: at ? nearest?.station.en : null,
      );
    }
    if (speedKmh < dwell.stopKmh) {
      return MotionState(MotionKind.waiting, speedKmh: speedKmh);
    }
    if (!directionKnown) return MotionState(MotionKind.confirming, speedKmh: speedKmh);
    if (next != null && gapToNext <= approachM) {
      return MotionState(MotionKind.approaching, speedKmh: speedKmh, station: next.station.en);
    }
    return MotionState(MotionKind.moving, speedKmh: speedKmh);
  }
}

class TimetableCurve {
  final List<double> halts;
  final double vMaxKmh;
  final double accel; // m/s²
  final double brake; // m/s²
  final Duration dwell;
  TimetableCurve(
    this.halts, {
    this.vMaxKmh = 72,
    this.accel = 0.35,
    this.brake = 0.45,
    this.dwell = const Duration(seconds: 20),
  });

  /// Demo stop profile: terminal stations and mapped corridor stations.
  factory TimetableCurve.forRoute(RailRoute route, RailGraph graph, {double vMaxKmh = 72}) {
    final stops = route.stops;
    bool isHalt(int i) =>
        i == 0 || i == stops.length - 1 || stops[i].station.isStation || graph.degree(stops[i].station.id) >= 3;
    return TimetableCurve([
      for (var i = 0; i < stops.length; i++)
        if (isHalt(i)) stops[i].along,
    ], vMaxKmh: vMaxKmh);
  }

  int nextHaltIndex(double along) {
    for (var i = 0; i < halts.length; i++) {
      if (halts[i] > along + 0.5) return i;
    }
    return halts.length;
  }

  double speedAt(double along) {
    final i = nextHaltIndex(along);
    final prevHalt = i == 0 ? 0.0 : halts[i - 1];
    final nextHalt = i < halts.length ? halts[i] : double.infinity;
    final fromHalt = math.max(0.0, along - prevHalt);
    final toHalt = math.max(0.0, nextHalt - along);
    // v² = 2·a·d, in m/s; at least 2 m/s out of a halt so the train gets going.
    final accelLimit = math.max(2.0, math.sqrt(2 * accel * fromHalt));
    final brakeLimit = math.sqrt(2 * brake * toHalt);
    return math.min(vMaxKmh / 3.6, math.min(accelLimit, brakeLimit)) * 3.6;
  }

  double secondsBetween(double from, double to, {double step = 25}) {
    if (to <= from) return 0;
    var seconds = 0.0;
    for (var along = from; along < to; along += step) {
      final piece = math.min(step, to - along);
      final speedMs = math.max(0.5, speedAt(along + piece / 2) / 3.6);
      seconds += piece / speedMs;
    }
    final haltsBetween = halts.where((h) => h > from + 0.5 && h < to - 0.5).length;
    return seconds + haltsBetween * dwell.inSeconds;
  }
}
