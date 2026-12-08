# Indian Railway Tracking

An Android and Flutter demo for the New Delhi (NDLS) to Agra Cantt (AGC) corridor. It draws a
train consist on an interactive satellite or street map, snaps device GPS fixes to railway track,
and routes through an OpenStreetMap-derived rail graph.

## Tracking modes

- **Demo simulation:** follows the bundled NDLS–AGC route with a generated timetable-style speed
  curve (up to 130 km/h). It is simulated movement, not an Indian Railways timetable or live train
  position.
- **Device GPS:** uses this phone's location and reported speed, filters poor fixes, and snaps the
  result to the bundled rail network. This is not train identification or a live railway feed.

The app has no backend, account system, or live train API. Train sprites are baked locally and show
a WAP-7-style electric locomotive with LHB-style passenger coaches. Map tiles are loaded from the
configured public map providers and need an internet connection.

## Setup

1. Install Flutter with Dart `^3.13.7` and the Android SDK.
2. Run `flutter pub get`.
3. Run `flutter run` to launch on a connected device or emulator.
4. Grant location permission and choose **Live GPS** in Settings to use device tracking.

Useful local checks:

```sh
flutter analyze
flutter test
flutter build apk
```

## Data and attribution

The bundled New Delhi–Agra corridor graph is derived from OpenStreetMap railway ways and station
nodes in the Delhi–Mathura–Agra region. Station coordinates, names, and references come from the
OSM extract; track geometry is simplified for routing and display. OSM data is available under the
[ODbL](https://www.openstreetmap.org/copyright); © OpenStreetMap contributors. The graph records
its source date in `assets/geo/rail_graph_v1.json`.

The project is based on [Chayan's live train tracking Flutter demo](https://github.com/chayanforyou/live_train_tracking_flutter_demo).
The upstream repository does not provide a reuse license in the checked-out source, so permission
for redistribution has not been confirmed. Preserve this attribution and verify the author's terms
before redistributing the app or source.

## Project layout

```text
lib/src/core/       # geo maths, snapping, and corner rounding
lib/src/rail/       # graph loading, routing, and track snapping
lib/src/train/      # consist layout, motion filter, sprite atlas and painter
lib/src/map/        # tilted map camera, track bed, and gestures
lib/src/tracking/   # Riverpod demo and device GPS pipeline
lib/src/ui/         # map screen and controls
assets/geo/         # OSM-derived NDLS–AGC rail graph
assets/train/       # generated sprite flipbooks
tools/              # graph and sprite generation scripts
test/               # unit and widget tests
```

## Regenerating assets

- **Graph:** download an Overpass JSON extract containing railway=rail ways with node refs and
  geometry, plus railway=station/halt nodes, then run
  `python3 tools/build_rail_graph.py <overpass.json> [assets/geo/rail_graph_v1.json]`. Include the
  way node references and coordinate-bearing node objects in the export. The builder
  filters metro and non-mainline service tracks and preserves OSM station references and source
  timestamp. Attribute any redistributed OSM-derived data under ODbL.
- **Train sprites:** run `python3 tools/gen_consist_atlas.py [out_dir]`; requires `numpy` and
  `pillow` already available in the local Python environment.

## Original project

Original project and author: [Chayan — live_train_tracking_flutter_demo](https://github.com/chayanforyou/live_train_tracking_flutter_demo).
This fork adapts the bundled corridor and presentation for Indian Railways while retaining the
original app architecture and attribution. Reuse and redistribution terms remain unverified.
