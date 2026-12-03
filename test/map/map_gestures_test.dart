import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;

import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/map/map_gestures.dart';

void main() {
  Future<({List<double> zooms, List<Offset> pans, double Function() zoom})> pump(
    WidgetTester tester, {
    Widget child = const SizedBox.expand(),
  }) async {
    var zoom = 17.0;
    final zooms = <double>[], pans = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => MapGestures(
            zoom: zoom,
            onZoom: (z) => setState(() {
              zoom = z;
              zooms.add(z);
            }),
            onPan: pans.add,
            child: child,
          ),
        ),
      ),
    );
    return (zooms: zooms, pans: pans, zoom: () => zoom);
  }

  Future<void> pinch(WidgetTester tester, double from, double to) async {
    final c = tester.getCenter(find.byType(MapGestures));
    final a = await tester.startGesture(c - Offset(from / 2, 0), pointer: 1);
    final b = await tester.startGesture(c + Offset(from / 2, 0), pointer: 2);
    await tester.pump();
    const steps = 10;
    final step = (to - from) / 2 / steps;
    for (var i = 0; i < steps; i++) {
      await a.moveBy(Offset(-step, 0));
      await b.moveBy(Offset(step, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
  }

  testWidgets('two-finger spread zooms in', (tester) async {
    final r = await pump(tester);
    await pinch(tester, 100, 200);
    // The recognizer eats its touch slop before accepting, so the measured
    // scale is a bit under 2x: expect clearly more than half a level.
    expect(r.zoom(), inInclusiveRange(17.4, 18.0));
    expect(r.zooms.length, greaterThan(3));
  });

  testWidgets('pinch still works over a child with its own scale recognizer', (tester) async {
    // flutter_map registers a ScaleGestureRecognizer even with
    // InteractiveFlag.none; deeper in the tree, it would win the arena and
    // swallow the pinch.
    final r = await pump(
      tester,
      child: GestureDetector(onScaleUpdate: (_) {}, child: const SizedBox.expand()),
    );
    await pinch(tester, 100, 200);
    expect(r.zoom(), greaterThan(17.4));
  });

  testWidgets('pinch works over the real (non-interactive) FlutterMap', (tester) async {
    final r = await pump(
      tester,
      child: FlutterMap(
        options: const MapOptions(
          initialCenter: ll.LatLng(23.9, 90.4),
          initialZoom: 17,
          interactionOptions: InteractionOptions(flags: InteractiveFlag.none),
        ),
        children: const [],
      ),
    );
    await pinch(tester, 100, 200);
    expect(r.zoom(), greaterThan(17.4));
  });

  testWidgets('two-finger pinch zooms out', (tester) async {
    final r = await pump(tester);
    await pinch(tester, 200, 100);
    expect(r.zoom(), inInclusiveRange(16.0, 16.6));
  });

  testWidgets('zoom is clamped to 14..19', (tester) async {
    final r = await pump(tester);
    await pinch(tester, 40, 400); // 10x would be +3.3
    expect(r.zoom(), 19);
  });

  testWidgets('double-tap zooms in one level', (tester) async {
    final r = await pump(tester);
    final c = tester.getCenter(find.byType(MapGestures));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(c);
    await tester.pumpAndSettle();
    expect(r.zoom(), 18);
  });

  testWidgets('one-finger drag pans without zooming', (tester) async {
    final r = await pump(tester);
    await tester.drag(find.byType(MapGestures), const Offset(-120, 40));
    await tester.pumpAndSettle();
    expect(r.zoom(), 17);
    final total = r.pans.fold(Offset.zero, (a, b) => a + b);
    expect(total.dx, lessThan(-60));
    expect(total.dy, greaterThan(10));
  });

  Future<List<double>> twist(WidgetTester tester, double deg) async {
    final rots = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapGestures(
          zoom: 17,
          onZoom: (_) {},
          onPan: (_) {},
          onRotate: rots.add,
          child: const SizedBox.expand(),
        ),
      ),
    );
    final c = tester.getCenter(find.byType(MapGestures));
    const r = 80.0;
    Offset at(double a, double sign) => c + Offset(math.cos(a), math.sin(a)) * r * sign;
    final a = await tester.startGesture(at(0, 1), pointer: 1);
    final b = await tester.startGesture(at(0, -1), pointer: 2);
    await tester.pump();
    const steps = 20;
    for (var i = 1; i <= steps; i++) {
      final ang = deg * math.pi / 180 * i / steps;
      await a.moveTo(at(ang, 1));
      await b.moveTo(at(ang, -1));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    return rots;
  }

  testWidgets('two-finger twist rotates after the slop', (tester) async {
    final rots = await twist(tester, 60);
    final total = rots.fold(0.0, (a, b) => a + b);
    // Clockwise twist reports positive degrees. The recognizer's own touch
    // slop and our 12 deg rotate slop are not reported.
    expect(total, greaterThan(25));
    expect(total, lessThan(50));
    expect(rots.length, greaterThan(3));
  });

  testWidgets('a small twist during a pinch does not rotate', (tester) async {
    final rots = await twist(tester, 8);
    expect(rots, isEmpty);
  });

  test('camera rotation helpers', () {
    final up = rotateOffset(const Offset(1, 0), -90);
    expect(up.dx, closeTo(0, 1e-9));
    expect(up.dy, closeTo(-1, 1e-9));
    final g = rotateOffset(up, 90);
    expect(g.dx, closeTo(1, 1e-9));
    expect(approachAngle(350, 10, 0.5), closeTo(0, 1e-9));
    expect(approachAngle(10, 350, 1), closeTo(350, 1e-9));
  });
}
