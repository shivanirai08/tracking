import 'dart:math' as math;

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';

enum MotionKind { unknown, waiting, confirming, moving, approaching, stopped, atStation, offLine }

enum FixReject { mock, outsideBangladesh, tooOld, samePosition, jumpedTooFar }

extension FixRejectText on FixReject {
  String get text => switch (this) {
    FixReject.mock => 'mock location detected',
    FixReject.outsideBangladesh => 'position outside Bangladesh',
    FixReject.tooOld => 'position was too old',
    FixReject.samePosition => 'same position as the last one',
    FixReject.jumpedTooFar => 'position jumped too far',
  };
}

/// Only accepted fixes become the reference for the next check, except that [reanchorAfter]
/// consecutive "jumps" that agree with each other mean the reference was the outlier.
class FixFilter {
  /// Fastest believable train in km/h (BR tops out near 100; the margin absorbs GPS noise).
  final double maxKmh;
  final Duration maxAge;
  final int reanchorAfter;
  FixFilter({this.maxKmh = 160, this.maxAge = const Duration(seconds: 60), this.reanchorAfter = 3});

  LatLng? _last;
  DateTime? _lastTime;
  LatLng? _jumpAt;
  int _jumps = 0;

  static bool inBangladesh(LatLng p) =>
      p.lat >= 20.3 && p.lat <= 26.8 && p.lng >= 87.9 && p.lng <= 92.8;

  void reset() {
    _last = null;
    _lastTime = null;
    _jumpAt = null;
    _jumps = 0;
  }

  /// null = accept (and remember it); otherwise why it was dropped.
  FixReject? check(LatLng p, DateTime time, {bool mocked = false, DateTime? now}) {
    if (mocked) return FixReject.mock;
    if (!inBangladesh(p)) return FixReject.outsideBangladesh;
    if ((now ?? DateTime.now()).difference(time) > maxAge) return FixReject.tooOld;
    final last = _last, lastTime = _lastTime;
    if (last != null && lastTime != null) {
      if (last.lat == p.lat && last.lng == p.lng) return FixReject.samePosition;
      final dt = time.difference(lastTime).inMilliseconds / 1000.0;
      final d = haversineMeters(last, p);
      if (d > 150 && (dt <= 0 || d / dt * 3.6 > maxKmh)) {
        final at = _jumpAt;
        _jumps = at != null && haversineMeters(at, p) < 150 ? _jumps + 1 : 1;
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

/// Speed must stay under [stopKmh] for [settle] to count as a stop (trains crawl through
/// yards); a stop within [stationM] of a station is "at station".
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

/// Demo speed profile (trapezoid): v(s) = min(vMax, √(2·a·s_from_halt), √(2·b·s_to_halt)).
class TimetableCurve {
  final List<double> halts; // along-route metres, ascending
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

  /// Halts = origin, junction stops (graph degree ≥ 3) and destination.
  factory TimetableCurve.forRoute(RailRoute r, RailGraph g, {double vMaxKmh = 72}) {
    final halts = <double>[
      for (var i = 0; i < r.stops.length; i++)
        if (i == 0 || i == r.stops.length - 1 || g.degree(r.stops[i].station.id) >= 3)
          r.stops[i].along,
    ];
    return TimetableCurve(halts, vMaxKmh: vMaxKmh);
  }

  int nextHaltIndex(double along) {
    for (var i = 0; i < halts.length; i++) {
      if (halts[i] > along + 0.5) return i;
    }
    return halts.length;
  }

  /// Target speed (km/h) at [along].
  double speedAt(double along) {
    final i = nextHaltIndex(along);
    final prev = i == 0 ? 0.0 : halts[i - 1];
    final next = i < halts.length ? halts[i] : double.infinity;
    final vMax = vMaxKmh / 3.6;
    final fromHalt = math.max(0.0, along - prev);
    final toHalt = math.max(0.0, next - along);
    // Floor of 2 m/s out of a halt so the train actually starts moving.
    final up = math.max(2.0, math.sqrt(2 * accel * fromHalt));
    final down = math.sqrt(2 * brake * toHalt);
    return math.min(vMax, math.min(up, down)) * 3.6;
  }

  double secondsBetween(double from, double to, {double step = 25}) {
    if (to <= from) return 0;
    var t = 0.0;
    for (var a = from; a < to; a += step) {
      final ds = math.min(step, to - a);
      t += ds / math.max(0.5, speedAt(a + ds / 2) / 3.6);
    }
    for (final h in halts) {
      if (h > from + 0.5 && h < to - 0.5) t += dwell.inSeconds;
    }
    return t;
  }
}
