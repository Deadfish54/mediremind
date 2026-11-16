import 'package:cloud_firestore/cloud_firestore.dart';

enum DoseStatus { pending, taken, missed, skipped }

/// users/{uid}/doseLogs/{logId} — one document per scheduled dose.
class DoseLog {
  const DoseLog({
    required this.id,
    required this.medId,
    required this.scheduledAt,
    this.status = DoseStatus.pending,
    this.takenAt,
  });

  final String id;
  final String medId;
  final DateTime scheduledAt;
  final DoseStatus status;
  final DateTime? takenAt;

  /// Deterministic id so the same dose is never logged twice:
  /// e.g. "med42_20261104_0800".
  static String idFor(String medId, DateTime scheduledAt) {
    String two(int n) => n.toString().padLeft(2, '0');
    final d = scheduledAt;
    return '${medId}_${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}';
  }

  factory DoseLog.fromJson(String id, Map<String, dynamic> json) => DoseLog(
        id: id,
        medId: json['medId'] as String,
        scheduledAt: (json['scheduledAt'] as Timestamp).toDate(),
        status: DoseStatus.values.byName(json['status'] as String? ?? 'pending'),
        takenAt: (json['takenAt'] as Timestamp?)?.toDate(),
      );

  Map<String, dynamic> toJson() => {
        'medId': medId,
        'scheduledAt': Timestamp.fromDate(scheduledAt),
        'status': status.name,
        'takenAt': takenAt == null ? null : Timestamp.fromDate(takenAt!),
      };

  DoseLog copyWith({DoseStatus? status, DateTime? takenAt}) => DoseLog(
        id: id,
        medId: medId,
        scheduledAt: scheduledAt,
        status: status ?? this.status,
        takenAt: takenAt ?? this.takenAt,
      );
}
