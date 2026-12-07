import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:train_tracking/src/train/sample_train.dart';

/// Small on-device JSON store for the demo's saved sample services.
class SavedTripsStore {
  static const _fileName = 'railsathi_saved_trips.json';
  static const _languageFileName = 'railsathi_language.txt';

  Future<File> _file() async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/$_fileName');
  }

  Future<Set<String>> load() async {
    final file = await _file();
    if (!await file.exists()) return <String>{};
    try {
      final data = jsonDecode(await file.readAsString()) as List;
      return data.cast<String>().toSet();
    } on FormatException {
      return <String>{};
    } on TypeError {
      return <String>{};
    }
  }

  Future<void> save(Set<String> numbers) async {
    final file = await _file();
    await file.writeAsString(jsonEncode(numbers.toList()..sort()));
  }

  Future<List<SampleTrain>> savedTrains() async {
    final numbers = await load();
    return SampleTrain.all.where((train) => numbers.contains(train.number)).toList();
  }

  Future<bool> loadHindi() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/$_languageFileName');
    return await file.exists() && (await file.readAsString()).trim() == 'hi';
  }

  Future<void> saveHindi(bool hindi) async {
    final directory = await getApplicationDocumentsDirectory();
    await File('${directory.path}/$_languageFileName').writeAsString(hindi ? 'hi' : 'en');
  }
}
