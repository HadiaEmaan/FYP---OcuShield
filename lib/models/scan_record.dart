import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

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
    this.imageUrl,
    this.synced = false,
  });

  final String id;
  final DateTime dateTime;
  final String testType;
  final String eye;
  final String result;
  final String measurement;
  final double? score;
  final String status;
  final String? imageUrl;
  final bool synced;

  ScanRecord copyWith({
    String? id,
    DateTime? dateTime,
    String? testType,
    String? eye,
    String? result,
    String? measurement,
    double? score,
    String? status,
    String? imageUrl,
    bool? synced,
  }) {
    return ScanRecord(
      id: id ?? this.id,
      dateTime: dateTime ?? this.dateTime,
      testType: testType ?? this.testType,
      eye: eye ?? this.eye,
      result: result ?? this.result,
      measurement: measurement ?? this.measurement,
      score: score ?? this.score,
      status: status ?? this.status,
      imageUrl: imageUrl ?? this.imageUrl,
      synced: synced ?? this.synced,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'dateTime': dateTime.toIso8601String(),
    'testType': testType,
    'eye': eye,
    'result': result,
    'measurement': measurement,
    'score': score,
    'status': status,
    if (imageUrl != null) 'imageUrl': imageUrl,
    'synced': synced,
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
    imageUrl: json['imageUrl']?.toString(),
    synced: json['synced'] as bool? ?? false,
  );

  Map<String, dynamic> toFirestore({String? storagePath}) => {
    'id': id,
    'dateTime': Timestamp.fromDate(dateTime.toUtc()),
    'dateTimeIso': dateTime.toIso8601String(),
    'testType': testType,
    'eye': eye,
    'result': result,
    'measurement': measurement,
    'score': score,
    'status': status,
    if (imageUrl != null) 'imageUrl': imageUrl,
    if (storagePath != null) 'storagePath': storagePath,
    'syncedAt': FieldValue.serverTimestamp(),
  };

  factory ScanRecord.fromFirestore(
    Map<String, dynamic> data, {
    required String fallbackId,
  }) {
    final rawDate = data['dateTime'];
    DateTime parsedDate;
    if (rawDate is Timestamp) {
      parsedDate = rawDate.toDate().toLocal();
    } else if (rawDate is DateTime) {
      parsedDate = rawDate.toLocal();
    } else if (rawDate is String && rawDate.isNotEmpty) {
      parsedDate = DateTime.parse(rawDate).toLocal();
    } else if (data['dateTimeIso'] is String) {
      parsedDate = DateTime.parse(data['dateTimeIso'] as String).toLocal();
    } else {
      parsedDate = DateTime.now();
    }

    return ScanRecord(
      id: data['id']?.toString() ?? fallbackId,
      dateTime: parsedDate,
      testType: data['testType']?.toString() ?? 'Screening',
      eye: data['eye']?.toString() ?? 'Left Eye',
      result: data['result']?.toString() ?? '',
      measurement: data['measurement']?.toString() ?? '',
      score: (data['score'] as num?)?.toDouble(),
      status: data['status']?.toString() ?? 'completed',
      imageUrl: data['imageUrl']?.toString(),
      synced: true,
    );
  }
}

List<ScanRecord> mergeScanRecords(
  List<ScanRecord> local,
  List<ScanRecord> remote,
) {
  final byId = <String, ScanRecord>{};
  for (final item in remote) {
    byId[item.id] = item.copyWith(synced: true);
  }
  for (final item in local) {
    final existing = byId[item.id];
    if (existing == null) {
      byId[item.id] = item;
    } else if ((existing.imageUrl == null || existing.imageUrl!.isEmpty) &&
        item.imageUrl != null &&
        item.imageUrl!.isNotEmpty) {
      byId[item.id] = existing.copyWith(imageUrl: item.imageUrl);
    }
  }
  final merged = byId.values.toList()
    ..sort((a, b) {
      final dateCmp = b.dateTime.compareTo(a.dateTime);
      return dateCmp != 0 ? dateCmp : b.id.compareTo(a.id);
    });
  return merged;
}

String createScanId() {
  final random = Random.secure().nextInt(1 << 32).toRadixString(16);
  return 'scan_${DateTime.now().microsecondsSinceEpoch}_$random';
}
