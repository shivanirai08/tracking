import 'package:flutter/painting.dart';

import 'package:train_tracking/src/map/track_bed.dart';

// Bottom to top, map px at the follow zoom. Stacked because a line can't be offset sideways:
// a wide rail stroke under a narrower gravel one leaves two thin rails.
const _sleeperDash = [2.2, 3.6];
const List<BedStroke> satelliteTrack = [
  (width: 34.0, color: Color(0x3026231D), dash: null), // soft shadow at the toe
  (width: 29.0, color: Color(0x997E7361), dash: null), // earth-stone slope
  (width: 25.0, color: Color(0xFF8D806D), dash: null), // compacted soil-stone shoulder
  (width: 19.6, color: Color(0xFF6A635A), dash: null), // ballast toe, darker stones
  (width: 17.4, color: null, dash: null),
  (width: 14.4, color: Color(0xFF5F584F), dash: _sleeperDash), // concrete sleepers
  (width: 10.0, color: Color(0xFF3F3631), dash: null), // rail sides: rusty iron
  (width: 9.0, color: Color(0xFF7E7F80), dash: null), // rail heads: worn steel
  (width: 6.4, color: null, dash: null), // gravel between the rails
  (width: 6.4, color: Color(0xFF5F584F), dash: _sleeperDash),
];

/// Flat cartographic track in the OSM palette, so it doesn't look pasted on the street map.
const List<BedStroke> streetTrack = [
  (width: 15.0, color: Color(0x40000000), dash: null), // thin outline
  (width: 13.6, color: Color(0xFFE4DFD6), dash: null), // pale bed
  (width: 11.0, color: Color(0xFFB3ACA1), dash: _sleeperDash), // sleepers
  (width: 7.6, color: Color(0xFF5B6168), dash: null), // rails (slate)
  (width: 5.8, color: Color(0xFFE4DFD6), dash: null), // bed between them
  (width: 5.8, color: Color(0xFFB3ACA1), dash: _sleeperDash),
];
