import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:train_tracking/src/core/geo.dart';
import 'package:train_tracking/src/core/local_frame.dart';
import 'package:train_tracking/src/map/map_gestures.dart';
import 'package:train_tracking/src/map/tilt_view.dart';
import 'package:train_tracking/src/map/track_bed.dart';
import 'package:train_tracking/src/map/track_styles.dart';
import 'package:train_tracking/src/rail/rail_graph.dart';
import 'package:train_tracking/src/tracking/tracking_notifier.dart';
import 'package:train_tracking/src/tracking/tracking_state.dart';
import 'package:train_tracking/src/train/sample_train.dart';
import 'package:train_tracking/src/train/consist.dart';
import 'package:train_tracking/src/train/train_atlas.dart';
import 'package:train_tracking/src/train/train_motion.dart';
import 'package:train_tracking/src/train/train_sprite.dart';
import 'package:train_tracking/src/ui/widgets/map_controls.dart';
import 'package:train_tracking/src/ui/widgets/map_overlays.dart';
import 'package:train_tracking/src/ui/widgets/settings_panel.dart';
import 'package:train_tracking/src/ui/widgets/status_sheet.dart';
import 'package:train_tracking/src/ui/app_copy.dart';

typedef MapAssets = ({Map<VehicleKind, TrainAtlas> atlases, ui.Image gravel});

final mapAssetsProvider = FutureProvider<MapAssets>((ref) async {
  final atlases = {
    for (final k in VehicleKind.values)
      k: await TrainAtlas.load(
        png: 'assets/train/train_${k.name}.png',
        meta: 'assets/train/train_${k.name}.json',
      ),
  };
  return (atlases: atlases, gravel: await GravelTexture.build());
});

typedef _Vehicles = ({List<VehicleSprite> sprites, Offset? pinAt, double pinRoof});

class LiveMapScreen extends ConsumerStatefulWidget {
  final SampleTrain? train;
  final bool hindi;
  const LiveMapScreen({super.key, this.train, this.hindi = false});
  @override
  ConsumerState<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends ConsumerState<LiveMapScreen> with SingleTickerProviderStateMixin {
  static const _satUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
  static const _mapUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const _labelsUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}';
  static const _userAgent = 'io.github.chayanforyou.traintracking';
  static const _fallbackCenter = LatLng(27.9, 77.65);
  static const _followZoom = 17.0;
  static const _camHeadingOffset = 25.0;
  static const _vehicleDpPerUnit = 20.0;

  final _map = MapController();
  final _scaffold = GlobalKey<ScaffoldState>();
  final Map<int, int> _vehicleFrames = {};
  TrackGeometry? _track;
  bool _mapReady = false;

  bool _is3d = true;
  bool _satellite = true;
  bool _stationNames = true;
  bool _coachPin = true;
  bool _panelOpen = false;

  LatLng? _center;
  LatLng? _camFix;
  double _zoom = _followZoom;
  double _camBearing = 0;

  late final AnimationController _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..addListener(_onFly);
  LatLng _flyFrom = const LatLng(0, 0);
  double _flyFromZoom = 0, _flyToZoom = 0, _flyFromBearing = 0;
  double? _flyToBearing;
  bool _flyHome = false;

  TrackingState get _tracking => ref.read(trackingProvider);

  bool get _following => _camFix == null;
  bool get _flyingHome => _fly.isAnimating && _flyHome;
  bool get _canAim => _tracking.route != null && _tracking.onRail;

  double get _bearing360 => approachAngle(0, _camBearing, 1);
  bool get _labelsUpright => _bearing360 <= 90 || _bearing360 >= 270;
  AppCopy get _copy => AppCopy(widget.hindi);
  bool get _northUp => _bearing360 < 0.5 || _bearing360 > 359.5;

  double get _aimBearing =>
      _tracking.route!.bearingAround(_tracking.along, span: 400) - _camHeadingOffset;

  double get _northOnScreenDeg =>
      _is3d ? screenHeadingDeg(-_camBearing, TiltView.tiltRad) : -_camBearing;

  Matrix4 get _tilt => _is3d ? TiltView.matrix : Matrix4.identity();
  double get _zoomFactor => math.pow(2, _zoom - _followZoom).toDouble();

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _fly.dispose();
    super.dispose();
  }

  void _onTracking(TrackingState? prev, TrackingState next) {
    if (prev?.layoutEpoch != next.layoutEpoch || prev?.gen != next.gen) _vehicleFrames.clear();
    if (prev?.gen != next.gen) {
      _recenter();
      return;
    }
    final pos = next.trainPos;
    if (pos == null || !_following || _fly.isAnimating) return;
    if (next.onRail && next.route != null) _aimCamera(prev?.fixSeq != next.fixSeq ? 0.7 : 0.03);
    _moveTo(pos);
  }

  void _recenter({double ease = 1}) {
    if (_camFix != null) {
      _moveTo(_camFix!);
      return;
    }
    final pos = _tracking.trainPos;
    if (pos == null) return;
    if (_canAim) _aimCamera(ease);
    _moveTo(pos);
  }

  void _aimCamera(double ease) {
    _camBearing = approachAngle(_camBearing, _aimBearing, ease);
  }

  void _moveTo(LatLng c) {
    _center = c;
    if (_mapReady) _map.moveAndRotate(_toLl(c), _zoom, -_camBearing);
  }

  void _detach() {
    if (_fly.isAnimating) _fly.stop();
    _camFix ??= _center;
  }

  void _zoomBy(double delta) {
    final base = _fly.isAnimating && !_flyHome ? _flyToZoom : _zoom;
    _detach();
    _flyTo((base + delta).clamp(14.0, 19.0), home: false);
  }

  void _follow() => _flyTo(_followZoom, home: true);

  void _faceNorth() {
    _detach();
    _flyTo(_zoom, home: false, bearing: 0);
  }

  void _flyTo(double zoom, {required bool home, double? bearing}) {
    final from = _center;
    if (from == null) return;
    _flyHome = home;
    _flyFrom = from;
    _flyFromZoom = _zoom;
    _flyToZoom = zoom;
    _flyFromBearing = _camBearing;
    _flyToBearing = bearing;
    final train = _tracking.trainPos;
    final meters = home && train != null ? haversineMeters(from, train) : 0.0;
    final ms = (350 + meters * 0.6 + (zoom - _zoom).abs() * 150).clamp(350, 900);
    _fly.duration = Duration(milliseconds: ms.round());
    _fly.forward(from: 0);
  }

  void _onFly() {
    final done = _fly.isCompleted;
    final t = done ? 1.0 : Curves.easeInOutCubic.transform(_fly.value);
    _zoom = _flyFromZoom + (_flyToZoom - _flyFromZoom) * t;
    final train = _tracking.trainPos;
    if (_flyHome && train != null) {
      if (_canAim) _camBearing = approachAngle(_flyFromBearing, _aimBearing, t);
      if (done) _camFix = null;
      _moveTo(lerpLatLng(_flyFrom, train, t));
    } else {
      final toBearing = _flyToBearing;
      if (toBearing != null) _camBearing = approachAngle(_flyFromBearing, toBearing, t);
      _moveTo(_camFix ?? _center!);
    }
    if (done && _flyHome) _zoom = _followZoom;
    setState(() {});
  }

  void _rotate(double deg) {
    if (_center == null) return;
    _detach();
    _camBearing = approachAngle(_camBearing, _camBearing - deg, 1);
    _recenter();
    setState(() {});
  }

  void _setZoom(double zoom) {
    _detach();
    _zoom = zoom;
    _recenter();
    setState(() {});
  }

  void _pan(Offset delta) {
    if (_center == null) return;
    _detach();
    final fix = _camFix!;
    final metersPerPx = metresPerPixel(fix.lat, _zoom);
    final scaleX = _is3d ? TiltView.zoomIn : 1.0;
    final scaleY = _is3d ? TiltView.zoomIn * math.cos(TiltView.tiltRad) : 1.0;
    final ground = rotateOffset(Offset(delta.dx / scaleX, delta.dy / scaleY), _camBearing);
    _camFix = LocalFrame(fix).toLatLng(Vec2(-ground.dx * metersPerPx, ground.dy * metersPerPx));
    _recenter();
    setState(() {});
  }

  void _switchDrive(Drive drive) {
    _fly.stop();
    _camFix = null;
    _zoom = _followZoom;
    ref.read(trackingProvider.notifier).setDrive(drive);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(trackingProvider, _onTracking);
    final t = ref.watch(trackingProvider);
    final assets = ref.watch(mapAssetsProvider);
    final graph = ref.watch(railGraphProvider).value;
    final loaded = assets.value;
    if (loaded == null || graph == null || !t.ready) {
      return _loadingScreen(
        _copy.status(assets.hasError ? 'Could not load map data: ${assets.error}' : t.status),
      );
    }

    _track ??= TrackGeometry([for (final e in graph.edges) e.points.map(_toLl).toList()]);
    final map = _buildMap(t.route?.stops ?? const [], loaded.gravel);

    return _statusBar(
      lightIcons: _satellite,
      // Predictive back: claim Back while the panel is open, to close it.
      child: PopScope(
        canPop: !_panelOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _scaffold.currentState?.closeEndDrawer();
        },
        child: Scaffold(
          key: _scaffold,
          onEndDrawerChanged: (open) => setState(() => _panelOpen = open),
          endDrawerEnableOpenDragGesture: false,
          endDrawer: _settings(t),
          body: LayoutBuilder(builder: (context, box) => _mapView(box, t, loaded.atlases, map)),
        ),
      ),
    );
  }

  Widget _loadingScreen(String message) => _statusBar(
    lightIcons: true,
    child: Scaffold(
      backgroundColor: const Color(0xFF26331F),
      body: Center(
        child: Text(message, style: const TextStyle(color: Colors.white)),
      ),
    ),
  );

  Widget _mapView(
    BoxConstraints box,
    TrackingState t,
    Map<VehicleKind, TrainAtlas> atlases,
    Widget map,
  ) {
    final lift = _is3d ? box.maxHeight * 0.01 : 0.0;
    final view = _ScreenProjection(
      center: _center ?? t.trainPos ?? _fallbackCenter,
      zoom: _zoom,
      camBearing: _camBearing,
      is3d: _is3d,
      tilt: _tilt,
      screenCenter: box.biggest.center(Offset.zero) - Offset(0, lift),
    );
    final vehicles = _layoutVehicles(view, t, atlases, box.biggest);
    final pinAt = vehicles.pinAt;
    final rawPos = t.trainPos;
    final rawAt = !t.onRail && rawPos != null ? view.toScreen(rawPos) : null;
    final labels = _stationLabels(view, t.route?.stops ?? const [], box.biggest);

    return Stack(
      fit: StackFit.expand,
      children: [
        MapGestures(
          zoom: _zoom,
          onZoom: _setZoom,
          onPan: _pan,
          onRotate: _rotate,
          child: _tiltedMap(box, lift, map),
        ),
        IgnorePointer(
          child: CustomPaint(painter: ConsistPainter(vehicles.sprites, flat: !_is3d)),
        ),
        if (rawAt != null)
          Positioned(
            left: rawAt.dx - PositionDot.size / 2,
            top: rawAt.dy - PositionDot.size / 2,
            child: const IgnorePointer(child: PositionDot()),
          ),
        if (pinAt != null && _coachPin)
          Positioned(
            left: pinAt.dx - CoachPin.width / 2,
            top: pinAt.dy - vehicles.pinRoof - CoachPin.height,
            child: IgnorePointer(child: CoachPin(letter: coachLetters.first)),
          ),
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
        _chrome(t),
      ],
    );
  }

  Widget _tiltedMap(BoxConstraints box, double lift, Widget map) => ClipRect(
    child: Transform.translate(
      offset: Offset(0, -lift),
      child: OverflowBox(
        maxWidth: box.maxWidth * (_is3d ? 1.6 : 1.0),
        maxHeight: _is3d ? 2 * TiltView.mapHalfExtent(box.maxHeight / 2 + lift) : box.maxHeight,
        child: Transform(alignment: Alignment.center, transform: _tilt, child: map),
      ),
    ),
  );

  _Vehicles _layoutVehicles(
    _ScreenProjection view,
    TrackingState t,
    Map<VehicleKind, TrainAtlas> atlases,
    Size size,
  ) {
    final route = t.route;
    if (route == null || !t.onRail) return (sprites: const [], pinAt: null, pinRoof: 0);

    final coach = atlases[VehicleKind.coach]!;
    final vehicleScale = _vehicleDpPerUnit / coach.pxPerUnit * _zoomFactor;
    final metersPerUnit =
        coach.pxPerUnit *
        vehicleScale /
        view.pxPerGroundPx *
        metresPerPixel(view.center.lat, _zoom);
    double scaleAt(Offset ground) => vehicleScale * view.depthScaleAt(ground);
    double halfLength(VehicleKind kind, LatLng q, double bearing) =>
        Consist.lengthUnits[kind]! /
        2 *
        atlases[kind]!.pxPerUnit *
        scaleAt(view.ground(q)) *
        view.foreshortening(view.screenYaw(q, bearing));

    final placed = t.consist.layoutOnScreen(
      route,
      t.along,
      metersPerUnit,
      toScreen: view.toScreen,
      halfLenPx: halfLength,
    );
    final visible = (Offset.zero & size).inflate(300);
    final sprites = <VehicleSprite>[];
    Offset? pinAt;
    double pinRoof = 0;
    for (final vehicle in placed) {
      final ground = view.ground(vehicle.pos);
      if (view.pastHorizon(ground)) continue;
      final p = view.project(ground);
      if (!visible.contains(p)) continue;
      final scale = scaleAt(ground);
      final atlas = atlases[vehicle.kind]!;
      final yaw = view.screenYaw(vehicle.pos, vehicle.bearing);
      final frame = atlas.frameForSticky(yaw, _vehicleFrames[vehicle.index], stickiness: 0.6);
      _vehicleFrames[vehicle.index] = frame;
      final residual = _is3d
          ? residualScreenRotationDeg(yaw, atlas.frameYaw(frame), atlas.spanDeg, TiltView.tiltRad)
          : 0.0;
      sprites.add(
        VehicleSprite(
          atlas,
          frame,
          p,
          scale,
          kind: vehicle.kind,
          bearing: yaw,
          residualDeg: residual,
        ),
      );
      if (vehicle.letter == coachLetters.first) {
        pinAt = p;
        pinRoof = _is3d
            ? (0.8 * atlas.pxPerUnit - (0.5 - atlas.anchorY) * atlas.frameH) * scale
            : 0;
      }
    }
    return (sprites: sprites, pinAt: pinAt, pinRoof: pinRoof);
  }

  List<(Offset, String)> _stationLabels(_ScreenProjection view, List<RouteStop> stops, Size size) {
    if (!_stationNames || _zoom < 14.5) return const [];
    final area = Rect.fromLTRB(-60, 40, size.width + 60, size.height * 0.78);
    final labels = <(Offset, String)>[];
    for (final stop in stops) {
      final ground = view.ground(stop.station.pos);
      if (view.pastHorizon(ground)) continue;
      final p = view.project(ground);
      if (area.contains(p)) labels.add((p, _copy.station(stop.station.en)));
    }
    return labels;
  }

  Widget _chrome(TrackingState t) => SafeArea(
    child: Stack(
      children: [
        Positioned(left: 15, top: 22, child: BackPill(hindi: widget.hindi, onTap: () => Navigator.of(context).maybePop())),
        Positioned(
          right: 15,
          top: 22,
          child: SettingsPill(hindi: widget.hindi, onTap: () => _scaffold.currentState?.openEndDrawer()),
        ),
        Positioned(left: 70, right: 70, top: 28, child: IgnorePointer(child: _statusChips(t))),
        Positioned(left: 15, right: 15, bottom: 10, child: _bottomPanel(t)),
      ],
    ),
  );

  static Widget _statusBar({required bool lightIcons, required Widget child}) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
          statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
        ),
        child: child,
      );

  static ll.LatLng _toLl(LatLng p) => ll.LatLng(p.lat, p.lng);

  Widget _buildMap(List<RouteStop> stops, ui.Image gravel) {
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: _toLl(_center ?? _fallbackCenter),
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
          userAgentPackageName: _userAgent,
          // Esri has no rural tiles above z17: upscale z17.
          maxNativeZoom: _satellite ? 17 : 19,
        ),
        if (_satellite && _labelsUpright)
          TileLayer(urlTemplate: _labelsUrl, userAgentPackageName: _userAgent, maxNativeZoom: 19),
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
                ? '${_copy.awayFromTrack} · ${_copy.motionLabel(t.motion.kind)}'
                : _copy.motionLabel(t.motion.kind),
          ),
        if (t.live && t.route == null && t.motion.kind == MotionKind.unknown)
          InfoChip(icon: Icons.gps_not_fixed_rounded, text: _copy.waitingForGps),
        if (showUpdated) InfoChip(icon: Icons.check_circle_rounded, text: _copy.positionUpdated),
        if (showReject)
          InfoChip(
            icon: Icons.block_rounded,
            text: '${_copy.ignored} · ${_copy.rejectedFix(t.rejectNote!)}',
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
                Expanded(child: _attribution()),
                MapControls(
                  is3d: _is3d,
                  onToggle3d: () => setState(() => _is3d = !_is3d),
                  satellite: _satellite,
                  onZoomIn: () => _zoomBy(1),
                  onZoomOut: () => _zoomBy(-1),
                  onToggleBasemap: () => setState(() => _satellite = !_satellite),
                  compassDeg: _northOnScreenDeg,
                  onCompass: !_following && !_flyingHome && !_northUp ? _faceNorth : null,
                  hindi: widget.hindi,
                ),
              ],
            ),
            if (!_following && !_flyingHome)
              Positioned(bottom: 8, child: FollowButton(onTap: _follow, hindi: widget.hindi)),
          ],
        ),
        const SizedBox(height: 12),
        StatusSheet(
          state: t.live ? _copy.motionLabel(t.motion.kind) : _copy.demoSimulation,
          updatedAgo: _updatedAgo(t, DateTime.now()),
          nextStation: next == null ? '—' : _copy.station(next.station.en),
          nextDistance: '${_copy.distance} ${_km(gap)}',
          nextEta: _sampleEta(t.secondsAhead(gap)),
          speed: t.speedKmh.round().toString(),
          delay: t.live
              ? '—'
              : widget.train == null ? _copy.sampleOnly : _copy.sampleDelayValue(widget.train!.delayMinutes),
          origin: route == null ? '—' : _copy.station(route.origin.station.en),
          dest: route == null ? '—' : _copy.station(route.destination.station.en),
          progress: t.progress,
          stops: ((route?.stops.length ?? 0) - 2).clamp(1, 7),
          serviceLabel: widget.train == null ? null : '${widget.train!.name} · ${widget.train!.number}',
          hindi: widget.hindi,
          liveData: t.live,
          onShowRoute: route == null ? null : () => _showRouteDetails(t),
        ),
      ],
    );
  }

  Future<void> _showRouteDetails(TrackingState t) async {
    final route = t.route;
    if (route == null) return;
    final copy = _copy;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(copy.routeStations, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('${copy.station(route.origin.station.en)} → ${copy.station(route.destination.station.en)}',
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  Text(copy.routeDemoNote, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(copy.calculatedEtaNote(t.live), style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: route.stops.length,
                  itemBuilder: (context, index) {
                    final stop = route.stops[index];
                    final remaining = stop.along - t.along;
                    final passed = remaining < -120;
                    final current = remaining.abs() <= 120;
                    final state = passed ? copy.passed : current ? copy.atStation : copy.upcoming;
                    final eta = passed ? null : _eta(t.secondsAhead(math.max(0.0, remaining).toDouble()));
                    final isEnd = index == 0 || index == route.stops.length - 1;
                    return ListTile(
                      leading: Icon(
                        passed ? Icons.check_circle_rounded : current ? Icons.radio_button_checked_rounded : Icons.circle_outlined,
                        color: passed || current ? StatusSheet.green : StatusSheet.grey,
                      ),
                      title: Text(copy.station(stop.station.en), style: TextStyle(fontWeight: isEnd ? FontWeight.w700 : FontWeight.w500)),
                      subtitle: Text('$state${eta == null ? '' : ' · ${t.live ? copy.estimateEta : copy.sampleEta}: $eta'}'),
                      trailing: Text('${(stop.along / 1000).toStringAsFixed(0)} km'),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attribution() => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Text(
      _satellite ? 'Esri, Maxar' : '© OpenStreetMap',
      style: TextStyle(
        fontSize: 10,
        color: _satellite ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF3C4043),
        shadows: _satellite ? const [Shadow(color: Colors.black54, blurRadius: 2)] : null,
      ),
    ),
  );

  Widget _settings(TrackingState t) {
    final notifier = ref.read(trackingProvider.notifier);
    return SettingsPanel(
      drive: t.drive,
      onDrive: (d) {
        if (d != t.drive) _switchDrive(d);
      },
      speedFactor: t.speedFactor,
      minSpeedFactor: TrackingNotifier.minSpeedFactor,
      maxSpeedFactor: TrackingNotifier.maxSpeedFactor,
      baseTopKmh: TrackingNotifier.demoTopKmh,
      onSpeedFactor: notifier.setSpeedFactor,
      coachKAtFront: t.consist.kAtFront,
      onCoachKAtFront: notifier.setCoachKAtFront,
      gapUnits: t.consist.gapUnits,
      minGapUnits: Consist.minGapUnits,
      maxGapUnits: Consist.maxGapUnits,
      onGapUnits: notifier.setGapUnits,
      stationNames: _stationNames,
      onStationNames: (v) => setState(() => _stationNames = v),
      coachPin: _coachPin,
      onCoachPin: (v) => setState(() => _coachPin = v),
      hindi: widget.hindi,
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

  String _sampleEta(double? seconds) {
    final eta = _eta(seconds);
    return eta == '—' ? eta : '~$eta';
  }

  String _updatedAgo(TrackingState state, DateTime now) {
    if (!widget.hindi) return state.updatedAgo(now);
    if (!state.live) return 'अभी';
    final last = state.lastFixAt;
    if (last == null) return '—';
    final seconds = now.difference(last).inSeconds;
    if (seconds < 2) return 'अभी';
    if (seconds < 60) return '$seconds सेकंड पहले';
    return '${seconds ~/ 60} मिनट पहले';
  }
}

class _ScreenProjection {
  final LatLng center;
  final double zoom;
  final double camBearing;
  final bool is3d;
  final Matrix4 tilt;
  final Offset screenCenter;

  _ScreenProjection({
    required this.center,
    required this.zoom,
    required this.camBearing,
    required this.is3d,
    required this.tilt,
    required this.screenCenter,
  });

  late final double pxPerGroundPx = (project(const Offset(1, 0)) - project(Offset.zero)).distance;

  Offset ground(LatLng q) => rotateOffset(mercatorDelta(q, center, zoom), -camBearing);

  Offset project(Offset ground) => screenCenter + MatrixUtils.transformPoint(tilt, ground);

  Offset toScreen(LatLng q) => project(ground(q));

  bool pastHorizon(Offset ground) => is3d && TiltView.pastHorizon(ground);

  double depthScaleAt(Offset ground) =>
      (project(ground + const Offset(1, 0)) - project(ground)).distance / pxPerGroundPx;

  double screenYaw(LatLng q, double bearing) {
    final rel = bearing - camBearing;
    if (!is3d) return rel;
    final b = bearing.toRad;
    final step = rotateOffset(Offset(math.sin(b), -math.cos(b)), -camBearing) * 4;
    final d = ground(q);
    final v = project(d + step) - project(d - step);
    if (v.distance < 1e-6) return rel;
    final seen = math.atan2(v.dx, -v.dy / math.cos(TiltView.tiltRad)).toDeg;
    return rel + angleDiffDeg(rel, seen);
  }

  double foreshortening(double yawDeg) {
    if (!is3d) return 1;
    final r = yawDeg.toRad;
    return math.sqrt(
      math.pow(math.sin(r), 2) + math.pow(math.cos(r) * math.cos(TiltView.tiltRad), 2),
    );
  }
}
