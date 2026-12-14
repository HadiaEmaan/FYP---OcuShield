import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../models/scan_record.dart';
import 'firebase_bootstrap.dart';

class UserCloudProfile {
  const UserCloudProfile({
    required this.uid,
    required this.email,
    required this.fullName,
    this.role = 'user',
    this.age,
    this.gender,
    this.city,
    this.latitude,
    this.longitude,
    this.language,
    this.speechSpeed,
    this.ttsVoice,
    this.fontScale,
    this.relaxed,
    this.highContrast,
    this.brightness,
    this.framingGuide,
    this.alertsEnabled,
    this.autoSpeak,
    this.breakReminderEnabled,
    this.scanCount = 0,
    this.latestResult,
    this.latestScanAt,
    this.lastLoginAt,
  });

  final String uid;
  final String email;
  final String fullName;
  final String role;
  final int? age;
  final String? gender;
  final String? city;
  final double? latitude;
  final double? longitude;
  final String? language;
  final double? speechSpeed;
  final String? ttsVoice;
  final double? fontScale;
  final bool? relaxed;
  final bool? highContrast;
  final double? brightness;
  final bool? framingGuide;
  final bool? alertsEnabled;
  final bool? autoSpeak;
  final bool? breakReminderEnabled;
  final int scanCount;
  final String? latestResult;
  final DateTime? latestScanAt;
  final DateTime? lastLoginAt;

  bool get isAdmin => role.toLowerCase() == 'admin';

  factory UserCloudProfile.fromMap(String uid, Map<String, dynamic> map) {
    final display = map['displaySettings'] as Map<String, dynamic>?;
    return UserCloudProfile(
      uid: uid,
      email: map['email']?.toString() ?? '',
      fullName: map['fullName']?.toString() ?? '',
      role: map['role']?.toString() ?? 'user',
      age: (map['age'] as num?)?.toInt(),
      gender: map['gender']?.toString(),
      city: map['city']?.toString(),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      language: map['language']?.toString(),
      speechSpeed: (map['speechSpeed'] as num?)?.toDouble(),
      ttsVoice: map['ttsVoice']?.toString(),
      fontScale: (display?['fontScale'] as num?)?.toDouble(),
      relaxed: display?['relaxed'] as bool?,
      highContrast: display?['highContrast'] as bool?,
      brightness: (display?['brightness'] as num?)?.toDouble(),
      framingGuide: map['framingGuide'] as bool?,
      alertsEnabled: map['alertsEnabled'] as bool?,
      autoSpeak: map['autoSpeak'] as bool?,
      breakReminderEnabled: map['breakReminderEnabled'] as bool?,
      scanCount: (map['scanCount'] as num?)?.toInt() ?? 0,
      latestResult: map['latestResult']?.toString(),
      latestScanAt: _parseTimestamp(map['latestScanAt']),
      lastLoginAt: _parseTimestamp(map['lastLoginAt']),
    );
  }
}

class LoginLogEntry {
  const LoginLogEntry({
    required this.id,
    required this.uid,
    required this.email,
    required this.fullName,
    required this.role,
    required this.deviceModel,
    required this.platform,
    this.timestamp,
  });

  final String id;
  final String uid;
  final String email;
  final String fullName;
  final String role;
  final String deviceModel;
  final String platform;
  final DateTime? timestamp;

  factory LoginLogEntry.fromMap(String id, Map<String, dynamic> map) {
    return LoginLogEntry(
      id: id,
      uid: map['uid']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      fullName: map['fullName']?.toString() ?? '',
      role: map['role']?.toString() ?? 'user',
      deviceModel: map['deviceModel']?.toString() ?? 'Android',
      platform: map['platform']?.toString() ?? 'android',
      timestamp: _parseTimestamp(map['timestamp']),
    );
  }
}

DateTime? _parseTimestamp(Object? raw) {
  if (raw is Timestamp) return raw.toDate().toLocal();
  if (raw is DateTime) return raw.toLocal();
  if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw)?.toLocal();
  return null;
}

class FirebaseSyncService {
  FirebaseSyncService._();

  static final FirebaseSyncService instance = FirebaseSyncService._();

  bool get isReady =>
      FirebaseBootstrap.live && FirebaseAuth.instance.currentUser != null;

  String? get activeUid =>
      isReady ? FirebaseAuth.instance.currentUser?.uid : null;

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseStorage get _storage => FirebaseStorage.instance;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _scansCollection(String uid) =>
      _userDoc(uid).collection('scans');

  Future<UserCloudProfile?> fetchUserProfile(String uid) async {
    if (!isReady || uid.isEmpty) return null;
    final snapshot = await _userDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return UserCloudProfile.fromMap(uid, data);
  }

  Future<UserCloudProfile> upsertUserProfileOnAuth({
    required String uid,
    required String email,
    required String fullName,
    required bool isSignup,
    bool preferLocalLocation = false,
    int? age,
    String? gender,
    String? city,
    double? latitude,
    double? longitude,
    required String language,
    required double speechSpeed,
    required String ttsVoice,
    required double fontScale,
    required bool relaxed,
    required bool highContrast,
    double? brightness,
    required bool framingGuide,
    required bool alertsEnabled,
    required bool autoSpeak,
    required bool breakReminderEnabled,
  }) async {
    final docRef = _userDoc(uid);
    final existingSnap = await docRef.get();
    final existingData = existingSnap.data();

    final resolvedRole = existingData?['role']?.toString() ?? 'user';
    final resolvedName = fullName.trim().isNotEmpty
        ? fullName.trim()
        : (existingData?['fullName']?.toString() ?? email.split('@').first);

    final payload = <String, dynamic>{
      'uid': uid,
      'email': email,
      'fullName': resolvedName,
      'role': resolvedRole,
      'lastLoginAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (!existingSnap.exists || isSignup) {
      payload['createdAt'] =
          existingData?['createdAt'] ?? FieldValue.serverTimestamp();
      if (age != null) payload['age'] = age;
      if (gender != null && gender.isNotEmpty) payload['gender'] = gender;
      if (city != null && city.isNotEmpty) payload['city'] = city;
      if (latitude != null) payload['latitude'] = latitude;
      if (longitude != null) payload['longitude'] = longitude;
      payload['language'] = language;
      payload['speechSpeed'] = speechSpeed;
      payload['ttsVoice'] = ttsVoice;
      payload['displaySettings'] = {
        'fontScale': fontScale,
        'relaxed': relaxed,
        'highContrast': highContrast,
        if (brightness != null) 'brightness': brightness,
      };
      payload['framingGuide'] = framingGuide;
      payload['alertsEnabled'] = alertsEnabled;
      payload['autoSpeak'] = autoSpeak;
      payload['breakReminderEnabled'] = breakReminderEnabled;
      if (existingData == null) {
        payload['scanCount'] = 0;
      }
    } else {
      // On login, always update location when a fresh real-time GPS fix was captured.
      if (existingData?['language'] == null) payload['language'] = language;
      if ((preferLocalLocation || existingData?['city'] == null) &&
          city != null &&
          city.isNotEmpty) {
        payload['city'] = city;
      }
      if ((preferLocalLocation || existingData?['latitude'] == null) &&
          latitude != null) {
        payload['latitude'] = latitude;
      }
      if ((preferLocalLocation || existingData?['longitude'] == null) &&
          longitude != null) {
        payload['longitude'] = longitude;
      }
    }

    await docRef.set(payload, SetOptions(merge: true));
    final refreshed = await docRef.get();
    final finalData = refreshed.data();
    if (finalData != null) {
      return UserCloudProfile.fromMap(uid, finalData);
    }
    return UserCloudProfile(
      uid: uid,
      email: email,
      fullName: resolvedName,
      role: resolvedRole,
    );
  }

  Future<void> recordLoginLog({
    required String uid,
    required String email,
    required String fullName,
    required String role,
  }) async {
    if (!isReady || uid.isEmpty) return;
    var deviceModel = 'Android Device';
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final info = await DeviceInfoPlugin().androidInfo;
        final brand = info.manufacturer.trim();
        final model = info.model.trim();
        deviceModel = [brand, model].where((part) => part.isNotEmpty).join(' ');
        if (deviceModel.isEmpty) deviceModel = 'Android Device';
      }
    } catch (_) {
      deviceModel = 'Android Device';
    }

    await _firestore.collection('login_logs').add({
      'uid': uid,
      'email': email,
      'fullName': fullName,
      'role': role,
      'deviceModel': deviceModel,
      'platform': defaultTargetPlatform.name,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> syncUserFields(String uid, Map<String, dynamic> fields) async {
    if (!isReady || uid.isEmpty || activeUid != uid) return;
    await _userDoc(uid).set({
      ...fields,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<ScanRecord> uploadScan(
    String uid,
    ScanRecord record, {
    String? localImagePath,
  }) async {
    if (!isReady || uid.isEmpty || activeUid != uid) {
      throw StateError('Firebase user session is not active.');
    }

    String? uploadedUrl = record.imageUrl;
    String? storagePath;
    if ((uploadedUrl == null || uploadedUrl.isEmpty) &&
        localImagePath != null &&
        localImagePath.isNotEmpty) {
      final file = File(localImagePath);
      if (await file.exists()) {
        try {
          storagePath = 'users/$uid/scans/${record.id}.jpg';
          final ref = _storage.ref(storagePath);
          await ref.putFile(file, SettableMetadata(contentType: 'image/jpeg'));
          uploadedUrl = await ref.getDownloadURL();
        } catch (error) {
          // Storage bucket may be disabled or unreachable; Firestore metadata still syncs.
          debugPrint('Scan image upload skipped: $error');
          storagePath = null;
        }
      }
    }

    final recordToSave = record.copyWith(imageUrl: uploadedUrl, synced: true);
    await _scansCollection(uid)
        .doc(record.id)
        .set(
          recordToSave.toFirestore(storagePath: storagePath),
          SetOptions(merge: true),
        );
    return recordToSave;
  }

  Future<void> updateUserScanSummary(
    String uid,
    List<ScanRecord> sortedRecords,
  ) async {
    if (!isReady || uid.isEmpty || activeUid != uid) return;
    final latest = sortedRecords.isNotEmpty ? sortedRecords.first : null;
    await _userDoc(uid).set({
      'scanCount': sortedRecords.length,
      if (latest != null) 'latestResult': latest.result,
      if (latest != null)
        'latestScanAt': Timestamp.fromDate(latest.dateTime.toUtc()),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<List<ScanRecord>> fetchUserScans(String uid) async {
    if (!isReady || uid.isEmpty) return [];
    final query = await _scansCollection(uid)
        .orderBy('dateTime', descending: true)
        .get();
    return query.docs
        .map((doc) => ScanRecord.fromFirestore(doc.data(), fallbackId: doc.id))
        .toList();
  }

  Stream<List<ScanRecord>> watchUserScans(String uid) {
    return _scansCollection(uid)
        .orderBy('dateTime', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) =>
                    ScanRecord.fromFirestore(doc.data(), fallbackId: doc.id),
              )
              .toList(),
        );
  }

  Stream<List<UserCloudProfile>> watchAllUsers() {
    return _firestore.collection('users').snapshots().map((snap) {
      final list = snap.docs
          .map((doc) => UserCloudProfile.fromMap(doc.id, doc.data()))
          .toList();
      list.sort((a, b) {
        final ta = a.lastLoginAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.lastLoginAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  Stream<List<LoginLogEntry>> watchLoginLogs({int limit = 25}) {
    return _firestore
        .collection('login_logs')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => LoginLogEntry.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }
}
