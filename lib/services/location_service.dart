import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

enum LocationIssue { gpsDisabled, permissionRequired, permissionDeniedForever }

class LocationException implements Exception {
  const LocationException(this.issue);

  final LocationIssue issue;
}

class DetectedLocation {
  const DetectedLocation({
    required this.latitude,
    required this.longitude,
    required this.label,
  });

  final double latitude;
  final double longitude;
  final String label;
}

enum EnvironmentalCondition {
  dryness,
  highHumidity,
  windyDust,
  highUv,
  balanced,
}

class RegionalEyeAdvisory {
  const RegionalEyeAdvisory({
    required this.areaLabel,
    required this.humidityPercent,
    required this.temperatureC,
    required this.windSpeedKmh,
    required this.uvIndex,
    required this.condition,
  });

  final String areaLabel;
  final int humidityPercent;
  final double temperatureC;
  final double windSpeedKmh;
  final double uvIndex;
  final EnvironmentalCondition condition;
}

class NearbyFacility {
  const NearbyFacility({
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.phone,
    this.isEyeCare = false,
  });

  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String phone;
  final bool isEyeCare;
}

class LocationService {
  static String formatCoordinateLabel(double latitude, double longitude) =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  static final RegExp _arabicScriptRegex = RegExp(r'[\u0600-\u06FF]');

  static bool _matchesScript(String value, String language) {
    if (language == 'en') {
      return !_arabicScriptRegex.hasMatch(value);
    }
    return true;
  }

  static String formatPlaceLabel(
    Map<String, dynamic> nominatimJson,
    double latitude,
    double longitude, {
    String language = 'en',
  }) {
    final address = nominatimJson['address'];
    if (address is Map<String, dynamic>) {
      final area =
          [
                address['suburb'],
                address['neighbourhood'],
                address['quarter'],
                address['city_district'],
                address['town'],
                address['village'],
              ]
              .whereType<String>()
              .map((v) => v.trim())
              .firstWhere(
                (v) => v.isNotEmpty && _matchesScript(v, language),
                orElse: () => '',
              );
      final city =
          [
                address['city'],
                address['municipality'],
                address['state_district'],
                address['county'],
                address['state'],
              ]
              .whereType<String>()
              .map((v) => v.trim())
              .firstWhere(
                (v) => v.isNotEmpty && _matchesScript(v, language),
                orElse: () => '',
              );

      if (area.isNotEmpty &&
          city.isNotEmpty &&
          area.toLowerCase() != city.toLowerCase()) {
        return '$area, $city';
      }
      if (city.isNotEmpty) return city;
      if (area.isNotEmpty) return area;
    }

    final displayName = nominatimJson['display_name']?.toString().trim() ?? '';
    if (displayName.isNotEmpty) {
      final parts = displayName
          .split(',')
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty && _matchesScript(part, language))
          .take(2)
          .toList();
      if (parts.isNotEmpty) return parts.join(', ');
    }
    return formatCoordinateLabel(latitude, longitude);
  }

  static Future<String> reverseGeocodeLabel(
    double latitude,
    double longitude, {
    String language = 'en',
  }) async {
    final acceptLang = language == 'en' ? 'en' : '$language,en;q=0.8';
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?format=jsonv2&lat=$latitude&lon=$longitude&zoom=14'
        '&accept-language=${Uri.encodeQueryComponent(acceptLang)}',
      );
      final response = await http
          .get(
            uri,
            headers: {
              'User-Agent': 'OcuShield/1.0',
              'Accept-Language': acceptLang,
            },
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return formatPlaceLabel(
            decoded,
            latitude,
            longitude,
            language: language,
          );
        }
      }
    } catch (_) {
      // Fallback to coordinates when offline or geocoder times out.
    }
    return formatCoordinateLabel(latitude, longitude);
  }

  static Future<DetectedLocation> detectCurrentLocation({
    bool requestPermission = true,
    String language = 'en',
  }) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationException(LocationIssue.gpsDisabled);
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && requestPermission) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(LocationIssue.permissionDeniedForever);
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationException(LocationIssue.permissionRequired);
    }

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
    } catch (_) {
      position = await Geolocator.getLastKnownPosition();
    }
    if (position == null) {
      throw Exception('Unable to determine GPS position.');
    }

    final label = await reverseGeocodeLabel(
      position.latitude,
      position.longitude,
      language: language,
    );
    return DetectedLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      label: label,
    );
  }

  static EnvironmentalCondition classifyCondition({
    required int humidityPercent,
    required double temperatureC,
    required double windSpeedKmh,
    required double uvIndex,
  }) {
    if (humidityPercent < 40 || (humidityPercent < 45 && temperatureC >= 30)) {
      return EnvironmentalCondition.dryness;
    }
    if (humidityPercent >= 75) {
      return EnvironmentalCondition.highHumidity;
    }
    if (windSpeedKmh >= 22) {
      return EnvironmentalCondition.windyDust;
    }
    if (uvIndex >= 6) {
      return EnvironmentalCondition.highUv;
    }
    return EnvironmentalCondition.balanced;
  }

  static Future<RegionalEyeAdvisory> fetchRegionalAdvisory({
    required double latitude,
    required double longitude,
    required String areaLabel,
  }) async {
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast'
      '?latitude=$latitude&longitude=$longitude'
      '&current=temperature_2m,relative_humidity_2m,wind_speed_10m,uv_index'
      '&timezone=auto',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw Exception('Weather data unavailable (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final current = decoded['current'] as Map<String, dynamic>?;
    if (current == null) {
      throw Exception('Weather current block missing');
    }
    final humidity = (current['relative_humidity_2m'] as num?)?.round() ?? 50;
    final temp = (current['temperature_2m'] as num?)?.toDouble() ?? 25.0;
    final wind = (current['wind_speed_10m'] as num?)?.toDouble() ?? 0.0;
    final uv = (current['uv_index'] as num?)?.toDouble() ?? 0.0;

    return RegionalEyeAdvisory(
      areaLabel: areaLabel,
      humidityPercent: humidity,
      temperatureC: temp,
      windSpeedKmh: wind,
      uvIndex: uv,
      condition: classifyCondition(
        humidityPercent: humidity,
        temperatureC: temp,
        windSpeedKmh: wind,
        uvIndex: uv,
      ),
    );
  }

  static final RegExp _eyeKeywordRegex = RegExp(
    r'(eye|ophthalm|vision|optic|optometr|shifa|lrbt|retina)',
    caseSensitive: false,
  );

  static bool isEyeCareNameOrTag(String name, {String extra = ''}) =>
      _eyeKeywordRegex.hasMatch(name) || _eyeKeywordRegex.hasMatch(extra);

  static List<NearbyFacility> parseNominatimFacilities(
    List<dynamic> items, {
    required bool forceEyeCare,
    String language = 'en',
  }) {
    final results = <NearbyFacility>[];
    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;
      final lat = double.tryParse(raw['lat']?.toString() ?? '');
      final lon = double.tryParse(raw['lon']?.toString() ?? '');
      if (lat == null || lon == null) continue;
      final display = raw['display_name']?.toString().trim() ?? '';
      final rawName = raw['name']?.toString().trim() ?? '';
      final fallbackName = display.isNotEmpty
          ? display.split(',').first.trim()
          : '';
      final name = rawName.isNotEmpty ? rawName : fallbackName;
      if (name.isEmpty) continue;
      final rawExtra = raw['extratags'];
      final extratags = rawExtra is Map
          ? Map<String, dynamic>.from(rawExtra)
          : const <String, dynamic>{};
      final phone =
          extratags['phone']?.toString() ??
          extratags['contact:phone']?.toString() ??
          '';
      final address = formatPlaceLabel(raw, lat, lon, language: language);
      final eyeTag =
          forceEyeCare ||
          isEyeCareNameOrTag(
            name,
            extra:
                '${raw['type'] ?? ''} ${extratags['healthcare:speciality'] ?? ''}',
          );
      results.add(
        NearbyFacility(
          name: name,
          address: address == formatCoordinateLabel(lat, lon)
              ? display
              : address,
          latitude: lat,
          longitude: lon,
          phone: phone,
          isEyeCare: eyeTag,
        ),
      );
    }
    return results;
  }

  static Future<List<NearbyFacility>> findNearbyEyeFacilities({
    required double latitude,
    required double longitude,
    String language = 'en',
  }) async {
    final acceptLang = language == 'en' ? 'en' : '$language,en;q=0.8';
    final headers = {
      'User-Agent': 'OcuShield/1.0',
      'Accept-Language': acceptLang,
    };
    final collected = <NearbyFacility>[];
    var anyRequestSucceeded = false;

    Future<void> queryNominatim(
      String query, {
      required double delta,
      required bool forceEyeCare,
    }) async {
      final left = (longitude - delta).toStringAsFixed(4);
      final right = (longitude + delta).toStringAsFixed(4);
      final top = (latitude + delta).toStringAsFixed(4);
      final bottom = (latitude - delta).toStringAsFixed(4);
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?format=jsonv2&q=${Uri.encodeQueryComponent(query)}'
        '&viewbox=$left,$top,$right,$bottom&bounded=1'
        '&limit=15&addressdetails=1&extratags=1'
        '&accept-language=${Uri.encodeQueryComponent(acceptLang)}',
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        anyRequestSucceeded = true;
        final decoded = jsonDecode(response.body);
        if (decoded is List<dynamic>) {
          collected.addAll(
            parseNominatimFacilities(
              decoded,
              forceEyeCare: forceEyeCare,
              language: language,
            ),
          );
        }
      }
    }

    Future<void> queryOverpassOptional() async {
      try {
        const radius = 15000;
        final query =
            '[out:json][timeout:6];('
            'nwr["amenity"~"^(hospital|clinic)\$"](around:$radius,$latitude,$longitude);'
            'nwr["healthcare"~"^(hospital|clinic|doctor|optometrist)\$"](around:$radius,$latitude,$longitude);'
            'nwr["shop"="optician"](around:$radius,$latitude,$longitude);'
            ');out center 35;';
        final response = await http
            .post(
              Uri.parse('https://overpass-api.de/api/interpreter'),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'User-Agent': 'OcuShield/1.0',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 7));
        if (response.statusCode != 200) return;
        anyRequestSucceeded = true;
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final elements = data['elements'] as List<dynamic>? ?? const [];
        for (final element in elements) {
          if (element is! Map<String, dynamic>) continue;
          final center = element['center'] as Map<String, dynamic>?;
          final lat = ((element['lat'] ?? center?['lat']) as num?)?.toDouble();
          final lon = ((element['lon'] ?? center?['lon']) as num?)?.toDouble();
          if (lat == null || lon == null) continue;
          final tags = element['tags'] as Map<String, dynamic>? ?? const {};
          final name = tags['name']?.toString().trim() ?? '';
          if (name.isEmpty) continue;
          final address = [
            tags['addr:housenumber'],
            tags['addr:street'],
            tags['addr:suburb'],
            tags['addr:city'],
          ].whereType<String>().where((v) => v.isNotEmpty).join(', ');
          final speciality =
              '${tags['healthcare:speciality'] ?? ''} ${tags['healthcare'] ?? ''} ${tags['shop'] ?? ''}';
          collected.add(
            NearbyFacility(
              name: name,
              address: address,
              latitude: lat,
              longitude: lon,
              phone:
                  tags['phone']?.toString() ??
                  tags['contact:phone']?.toString() ??
                  '',
              isEyeCare:
                  tags['healthcare'] == 'optometrist' ||
                  tags['shop'] == 'optician' ||
                  isEyeCareNameOrTag(name, extra: speciality),
            ),
          );
        }
      } catch (_) {
        // Public Overpass frequently returns 502/timeouts; Nominatim handles discovery.
      }
    }

    try {
      await queryNominatim('eye hospital', delta: 0.22, forceEyeCare: true);
    } catch (_) {}
    try {
      await queryNominatim('eye clinic', delta: 0.22, forceEyeCare: true);
    } catch (_) {}
    if (collected.length < 5) {
      try {
        await queryNominatim('hospital', delta: 0.18, forceEyeCare: false);
      } catch (_) {}
    }
    if (collected.length < 3) {
      await queryOverpassOptional();
    }

    if (!anyRequestSucceeded && collected.isEmpty) {
      throw Exception('Could not retrieve nearby hospitals');
    }

    final deduped = <String, NearbyFacility>{};
    for (final place in collected) {
      final distance = Geolocator.distanceBetween(
        latitude,
        longitude,
        place.latitude,
        place.longitude,
      );
      if (distance > 35000) continue;
      final key =
          '${place.name.toLowerCase().trim()}_${(place.latitude * 500).round()}_${(place.longitude * 500).round()}';
      final existing = deduped[key];
      if (existing == null || (!existing.isEyeCare && place.isEyeCare)) {
        deduped[key] = place;
      }
    }

    final sorted = deduped.values.toList()
      ..sort((a, b) {
        if (a.isEyeCare != b.isEyeCare) return a.isEyeCare ? -1 : 1;
        final da = Geolocator.distanceBetween(
          latitude,
          longitude,
          a.latitude,
          a.longitude,
        );
        final db = Geolocator.distanceBetween(
          latitude,
          longitude,
          b.latitude,
          b.longitude,
        );
        return da.compareTo(db);
      });
    return sorted.take(30).toList();
  }
}
