import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/rail/rail_network.dart';
import 'package:train_tracking/src/tracking/location_source.dart';
import 'package:train_tracking/src/tracking/tracking_notifier.dart';
import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_motion.dart';

// A straight line due east near New Delhi (0.05 deg ≈ 4.9 km): DA -- MID -- CG.
RailGraph _line() {
  Station st(int id, String code, double lng) => Station(id, code, code, code, LatLng(28.64, lng));
  return RailGraph.build(
    RailNetwork(
      [st(1, 'DA', 77.20), st(2, 'MID', 77.25), st(3, 'CG', 77.30)],
      [
        RailLine(1, const [LatLng(28.64, 77.20), LatLng(28.64, 77.30)]),
      ],
    ),
  );
}

class _FakeLocation implements LocationSource {
  String? problem;
  final fixesCtl = StreamController<Fix>.broadcast();

  @override
  Future<String?> prepare() async => problem;

  @override
  Stream<Fix> fixes() => fixesCtl.stream;

  void send(LatLng pos, DateTime time, {double? speedKmh}) =>
      fixesCtl.add((pos: pos, speedKmh: speedKmh, accuracyM: 5, time: time, mocked: false));
}

void main() {
  late ProviderContainer c;
  late _FakeLocation gps;
  var now = DateTime(2026, 1, 1, 12);

  Future<TrackingNotifier> start() async {
    gps = _FakeLocation();
    c = ProviderContainer(
      overrides: [
        railGraphProvider.overrideWith((ref) async => _line()),
        locationSourceProvider.overrideWithValue(gps),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    c.listen(trackingProvider, (_, _) {});
    await c.read(railGraphProvider.future);
    return c.read(trackingProvider.notifier);
  }

  TrackingState state() => c.read(trackingProvider);

  Future<TrackingNotifier> startGps() async {
    final n = await start();
    n.setDrive(Drive.gps);
    await pumpEventQueue();
    return n;
  }

  setUp(() => now = DateTime(2026, 1, 1, 12));
  tearDown(() => c.dispose());

  test('starts the demo once the graph loads', () async {
    await start();
    final s = state();
    expect(s.ready, isTrue);
    expect(s.drive, Drive.demo);
    expect(s.route!.origin.station.code, 'DA');
    expect(s.along, closeTo(s.route!.length * 0.35, 1));
    expect(s.trainPos, isNotNull);
  });

  test('demo ticks move the train forward', () async {
    final n = await start();
    final before = state().along;
    for (var i = 0; i < 50; i++) {
      n.advanceDemo();
    }
    expect(state().along, greaterThan(before));
  });

  test('demo speed factor raises the top speed and clamps to its range', () async {
    final n = await start();
    n.setSpeedFactor(2);
    expect(state().speedFactor, 2);
    expect(state().curve!.vMaxKmh, 144);
    for (var i = 0; i < 400; i++) {
      n.advanceDemo();
    }
    expect(state().speedKmh, greaterThan(72));
    n.setSpeedFactor(10);
    expect(state().speedFactor, TrackingNotifier.maxSpeedFactor);
    n.setDrive(Drive.gps);
    n.setDrive(Drive.demo);
    expect(state().curve!.vMaxKmh, 72 * TrackingNotifier.maxSpeedFactor);
  });

  test('coach A1 can be moved to the rear and back', () async {
    final n = await start();
    expect(state().consist.firstCoachAtFront, isTrue);
    final epoch = state().layoutEpoch;
    n.setFirstCoachAtFront(false);
    expect(state().consist.firstCoachAtFront, isFalse);
    expect(state().consist.vehicles.last.coachId, 'A1');
    expect(state().layoutEpoch, epoch + 1);
    n.setFirstCoachAtFront(false);
    expect(state().layoutEpoch, epoch + 1);
    n.setFirstCoachAtFront(true);
    expect(state().consist.vehicles[1].coachId, 'A1');
  });

  test('coach gap is clamped and survives flipping the rake', () async {
    final n = await start();
    expect(state().consist.gapUnits, Consist.defaultGapUnits);
    n.setGapUnits(0.8);
    expect(state().consist.gapUnits, 0.8);
    n.setGapUnits(99);
    expect(state().consist.gapUnits, Consist.maxGapUnits);
    n.setGapUnits(-1);
    expect(state().consist.gapUnits, Consist.minGapUnits);
    n.setGapUnits(0.5);
    n.setFirstCoachAtFront(false);
    expect(state().consist.gapUnits, 0.5);
  });

  test('GPS mode shows no train until the first fix', () async {
    await startGps();
    final s = state();
    expect(s.drive, Drive.gps);
    expect(s.route, isNull);
    expect(s.trainPos, isNull);
    expect(s.status, 'Waiting for GPS…');
  });

  test('a denied permission is reported', () async {
    final n = await start();
    gps.problem = 'Location permission denied';
    n.setDrive(Drive.gps);
    await pumpEventQueue();
    expect(state().status, 'Location permission denied');
  });

  test('fixes snap to the rail and set the direction of travel', () async {
    await startGps();
    gps.send(const LatLng(28.6403, 77.24), now);
    await pumpEventQueue();
    var s = state();
    expect(s.onRail, isTrue);
    expect(s.route, isNotNull);
    expect(s.status, 'GPS');
    expect(s.fixSeq, 1);
    expect(s.trainPos!.lat, closeTo(28.64, 1e-4));

    now = now.add(const Duration(seconds: 20));
    gps.send(const LatLng(28.64, 77.245), now); // ~490 m east in 20 s, no reported speed
    await pumpEventQueue();
    s = state();
    expect(s.speedKmh, closeTo(92, 3));
    expect(s.motion.kind, isNot(MotionKind.unknown));
    expect(s.route!.bearingAround(s.along), closeTo(90, 2));
  });

  test('the same fix repeated at rest becomes a stop at the station', () async {
    await startGps();
    const atMid = LatLng(28.64, 77.25);
    for (var i = 0; i <= 3; i++) {
      gps.send(atMid, now, speedKmh: 0);
      await pumpEventQueue();
      now = now.add(const Duration(seconds: 5));
    }
    expect(state().speedKmh, 0);
    expect(state().motion.kind, MotionKind.atStation);
  });

  test('a fix far from any rail shows the raw position', () async {
    await startGps();
    gps.send(const LatLng(28.74, 77.25), now); // ~11 km north of the line
    await pumpEventQueue();
    final s = state();
    expect(s.onRail, isFalse);
    expect(s.trainPos!.lat, 28.74);
  });

  test('switching source drops a GPS start still waiting on permission', () async {
    final n = await start();
    n.setDrive(Drive.gps);
    n.setDrive(Drive.demo);
    await pumpEventQueue();
    gps.send(const LatLng(28.64, 77.24), now);
    await pumpEventQueue();
    expect(state().drive, Drive.demo);
    expect(state().fixSeq, 0);
  });
}
