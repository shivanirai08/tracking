import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:train_tracking/src/core/geo.dart';

typedef Fix = ({LatLng pos, double? speedKmh, double? accuracyM, DateTime time, bool mocked});

abstract interface class LocationSource {
  Future<String?> prepare();

  Stream<Fix> fixes();
}

class DeviceLocation implements LocationSource {
  const DeviceLocation();

  @override
  Future<String?> prepare() async {
    if (!(await Permission.locationWhenInUse.request()).isGranted) {
      return 'Location permission denied';
    }
    if (!await Geolocator.isLocationServiceEnabled()) return 'Turn on location services';
    return null;
  }

  @override
  Stream<Fix> fixes() =>
      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).map(
        (p) => (
          pos: LatLng(p.latitude, p.longitude),
          speedKmh: p.speed >= 0 ? p.speed * 3.6 : null,
          accuracyM: p.accuracy,
          time: p.timestamp,
          mocked: p.isMocked,
        ),
      );
}

final locationSourceProvider = Provider<LocationSource>((ref) => const DeviceLocation());

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
