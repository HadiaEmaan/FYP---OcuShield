import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocushield/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeScanSyncGateway implements ScanSyncGateway {
  bool ready = true;
  String? currentUid = 'user-1';
  final Map<String, List<ScanRecord>> remoteByUser = {};
  final StreamController<List<ScanRecord>> streamController =
      StreamController<List<ScanRecord>>.broadcast();
  final List<String> uploadedIds = [];
  int summaryUpdates = 0;

  @override
  bool get isReady => ready;

  @override
  String? get activeUid => currentUid;

  @override
  Future<ScanRecord> uploadScan(
    String uid,
    ScanRecord record, {
    String? localImagePath,
  }) async {
    if (!ready) throw StateError('Offline');
    uploadedIds.add(record.id);
    final synced = record.copyWith(
      synced: true,
      imageUrl: localImagePath != null
          ? 'https://storage.example/$uid/${record.id}.jpg'
          : record.imageUrl,
    );
    final list = remoteByUser.putIfAbsent(uid, () => []);
    list.removeWhere((item) => item.id == synced.id);
    list.add(synced);
    return synced;
  }

  @override
  Future<void> updateUserScanSummary(
    String uid,
    List<ScanRecord> sortedRecords,
  ) async {
    summaryUpdates++;
  }

  @override
  Future<List<ScanRecord>> fetchUserScans(String uid) async {
    return List<ScanRecord>.from(remoteByUser[uid] ?? const []);
  }

  @override
  Stream<List<ScanRecord>> watchUserScans(String uid) =>
      streamController.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ScanRecord serialization and merge', () {
    test('defaults legacy local records without synced flag to false', () {
      final legacy = ScanRecord.fromJson({
        'id': 'legacy-1',
        'dateTime': '2026-12-10T10:00:00.000',
        'testType': 'Live Eye Capture',
        'eye': 'Left Eye',
        'result': 'Normal',
        'measurement': 'Approximate camera framing',
        'score': 0.12,
      });

      expect(legacy.synced, isFalse);
      expect(legacy.imageUrl, isNull);
    });

    test('parses Firestore Timestamp and marks record synced', () {
      final timestamp = Timestamp.fromDate(DateTime.utc(2026, 12, 12, 8, 30));
      final record = ScanRecord.fromFirestore({
        'dateTime': timestamp,
        'testType': 'Uploaded Photo',
        'eye': 'Right Eye',
        'result': 'Redness detected',
        'measurement': 'Model result from uploaded image',
        'score': 0.74,
        'imageUrl': 'https://storage.example/scan.jpg',
      }, fallbackId: 'doc-99');

      expect(record.id, 'doc-99');
      expect(record.synced, isTrue);
      expect(record.score, 0.74);
      expect(record.imageUrl, 'https://storage.example/scan.jpg');
    });

    test(
      'mergeScanRecords keeps unsynced local scans and sorts newest first',
      () {
        final remote = [
          ScanRecord(
            id: 'scan-1',
            dateTime: DateTime(2026, 12, 11, 9, 0),
            testType: 'Live Eye Capture',
            eye: 'Left Eye',
            result: 'Normal',
            measurement: 'm1',
            synced: true,
          ),
        ];
        final local = [
          ScanRecord(
            id: 'scan-1',
            dateTime: DateTime(2026, 12, 11, 9, 0),
            testType: 'Live Eye Capture',
            eye: 'Left Eye',
            result: 'Normal',
            measurement: 'm1',
            synced: false,
          ),
          ScanRecord(
            id: 'scan-2',
            dateTime: DateTime(2026, 12, 12, 12, 0),
            testType: 'Live Eye Capture',
            eye: 'Right Eye',
            result: 'Redness detected',
            measurement: 'm2',
            synced: false,
          ),
        ];

        final merged = mergeScanRecords(local, remote);
        expect(merged.map((e) => e.id).toList(), ['scan-2', 'scan-1']);
        expect(merged[0].synced, isFalse);
        expect(merged[1].synced, isTrue);
      },
    );
  });

  group('ScanHistoryNotifier two-way sync', () {
    test('queues offline scans locally and flushes them on syncNow', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final gateway = _FakeScanSyncGateway()..ready = false;
      final statuses = <SyncStatusState>[];

      final notifier = ScanHistoryNotifier(
        prefs,
        gateway: gateway,
        onSyncStatusChanged: statuses.add,
      );
      addTearDown(() async {
        notifier.dispose();
        await gateway.streamController.close();
      });

      await notifier.activateUser('user-1');

      final offlineScan = ScanRecord(
        id: 'offline-1',
        dateTime: DateTime(2026, 12, 13, 14, 0),
        testType: 'Live Eye Capture',
        eye: 'Left Eye',
        result: 'Normal',
        measurement: 'Approximate camera framing',
        score: 0.15,
      );

      await notifier.add(offlineScan, localImagePath: '/tmp/eye.jpg');
      expect(notifier.state.length, 1);
      expect(notifier.state.first.synced, isFalse);
      expect(gateway.uploadedIds, isEmpty);
      expect(statuses.last.phase, SyncPhase.pending);
      expect(statuses.last.pendingCount, 1);

      // Simulate another device already having a scan in Firestore.
      gateway.remoteByUser['user-1'] = [
        ScanRecord(
          id: 'cloud-2',
          dateTime: DateTime(2026, 12, 13, 15, 0),
          testType: 'Uploaded Photo',
          eye: 'Right Eye',
          result: 'Redness detected',
          measurement: 'Model result from uploaded image',
          score: 0.68,
          synced: true,
        ),
      ];
      gateway.ready = true;

      await notifier.syncNow();

      expect(gateway.uploadedIds, ['offline-1']);
      expect(notifier.state.map((e) => e.id).toList(), [
        'cloud-2',
        'offline-1',
      ]);
      expect(notifier.state.every((e) => e.synced), isTrue);
      expect(
        notifier.state.firstWhere((e) => e.id == 'offline-1').imageUrl,
        'https://storage.example/user-1/offline-1.jpg',
      );
      expect(statuses.last.phase, SyncPhase.synced);
      expect(statuses.last.pendingCount, 0);
    });

    test('isolates records per user UID on account switch', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final gateway = _FakeScanSyncGateway();

      final notifier = ScanHistoryNotifier(prefs, gateway: gateway);
      addTearDown(() async {
        notifier.dispose();
        await gateway.streamController.close();
      });

      await notifier.activateUser('user-1');
      await notifier.add(
        ScanRecord(
          id: 'u1-scan',
          dateTime: DateTime(2026, 12, 13, 10, 0),
          testType: 'Near Vision',
          eye: 'Left Eye',
          result: 'Self-reported readable: small',
          measurement: 'Display tier small',
        ),
      );
      expect(notifier.state.length, 1);

      gateway.currentUid = 'user-2';
      await notifier.activateUser('user-2');
      expect(notifier.state, isEmpty);

      gateway.currentUid = 'user-1';
      await notifier.activateUser('user-1');
      expect(notifier.state.map((e) => e.id).toList(), ['u1-scan']);
    });
  });
}
