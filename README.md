# Train Tracking Demo

A Flutter app that displays a moving train on an interactive map. It includes a simulated journey
and a device GPS mode, with train movement shown against a bundled railway network.

## Features

- **Simulation:** animates a train along the bundled route with a generated speed profile. The
  position and speed are simulated; they do not represent a live service or published timetable.
- **Device GPS:** displays the device's location and reported speed, filters inaccurate fixes, and
  snaps the result to nearby railway track. This mode does not identify a train or connect to a live
  railway feed.
- **Interactive map:** supports map movement and displays the railway network with a custom train
  consist illustration.

The app has no backend, account system, or live train API. Map tiles are provided by the configured
map services and require an internet connection.

## Setup

1. Install Flutter and the Android SDK.
2. Fetch dependencies with `flutter pub get`.
3. Run `flutter run` on a connected device or emulator.
4. Grant location permission and select **Live GPS** in Settings to use device tracking.

## Data and attribution

The bundled rail graph is derived from OpenStreetMap railway ways and station nodes. Track geometry
is simplified for routing and display. The source date is recorded in
`assets/geo/rail_graph_v1.json`. OpenStreetMap data is available under the
[ODbL](https://www.openstreetmap.org/copyright); © OpenStreetMap contributors.

## Project structure

```text
lib/src/core/       # geographic calculations and snapping helpers
lib/src/rail/       # graph loading, routing, and track snapping
lib/src/train/      # train layout, movement, sprite atlas, and painting
lib/src/map/        # map camera, track rendering, and gestures
lib/src/tracking/   # simulation and device GPS state
lib/src/ui/         # map screen and controls
assets/geo/         # bundled railway graph
assets/train/       # train sprite assets
tools/              # graph and sprite generation scripts
test/               # unit and widget tests
```

## Regenerating assets

- **Rail graph:** provide an Overpass JSON export with railway ways, node references and geometry,
  plus station or halt nodes, then run `python3 tools/build_rail_graph.py <overpass.json>
  [assets/geo/rail_graph_v1.json]`. Attribute redistributed OpenStreetMap-derived data under the
  ODbL.
- **Train sprites:** run `python3 tools/gen_consist_atlas.py [out_dir]`. The script requires `numpy`
  and `pillow` in the local Python environment.
