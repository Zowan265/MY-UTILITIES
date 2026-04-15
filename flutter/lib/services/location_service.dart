import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class LocationService {
  static Future<bool> checkPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  static Future<Position?> getCurrentLocation() async {
    try {
      final hasPermission = await checkPermission();
      if (!hasPermission) return null;

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (e) {
      return null;
    }
  }

  static Future<void> saveLocationTag(String name, double lat, double lng, String type) async {
    final prefs = await SharedPreferences.getInstance();
    final tags = prefs.getStringList('location_tags') ?? [];
    
    final tag = jsonEncode({
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'name': name,
      'lat': lat,
      'lng': lng,
      'type': type,
      'created_at': DateTime.now().toIso8601String(),
    });
    
    tags.add(tag);
    await prefs.setStringList('location_tags', tags);
  }

  static Future<List<Map<String, dynamic>>> getLocationTags() async {
    final prefs = await SharedPreferences.getInstance();
    final tags = prefs.getStringList('location_tags') ?? [];
    return tags.map((t) => jsonDecode(t) as Map<String, dynamic>).toList();
  }

  static Future<void> deleteLocationTag(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final tags = prefs.getStringList('location_tags') ?? [];
    tags.removeWhere((t) {
      final data = jsonDecode(t);
      return data['id'] == id;
    });
    await prefs.setStringList('location_tags', tags);
  }
}
