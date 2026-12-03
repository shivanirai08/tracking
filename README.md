# Live Train Tracking

A Flutter demo that live-tracks a Bangladesh Railway train on a tilted satellite map. The train is
drawn in "3D" from pre-rendered sprite flipbooks and follows the real rail network. No backend, no
uploads, no Google Maps API key.

https://github.com/user-attachments/assets/b3f7a540-ebf0-4dcc-bbcf-43cc1d46e6c9

## Download

Get the Android APK from the
[latest release](https://github.com/chayanforyou/live_train_tracking_flutter_demo/releases/latest)
or download it directly:
[train_tracking.apk](https://github.com/chayanforyou/live_train_tracking_flutter_demo/releases/latest/download/train_tracking.apk).

## Key Features

* **3D train on a tilted map:** every vehicle picks the sprite frame for the rail bearing under it,
  so the train bends round curves.
* **Real rail network:** a graph of Bangladesh's stations, junctions and track with smoothed corners
  and shortest-path routing.
* **Demo and live GPS:** a Dhaka → Chattogram simulation on a timetable speed curve, or the phone's
  GPS snapped to the track with outlier filtering.
* **Map controls:** satellite or street basemap, 2D/3D, pinch zoom, rotate, compass and a follow
  camera.
* **Live tuning:** demo speed, coach ক position, coach gap, station names and the coach pin, from
  the settings panel.

## How to Run

1. **Flutter SDK** with Dart `^3.13.7`.
2. **Run:** `flutter pub get` then `flutter run`.
3. **Live GPS:** allow location access and pick *Live GPS* in Settings.

## Tech Stack

* **[Flutter](https://flutter.dev):** UI and custom painting of the track and train.
* **[flutter_map](https://pub.dev/packages/flutter_map):** map tiles from Esri World Imagery and
  OpenStreetMap.
* **[flutter_riverpod](https://pub.dev/packages/flutter_riverpod):** tracking state.
* **[geolocator](https://pub.dev/packages/geolocator)** and
  **[permission_handler](https://pub.dev/packages/permission_handler):** live GPS.
* **[wakelock_plus](https://pub.dev/packages/wakelock_plus):** keeps the screen on while tracking.

## Project Structure

```
lib/src/
  core/       # geo maths: distance, bearing, snapping, corner rounding
  rail/       # rail graph loader, routing and snapping
  train/      # consist layout, sprite atlas and painter, motion filter
  map/        # tilt camera, track bed layer, gestures
  tracking/   # Riverpod state: demo and GPS pipeline
  ui/         # live map screen and widgets
assets/
  geo/        # rail_graph_v1.json
  train/      # sprite flipbooks (PNG + JSON)
tools/        # data and sprite bake scripts
test/         # mirrors lib/src
```

## Tools

* **Rail graph:** `python3 -I tools/build_rail_graph.py <nodes.json> <edges.json> [assets/geo/rail_graph_v1.json]`
* **Train sprites:** `python3 tools/gen_consist_atlas.py [out_dir]`, needs `numpy` and `pillow`.

## Support & Contributions

Found a bug or have an idea? **Open an issue** or send a **pull request**.
