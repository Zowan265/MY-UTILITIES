import 'dart:io';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../constants/malawi_location.dart';

/// Location service tuned for Malawi utility payments (GPS + local geocoding).
class LocationService {
  static const String _nominatimBaseUrl = 'https://nominatim.openstreetmap.org';
  static const Map<String, String> _nominatimHeaders = {
    'User-Agent': 'MyUtilitiesApp/2.0 (Malawi utility payments)',
    'Accept-Language': 'en-MW,en',
  };
  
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

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(timeout, onTimeout: () {
        throw LocationTimeoutException('Location request timed out');
      });

      String? address;
      String? country;
      String? city;
      String? region;
      bool outsideMalawi = !MalawiLocation.contains(
        position.latitude,
        position.longitude,
      );

      if (includeAddress) {
        final addressInfo = await reverseGeocode(
          position.latitude,
          position.longitude,
        );
        if (addressInfo != null) {
          address = formatMalawiAddress(addressInfo);
          country = addressInfo['country'];
          city = addressInfo['city'];
          region = addressInfo['region'];
          final code = (addressInfo['country_code'] ?? '').toUpperCase();
          outsideMalawi = code.isNotEmpty
              ? code != 'MW'
              : !MalawiLocation.contains(position.latitude, position.longitude);
        }
      }

      return LocationResult(
        success: true,
        position: position,
        address: address,
        country: country,
        city: city,
        region: region,
        outsideMalawi: outsideMalawi,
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
    } else if (Platform.isIOS || Platform.isMacOS) {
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

  static bool isInMalawi(double lat, double lon) => MalawiLocation.contains(lat, lon);

  static String formatMalawiAddress(Map<String, String> info) {
    final city = info['city'] ?? '';
    final district = info['district'] ?? '';
    final region = info['region'] ?? '';
    final country = info['country'] ?? 'Malawi';

    final parts = <String>[
      if (city.isNotEmpty) city,
      if (district.isNotEmpty && district != city) district,
      if (region.isNotEmpty) region,
      if (country.isNotEmpty) country,
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    final display = info['display_name'] ?? '';
    return display.isNotEmpty ? display : 'Malawi';
  }

  static LocationResult resultFromPlace(Map<String, dynamic> place) {
    final lat = place['lat'] as double;
    final lon = place['lon'] as double;
    final name = place['name'] as String;
    final region = place['region'] as String? ?? '';
    return LocationResult(
      success: true,
      position: Position(
        latitude: lat,
        longitude: lon,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      ),
      address: region.isNotEmpty ? '$name, $region, Malawi' : '$name, Malawi',
      city: name,
      region: region,
      country: 'Malawi',
      outsideMalawi: false,
    );
  }

  /// Reverse geocode coordinates (prefers Malawi address fields).
  static Future<Map<String, String>?> reverseGeocode(double lat, double lon) async {
    try {
      final url = Uri.parse(
        '$_nominatimBaseUrl/reverse?format=json&lat=$lat&lon=$lon&zoom=16&addressdetails=1',
      );

      final response = await http.get(
        url,
        headers: _nominatimHeaders,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final address = data['address'] as Map<String, dynamic>?;
        final city = address?['city'] ??
            address?['town'] ??
            address?['village'] ??
            address?['city_district'] ??
            address?['municipality'] ??
            '';
        final region = address?['state'] ??
            address?['region'] ??
            address?['province'] ??
            address?['county'] ??
            '';

        return {
          'display_name': data['display_name']?.toString() ?? '',
          'country': address?['country']?.toString() ?? '',
          'country_code': address?['country_code']?.toString().toUpperCase() ?? '',
          'region': region.toString(),
          'city': city.toString(),
          'district': address?['suburb']?.toString() ??
              address?['district']?.toString() ??
              address?['neighbourhood']?.toString() ??
              '',
          'road': address?['road']?.toString() ?? '',
          'postcode': address?['postcode']?.toString() ?? '',
        };
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Search places in Malawi (city / area names).
  static Future<List<LocationSearchResult>> searchLocationInMalawi(
    String query, {
    int limit = 8,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return MalawiLocation.popularPlaces
          .map(
            (p) => LocationSearchResult(
              displayName: '${p['name']}, ${p['region']}, Malawi',
              latitude: p['lat'] as double,
              longitude: p['lon'] as double,
              type: 'city',
              country: 'Malawi',
              city: p['name'] as String,
            ),
          )
          .toList();
    }
    return searchLocation('$trimmed, Malawi', limit: limit, countryCode: 'mw');
  }

  /// Search for a location by name.
  static Future<List<LocationSearchResult>> searchLocation(
    String query, {
    int limit = 5,
    String countryCode = 'mw',
  }) async {
    try {
      final url = Uri.parse(
        '$_nominatimBaseUrl/search?format=json&q=${Uri.encodeComponent(query)}&limit=$limit&addressdetails=1&countrycodes=$countryCode',
      );

      final response = await http.get(
        url,
        headers: _nominatimHeaders,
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
  final bool outsideMalawi;

  LocationResult({
    required this.success,
    this.position,
    this.error,
    this.errorType,
    this.address,
    this.country,
    this.city,
    this.region,
    this.outsideMalawi = false,
  });

  /// Get formatted location string
  String get locationString {
    if (address != null && address!.isNotEmpty) return address!;
    if (city != null && city!.isNotEmpty && country != null && country!.isNotEmpty) {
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
