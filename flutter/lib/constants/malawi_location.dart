/// Malawi geographic bounds and common places for utility payments.
class MalawiLocation {
  static const double minLat = -17.15;
  static const double maxLat = -9.35;
  static const double minLon = 32.65;
  static const double maxLon = 35.95;

  static const double lilongweLat = -13.9626;
  static const double lilongweLon = 33.7741;

  static bool contains(double lat, double lon) {
    return lat >= minLat && lat <= maxLat && lon >= minLon && lon <= maxLon;
  }

  static const List<Map<String, dynamic>> popularPlaces = [
    {
      'name': 'Lilongwe',
      'lat': lilongweLat,
      'lon': lilongweLon,
      'region': 'Central Region',
    },
    {
      'name': 'Blantyre',
      'lat': -15.7861,
      'lon': 35.0058,
      'region': 'Southern Region',
    },
    {
      'name': 'Mzuzu',
      'lat': -11.4527,
      'lon': 34.0281,
      'region': 'Northern Region',
    },
    {
      'name': 'Zomba',
      'lat': -15.3767,
      'lon': 35.3357,
      'region': 'Southern Region',
    },
  ];
}
