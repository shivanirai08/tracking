# train_tracking

Demo app: live-tracks a Bangladesh Railway train on a tilted satellite map, with
a multi-car "3D" train drawn from pre-rendered sprite flipbooks. No backend, no
uploads, no Google Maps API key.

## Project structure

```
lib/
  main.dart
  src/
    core/         geo maths (distance, bearing, snapping, corner rounding), polyline decoding
    rail/         rail network loader and station-to-station graph (routing, snapping)
    train/        consist layout, sprite atlas, sprite painter, motion filter and timetable curve
    map/          tilt camera, track bed layer + styles (ballast, sleepers, rails), gestures
    tracking/     Riverpod state: TrackingNotifier (demo + GPS pipeline), location source
    ui/
      screens/    live_map_screen.dart, the only screen (camera, gestures, drawing)
      widgets/    map controls, status sheet, overlays (station label, chips, pins)
assets/
  geo/            stations and rail lines (JSON)
  train/          sprite flipbooks (PNG + JSON)
tools/            gen_consist_atlas.py, bakes the train sprites
test/             mirrors lib/src (core, rail, train, map, tracking)
docs/             REVERSE_ENGINEERING.md, screenshots/
```