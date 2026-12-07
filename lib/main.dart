import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:train_tracking/src/ui/screens/live_map_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const ProviderScope(child: TrainApp()));
}

class TrainApp extends StatelessWidget {
  const TrainApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Indian Railway Tracking',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const LiveMapScreen(),
    );
  }
}
