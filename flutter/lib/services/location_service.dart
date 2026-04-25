import 'dart:io';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Cross-platform location service for iOS and Android
class LocationService {
  /// Check if location services are enabled
  static Future<bool> isLocationEnabled() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  /// Request location permission with cross-platform handling
  static Future<LocationPermissionStatus> requestPermission() async {
    // Check current permission status
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      // Request permission
      permission = await Geolocator.requestPermission();
    }

    // Map to our status enum
    switch (permission) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return LocationPermissionStatus.granted;
      case LocationPermission.denied:
        return LocationPermissionStatus.denied;
      case LocationPermission.deniedForever:
        return LocationPermissionStatus.permanentlyDenied;
      case LocationPermission.unableToDetermine:
        return LocationPermissionStatus.denied;
    }
  }

  /// Get current position with platform-specific settings
  static Future<LocationResult> getCurrentPosition({
    LocationAccuracy accuracy = LocationAccuracy.medium,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      // Check if location services are enabled
      final serviceEnabled = await isLocationEnabled();
      if (!serviceEnabled) {
        return LocationResult(
          success: false,
          error: 'Location services are disabled. Please enable them in settings.',
          errorType: LocationErrorType.serviceDisabled,
        );
      }

      // Check and request permission
      final permissionStatus = await requestPermission();
      if (permissionStatus != LocationPermissionStatus.granted) {
        if (permissionStatus == LocationPermissionStatus.permanentlyDenied) {
          return LocationResult(
            success: false,
            error: 'Location permission permanently denied. Please enable in app settings.',
            errorType: LocationErrorType.permissionDenied,
          );
        }
        return LocationResult(
          success: false,
          error: 'Location permission denied.',
          errorType: LocationErrorType.permissionDenied,
        );
      }

      // Platform-specific location settings
      LocationSettings locationSettings;
      
      if (Platform.isAndroid) {
        locationSettings = AndroidSettings(
          accuracy: accuracy,
          distanceFilter: 10,
          forceLocationManager: false,
          intervalDuration: const Duration(seconds: 1),
        );
      } else if (Platform.isIOS) {
        locationSettings = AppleSettings(
          accuracy: accuracy,
          activityType: ActivityType.other,
          distanceFilter: 10,
          pauseLocationUpdatesAutomatically: true,
          showBackgroundLocationIndicator: false,
        );
      } else {
        locationSettings = LocationSettings(
          accuracy: accuracy,
          distanceFilter: 10,
        );
      }

      // Get position with timeout
      final position = await Geolocator.getCurrentPosition(
        locationSettings: locationSettings,
      ).timeout(timeout);

      return LocationResult(
        success: true,
        position: position,
      );
    } catch (e) {
      return LocationResult(
        success: false,
        error: 'Failed to get location: ${e.toString()}',
        errorType: LocationErrorType.unknown,
      );
    }
  }

  /// Open app settings for permission management
  static Future<bool> openAppSettings() async {
    return await Geolocator.openAppSettings();
  }

  /// Open location settings
  static Future<bool> openLocationSettings() async {
    return await Geolocator.openLocationSettings();
  }

  /// Calculate distance between two points in meters
  static double calculateDistance(
    double startLat,
    double startLong,
    double endLat,
    double endLong,
  ) {
    return Geolocator.distanceBetween(startLat, startLong, endLat, endLong);
  }

  /// Format position as a readable string
  static String formatPosition(Position position) {
    return 'Lat: ${position.latitude.toStringAsFixed(6)}, '
        'Long: ${position.longitude.toStringAsFixed(6)}';
  }

  /// Format position as a short string
  static String formatPositionShort(Position position) {
    return '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}';
  }
}

/// Location permission status
enum LocationPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
}

/// Location error types
enum LocationErrorType {
  serviceDisabled,
  permissionDenied,
  timeout,
  unknown,
}

/// Result class for location requests
class LocationResult {
  final bool success;
  final Position? position;
  final String? error;
  final LocationErrorType? errorType;

  LocationResult({
    required this.success,
    this.position,
    this.error,
    this.errorType,
  });
}
