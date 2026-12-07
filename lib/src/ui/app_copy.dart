import 'package:train_tracking/src/train/train_motion.dart';

class AppCopy {
  final bool hindi;
  const AppCopy(this.hindi);

  String get appName => 'RailSaathi';
  String get findTrain => hindi ? 'ट्रेन खोजें' : 'Find a train';
  String get searchHint => hindi ? 'ट्रेन का नाम, नंबर या स्टेशन' : 'Train name, number or station';
  String get searchSubtitle => hindi ? 'नमूना ट्रेन या स्टेशन से खोजें।' : 'Search sample services by train or station.';
  String get disclaimer => hindi
      ? 'केवल डेमो — ट्रेन, समय और स्थिति काल्पनिक नमूना डेटा हैं।'
      : 'Demo only — train names, timings and running status are fictional sample data.';
  String get noResults => hindi ? 'इस खोज से कोई नमूना ट्रेन नहीं मिली।' : 'No sample trains match that search.';
  String get savedTrips => hindi ? 'सहेजी गई यात्राएँ' : 'Saved trips';
  String get emptySaved => hindi ? 'अभी कोई यात्रा सहेजी नहीं गई।' : 'No saved trips yet.';
  String get removeSaved => hindi ? 'सहेजी यात्रा हटाएँ' : 'Remove saved trip';
  String get saveTrip => hindi ? 'यात्रा सहेजें' : 'Save trip';
  String get viewDemo => hindi ? 'डेमो देखें' : 'View demo';
  String get onTimeSample => hindi ? 'समय पर · नमूना' : 'On time · sample';
  String get lateSample => hindi ? '12 मिनट देर · नमूना' : '12 min late · sample';
  String get sampleOnly => hindi ? 'नमूना' : 'Sample';
  String get sampleDelay => hindi ? 'नमूना देरी' : 'SAMPLE DELAY';
  String sampleDelayValue(int minutes) => minutes == 0
      ? onTimeSample
      : hindi ? '+$minutes मिनट · नमूना' : '+$minutes min · sample';
  String motionLabel(MotionKind kind) => switch (kind) {
    MotionKind.unknown => hindi ? 'लोकेशन खोज रहे हैं' : 'Locating',
    MotionKind.waiting => hindi ? 'रुककर इंतज़ार' : 'Waiting',
    MotionKind.confirming => hindi ? 'दिशा जाँच रहे हैं' : 'Confirming',
    MotionKind.moving => hindi ? 'चल रही है' : 'Moving',
    MotionKind.approaching => hindi ? 'स्टेशन के पास' : 'Approaching',
    MotionKind.stopped => hindi ? 'रुकी हुई' : 'Stopped',
    MotionKind.atStation => hindi ? 'स्टेशन पर' : 'At station',
    MotionKind.offLine => hindi ? 'ट्रैक से दूर' : 'Off the line',
  };
  String get awayFromTrack => hindi ? 'ट्रैक से दूर' : 'Away from the track';
  String get positionUpdated => hindi ? 'लोकेशन अपडेट हुई' : 'Position updated';
  String get ignored => hindi ? 'अनदेखा किया' : 'Ignored';
  String get waitingForGps => hindi ? 'GPS की प्रतीक्षा…' : 'Waiting for GPS…';
  String status(String value) {
    if (!hindi) return value;
    if (value == 'Loading…') return 'लोड हो रहा है…';
    if (value == 'Waiting for GPS…') return waitingForGps;
    if (value == 'Location permission denied') return 'लोकेशन अनुमति नहीं मिली';
    if (value == 'Turn on location services') return 'लोकेशन सेवा चालू करें';
    if (value.startsWith('Could not load map data:')) return 'मैप डेटा लोड नहीं हो सका: ${value.substring(value.indexOf(':') + 1).trim()}';
    if (value.startsWith('GPS error:')) return 'GPS त्रुटि: ${value.substring(value.indexOf(':') + 1).trim()}';
    return value;
  }

  String rejectedFix(String value) {
    if (!hindi) return value;
    return switch (value) {
      'mock location detected' => 'नकली लोकेशन मिली',
      'position outside India' => 'लोकेशन भारत के बाहर है',
      'position was too old' => 'लोकेशन बहुत पुरानी थी',
      'same position as the last one' => 'लोकेशन में बदलाव नहीं हुआ',
      'position jumped too far' => 'लोकेशन में बहुत बड़ा बदलाव था',
      _ => value,
    };
  }
  String get settings => hindi ? 'सेटिंग्स' : 'Settings';
  String get dataSource => hindi ? 'डेटा स्रोत' : 'DATA SOURCE';
  String get demoSimulation => hindi ? 'डेमो सिमुलेशन' : 'Demo simulation';
  String get liveGps => hindi ? 'लाइव GPS' : 'Live GPS';
  String get thisPhone => hindi ? 'इस फ़ोन की लोकेशन' : 'This phone’s location';
  String get demoSpeed => hindi ? 'डेमो गति' : 'DEMO SPEED';
  String get topSpeed => hindi ? 'अधिकतम' : 'top';
  String get realSpeedHint => hindi ? 'लाइव GPS फ़ोन की वास्तविक गति दिखाता है।' : 'Live GPS uses the phone’s speed.';
  String get coachPosition => hindi ? 'कोच की स्थिति' : 'COACH POSITION';
  String get firstCoach => hindi ? 'पहला कोच' : 'First coach';
  String get lastCoach => hindi ? 'आख़िरी कोच' : 'Last coach';
  String get firstCoachHint => hindi ? 'लोकोमोटिव के ठीक पीछे।' : 'Right behind the locomotive.';
  String get lastCoachHint => hindi ? 'ट्रेन के सबसे पीछे।' : 'At the end of the train.';
  String get coachGap => hindi ? 'कोच के बीच दूरी' : 'COACH GAP';
  String get gapDescription => hindi ? 'वाहनों के बीच दूरी; हर वाहन 4 यूनिट लंबा है।' : 'Space between vehicles; each vehicle is 4 units long.';
  String get map => hindi ? 'मैप' : 'MAP';
  String get stationNames => hindi ? 'स्टेशन के नाम' : 'Station names';
  String get coachPin => hindi ? 'कोच पिन' : 'Coach pin';
  String get mapLabel => hindi ? 'मैप' : 'Map';
  String get satellite => hindi ? 'सैटेलाइट' : 'Satellite';
  String get followTrain => hindi ? 'ट्रेन का अनुसरण करें' : 'Follow train';
  String get routeStations => hindi ? 'रूट और स्टेशन' : 'Route & stations';
  String get nextStop => hindi ? 'अगला स्टेशन' : 'Next stop';
  String get distance => hindi ? 'दूरी' : 'Distance';
  String get sampleEta => hindi ? 'नमूना ETA' : 'Sample ETA';
  String get estimateEta => hindi ? 'अनुमानित ETA' : 'Estimated ETA';
  String etaHeading(bool live) => hindi
      ? live ? 'अगला · अनुमानित ETA' : 'अगला · नमूना ETA'
      : live ? 'NEXT · ETA ESTIMATE' : 'NEXT · SAMPLE ETA';
  String delayHeading(bool live) => hindi
      ? live ? 'देरी' : 'नमूना देरी'
      : live ? 'DELAY' : 'SAMPLE DELAY';
  String get upcoming => hindi ? 'आगे' : 'Upcoming';
  String get passed => hindi ? 'पार हो चुका' : 'Passed';
  String get atStation => hindi ? 'यहाँ' : 'At station';
  String get routeDemoNote => hindi
      ? 'यह नमूना रूट है। नक्शे की लाइन आधिकारिक रेल डेटा नहीं है।'
      : 'Sample route only. Map geometry is not official rail data.';
  String get routeEnds => hindi ? 'प्रस्थान से गंतव्य तक' : 'Origin to destination';
  String get sampleDistance => hindi ? 'नमूना दूरी' : 'Sample distance';
  String calculatedEtaNote(bool live) => hindi
      ? live ? 'ETA फ़ोन के GPS और गति से अनुमानित है; यह ट्रेन का लाइव स्टेटस नहीं है।' : 'नमूना ETA सिमुलेशन से अनुमानित है; यह लाइव रनिंग स्टेटस नहीं है।'
      : live ? 'ETA is estimated from phone GPS and speed, not live train status.' : 'Sample ETA is simulated and is not live running status.';
  String get journeyProgress => hindi ? 'यात्रा की प्रगति' : 'Journey progress';
  String get switchTo2d => hindi ? '2D दृश्य' : 'Switch to 2D';
  String get switchTo3d => hindi ? '3D दृश्य' : 'Switch to 3D';

  String station(String english) {
    if (!hindi) return english;
    return switch (english) {
      'New Delhi' => 'नई दिल्ली',
      'Mathura Junction' => 'मथुरा जंक्शन',
      'Agra Cantt' => 'आगरा कैंट',
      _ => english,
    };
  }
}
