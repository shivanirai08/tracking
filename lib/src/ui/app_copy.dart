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
