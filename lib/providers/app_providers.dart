import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/scan_record.dart';
import '../services/firebase_sync_service.dart';
import '../services/location_service.dart';

export '../models/scan_record.dart';

final preferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError('SharedPreferences not initialized');
});

class StringPreferenceNotifier extends StateNotifier<String> {
  StringPreferenceNotifier(
    this.prefs,
    this.key,
    String fallback, {
    this.cloudField,
    this.onCloudSync,
  }) : super(prefs.getString(key) ?? fallback);

  final SharedPreferences prefs;
  final String key;
  final String? cloudField;
  final Future<void> Function(Map<String, dynamic> fields)? onCloudSync;

  Future<void> setValue(String value, {bool syncCloud = true}) async {
    state = value;
    await prefs.setString(key, value);
    if (syncCloud && cloudField != null && onCloudSync != null) {
      unawaited(onCloudSync!({cloudField!: value}));
    }
  }
}

class DoublePreferenceNotifier extends StateNotifier<double> {
  DoublePreferenceNotifier(
    this.prefs,
    this.key,
    double fallback, {
    this.cloudField,
    this.onCloudSync,
  }) : super(prefs.getDouble(key) ?? fallback);

  final SharedPreferences prefs;
  final String key;
  final String? cloudField;
  final Future<void> Function(Map<String, dynamic> fields)? onCloudSync;

  Future<void> setValue(double value, {bool syncCloud = true}) async {
    state = value;
    await prefs.setDouble(key, value);
    if (syncCloud && cloudField != null && onCloudSync != null) {
      unawaited(onCloudSync!({cloudField!: value}));
    }
  }
}

Future<void> _syncActiveUserFields(Ref ref, Map<String, dynamic> fields) async {
  final uid = ref.read(currentUserIdProvider);
  if (uid.isEmpty) return;
  try {
    await FirebaseSyncService.instance.syncUserFields(uid, fields);
  } catch (error) {
    debugPrint('Preference cloud sync skipped: $error');
  }
}

final languageProvider =
    StateNotifierProvider<StringPreferenceNotifier, String>((ref) {
      return StringPreferenceNotifier(
        ref.watch(preferencesProvider),
        'language',
        'en',
        cloudField: 'language',
        onCloudSync: (fields) => _syncActiveUserFields(ref, fields),
      );
    });

final isAdminProvider = StateProvider<bool>(
  (ref) =>
      ref.watch(preferencesProvider).getBool('current_user_is_admin') ?? false,
);

final currentUserNameProvider = StateProvider<String>(
  (ref) =>
      ref.watch(preferencesProvider).getString('current_user_name') ?? 'User',
);

final currentUserIdProvider = StateProvider<String>(
  (ref) => ref.watch(preferencesProvider).getString('current_user_id') ?? '',
);

final currentUserEmailProvider = StateProvider<String>(
  (ref) => ref.watch(preferencesProvider).getString('current_user_email') ?? '',
);

final cityProvider = StateProvider<String>(
  (ref) =>
      ref.watch(preferencesProvider).getString('location_label') ??
      'Rawalpindi',
);

final latitudeProvider = StateProvider<double?>(
  (ref) => ref.watch(preferencesProvider).getDouble('location_latitude'),
);

final longitudeProvider = StateProvider<double?>(
  (ref) => ref.watch(preferencesProvider).getDouble('location_longitude'),
);

final regionalAdvisoryProvider =
    FutureProvider.autoDispose<RegionalEyeAdvisory?>((ref) async {
      final alertsEnabled = ref.watch(alertsEnabledProvider);
      final lat = ref.watch(latitudeProvider);
      final lon = ref.watch(longitudeProvider);
      final areaLabel = ref.watch(cityProvider);
      if (!alertsEnabled || lat == null || lon == null) return null;
      return LocationService.fetchRegionalAdvisory(
        latitude: lat,
        longitude: lon,
        areaLabel: areaLabel,
      );
    });

final framingGuideProvider = StateProvider<bool>(
  (ref) => ref.watch(preferencesProvider).getBool('framingGuide') ?? true,
);

final alertsEnabledProvider = StateProvider<bool>(
  (ref) => ref.watch(preferencesProvider).getBool('alertsEnabled') ?? true,
);

final autoSpeakProvider = StateProvider<bool>(
  (ref) => ref.watch(preferencesProvider).getBool('autoSpeak') ?? true,
);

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
        cloudField: 'speechSpeed',
        onCloudSync: (fields) => _syncActiveUserFields(ref, fields),
      );
    });

final voiceNameProvider =
    StateNotifierProvider<StringPreferenceNotifier, String>((ref) {
      return StringPreferenceNotifier(
        ref.watch(preferencesProvider),
        'ttsVoice',
        '',
        cloudField: 'ttsVoice',
        onCloudSync: (fields) => _syncActiveUserFields(ref, fields),
      );
    });

class DisplaySettings {
  const DisplaySettings({
    this.fontScale = 1,
    this.relaxed = false,
    this.highContrast = false,
    this.brightness,
  });

  final double fontScale;
  final bool relaxed;
  final bool highContrast;
  final double? brightness;
}

class DisplaySettingsNotifier extends StateNotifier<DisplaySettings> {
  DisplaySettingsNotifier(this.prefs, {this.onCloudSync})
    : super(
        DisplaySettings(
          fontScale: prefs.getDouble('fontScale') ?? 1,
          relaxed: prefs.getBool('textSpacingRelaxed') ?? false,
          highContrast: prefs.getBool('highContrast') ?? false,
          brightness: prefs.getDouble('adaptiveBrightness'),
        ),
      );

  final SharedPreferences prefs;
  final Future<void> Function(Map<String, dynamic> fields)? onCloudSync;

  Future<void> apply({
    required double fontScale,
    required bool relaxed,
    required bool highContrast,
    double? brightness,
    bool clearBrightness = false,
    bool syncCloud = true,
  }) async {
    final nextBrightness = clearBrightness
        ? null
        : (brightness ?? state.brightness);
    state = DisplaySettings(
      fontScale: fontScale,
      relaxed: relaxed,
      highContrast: highContrast,
      brightness: nextBrightness,
    );
    await prefs.setDouble('fontScale', fontScale);
    await prefs.setBool('textSpacingRelaxed', relaxed);
    await prefs.setBool('highContrast', highContrast);
    if (nextBrightness == null) {
      await prefs.remove('adaptiveBrightness');
    } else {
      await prefs.setDouble('adaptiveBrightness', nextBrightness);
    }
    if (syncCloud && onCloudSync != null) {
      unawaited(
        onCloudSync!({
          'displaySettings': {
            'fontScale': fontScale,
            'relaxed': relaxed,
            'highContrast': highContrast,
            'brightness': nextBrightness,
          },
        }),
      );
    }
  }

  Future<void> setFontScale(double value, {bool syncCloud = true}) async {
    await apply(
      fontScale: value,
      relaxed: state.relaxed,
      highContrast: state.highContrast,
      syncCloud: syncCloud,
    );
  }
}

final displaySettingsProvider =
    StateNotifierProvider<DisplaySettingsNotifier, DisplaySettings>((ref) {
      return DisplaySettingsNotifier(
        ref.watch(preferencesProvider),
        onCloudSync: (fields) => _syncActiveUserFields(ref, fields),
      );
    });

enum SyncPhase { idle, syncing, synced, pending, error }

class SyncStatusState {
  const SyncStatusState({
    this.phase = SyncPhase.idle,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  final SyncPhase phase;
  final int pendingCount;
  final DateTime? lastSyncedAt;
  final String? lastError;

  SyncStatusState copyWith({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncStatusState(
      phase: phase ?? this.phase,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final syncStatusProvider = StateProvider<SyncStatusState>(
  (ref) => const SyncStatusState(),
);

abstract class ScanSyncGateway {
  bool get isReady;
  String? get activeUid;
  Future<ScanRecord> uploadScan(
    String uid,
    ScanRecord record, {
    String? localImagePath,
  });
  Future<void> updateUserScanSummary(
    String uid,
    List<ScanRecord> sortedRecords,
  );
  Future<List<ScanRecord>> fetchUserScans(String uid);
  Stream<List<ScanRecord>> watchUserScans(String uid);
}

class _FirebaseScanSyncGateway implements ScanSyncGateway {
  const _FirebaseScanSyncGateway();

  @override
  bool get isReady => FirebaseSyncService.instance.isReady;

  @override
  String? get activeUid => FirebaseSyncService.instance.activeUid;

  @override
  Future<ScanRecord> uploadScan(
    String uid,
    ScanRecord record, {
    String? localImagePath,
  }) => FirebaseSyncService.instance.uploadScan(
    uid,
    record,
    localImagePath: localImagePath,
  );

  @override
  Future<void> updateUserScanSummary(
    String uid,
    List<ScanRecord> sortedRecords,
  ) => FirebaseSyncService.instance.updateUserScanSummary(uid, sortedRecords);

  @override
  Future<List<ScanRecord>> fetchUserScans(String uid) =>
      FirebaseSyncService.instance.fetchUserScans(uid);

  @override
  Stream<List<ScanRecord>> watchUserScans(String uid) =>
      FirebaseSyncService.instance.watchUserScans(uid);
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
  final ScanSyncGateway gateway;
  final void Function(SyncStatusState status)? onSyncStatusChanged;
  String _activeUserId;
  StreamSubscription<List<ScanRecord>>? _remoteSubscription;
  bool _syncInFlight = false;

  ScanHistoryNotifier(
    this.prefs, {
    this.gateway = const _FirebaseScanSyncGateway(),
    this.onSyncStatusChanged,
  }) : _activeUserId = prefs.getString('current_user_id') ?? '',
       super(_load(prefs));

  @override
  void dispose() {
    unawaited(_remoteSubscription?.cancel());
    super.dispose();
  }

  void _emitSyncStatus(SyncStatusState status) {
    onSyncStatusChanged?.call(status);
  }

  int _countPending(List<ScanRecord> records) =>
      records.where((item) => !item.synced).length;

  Map<String, String> _readPendingImages(String uid) {
    final raw = prefs.getString('pendingScanImages_$uid');
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> _writePendingImages(String uid, Map<String, String> map) async {
    if (map.isEmpty) {
      await prefs.remove('pendingScanImages_$uid');
    } else {
      await prefs.setString('pendingScanImages_$uid', jsonEncode(map));
    }
  }

  Future<void> _saveLocal(String uid, List<ScanRecord> records) async {
    await prefs.setStringList(
      'scanHistory_$uid',
      records.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  Future<void> activateUser(String userId, {bool syncFromCloud = true}) async {
    await _remoteSubscription?.cancel();
    _remoteSubscription = null;
    _activeUserId = userId;
    if (userId.isEmpty) {
      await prefs.remove('current_user_id');
      state = [];
      _emitSyncStatus(const SyncStatusState(phase: SyncPhase.idle));
      return;
    }
    await prefs.setString('current_user_id', userId);
    final local = _load(prefs);
    state = local;
    final pendingCount = _countPending(local);
    _emitSyncStatus(
      SyncStatusState(
        phase: pendingCount > 0 ? SyncPhase.pending : SyncPhase.idle,
        pendingCount: pendingCount,
      ),
    );
    _attachRemoteListener(userId);
    if (syncFromCloud) {
      await syncNow();
    }
  }

  void _attachRemoteListener(String uid) {
    if (!gateway.isReady || gateway.activeUid != uid) return;
    _remoteSubscription = gateway
        .watchUserScans(uid)
        .listen(
          (remoteRecords) {
            if (_activeUserId != uid) return;
            final merged = mergeScanRecords(state, remoteRecords);
            if (_listsDiffer(state, merged)) {
              state = merged;
              unawaited(_saveLocal(uid, merged));
            }
            final pending = _countPending(merged);
            _emitSyncStatus(
              SyncStatusState(
                phase: pending > 0 ? SyncPhase.pending : SyncPhase.synced,
                pendingCount: pending,
                lastSyncedAt: DateTime.now(),
              ),
            );
          },
          onError: (Object error) {
            debugPrint('Scan history stream error: $error');
          },
        );
  }

  bool _listsDiffer(List<ScanRecord> a, List<ScanRecord> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].synced != b[i].synced ||
          a[i].imageUrl != b[i].imageUrl ||
          a[i].result != b[i].result) {
        return true;
      }
    }
    return false;
  }

  Future<void> add(ScanRecord record, {String? localImagePath}) async {
    final uid = _activeUserId;
    if (uid.isEmpty) {
      throw StateError('Sign in before saving a screening result.');
    }
    if (state.any((item) => item.id == record.id)) return;

    final pendingRecord = record.copyWith(synced: false);
    final nextState = [pendingRecord, ...state]
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    await _saveLocal(uid, nextState);
    if (localImagePath != null && localImagePath.isNotEmpty) {
      final pendingImages = _readPendingImages(uid);
      pendingImages[record.id] = localImagePath;
      await _writePendingImages(uid, pendingImages);
    }
    state = nextState;

    if (!gateway.isReady || gateway.activeUid != uid) {
      _emitSyncStatus(
        SyncStatusState(
          phase: SyncPhase.pending,
          pendingCount: _countPending(nextState),
        ),
      );
      return;
    }

    _emitSyncStatus(
      SyncStatusState(
        phase: SyncPhase.syncing,
        pendingCount: _countPending(nextState),
      ),
    );
    try {
      final uploaded = await gateway.uploadScan(
        uid,
        pendingRecord,
        localImagePath: localImagePath,
      );
      final pendingImages = _readPendingImages(uid);
      if (pendingImages.remove(record.id) != null) {
        await _writePendingImages(uid, pendingImages);
      }
      final updatedList =
          state.map((item) => item.id == uploaded.id ? uploaded : item).toList()
            ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
      await _saveLocal(uid, updatedList);
      state = updatedList;
      await gateway.updateUserScanSummary(uid, updatedList);
      final remaining = _countPending(updatedList);
      _emitSyncStatus(
        SyncStatusState(
          phase: remaining > 0 ? SyncPhase.pending : SyncPhase.synced,
          pendingCount: remaining,
          lastSyncedAt: DateTime.now(),
        ),
      );
    } catch (error) {
      debugPrint('Scan cloud sync deferred: $error');
      _emitSyncStatus(
        SyncStatusState(
          phase: SyncPhase.pending,
          pendingCount: _countPending(state),
          lastError: error.toString(),
        ),
      );
    }
  }

  Future<void> syncNow() async {
    final uid = _activeUserId;
    if (uid.isEmpty || _syncInFlight) return;
    if (!gateway.isReady || gateway.activeUid != uid) {
      final pending = _countPending(state);
      _emitSyncStatus(
        SyncStatusState(
          phase: pending > 0 ? SyncPhase.pending : SyncPhase.idle,
          pendingCount: pending,
        ),
      );
      return;
    }
    if (_remoteSubscription == null) {
      _attachRemoteListener(uid);
    }

    _syncInFlight = true;
    _emitSyncStatus(
      SyncStatusState(
        phase: SyncPhase.syncing,
        pendingCount: _countPending(state),
      ),
    );

    try {
      final pendingImages = _readPendingImages(uid);
      var working = List<ScanRecord>.from(state);
      var uploadedAny = false;

      for (var i = 0; i < working.length; i++) {
        final item = working[i];
        if (item.synced) continue;
        try {
          final uploaded = await gateway.uploadScan(
            uid,
            item,
            localImagePath: pendingImages[item.id],
          );
          working[i] = uploaded;
          pendingImages.remove(item.id);
          uploadedAny = true;
        } catch (error) {
          debugPrint('Pending scan ${item.id} upload deferred: $error');
        }
      }
      await _writePendingImages(uid, pendingImages);

      final remote = await gateway.fetchUserScans(uid);
      final merged = mergeScanRecords(working, remote);
      await _saveLocal(uid, merged);
      state = merged;

      if (uploadedAny || merged.isNotEmpty) {
        try {
          await gateway.updateUserScanSummary(uid, merged);
        } catch (error) {
          debugPrint('User scan summary update skipped: $error');
        }
      }

      final remaining = _countPending(merged);
      _emitSyncStatus(
        SyncStatusState(
          phase: remaining > 0 ? SyncPhase.pending : SyncPhase.synced,
          pendingCount: remaining,
          lastSyncedAt: DateTime.now(),
        ),
      );
    } catch (error) {
      debugPrint('Scan history sync failed: $error');
      _emitSyncStatus(
        SyncStatusState(
          phase: SyncPhase.error,
          pendingCount: _countPending(state),
          lastError: error.toString(),
        ),
      );
    } finally {
      _syncInFlight = false;
    }
  }
}

final scanHistoryProvider =
    StateNotifierProvider<ScanHistoryNotifier, List<ScanRecord>>((ref) {
      return ScanHistoryNotifier(
        ref.watch(preferencesProvider),
        onSyncStatusChanged: (status) {
          Future.microtask(() {
            ref.read(syncStatusProvider.notifier).state = status;
          });
        },
      );
    });

/// Helper to apply a fetched cloud profile onto local Riverpod + SharedPreferences.
Future<void> applyCloudProfileToSession({
  required SharedPreferences prefs,
  required UserCloudProfile profile,
  required void Function(bool) setAdmin,
  required void Function(String) setUserId,
  required void Function(String) setUserName,
  required void Function(String) setUserEmail,
  required void Function(String) setCity,
  required void Function(double?) setLatitude,
  required void Function(double?) setLongitude,
  required void Function(bool) setFraming,
  required void Function(bool) setAlerts,
  required void Function(bool) setAutoSpeak,
  required void Function(bool) setBreakReminder,
  required Future<void> Function(String) setLanguage,
  required Future<void> Function(double) setSpeechSpeed,
  required Future<void> Function(String) setVoiceName,
  required Future<void> Function({
    required double fontScale,
    required bool relaxed,
    required bool highContrast,
    double? brightness,
  })
  setDisplaySettings,
}) async {
  await prefs.setBool('current_user_is_admin', profile.isAdmin);
  await prefs.setString('current_user_id', profile.uid);
  await prefs.setString('current_user_email', profile.email);
  final resolvedName = profile.fullName.isNotEmpty
      ? profile.fullName
      : profile.email.split('@').first;
  await prefs.setString('current_user_name', resolvedName);

  setAdmin(profile.isAdmin);
  setUserId(profile.uid);
  setUserEmail(profile.email);
  setUserName(resolvedName);

  if (profile.city != null && profile.city!.isNotEmpty) {
    await prefs.setString('location_label', profile.city!);
    setCity(profile.city!);
  }
  if (profile.latitude != null) {
    await prefs.setDouble('location_latitude', profile.latitude!);
    setLatitude(profile.latitude);
  }
  if (profile.longitude != null) {
    await prefs.setDouble('location_longitude', profile.longitude!);
    setLongitude(profile.longitude);
  }
  if (profile.framingGuide != null) {
    await prefs.setBool('framingGuide', profile.framingGuide!);
    setFraming(profile.framingGuide!);
  }
  if (profile.alertsEnabled != null) {
    await prefs.setBool('alertsEnabled', profile.alertsEnabled!);
    setAlerts(profile.alertsEnabled!);
  }
  if (profile.autoSpeak != null) {
    await prefs.setBool('autoSpeak', profile.autoSpeak!);
    setAutoSpeak(profile.autoSpeak!);
  }
  if (profile.breakReminderEnabled != null) {
    await prefs.setBool('breakReminderEnabled', profile.breakReminderEnabled!);
    setBreakReminder(profile.breakReminderEnabled!);
  }
  if (profile.language != null && profile.language!.isNotEmpty) {
    await setLanguage(profile.language!);
  }
  if (profile.speechSpeed != null) {
    await setSpeechSpeed(profile.speechSpeed!);
  }
  if (profile.ttsVoice != null) {
    await setVoiceName(profile.ttsVoice!);
  }
  if (profile.fontScale != null ||
      profile.relaxed != null ||
      profile.highContrast != null ||
      profile.brightness != null) {
    await setDisplaySettings(
      fontScale: profile.fontScale ?? 1.0,
      relaxed: profile.relaxed ?? false,
      highContrast: profile.highContrast ?? false,
      brightness: profile.brightness,
    );
  }
}
