import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import 'dart:math';

final preferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError('SharedPreferences not initialized');
});

class StringPreferenceNotifier extends StateNotifier<String> {
  StringPreferenceNotifier(this.prefs, this.key, String fallback)
    : super(prefs.getString(key) ?? fallback);

  final SharedPreferences prefs;
  final String key;

  Future<void> setValue(String value) async {
    state = value;
    await prefs.setString(key, value);
  }
}

class DoublePreferenceNotifier extends StateNotifier<double> {
  DoublePreferenceNotifier(this.prefs, this.key, double fallback)
    : super(prefs.getDouble(key) ?? fallback);

  final SharedPreferences prefs;
  final String key;

  Future<void> setValue(double value) async {
    state = value;
    await prefs.setDouble(key, value);
  }
}

class BoolPreferenceNotifier extends StateNotifier<bool> {
  BoolPreferenceNotifier(this.prefs, this.key, bool fallback)
    : super(prefs.getBool(key) ?? fallback);

  final SharedPreferences prefs;
  final String key;

  Future<void> setValue(bool value) async {
    state = value;
    await prefs.setBool(key, value);
  }
}

final languageProvider =
    StateNotifierProvider<StringPreferenceNotifier, String>((ref) {
      return StringPreferenceNotifier(
        ref.watch(preferencesProvider),
        'language',
        'en',
      );
    });
final isAdminProvider = StateProvider<bool>((ref) => false);
final currentUserNameProvider = StateProvider<String>((ref) => 'Ayesha');
final currentUserIdProvider = StateProvider<String>(
  (ref) => ref.watch(preferencesProvider).getString('current_user_id') ?? '',
);
final cityProvider = StateProvider<String>((ref) => 'Rawalpindi');
final latitudeProvider = StateProvider<double?>(
  (ref) => ref.watch(preferencesProvider).getDouble('location_latitude'),
);
final longitudeProvider = StateProvider<double?>(
  (ref) => ref.watch(preferencesProvider).getDouble('location_longitude'),
);
final framingGuideProvider = StateProvider<bool>((ref) => true);
final alertsEnabledProvider = StateProvider<bool>((ref) => true);
final autoSpeakProvider = StateProvider<bool>((ref) => true);
final breakReminderEnabledProvider = StateProvider<bool>(
  (ref) =>
      ref.watch(preferencesProvider).getBool('breakReminderEnabled') ?? false,
);
final speechSpeedProvider =
    StateNotifierProvider<DoublePreferenceNotifier, double>((ref) {
      return DoublePreferenceNotifier(
        ref.watch(preferencesProvider),
        'speechSpeed',
        0.5,
      );
    });
final voiceNameProvider =
    StateNotifierProvider<StringPreferenceNotifier, String>((ref) {
      return StringPreferenceNotifier(
        ref.watch(preferencesProvider),
        'ttsVoice',
        '',
      );
    });

class DisplaySettings {
  const DisplaySettings({
    this.fontScale = 1,
    this.relaxed = false,
    this.highContrast = false,
  });

  final double fontScale;
  final bool relaxed;
  final bool highContrast;
}

class DisplaySettingsNotifier extends StateNotifier<DisplaySettings> {
  DisplaySettingsNotifier(this.prefs)
    : super(
        DisplaySettings(
          fontScale: prefs.getDouble('fontScale') ?? 1,
          relaxed: prefs.getBool('textSpacingRelaxed') ?? false,
          highContrast: prefs.getBool('highContrast') ?? false,
        ),
      );

  final SharedPreferences prefs;

  Future<void> apply({
    required double fontScale,
    required bool relaxed,
    required bool highContrast,
  }) async {
    state = DisplaySettings(
      fontScale: fontScale,
      relaxed: relaxed,
      highContrast: highContrast,
    );
    await prefs.setDouble('fontScale', fontScale);
    await prefs.setBool('textSpacingRelaxed', relaxed);
    await prefs.setBool('highContrast', highContrast);
  }

  Future<void> setFontScale(double value) async {
    await apply(
      fontScale: value,
      relaxed: state.relaxed,
      highContrast: state.highContrast,
    );
  }
}

final displaySettingsProvider =
    StateNotifierProvider<DisplaySettingsNotifier, DisplaySettings>((ref) {
      return DisplaySettingsNotifier(ref.watch(preferencesProvider));
    });

class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.dateTime,
    required this.testType,
    required this.eye,
    required this.result,
    required this.measurement,
    this.score,
    this.status = 'completed',
  });

  final String id;
  final DateTime dateTime;
  final String testType;
  final String eye;
  final String result;
  final String measurement;
  final double? score;
  final String status;

  Map<String, dynamic> toJson() => {
    'id': id,
    'dateTime': dateTime.toIso8601String(),
    'testType': testType,
    'eye': eye,
    'result': result,
    'measurement': measurement,
    'score': score,
    'status': status,
  };

  factory ScanRecord.fromJson(Map<String, dynamic> json) => ScanRecord(
    id: json['id'] as String,
    dateTime: DateTime.parse(json['dateTime'] as String),
    testType: json['testType'] as String,
    eye: json['eye'] as String,
    result: json['result'] as String,
    measurement: json['measurement'] as String,
    score: (json['score'] as num?)?.toDouble(),
    status: json['status']?.toString() ?? 'completed',
  );
}

class ScanHistoryNotifier extends StateNotifier<List<ScanRecord>> {
  static List<ScanRecord> _load(SharedPreferences prefs) {
    final uid = prefs.getString('current_user_id') ?? '';
    if (uid.isEmpty) return [];
    return (prefs.getStringList('scanHistory_$uid') ?? [])
        .map(
          (value) =>
              ScanRecord.fromJson(jsonDecode(value) as Map<String, dynamic>),
        )
        .toList()
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
  }

  final SharedPreferences prefs;
  String _activeUserId;

  ScanHistoryNotifier(this.prefs)
    : _activeUserId = prefs.getString('current_user_id') ?? '',
      super(_load(prefs));

  Future<void> activateUser(String userId) async {
    _activeUserId = userId;
    if (userId.isEmpty) {
      await prefs.remove('current_user_id');
      state = [];
      return;
    }
    await prefs.setString('current_user_id', userId);
    state = _load(prefs);
  }

  Future<void> add(ScanRecord record) async {
    final uid = _activeUserId;
    if (uid.isEmpty) {
      throw StateError('Sign in before saving a screening result.');
    }
    if (state.where((item) => item.id == record.id).isNotEmpty) return;
    final nextState = [record, ...state]
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    await prefs.setStringList(
      'scanHistory_$uid',
      nextState.map((item) => jsonEncode(item.toJson())).toList(),
    );
    state = nextState;
  }
}

final scanHistoryProvider =
    StateNotifierProvider<ScanHistoryNotifier, List<ScanRecord>>((ref) {
      return ScanHistoryNotifier(ref.watch(preferencesProvider));
    });

String createScanId() {
  final random = Random.secure().nextInt(1 << 32).toRadixString(16);
  return 'scan_${DateTime.now().microsecondsSinceEpoch}_$random';
}
