import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/tracking/location_source.dart';
import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_motion.dart';

final railGraphProvider = FutureProvider<RailGraph>((ref) async => RailGraph.loadGraph());

final trackingProvider = NotifierProvider.autoDispose<TrackingNotifier, TrackingState>(
  TrackingNotifier.new,
);

class TrackingNotifier extends Notifier<TrackingState> {
  static const tickSeconds = 0.04;
  static const _tickInterval = Duration(milliseconds: 40);
  static const _newDelhiCode = 'NDLS', _mathuraCode = 'MTJ', _agraCanttCode = 'AGC';
  static const snapLimitM = 3000.0;
  static const stickyM = 25.0;
  static const demoTopKmh = 130.0;
  static const minSpeedFactor = 0.5, maxSpeedFactor = 5.0;

  late RailGraph _graph;
  late DateTime Function() _now;
  Timer? _tick;
  StreamSubscription<Fix>? _gpsSub;

  Drive _drive = Drive.demo;
  int _gen = 0;
  int _layoutEpoch = 0;
  int _fixSeq = 0;
  String _status = '';

  RailRoute? _route;
  double _along = 0;
  double _bearing = 0;
  double _speedKmh = 0;
  bool _onRail = true;
  LatLng? _trainPos;
  var _consist = TrackingState.defaultConsist;

  final _fixFilter = FixFilter();
  final _dwell = DwellDetector();
  TimetableCurve? _curve;
  double _dwellLeft = 0;
  double _speedFactor = 1;
  MotionState _motion = const MotionState(MotionKind.unknown);
  bool _directionKnown = false;
  double _crossTrackM = 0;

  LatLng? _lastRaw;
  DateTime? _lastFixTime;
  DateTime? _lastWall;
  DateTime? _posUpdatedAt;
  String? _rejectNote;
  DateTime? _rejectAt;

  @override
  TrackingState build() {
    ref.onDispose(_stop);
    _now = ref.watch(clockProvider);
    return ref
        .watch(railGraphProvider)
        .when(
          data: (g) {
            _graph = g;
            _reset(Drive.demo);
            return _snapshot();
          },
          loading: () => TrackingState.message('Loading…'),
          error: (e, _) => TrackingState.message('Could not load map data: $e'),
        );
  }

  void setDrive(Drive drive) {
    if (!state.ready) return;
    _reset(drive);
    _publish();
  }

  void setSpeedFactor(double factor) {
    _speedFactor = factor.clamp(minSpeedFactor, maxSpeedFactor).toDouble();
    final route = _route;
    if (_drive == Drive.demo && route != null) _curve = _demoCurve(route);
    _publish();
  }

  void setFirstCoachAtFront(bool atFront) {
    if (_consist.firstCoachAtFront == atFront) return;
    _consist = _consist.flipped();
    _layoutEpoch++;
    _publish();
  }

  void setGapUnits(double units) {
    final gap = units.clamp(Consist.minGapUnits, Consist.maxGapUnits).toDouble();
    if (gap == _consist.gapUnits) return;
    _consist = _consist.withGap(gap);
    _publish();
  }

  TimetableCurve _demoCurve(RailRoute route) =>
      TimetableCurve.forRoute(route, _graph, vMaxKmh: demoTopKmh * _speedFactor);

  void _stop() {
    _tick?.cancel();
    _gpsSub?.cancel();
    _tick = null;
    _gpsSub = null;
  }

  void _reset(Drive drive) {
    _stop();
    _gen++;
    _drive = drive;
    _lastRaw = null;
    _lastFixTime = null;
    _lastWall = null;
    _trainPos = null;
    _onRail = true;
    _fixFilter.reset();
    _dwell.reset();
    _directionKnown = false;
    _dwellLeft = 0;
    _posUpdatedAt = null;
    _rejectNote = null;
    _motion = const MotionState(MotionKind.unknown);

    switch (drive) {
      case Drive.demo:
        final route = _route = _demoRoute();
        _along = route.length * 0.35;
        _curve = _demoCurve(route);
        _speedKmh = _curve!.speedAt(_along);
        _directionKnown = true;
        _status = 'Loading…';
        _placeTrain();
        _tick = Timer.periodic(_tickInterval, (_) => advanceDemo());
      case Drive.gps:
        _route = null;
        _curve = null;
        _speedKmh = 0;
        _status = 'Waiting for GPS…';
        _tick = Timer.periodic(_tickInterval, (_) => estimate());
        _startGps();
    }
  }

  RailRoute _demoRoute() {
    final from = _graph.stationByCode(_newDelhiCode);
    final via = _graph.stationByCode(_mathuraCode);
    final to = _graph.stationByCode(_agraCanttCode);
    final route = (from != null && via != null && to != null)
        ? _graph.routeVia([from.id, via.id, to.id])
        : null;
    if (route != null) return route;
    final longest = _graph.edges.reduce((x, y) => x.length >= y.length ? x : y);
    return _graph.corridor(longest);
  }

  void _placeTrain() {
    final at = _route!.at(_along);
    _trainPos = at.pos;
    _bearing = at.bearing;
  }

  Future<void> _startGps() async {
    final gen = _gen;
    bool stale() => !ref.mounted || gen != _gen;
    final source = ref.read(locationSourceProvider);
    final problem = await source.prepare();
    if (stale()) return;
    if (problem != null) {
      _status = problem;
      _publish();
      return;
    }
    _gpsSub = source.fixes().listen(
      (f) => applyFix(
        f.pos,
        speedKmh: f.speedKmh,
        accuracyM: f.accuracyM,
        time: f.time,
        mocked: f.mocked,
      ),
      onError: (Object e) {
        _status = 'GPS error: $e';
        _publish();
      },
    );
  }

  void applyFix(
    LatLng raw, {
    double? speedKmh,
    double? accuracyM,
    DateTime? time,
    bool mocked = false,
  }) {
    final now = _now();
    final fixTime = time ?? now;
    final reject = _fixFilter.check(raw, fixTime, mocked: mocked, now: now);
    if (reject == FixReject.samePosition) return _holdStill(now);
    if (reject != null) {
      _rejectNote = reject.text;
      _rejectAt = now;
      _publish();
      return;
    }

    final travel = _travelBearing(raw);
    final speed = _speedForFix(raw, fixTime, speedKmh, accuracyM);
    final pos = _placeFix(raw, travel);

    if (speed != null) _speedKmh = speed;
    _lastRaw = raw;
    _lastFixTime = fixTime;
    _lastWall = now;
    _posUpdatedAt = now;
    _dwell.update(now, _speedKmh);
    _updateMotion();
    _trainPos = pos;
    _fixSeq++;
    _publish();
  }

  // A phone at rest repeats the same fix: a live "not moving", not noise.
  void _holdStill(DateTime now) {
    _speedKmh = 0;
    _lastWall = now;
    _posUpdatedAt = now;
    _dwell.update(now, 0);
    _updateMotion();
    _publish();
  }

  double? _travelBearing(LatLng raw) {
    final last = _lastRaw;
    if (last == null || haversineMeters(last, raw) <= 3) return null;
    return bearingDeg(last, raw);
  }

  double? _speedForFix(LatLng raw, DateTime fixTime, double? reported, double? accuracyM) {
    final last = _lastRaw, lastTime = _lastFixTime;
    if (last == null || lastTime == null) return reported;
    final moved = haversineMeters(last, raw);
    final seconds = fixTime.difference(lastTime).inMilliseconds / 1000.0;
    if (seconds <= 0.2) return reported;
    final derived = moved / seconds * 3.6;
    // Mock/emulator fixes report 0: use the speed implied by the move.
    final realMove = moved > math.max(15.0, 2 * (accuracyM ?? 10));
    final reportedIsWrong = reported != null && reported < 1 && derived > 5 && realMove;
    return reported == null || reportedIsWrong ? derived : reported;
  }

  LatLng _placeFix(LatLng raw, double? travel) {
    final graphSnap = _graph.snap(raw, maxMeters: snapLimitM);
    var onRoute = _route?.project(raw);
    final routeInRange = onRoute != null && onRoute.offset <= snapLimitM;

    if (graphSnap == null && !routeInRange) {
      _bearing = travel ?? _bearing;
      _onRail = false;
      _crossTrackM = onRoute?.offset ?? snapLimitM;
      _status = 'Off rail (${snapLimitM.toStringAsFixed(0)}+ m)';
      return raw;
    }

    final keepRoute =
        routeInRange && (graphSnap == null || onRoute.offset <= graphSnap.offsetMeters + stickyM);
    if (!keepRoute) {
      _route = _graph.corridor(graphSnap!.edge);
      onRoute = _route!.project(graphSnap.point);
      _directionKnown = false;
    }
    var snapped = onRoute!;
    if (travel != null && angleDiffDeg(snapped.bearing, travel).abs() > 100) {
      _route = _route!.reversed();
      _along = _route!.length - _along;
      snapped = _route!.project(raw)!;
      _layoutEpoch++;
    }
    if (travel != null) _directionKnown = true;
    _crossTrackM = snapped.offset;
    // Never step back onto a spot the dead reckoning already passed: hold there.
    final stepBack = _along - snapped.along;
    final hold = keepRoute && _directionKnown && stepBack > 0 && stepBack < 80;
    if (!hold) _along = snapped.along;
    _bearing = snapped.bearing;
    _onRail = true;
    _status = 'GPS';
    return _route!.at(_along).pos;
  }

  void advanceDemo() {
    final curve = _curve, route = _route;
    if (curve == null || route == null) return;
    if (_dwellLeft > 0) {
      _dwellTick(route);
    } else {
      _runTick(curve, route);
    }
    _dwell.update(_now(), _speedKmh);
    _updateMotion();
    _placeTrain();
    _publish();
  }

  void _dwellTick(RailRoute route) {
    _dwellLeft -= tickSeconds;
    _speedKmh = 0;
    final atTerminus = _along >= route.length - 0.5;
    if (_dwellLeft <= 0 && atTerminus) {
      // Run back. The loco runs round but the rake isn't turned, so coach A1 swaps ends.
      _route = route.reversed();
      _consist = _consist.flipped();
      _layoutEpoch++;
      _along = 0;
      _curve = _demoCurve(_route!);
    }
  }

  void _runTick(TimetableCurve curve, RailRoute route) {
    _speedKmh += (curve.speedAt(_along) - _speedKmh) * 0.25;
    var next = _along + _speedKmh / 3.6 * tickSeconds;
    final haltIndex = curve.nextHaltIndex(_along);
    if (haltIndex < curve.halts.length && next >= curve.halts[haltIndex] - 0.5) {
      next = curve.halts[haltIndex];
      _dwellLeft = curve.dwell.inMilliseconds / 1000;
      _speedKmh = 0;
    }
    _along = math.min(next, route.length);
  }

  void estimate() {
    final route = _route, lastWall = _lastWall;
    if (route == null || lastWall == null || !_onRail) return;
    final now = _now();
    // A phone at rest may stop sending fixes: keep the stop timer running between them.
    if (_speedKmh < _dwell.stopKmh && !_dwell.stopped) {
      _dwell.update(now, _speedKmh);
      if (_dwell.stopped) {
        _updateMotion();
        _publish();
      }
    }
    final secondsSinceFix = now.difference(lastWall).inMilliseconds / 1000;
    if (!_directionKnown || secondsSinceFix > 20 || _dwell.stopped || _speedKmh < 3) return;
    _along = math.min(route.length, _along + _speedKmh / 3.6 * tickSeconds);
    _placeTrain();
    _publish();
  }

  (RouteStop?, double) _nearestStop() {
    final route = _route;
    if (route == null || route.stops.isEmpty) return (null, double.infinity);
    RouteStop? best;
    var bestGap = double.infinity;
    for (final stop in route.stops) {
      final gap = (stop.along - _along).abs();
      if (gap < bestGap) {
        bestGap = gap;
        best = stop;
      }
    }
    return (best, bestGap);
  }

  void _updateMotion() {
    final (nearest, nearestM) = _nearestStop();
    final next = _route?.nextStop(_along);
    _motion = MotionState.classify(
      onRail: _onRail,
      directionKnown: _directionKnown,
      dwell: _dwell,
      speedKmh: _speedKmh,
      crossTrackM: _crossTrackM,
      nearest: nearest,
      nearestM: nearestM,
      next: next,
      gapToNext: next == null ? double.infinity : next.along - _along,
    );
  }

  void _publish() {
    if (ref.mounted) state = _snapshot();
  }

  TrackingState _snapshot() => TrackingState(
    ready: true,
    drive: _drive,
    gen: _gen,
    layoutEpoch: _layoutEpoch,
    fixSeq: _fixSeq,
    status: _status,
    route: _route,
    along: _along,
    bearing: _bearing,
    speedKmh: _speedKmh,
    onRail: _onRail,
    trainPos: _trainPos,
    consist: _consist,
    motion: _motion,
    curve: _curve,
    dwellLeft: _dwellLeft,
    speedFactor: _speedFactor,
    lastFixAt: _lastWall,
    posUpdatedAt: _posUpdatedAt,
    rejectNote: _rejectNote,
    rejectAt: _rejectAt,
  );
}
