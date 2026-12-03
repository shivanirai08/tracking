import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' as ll;

import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/tracking/tracking_notifier.dart';
import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/ui/widgets/status_sheet.dart';
import 'package:train_tracking/src/ui/widgets/map_controls.dart';
import 'package:train_tracking/src/ui/widgets/map_overlays.dart';
import 'package:train_tracking/src/ui/widgets/settings_panel.dart';
import 'package:train_tracking/src/map/map_gestures.dart';
import 'package:train_tracking/src/map/track_bed.dart';
import 'package:train_tracking/src/map/tilt_view.dart';
import 'package:train_tracking/src/map/track_styles.dart';
import 'package:train_tracking/src/train/train_atlas.dart';
import 'package:train_tracking/src/train/train_motion.dart';
import 'package:train_tracking/src/train/train_sprite.dart';

typedef MapAssets = ({Map<CarKind, TrainAtlas> atlases, ui.Image gravel});

final mapAssetsProvider = FutureProvider<MapAssets>((ref) async {
  final atlases = {
    for (final k in CarKind.values)
      k: await TrainAtlas.load(
        png: 'assets/train/train_${k.name}.png',
        meta: 'assets/train/train_${k.name}.json',
      ),
  };
  return (atlases: atlases, gravel: await GravelTexture.build());
});

/// Draws [trackingProvider] on a tilted map: camera follow/fly, gestures, sprites and overlays.
class LiveMapScreen extends ConsumerStatefulWidget {
  const LiveMapScreen({super.key});
  @override
  ConsumerState<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends ConsumerState<LiveMapScreen> with SingleTickerProviderStateMixin {
  static const _satUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
  static const _mapUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const _labelsUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}';

  final _map = MapController();
  bool _mapReady = false;
  LatLng? _center;
  final Map<int, int> _carFrames = {}; // last frame per car index (hysteresis)

  final _scaffold = GlobalKey<ScaffoldState>();
  bool _is3d = true;
  bool _satellite = true;
  bool _stationNames = true;
  bool _coachPin = true;
  bool _panelOpen = false;
  static const _followZoom = 17.0;
  double _zoom = _followZoom;
  // Parked camera position when not following (null = following).
  LatLng? _camFix;
  // Track shows ~31° right of screen-up; the tilt widens sideways angles (screen tan ≈ 1.36 ×
  // ground tan), so the ground offset is ~25°.
  static const _camHeadingOffset = 25.0;
  // Ground direction pointing screen-up. flutter_map's rotation is clockwise map -> screen, so
  // we pass rotation = -_camBearing and ground heading T shows at T - _camBearing.
  double _camBearing = 0;
  bool get _following => _camFix == null;
  // Raster label tiles are upright only while the camera faces roughly north.
  bool get _labelsUpright {
    final b = approachAngle(0, _camBearing, 1);
    return b <= 90 || b >= 270;
  }

  late final AnimationController _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..addListener(_onFly);
  double _flyZoom0 = 0, _flyZoom1 = 0, _flyBearing0 = 0;
  double? _flyBearing1;
  LatLng _flyFrom = const LatLng(0, 0);
  bool _flyHome = false;
  bool get _flyingHome => _fly.isAnimating && _flyHome;

  TrackingState get _t => ref.read(trackingProvider);

  @override
  void dispose() {
    _fly.dispose();
    super.dispose();
  }

  void _onTracking(TrackingState? prev, TrackingState next) {
    if (prev?.layoutEpoch != next.layoutEpoch || prev?.gen != next.gen) _carFrames.clear();
    if (prev?.gen != next.gen) {
      _recenter();
      return;
    }
    final pos = next.trainPos;
    if (pos == null || !_following || _fly.isAnimating) return;
    // Live fixes arrive every 1-4 s, so turn most of the way; ticks ease in over ~2 s.
    if (next.onRail && next.route != null) _aimCamera(prev?.fixSeq != next.fixSeq ? 0.7 : 0.03);
    _moveTo(pos);
  }

  /// [ease] = fraction of the way the camera bearing moves toward its target (1 = snap).
  void _recenter({double ease = 1}) {
    if (_camFix != null) {
      _moveTo(_camFix!);
      return;
    }
    final pos = _t.trainPos;
    if (pos == null) return;
    if (_t.route != null && _t.onRail) _aimCamera(ease);
    _moveTo(pos);
  }

  void _aimCamera(double ease) {
    _camBearing = approachAngle(_camBearing, _aimBearing, ease);
  }

  // Long chord (±400 m): the camera turns with the line, not every kink.
  double get _aimBearing => _t.route!.bearingAround(_t.along, span: 400) - _camHeadingOffset;

  void _moveTo(LatLng c) {
    _center = c;
    if (_mapReady) _map.moveAndRotate(ll.LatLng(c.lat, c.lng), _zoom, -_camBearing);
  }

  void _detach() {
    if (_fly.isAnimating) _fly.stop();
    _camFix ??= _center;
  }

  void _zoomBy(double d) {
    final base = _fly.isAnimating && !_flyHome ? _flyZoom1 : _zoom;
    _detach();
    _flyTo((base + d).clamp(14.0, 19.0), home: false);
  }

  void _follow() => _flyTo(_followZoom, home: true);

  void _flyTo(double zoom, {required bool home, double? bearing}) {
    final from = _center;
    if (from == null) return;
    _flyHome = home;
    _flyBearing1 = bearing;
    _flyFrom = from;
    _flyBearing0 = _camBearing;
    _flyZoom0 = _zoom;
    _flyZoom1 = zoom;
    final train = _t.trainPos;
    final metres = home && train != null ? haversineMeters(from, train) : 0.0;
    final ms = (350 + metres * 0.6 + (zoom - _zoom).abs() * 150).clamp(350, 900);
    _fly.duration = Duration(milliseconds: ms.round());
    _fly.forward(from: 0);
  }

  void _onFly() {
    final done = _fly.isCompleted;
    final t = done ? 1.0 : Curves.easeInOutCubic.transform(_fly.value);
    _zoom = _flyZoom0 + (_flyZoom1 - _flyZoom0) * t;
    final to = _t.trainPos;
    if (_flyHome && to != null) {
      final c = LatLng(
        _flyFrom.lat + (to.lat - _flyFrom.lat) * t,
        _flyFrom.lng + (to.lng - _flyFrom.lng) * t,
      );
      if (_t.route != null && _t.onRail) {
        _camBearing = approachAngle(_flyBearing0, _aimBearing, t);
      }
      if (done) _camFix = null;
      _moveTo(c);
    } else {
      final b1 = _flyBearing1;
      if (b1 != null) _camBearing = approachAngle(_flyBearing0, b1, t);
      _moveTo(_camFix ?? _center!);
    }
    if (done && _flyHome) _zoom = _followZoom;
    setState(() {});
  }

  /// Content follows the twist, so the bearing goes the other way. Stops following, like a pan.
  void _rotate(double deg) {
    if (_center == null) return;
    _detach();
    _camBearing = approachAngle(_camBearing, _camBearing - deg, 1);
    _recenter();
    setState(() {});
  }

  void _faceNorth() {
    _detach();
    _flyTo(_zoom, home: false, bearing: 0);
  }

  double get _northOnScreenDeg =>
      _is3d ? screenHeadingDeg(-_camBearing, TiltView.tiltRad) : -_camBearing;

  bool get _northUp {
    final b = approachAngle(0, _camBearing, 1);
    return b < 0.5 || b > 359.5;
  }

  void _setZoom(double z) {
    _detach();
    _zoom = z;
    _recenter();
    setState(() {});
  }

  /// Screen delta -> ground metres via the tilt at the centre (x: 1/s0, y: 1/(s0·cos tilt)).
  void _pan(Offset delta) {
    if (_center == null) return;
    _detach();
    final c = _camFix!;
    final mpp = metresPerPixel(c.lat, _zoom);
    final sx = _is3d ? TiltView.zoomIn : 1.0;
    final sy = _is3d ? TiltView.zoomIn * math.cos(TiltView.tiltRad) : 1.0;
    final g = rotateOffset(Offset(delta.dx / sx, delta.dy / sy), _camBearing);
    final dE = -g.dx * mpp, dN = g.dy * mpp;
    _camFix = LatLng(
      c.lat + dN / 111320.0,
      c.lng + dE / (111320.0 * math.cos(c.lat * math.pi / 180)),
    );
    _recenter();
    setState(() {});
  }

  Matrix4 get _tilt => _is3d ? TiltView.matrix : Matrix4.identity();

  // Logical px per sprite model unit at the map centre; at the follow zoom a coach is ~80 dp
  // (~2.5x true). Independent of the atlas resolution.
  static const _carDpPerUnit = 20.0;
  double get _zoomFactor => math.pow(2, _zoom - _followZoom).toDouble();

  TrackGeometry? _track;

  @override
  Widget build(BuildContext context) {
    ref.listen(trackingProvider, _onTracking);
    final t = ref.watch(trackingProvider);
    final assets = ref.watch(mapAssetsProvider);
    final graph = ref.watch(railGraphProvider).value;
    final loaded = assets.value;
    if (loaded == null || graph == null || !t.ready) {
      final msg = assets.hasError ? 'Could not load map data: ${assets.error}' : t.status;
      return _statusBar(
        lightIcons: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF26331F),
          body: Center(
            child: Text(msg, style: const TextStyle(color: Colors.white)),
          ),
        ),
      );
    }
    final atlases = loaded.atlases;
    final route = t.route;

    _track ??= TrackGeometry([for (final e in graph.edges) e.points.map(_toLl).toList()]);
    final tilt = _tilt;

    final stops = route?.stops ?? const <RouteStop>[];
    final map = _buildMap(stops, loaded.gravel);

    return _statusBar(
      lightIcons: _satellite,
      // With predictive back the system only asks the app when it says it can pop, so claim
      // Back while the panel is open and close it instead of leaving the app.
      child: PopScope(
        canPop: !_panelOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _scaffold.currentState?.closeEndDrawer();
        },
        child: Scaffold(
          key: _scaffold,
          onEndDrawerChanged: (open) => setState(() => _panelOpen = open),
          // Edge swipes belong to the map; the panel opens from its button.
          endDrawerEnableOpenDragGesture: false,
          endDrawer: _settings(t),
          body: LayoutBuilder(
            builder: (context, box) {
              // Camera focus (the loco) sits at ~49% of the height.
              final lift = _is3d ? box.maxHeight * 0.01 : 0.0;
              final screenC = box.biggest.center(Offset.zero) - Offset(0, lift);
              Offset project(Offset d) => screenC + MatrixUtils.transformPoint(tilt, d);
              // Screen px per map px at the centre; includes the 1.5x zoom-in.
              final s0 = (project(const Offset(1, 0)) - project(Offset.zero)).distance;

              final coach = atlases[CarKind.coach]!;
              final dispScale = _carDpPerUnit / coach.pxPerUnit * _zoomFactor;
              final center = _center ?? t.trainPos ?? const LatLng(24.3, 91.3);
              final unitM = coach.pxPerUnit * dispScale / s0 * metresPerPixel(center.lat, _zoom);

              final sprites = <CarSprite>[];
              Offset? pinAt;
              double pinRoof = 0;
              Offset groundPx(LatLng q) =>
                  rotateOffset(mercatorDelta(q, center, _zoom), -_camBearing);
              // Sprite scale at a ground point: sideways map shrink there vs. the centre.
              double scaleAt(Offset d) =>
                  dispScale * (project(d + const Offset(1, 0)) - project(d)).distance / s0;
              // Sprite yaw matching how the rail LOOKS at [q]: perspective bends directions off-centre,
              // so project a short rail piece and invert the bake tilt (screen = (sin g, cos g·cos t)).
              double screenYaw(LatLng q, double bearing) {
                final rel = bearing - _camBearing;
                if (!_is3d) return rel;
                final b = bearing * math.pi / 180;
                final u = rotateOffset(Offset(math.sin(b), -math.cos(b)), -_camBearing) * 4;
                final d = groundPx(q);
                final v = project(d + u) - project(d - u);
                if (v.distance < 1e-6) return rel;
                final g = math.atan2(v.dx, -v.dy / math.cos(TiltView.tiltRad)) * 180 / math.pi;
                // Keep the result on the same side as the ground heading (the
                // loco's flipbook covers 360°, nose matters).
                return rel + angleDiffDeg(rel, g);
              }

              double halfLen(CarKind k, LatLng q, double bearing) {
                final atlas = atlases[k]!;
                final r = screenYaw(q, bearing) * math.pi / 180;
                final f = _is3d
                    ? math.sqrt(
                        math.pow(math.sin(r), 2) +
                            math.pow(math.cos(r) * math.cos(TiltView.tiltRad), 2),
                      )
                    : 1.0;
                return Consist.lengthUnits[k]! / 2 * atlas.pxPerUnit * scaleAt(groundPx(q)) * f;
              }

              final placed = route != null && t.onRail
                  ? t.consist.layoutOnScreen(
                      route,
                      t.along,
                      unitM,
                      toScreen: (q) => project(groundPx(q)),
                      halfLenPx: halfLen,
                    )
                  : const <CarPlacement>[];
              final rawPos = t.trainPos;
              final rawAt = !t.onRail && rawPos != null ? project(groundPx(rawPos)) : null;
              for (final car in placed) {
                final d = groundPx(car.pos);
                // Near/past the horizon the perspective divide flips sign; skip it,
                // and anything well off screen.
                if (_is3d && TiltView.pastHorizon(d)) continue;
                final p = project(d);
                if (p.dx < -300 ||
                    p.dx > box.maxWidth + 300 ||
                    p.dy < -300 ||
                    p.dy > box.maxHeight + 300) {
                  continue;
                }
                final scale = scaleAt(d);
                final atlas = atlases[car.kind]!;
                final rel = screenYaw(car.pos, car.bearing);
                final frame = atlas.frameForSticky(rel, _carFrames[car.index], stickiness: 0.6);
                _carFrames[car.index] = frame;
                final residual = _is3d
                    ? residualScreenRotationDeg(
                        rel,
                        atlas.frameYaw(frame),
                        atlas.spanDeg,
                        TiltView.tiltRad,
                      )
                    : 0.0;
                sprites.add(
                  CarSprite(
                    atlas,
                    frame,
                    p,
                    scale,
                    kind: car.kind,
                    bearing: rel,
                    residualDeg: residual,
                  ),
                );
                if (car.letter == coachLetters.first) {
                  pinAt = p;
                  // Roof above the sprite anchor. The anchor is at mid body height
                  // (atlas anchorY), so the roof is ~half the body height above it.
                  pinRoof = _is3d
                      ? (0.8 * atlas.pxPerUnit - (0.5 - atlas.anchorY) * atlas.frameH) * scale
                      : 0;
                }
              }

              final labels = <(Offset, String)>[];
              if (_stationNames && _zoom >= 14.5) {
                for (final st in stops) {
                  final d = groundPx(st.station.pos);
                  if (_is3d && TiltView.pastHorizon(d)) continue;
                  final p = project(d);
                  if (p.dx < -60 ||
                      p.dx > box.maxWidth + 60 ||
                      p.dy < 40 ||
                      p.dy > box.maxHeight * 0.78) {
                    continue;
                  }
                  labels.add((p, st.station.en));
                }
              }

              return Stack(
                fit: StackFit.expand,
                children: [
                  MapGestures(
                    zoom: _zoom,
                    onZoom: _setZoom,
                    onPan: _pan,
                    onRotate: _rotate,
                    child: ClipRect(
                      // Oversized so the tilted plane covers every corner; same centre, so
                      // sprite projection is unaffected.
                      child: Transform.translate(
                        offset: Offset(0, -lift),
                        child: OverflowBox(
                          maxWidth: box.maxWidth * (_is3d ? 1.6 : 1.0),
                          maxHeight: _is3d
                              ? 2 * TiltView.mapHalfExtent(box.maxHeight / 2 + lift)
                              : box.maxHeight,
                          child: Transform(
                            alignment: Alignment.center,
                            transform: tilt,
                            child: map,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: CustomPaint(painter: ConsistPainter(sprites, flat: !_is3d)),
                  ),
                  if (rawAt != null)
                    Positioned(
                      left: rawAt.dx - PositionDot.size / 2,
                      top: rawAt.dy - PositionDot.size / 2,
                      child: const IgnorePointer(child: PositionDot()),
                    ),
                  if (pinAt != null && _coachPin)
                    Positioned(
                      // ignore taps so pan/zoom works over the pin too
                      left: pinAt.dx - CoachPin.width / 2,
                      top: pinAt.dy - pinRoof - CoachPin.height,
                      child: IgnorePointer(child: CoachPin(letter: coachLetters.first)),
                    ),
                  // Above the train and pin, so a passing train never hides the name.
                  for (final (p, name) in labels)
                    Positioned(
                      left: p.dx,
                      top: p.dy - 34,
                      child: IgnorePointer(
                        child: FractionalTranslation(
                          translation: const Offset(-0.5, 0),
                          child: StationLabel(name),
                        ),
                      ),
                    ),
                  SafeArea(
                    child: Stack(
                      children: [
                        Positioned(left: 15, top: 22, child: BackPill(onTap: SystemNavigator.pop)),
                        Positioned(
                          right: 15,
                          top: 22,
                          child: SettingsPill(onTap: () => _scaffold.currentState?.openEndDrawer()),
                        ),
                        Positioned(
                          left: 70,
                          right: 70,
                          top: 28,
                          child: IgnorePointer(child: _statusChips(t)),
                        ),
                        Positioned(left: 15, right: 15, bottom: 10, child: _bottomPanel(t)),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // White icons over imagery or the loading screen, black over the light street map.
  static Widget _statusBar({required bool lightIcons, required Widget child}) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
          statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light, // iOS
        ),
        child: child,
      );

  static ll.LatLng _toLl(LatLng p) => ll.LatLng(p.lat, p.lng);

  Widget _buildMap(List<RouteStop> stops, ui.Image gravel) {
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: _toLl(_center ?? const LatLng(24.3, 91.3)),
        initialZoom: _zoom,
        initialRotation: -_camBearing,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
        onMapReady: () {
          _mapReady = true;
          _recenter();
        },
      ),
      children: [
        TileLayer(
          urlTemplate: _satellite ? _satUrl : _mapUrl,
          userAgentPackageName: 'io.github.chayanforyou.traintracking',
          // Esri imagery stops at z17 over rural Bangladesh and serves grey tiles above;
          // upscale z17 instead. OSM has real z19 tiles.
          maxNativeZoom: _satellite ? 17 : 19,
        ),
        // Raster labels turn with the map and read upside down past ±90°, so hide them then.
        if (_satellite && _labelsUpright)
          TileLayer(
            urlTemplate: _labelsUrl,
            userAgentPackageName: 'io.github.chayanforyou.traintracking',
            maxNativeZoom: 19,
          ),
        TrackBedLayer(
          geometry: _track!,
          strokes: _satellite ? satelliteTrack : streetTrack,
          gravel: gravel,
          widthScale: _zoomFactor,
          textureScale: GravelTexture.mapPx / GravelTexture.size * _zoomFactor,
        ),
        MarkerLayer(
          markers: [
            for (final s in stops)
              Marker(point: _toLl(s.station.pos), width: 12, height: 12, child: const StationDot()),
          ],
        ),
      ],
    );
  }

  Widget _statusChips(TrackingState t) {
    final now = DateTime.now();
    final showUpdated =
        t.live &&
        t.posUpdatedAt != null &&
        now.difference(t.posUpdatedAt!) < const Duration(milliseconds: 2500);
    final showReject =
        t.rejectNote != null &&
        t.rejectAt != null &&
        now.difference(t.rejectAt!) < const Duration(seconds: 4);
    final noteworthy = switch (t.motion.kind) {
      MotionKind.moving => false,
      MotionKind.unknown => t.live && t.route != null,
      _ => true,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (noteworthy)
          InfoChip(
            icon: switch (t.motion.kind) {
              MotionKind.atStation || MotionKind.stopped => Icons.pause_circle_filled_rounded,
              MotionKind.approaching => Icons.near_me_rounded,
              MotionKind.offLine => Icons.wrong_location_rounded,
              _ => Icons.my_location_rounded,
            },
            text: t.motion.kind == MotionKind.offLine
                ? 'Away from the track · ${t.motion.label}'
                : t.motion.label,
          ),
        if (t.live && t.route == null && t.motion.kind == MotionKind.unknown)
          InfoChip(icon: Icons.gps_not_fixed_rounded, text: t.status),
        if (showUpdated) const InfoChip(icon: Icons.check_circle_rounded, text: 'Position updated'),
        if (showReject)
          InfoChip(
            icon: Icons.block_rounded,
            text: 'Ignored · ${t.rejectNote!.replaceFirst('position ', '')}',
          ),
      ],
    );
  }

  Widget _bottomPanel(TrackingState t) {
    final route = t.route, next = t.nextStop, gap = t.gapToNext;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      _satellite ? 'Esri, Maxar' : '© OpenStreetMap',
                      style: TextStyle(
                        fontSize: 10,
                        color: _satellite
                            ? Colors.white.withValues(alpha: 0.9)
                            : const Color(0xFF3C4043),
                        shadows: _satellite
                            ? const [Shadow(color: Colors.black54, blurRadius: 2)]
                            : null,
                      ),
                    ),
                  ),
                ),
                MapControls(
                  is3d: _is3d,
                  onToggle3d: () => setState(() => _is3d = !_is3d),
                  satellite: _satellite,
                  onZoomIn: () => _zoomBy(1),
                  onZoomOut: () => _zoomBy(-1),
                  onToggleBasemap: () => setState(() => _satellite = !_satellite),
                  // Compass only while parked and turned off north;
                  // while following, the camera aims along the track.
                  compassDeg: _northOnScreenDeg,
                  onCompass: !_following && !_flyingHome && !_northUp ? _faceNorth : null,
                ),
              ],
            ),
            if (!_following && !_flyingHome)
              Positioned(bottom: 8, child: FollowButton(onTap: _follow)),
          ],
        ),
        const SizedBox(height: 12),
        StatusSheet(
          state: t.motion.short,
          updatedAgo: t.updatedAgo(DateTime.now()),
          nextStation: next?.station.en ?? '—',
          nextDistance: _km(gap),
          nextEta: _eta(t.secondsAhead(gap)),
          speed: t.speedKmh.round().toString(),
          delay: t.live ? '—' : '+1h 11m',
          origin: route?.origin.station.en ?? '—',
          dest: route?.destination.station.en ?? '—',
          progress: t.progress,
          stops: ((route?.stops.length ?? 0) - 2).clamp(1, 7),
        ),
      ],
    );
  }

  void _switchDrive(Drive d) {
    _fly.stop();
    _camFix = null;
    _zoom = _followZoom;
    ref.read(trackingProvider.notifier).setDrive(d);
  }

  Widget _settings(TrackingState t) {
    final tracking = ref.read(trackingProvider.notifier);
    return SettingsPanel(
      drive: t.drive,
      onDrive: (d) {
        if (d != t.drive) _switchDrive(d);
      },
      speedFactor: t.speedFactor,
      minSpeedFactor: TrackingNotifier.minSpeedFactor,
      maxSpeedFactor: TrackingNotifier.maxSpeedFactor,
      baseTopKmh: TrackingNotifier.demoTopKmh,
      onSpeedFactor: tracking.setSpeedFactor,
      coachKAtFront: t.consist.kAtFront,
      onCoachKAtFront: tracking.setCoachKAtFront,
      is3d: _is3d,
      onIs3d: (v) => setState(() => _is3d = v),
      satellite: _satellite,
      onSatellite: (v) => setState(() => _satellite = v),
      stationNames: _stationNames,
      onStationNames: (v) => setState(() => _stationNames = v),
      coachPin: _coachPin,
      onCoachPin: (v) => setState(() => _coachPin = v),
    );
  }

  static String _km(double m) =>
      m < 1000 ? '${m.toStringAsFixed(0)} m' : '${(m / 1000).toStringAsFixed(1)} km';

  static String _eta(double? secs) {
    if (secs == null) return '—';
    final at = DateTime.now().add(Duration(seconds: secs.round()));
    final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final m = at.minute.toString().padLeft(2, '0');
    return '$h:$m ${at.hour < 12 ? 'AM' : 'PM'}';
  }
}
