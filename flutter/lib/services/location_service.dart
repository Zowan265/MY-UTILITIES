import 'dart:io';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

/// Cross-platform location service for iOS and Android with global support
class LocationService {
  // Nominatim API for reverse geocoding (free, no API key needed)
  static const String _nominatimBaseUrl = 'https://nominatim.openstreetmap.org';
  
  /// Check if location services are enabled
  static Future<bool> isLocationEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (e) {
      return false;
    }
  }

  /// Check current permission status
  static Future<LocationPermissionStatus> checkPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      return _mapPermission(permission);
    } catch (e) {
      return LocationPermissionStatus.denied;
    }
  }

  /// Request location permission with cross-platform handling
  static Future<LocationPermissionStatus> requestPermission() async {
    try {
      // Check current permission status
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        // Request permission
        permission = await Geolocator.requestPermission();
      }

      return _mapPermission(permission);
    } catch (e) {
      return LocationPermissionStatus.denied;
    }
  }

  static LocationPermissionStatus _mapPermission(LocationPermission permission) {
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

  /// Get current position with platform-specific settings and global support
  static Future<LocationResult> getCurrentPosition({
    LocationAccuracy accuracy = LocationAccuracy.medium,
    Duration timeout = const Duration(seconds: 30),
    bool includeAddress = false,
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
      LocationSettings locationSettings = _getLocationSettings(accuracy);

      // Get position with timeout
      final position = await Geolocator.getCurrentPosition(
        locationSettings: locationSettings,
      ).timeout(timeout, onTimeout: () {
        throw LocationTimeoutException('Location request timed out');
      });

      // Optionally get address from coordinates
      String? address;
      String? country;
      String? city;
      String? region;
      
      if (includeAddress) {
        final addressInfo = await reverseGeocode(position.latitude, position.longitude);
        if (addressInfo != null) {
          address = addressInfo['display_name'];
          country = addressInfo['country'];
          city = addressInfo['city'];
          region = addressInfo['region'];
        }
      }

      return LocationResult(
        success: true,
        position: position,
        address: address,
        country: country,
        city: city,
        region: region,
      );
    } on LocationTimeoutException catch (e) {
      return LocationResult(
        success: false,
        error: e.message,
        errorType: LocationErrorType.timeout,
      );
    } catch (e) {
      return LocationResult(
        success: false,
        error: 'Failed to get location: ${e.toString()}',
        errorType: LocationErrorType.unknown,
      );
    }
  }

  /// Get last known position (faster, less accurate)
  static Future<LocationResult> getLastKnownPosition() async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position != null) {
        return LocationResult(success: true, position: position);
      }
      return LocationResult(
        success: false,
        error: 'No last known position available',
        errorType: LocationErrorType.unknown,
      );
    } catch (e) {
      return LocationResult(
        success: false,
        error: 'Failed to get last position: ${e.toString()}',
        errorType: LocationErrorType.unknown,
      );
    }
  }

  /// Get platform-specific location settings
  static LocationSettings _getLocationSettings(LocationAccuracy accuracy) {
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: 10,
        forceLocationManager: false,
        intervalDuration: const Duration(seconds: 1),
        // Use Google Play Services if available
        useMSLAltitude: false,
      );
    } else if (Platform.isIOS) {
      return AppleSettings(
        accuracy: accuracy,
        activityType: ActivityType.other,
        distanceFilter: 10,
        pauseLocationUpdatesAutomatically: true,
        showBackgroundLocationIndicator: false,
      );
    } else {
      return LocationSettings(
        accuracy: accuracy,
        distanceFilter: 10,
      );
    }
  }

  /// Reverse geocode coordinates to get address (works globally)
  static Future<Map<String, String>?> reverseGeocode(double lat, double lon) async {
    try {
      final url = Uri.parse(
        '$_nominatimBaseUrl/reverse?format=json&lat=$lat&lon=$lon&zoom=18&addressdetails=1'
      );
      
      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'SmartPayUtility/1.0',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final address = data['address'] as Map<String, dynamic>?;
        
        return {
          'display_name': data['display_name'] ?? '',
          'country': address?['country'] ?? '',
          'country_code': address?['country_code']?.toUpperCase() ?? '',
          'region': address?['state'] ?? address?['region'] ?? address?['province'] ?? '',
          'city': address?['city'] ?? address?['town'] ?? address?['village'] ?? address?['municipality'] ?? '',
          'district': address?['suburb'] ?? address?['district'] ?? address?['neighbourhood'] ?? '',
          'road': address?['road'] ?? '',
          'postcode': address?['postcode'] ?? '',
        };
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Search for a location by name (global geocoding)
  static Future<List<LocationSearchResult>> searchLocation(String query, {int limit = 5}) async {
    try {
      final url = Uri.parse(
        '$_nominatimBaseUrl/search?format=json&q=${Uri.encodeComponent(query)}&limit=$limit&addressdetails=1'
      );
      
      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'SmartPayUtility/1.0',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => LocationSearchResult(
          displayName: item['display_name'] ?? '',
          latitude: double.tryParse(item['lat']?.toString() ?? '') ?? 0,
          longitude: double.tryParse(item['lon']?.toString() ?? '') ?? 0,
          type: item['type'] ?? '',
          country: item['address']?['country'] ?? '',
          city: item['address']?['city'] ?? item['address']?['town'] ?? '',
        )).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Open app settings for permission management
  static Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (e) {
      return false;
    }
  }

  /// Open location settings
  static Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (e) {
      return false;
    }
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

  /// Calculate distance in kilometers
  static double calculateDistanceKm(
    double startLat,
    double startLong,
    double endLat,
    double endLong,
  ) {
    return calculateDistance(startLat, startLong, endLat, endLong) / 1000;
  }

  /// Format distance for display
  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.toStringAsFixed(0)} m';
    } else {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }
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

  /// Format coordinates as DMS (Degrees, Minutes, Seconds)
  static String formatAsDMS(double lat, double lon) {
    String latDir = lat >= 0 ? 'N' : 'S';
    String lonDir = lon >= 0 ? 'E' : 'W';
    
    lat = lat.abs();
    lon = lon.abs();
    
    int latDeg = lat.floor();
    int latMin = ((lat - latDeg) * 60).floor();
    double latSec = ((lat - latDeg) * 60 - latMin) * 60;
    
    int lonDeg = lon.floor();
    int lonMin = ((lon - lonDeg) * 60).floor();
    double lonSec = ((lon - lonDeg) * 60 - lonMin) * 60;
    
    return "$latDeg°$latMin'${latSec.toStringAsFixed(1)}\"$latDir, "
        "$lonDeg°$lonMin'${lonSec.toStringAsFixed(1)}\"$lonDir";
  }

  /// Get a Google Maps URL for the coordinates
  static String getGoogleMapsUrl(double lat, double lon) {
    return 'https://www.google.com/maps?q=$lat,$lon';
  }

  /// Get an OpenStreetMap URL for the coordinates
  static String getOSMUrl(double lat, double lon, {int zoom = 17}) {
    return 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=$zoom/$lat/$lon';
  }

  /// Stream position updates
  static Stream<Position> getPositionStream({
    LocationAccuracy accuracy = LocationAccuracy.medium,
    int distanceFilter = 10,
  }) {
    return Geolocator.getPositionStream(
      locationSettings: _getLocationSettings(accuracy),
    );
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
  final String? address;
  final String? country;
  final String? city;
  final String? region;

  LocationResult({
    required this.success,
    this.position,
    this.error,
    this.errorType,
    this.address,
    this.country,
    this.city,
    this.region,
  });

  /// Get formatted location string
  String get locationString {
    if (city != null && country != null) {
      return '$city, $country';
    }
    if (address != null) {
      return address!;
    }
    if (position != null) {
      return LocationService.formatPositionShort(position!);
    }
    return 'Unknown location';
  }
}

/// Search result for location search
class LocationSearchResult {
  final String displayName;
  final double latitude;
  final double longitude;
  final String type;
  final String country;
  final String city;

  LocationSearchResult({
    required this.displayName,
    required this.latitude,
    required this.longitude,
    required this.type,
    required this.country,
    required this.city,
  });
}

/// Custom exception for location timeout
class LocationTimeoutException implements Exception {
  final String message;
  LocationTimeoutException(this.message);
  
  @override
  String toString() => message;
}
