import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/rail/rail_network.dart';
import 'package:train_tracking/src/tracking/location_source.dart';
import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/train/train_motion.dart';

final railGraphProvider = FutureProvider<RailGraph>(
  (ref) async => RailGraph.build(await RailNetwork.load()),
);

final trackingProvider = NotifierProvider.autoDispose<TrackingNotifier, TrackingState>(
  TrackingNotifier.new,
);

/// Every fix (demo or GPS) snaps onto [RailGraph], sticky to the active [RailRoute]; the
/// along-distance and rail heading then drive the camera, sprite frame and status sheet.
class TrackingNotifier extends Notifier<TrackingState> {
  static const tickSeconds = 0.04;
  static const snapLimitM = 3000.0; // max offset to count as "on this rail"
  // Keep the current route unless another edge is this much closer: stops the
  // route flipping between parallel tracks / shared stations on noisy fixes.
  static const stickyM = 25.0;
  static const demoTopKmh = 72.0;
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
  DateTime? _lastFixTime; // fix timestamp
  DateTime? _lastWall; // when we received it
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

  void setDrive(Drive d) {
    if (!state.ready) return;
    _reset(d);
    _publish();
  }

  /// Demo top speed as a multiple of [demoTopKmh]; acceleration and braking stay the same.
  void setSpeedFactor(double f) {
    _speedFactor = f.clamp(minSpeedFactor, maxSpeedFactor).toDouble();
    final r = _route;
    if (_drive == Drive.demo && r != null) _curve = _demoCurve(r);
    _publish();
  }

  /// Puts coach ক right behind the loco or at the rear. The demo still swaps it at each terminus.
  void setCoachKAtFront(bool atFront) {
    if (_consist.kAtFront == atFront) return;
    _consist = _consist.flipped();
    _layoutEpoch++;
    _publish();
  }

  TimetableCurve _demoCurve(RailRoute r) =>
      TimetableCurve.forRoute(r, _graph, vMaxKmh: demoTopKmh * _speedFactor);

  void _stop() {
    _tick?.cancel();
    _gpsSub?.cancel();
    _tick = null;
    _gpsSub = null;
  }

  void _reset(Drive d) {
    _stop();
    _gen++;
    _drive = d;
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

    switch (d) {
      case Drive.demo:
        final r = _route = _demoRoute(_graph);
        _along = r.length * 0.35;
        _curve = _demoCurve(r);
        _speedKmh = _curve!.speedAt(_along);
        _directionKnown = true;
        _status = 'Demo';
        final s = r.at(_along);
        _trainPos = s.pos;
        _bearing = s.bearing;
        _tick = Timer.periodic(const Duration(milliseconds: 40), (_) => advanceDemo());
      case Drive.gps:
        _route = null;
        _curve = null;
        _speedKmh = 0;
        _status = 'Waiting for GPS…';
        _tick = Timer.periodic(const Duration(milliseconds: 40), (_) => estimate());
        _startGps();
    }
  }

  RailRoute _demoRoute(RailGraph g) {
    final a = g.stationByCode('DA'), b = g.stationByCode('CG');
    final r = (a != null && b != null) ? g.route(a.id, b.id) : null;
    if (r != null) return r;
    final longest = g.edges.reduce((x, y) => x.length >= y.length ? x : y);
    return g.corridor(longest);
  }

  Future<void> _startGps() async {
    // The user may switch source (or leave) while a dialog is up: drop stale starts.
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
    final reject = _fixFilter.check(raw, time ?? now, mocked: mocked, now: now);
    if (reject == FixReject.samePosition) {
      // A phone at rest repeats the same fix: that is a live "not moving", not noise.
      _speedKmh = 0;
      _lastWall = now;
      _posUpdatedAt = now;
      _dwell.update(now, 0);
      _updateMotion();
      _publish();
      return;
    }
    if (reject != null) {
      _rejectNote = reject.text;
      _rejectAt = now;
      _publish();
      return;
    }
    double? travel;
    if (_lastRaw != null) {
      final moved = haversineMeters(_lastRaw!, raw);
      if (moved > 3) travel = bearingDeg(_lastRaw!, raw);
      if (_lastFixTime != null) {
        final dt = (time ?? now).difference(_lastFixTime!).inMilliseconds / 1000.0;
        final derived = dt > 0.2 ? moved / dt * 3.6 : null;
        // No reported speed, or a 0 that contradicts a move well beyond GPS jitter (mock /
        // emulator fixes report 0): use the speed implied by the move.
        final realMove = moved > math.max(15.0, 2 * (accuracyM ?? 10));
        if (derived != null && (speedKmh == null || (speedKmh < 1 && derived > 5 && realMove))) {
          speedKmh = derived;
        }
      }
    }

    final graphSnap = _graph.snap(raw, maxMeters: snapLimitM);
    var onRoute = _route?.project(raw);

    LatLng pos;
    if (graphSnap == null && (onRoute == null || onRoute.offset > snapLimitM)) {
      pos = raw;
      _bearing = travel ?? _bearing;
      _onRail = false;
      _crossTrackM = graphSnap?.offsetMeters ?? onRoute?.offset ?? snapLimitM;
      _status = 'Off rail (${snapLimitM.toStringAsFixed(0)}+ m)';
    } else {
      final stay =
          onRoute != null &&
          onRoute.offset <= snapLimitM &&
          (graphSnap == null || onRoute.offset <= graphSnap.offsetMeters + stickyM);
      if (!stay) {
        _route = _graph.corridor(graphSnap!.edge);
        onRoute = _route!.project(graphSnap.point);
        _directionKnown = false;
      }
      var p = onRoute!;
      // Orient the route with observed travel so "next station" and progress count forwards.
      if (travel != null && angleDiffDeg(p.bearing, travel).abs() > 100) {
        _route = _route!.reversed();
        _along = _route!.length - _along;
        p = _route!.project(raw)!;
        _layoutEpoch++;
      }
      if (travel != null) _directionKnown = true;
      _crossTrackM = p.offset;
      // Never step backwards onto a spot the estimate already passed: hold
      // there instead (small overshoot of the dead reckoning).
      final back = _along - p.along;
      _along = stay && _directionKnown && back > 0 && back < 80 ? _along : p.along;
      pos = _route!.at(_along).pos;
      // Rail bearing, not raw motion bearing: the sprite must sit on the rail.
      _bearing = p.bearing;
      _onRail = true;
      _status = 'GPS';
    }

    if (speedKmh != null) _speedKmh = speedKmh;
    _lastRaw = raw;
    _lastFixTime = time ?? now;
    _lastWall = now;
    _posUpdatedAt = now;
    _dwell.update(now, _speedKmh);
    _updateMotion();
    _trainPos = pos;
    _fixSeq++;
    _publish();
  }

  /// One demo step along the speed curve, dwelling at halts and running back at the end.
  void advanceDemo() {
    final curve = _curve, r = _route;
    if (curve == null || r == null) return;
    if (_dwellLeft > 0) {
      _dwellLeft -= tickSeconds;
      _speedKmh = 0;
      if (_dwellLeft <= 0 && _along >= r.length - 0.5) {
        // Arrived: run back. The loco runs round but the rake isn't turned, so coach ক swaps ends.
        _route = r.reversed();
        _consist = _consist.flipped();
        _layoutEpoch++;
        _along = 0;
        _curve = _demoCurve(_route!);
      }
    } else {
      final target = curve.speedAt(_along);
      _speedKmh += (target - _speedKmh) * 0.25;
      var next = _along + _speedKmh / 3.6 * tickSeconds;
      final i = curve.nextHaltIndex(_along);
      if (i < curve.halts.length && next >= curve.halts[i] - 0.5) {
        next = curve.halts[i];
        _dwellLeft = curve.dwell.inMilliseconds / 1000;
        _speedKmh = 0;
      }
      _along = math.min(next, r.length);
    }
    _dwell.update(_now(), _speedKmh);
    _updateMotion();
    final s = _route!.at(_along);
    _trainPos = s.pos;
    _bearing = s.bearing;
    _publish();
  }

  /// Between live fixes, dead-reckon along the rail at the last speed (up to 20 s).
  void estimate() {
    final r = _route, last = _lastWall;
    if (r == null || last == null || !_onRail) return;
    final now = _now();
    // A phone at rest may stop sending fixes: keep the stop timer running between them.
    if (_speedKmh < _dwell.stopKmh && !_dwell.stopped) {
      _dwell.update(now, _speedKmh);
      if (_dwell.stopped) {
        _updateMotion();
        _publish();
      }
    }
    final age = now.difference(last).inMilliseconds / 1000;
    if (!_directionKnown || age > 20 || _dwell.stopped || _speedKmh < 3) return;
    _along = math.min(r.length, _along + _speedKmh / 3.6 * tickSeconds);
    final s = r.at(_along);
    _trainPos = s.pos;
    _bearing = s.bearing;
    _publish();
  }

  (RouteStop?, double) _nearestStop() {
    final r = _route;
    if (r == null || r.stops.isEmpty) return (null, double.infinity);
    RouteStop? best;
    var bestD = double.infinity;
    for (final st in r.stops) {
      final d = (st.along - _along).abs();
      if (d < bestD) {
        bestD = d;
        best = st;
      }
    }
    return (best, bestD);
  }

  void _updateMotion() {
    final (near, nearM) = _nearestStop();
    final next = _route?.nextStop(_along);
    _motion = MotionState.classify(
      onRail: _onRail,
      directionKnown: _directionKnown,
      dwell: _dwell,
      speedKmh: _speedKmh,
      crossTrackM: _crossTrackM,
      nearest: near,
      nearestM: nearM,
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
