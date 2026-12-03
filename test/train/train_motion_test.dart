import 'package:flutter_test/flutter_test.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/train/train_motion.dart';

void main() {
  final t0 = DateTime(2026, 12, 2, 10);
  const dhaka = LatLng(23.73, 90.42);

  group('FixFilter', () {
    test('drops mock, foreign, stale, repeated and impossible fixes', () {
      final f = FixFilter();
      expect(f.check(dhaka, t0, mocked: true, now: t0), FixReject.mock);
      expect(f.check(const LatLng(28.6, 77.2), t0, now: t0), FixReject.outsideBangladesh);
      expect(f.check(dhaka, t0, now: t0.add(const Duration(minutes: 5))), FixReject.tooOld);

      expect(f.check(dhaka, t0, now: t0), isNull);
      final t1 = t0.add(const Duration(seconds: 5));
      expect(f.check(dhaka, t1, now: t1), FixReject.samePosition);
      // 2 km in 5 s = 1440 km/h.
      expect(f.check(const LatLng(23.748, 90.42), t1, now: t1), FixReject.jumpedTooFar);
      expect(f.check(const LatLng(23.7309, 90.42), t1, now: t1), isNull);
    });
  });

  test('FixFilter re-anchors after consistent jumps (the reference was the outlier)', () {
    final f = FixFilter();
    const outlier = LatLng(23.78, 90.42); // ~5.5 km north of the real spot
    expect(f.check(outlier, t0, now: t0), isNull);
    DateTime t(int s) => t0.add(Duration(seconds: s));
    expect(f.check(const LatLng(23.7300, 90.42), t(1), now: t(1)), FixReject.jumpedTooFar);
    expect(f.check(const LatLng(23.7303, 90.42), t(2), now: t(2)), FixReject.jumpedTooFar);
    expect(f.check(const LatLng(23.7306, 90.42), t(3), now: t(3)), isNull);
    expect(f.check(const LatLng(23.7309, 90.42), t(4), now: t(4)), isNull);
  });

  test('FixFilter: scattered jumps never re-anchor', () {
    final f = FixFilter();
    expect(f.check(dhaka, t0, now: t0), isNull);
    DateTime t(int s) => t0.add(Duration(seconds: s));
    expect(f.check(const LatLng(23.78, 90.42), t(1), now: t(1)), FixReject.jumpedTooFar);
    expect(f.check(const LatLng(23.68, 90.42), t(2), now: t(2)), FixReject.jumpedTooFar);
    expect(f.check(const LatLng(23.78, 90.50), t(3), now: t(3)), FixReject.jumpedTooFar);
  });

  group('DwellDetector', () {
    test('needs to stay slow before it calls a stop', () {
      final d = DwellDetector(settle: const Duration(seconds: 8));
      d.update(t0, 50);
      expect(d.stopped, isFalse);
      d.update(t0.add(const Duration(seconds: 1)), 1);
      d.update(t0.add(const Duration(seconds: 5)), 0);
      expect(d.stopped, isFalse);
      d.update(t0.add(const Duration(seconds: 10)), 0);
      expect(d.stopped, isTrue);
      expect(d.stoppedSince, t0.add(const Duration(seconds: 1)));
      d.update(t0.add(const Duration(seconds: 12)), 20);
      expect(d.stopped, isFalse);
    });
  });

  group('MotionState.classify', () {
    test('off line, waiting, confirming, moving', () {
      final d = DwellDetector();
      MotionState c({bool onRail = true, bool dir = true, double v = 50, double x = 0}) =>
          MotionState.classify(
            onRail: onRail,
            directionKnown: dir,
            dwell: d,
            speedKmh: v,
            crossTrackM: x,
          );
      expect(c(onRail: false, x: 420).kind, MotionKind.offLine);
      expect(c(onRail: false, x: 420).label, '420 m from the track');
      expect(c(onRail: false, x: 2400).label, '2.4 km from the track');
      expect(c(v: 1).kind, MotionKind.waiting);
      expect(c(dir: false).kind, MotionKind.confirming);
      expect(c().kind, MotionKind.moving);
    });
  });

  group('TimetableCurve', () {
    final c = TimetableCurve([0, 10000, 20000], vMaxKmh: 72, accel: 0.35, brake: 0.45);

    test('pulls away, cruises, brakes into a halt', () {
      expect(c.speedAt(0), closeTo(2 * 3.6, 0.01));
      expect(c.speedAt(5000), closeTo(72, 0.01));
      expect(c.speedAt(9990), lessThan(12));
      expect(c.speedAt(9800), lessThan(c.speedAt(9600)));
      expect(c.nextHaltIndex(10000), 2);
    });

    test('ETA adds running time and dwell', () {
      final run = c.secondsBetween(0, 20000);
      // 20 km at ≤ 20 m/s is at least 1000 s, plus one 20 s dwell.
      expect(run, greaterThan(1020));
      expect(run, lessThan(1400));
      expect(c.secondsBetween(5000, 5000), 0);
    });
  });
}
