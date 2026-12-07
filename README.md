# RailSaathi — India Train Journey Demo

A Flutter resume project for an India-focused train journey experience. It uses sample data and a
simulated train position; it does not provide official Indian Railways running status, live train
tracking, booking, or verified timetable information. Phone GPS mode tracks this device, not a train,
and snaps its location to the short sample corridor; locations elsewhere can show as off track. No
backend or Google Maps API key is used.

This workspace was based on [live_train_tracking_flutter_demo](https://github.com/chayanforyou/live_train_tracking_flutter_demo).
The upstream repository has no visible `LICENSE` or `COPYING` file, so reuse and redistribution
terms have not been verified. Attribution does not grant a license. Keep this credit and obtain
permission or confirm licensing before publishing a redistributed fork.

https://github.com/user-attachments/assets/b3f7a540-ebf0-4dcc-bbcf-43cc1d46e6c9

## Download

Build and run this workspace locally using the instructions below.

## Key Features

* **3D train on a tilted map:** every vehicle picks the sprite frame for the rail bearing under it,
  so the train bends round curves.
* **Train search:** filter fictional sample services by train number, name, origin, destination or
  intermediate station. Save trips locally on the device.
* **Journey map:** a simulated New Delhi → Mathura → Agra Cantt corridor, with a station list,
  progress, speed, estimated arrival and clearly marked sample delay. Select a sample service to
  show its name and number. Its line geometry is schematic, not verified track data.
* **Hindi and English:** switch search, journey status, station details, map controls and settings
  between Hindi and English; the choice is saved on the device.
* **Demo and phone GPS:** a sample simulation or the phone's GPS snapped to the sample corridor with
  outlier filtering; this is not train GPS tracking.
* **Map controls:** satellite or street basemap, 2D/3D, pinch zoom, rotate, compass and a follow
  camera.
* **Live tuning:** demo speed, coach position, coach gap, station names and the coach pin, from
  the settings panel.

## Resume Project Checklist

- [x] India-focused sample train search, including origin, destination and intermediate stations.
- [x] Route/station list, journey progress, simulated ETA and explicitly marked sample delay.
- [x] On-device saved trips and a remembered Hindi/English selection.
- [x] Clear disclosure that the app has no official Indian Railways running-status feed.
- [ ] Upstream license terms still need verification; the upstream repository has no visible license file.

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
  geo/        # india_demo_v1.json (schematic app demo) and rail_graph_v1.json (upstream graph)
  train/      # sprite flipbooks (PNG + JSON)
tools/        # data and sprite bake scripts
test/         # mirrors lib/src
```

## Tools

* **Rail graph:** `python3 -I tools/build_rail_graph.py <nodes.json> <edges.json> [assets/geo/rail_graph_v1.json]`
* **Train sprites:** `python3 tools/gen_consist_atlas.py [out_dir]`, needs `numpy` and `pillow`.

## Support & Contributions

Found a bug or have an idea? **Open an issue** or send a **pull request**.
