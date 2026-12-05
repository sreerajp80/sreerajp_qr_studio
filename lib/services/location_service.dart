import 'package:geolocator/geolocator.dart';
import 'package:sreerajp_qr_studio/core/logging/app_logger.dart';
import 'package:sreerajp_qr_studio/models/location_result.dart';

/// Asks for location permission; returns how much access was allowed.
typedef LocationPermissionRequest = Future<LocationAccess> Function();

/// Reads the current position as latitude and longitude.
typedef PositionReader =
    Future<({double latitude, double longitude})> Function();

/// One-time device location lookup (used to fill a CodeForge location code).
///
/// Permission is requested only when this is called (point of use). The
/// service never throws and holds no user-visible text; the screen picks the
/// wording from the returned [LocationResult].
class LocationService {
  final LocationPermissionRequest _requestPermission;
  final PositionReader _readPosition;

  LocationService({
    LocationPermissionRequest? requestPermission,
    PositionReader? readPosition,
  }) : _requestPermission = requestPermission ?? _defaultRequestPermission,
       _readPosition = readPosition ?? _defaultReadPosition;

  /// Uses geolocator rather than permission_handler: on Android 12+ the user
  /// can pick "Approximate", and permission_handler then reports the whole
  /// location group as denied. Geolocator counts either grant as allowed and
  /// tells precise from approximate. The manifest declares coarse location
  /// only, so today this returns approximate; precise is kept for a future
  /// Android location button.
  static Future<LocationAccess> _defaultRequestPermission() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return LocationAccess.denied;
    }
    final accuracy = await Geolocator.getLocationAccuracy();
    return accuracy == LocationAccuracyStatus.reduced
        ? LocationAccess.approximate
        : LocationAccess.precise;
  }

  static Future<({double latitude, double longitude})>
  _defaultReadPosition() async {
    final position = await Geolocator.getCurrentPosition(
      // The app holds coarse location only, so ask for the low-power
      // (network) provider; it suits coarse access and does not turn on GPS.
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return (latitude: position.latitude, longitude: position.longitude);
  }

  /// Asks for permission, then reads the current position.
  Future<LocationResult> getCurrentLocation() async {
    final LocationAccess access;
    try {
      access = await _requestPermission();
      if (access == LocationAccess.denied) {
        return const LocationResult.permissionDenied();
      }
    } catch (e, st) {
      AppLogger.error(
        'Location permission request failed',
        error: e,
        stackTrace: st,
      );
      return const LocationResult.failed();
    }

    try {
      final position = await _readPosition();
      return LocationResult.success(
        latitude: position.latitude,
        longitude: position.longitude,
        isApproximate: access == LocationAccess.approximate,
      );
    } catch (e, st) {
      AppLogger.error(
        'Reading current position failed',
        error: e,
        stackTrace: st,
      );
      return const LocationResult.failed();
    }
  }
}
