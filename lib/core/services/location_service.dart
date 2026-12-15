import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

/// Shared file: changes need team approval.
/// [currentPosition] is built by work area D.
///
/// The phone's GPS position, for proof of work. Foreground only: the app
/// never tracks location in the background.
class LocationService {
  /// How long to wait for a fresh GPS fix before using the last known one.
  static const fixTimeout = Duration(seconds: 15);

  /// The current position, or null when it isn't available: permission was
  /// refused, location is switched off, or there's no fix. The proof screen
  /// should then explain to the user why it can't continue.
  ///
  /// Never throws.
  Future<Position?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: fixTimeout,
          ),
        );
      } catch (error) {
        // No fresh fix in time (common indoors and on emulators):
        // use the phone's last known position if it has one.
        debugPrint('LocationService: no fresh fix ($error)');
        return await Geolocator.getLastKnownPosition();
      }
    } catch (error) {
      debugPrint('LocationService: location unavailable ($error)');
      return null;
    }
  }
}
