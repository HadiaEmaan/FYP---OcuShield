import 'package:flutter_test/flutter_test.dart';
import 'package:ocushield/services/location_service.dart';

void main() {
  group('LocationService.formatPlaceLabel', () {
    test('formats suburb and city cleanly', () {
      final label = LocationService.formatPlaceLabel(
        {
          'address': {'suburb': 'Clifton', 'city': 'Karachi'},
        },
        24.8138,
        67.0299,
      );

      expect(label, 'Clifton, Karachi');
    });

    test('avoids duplicating identical area and city names', () {
      final label = LocationService.formatPlaceLabel(
        {
          'address': {'town': 'Rawalpindi', 'city': 'Rawalpindi'},
        },
        33.5651,
        73.0169,
      );

      expect(label, 'Rawalpindi');
    });

    test('falls back to coordinates when address data is empty', () {
      final label = LocationService.formatPlaceLabel({}, 33.5651, 73.0169);
      expect(label, '33.56510, 73.01690');
    });

    test('skips Urdu script fields when English language is selected', () {
      final label = LocationService.formatPlaceLabel(
        {
          'address': {'suburb': 'صدر', 'city': 'Rawalpindi'},
        },
        33.597,
        73.052,
        language: 'en',
      );

      expect(label, 'Rawalpindi');
    });
  });

  group('LocationService.classifyCondition', () {
    test('detects dryness when humidity is low', () {
      expect(
        LocationService.classifyCondition(
          humidityPercent: 30,
          temperatureC: 26,
          windSpeedKmh: 8,
          uvIndex: 3,
        ),
        EnvironmentalCondition.dryness,
      );
    });

    test('detects high humidity condition', () {
      expect(
        LocationService.classifyCondition(
          humidityPercent: 82,
          temperatureC: 31,
          windSpeedKmh: 10,
          uvIndex: 4,
        ),
        EnvironmentalCondition.highHumidity,
      );
    });

    test('detects windy dust condition', () {
      expect(
        LocationService.classifyCondition(
          humidityPercent: 52,
          temperatureC: 27,
          windSpeedKmh: 28,
          uvIndex: 4,
        ),
        EnvironmentalCondition.windyDust,
      );
    });

    test('detects high UV and balanced conditions', () {
      expect(
        LocationService.classifyCondition(
          humidityPercent: 55,
          temperatureC: 33,
          windSpeedKmh: 10,
          uvIndex: 7.5,
        ),
        EnvironmentalCondition.highUv,
      );
      expect(
        LocationService.classifyCondition(
          humidityPercent: 55,
          temperatureC: 24,
          windSpeedKmh: 10,
          uvIndex: 3,
        ),
        EnvironmentalCondition.balanced,
      );
    });
  });

  group('LocationService.parseNominatimFacilities', () {
    test('parses eye hospital details and eye-care tag accurately', () {
      final list = LocationService.parseNominatimFacilities([
        {
          'lat': '33.5912',
          'lon': '73.0654',
          'name': 'Al-Shifa Eye Hospital',
          'display_name': 'Al-Shifa Eye Hospital, Askari 10, Rawalpindi',
          'address': {'suburb': 'Askari 10', 'city': 'Rawalpindi'},
          'extratags': {'phone': '+92 51 5487821'},
        },
        {
          'lat': '33.6001',
          'lon': '73.0500',
          'name': 'City General Hospital',
          'display_name': 'City General Hospital, Saddar, Rawalpindi',
          'address': {'suburb': 'Saddar', 'city': 'Rawalpindi'},
          'extratags': {},
        },
      ], forceEyeCare: false);

      expect(list.length, 2);
      expect(list[0].name, 'Al-Shifa Eye Hospital');
      expect(list[0].address, 'Askari 10, Rawalpindi');
      expect(list[0].phone, '+92 51 5487821');
      expect(list[0].isEyeCare, isTrue);
      expect(list[1].isEyeCare, isFalse);
    });
  });
}
