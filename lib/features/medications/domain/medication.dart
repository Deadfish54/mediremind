import 'package:cloud_firestore/cloud_firestore.dart';

enum MedicineForm { tablet, capsule, syrup, injection, drops, other }

/// A time of day like 08:00, stored in Firestore as the string "HH:mm".
class DoseTime implements Comparable<DoseTime> {
  const DoseTime(this.hour, this.minute)
      : assert(hour >= 0 && hour < 24),
        assert(minute >= 0 && minute < 60);

  final int hour;
  final int minute;

  factory DoseTime.parse(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) throw FormatException('Expected HH:mm, got "$hhmm"');
    return DoseTime(int.parse(parts[0]), int.parse(parts[1]));
  }

  String format() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  DateTime onDate(DateTime day) => DateTime(day.year, day.month, day.day, hour, minute);

  @override
  int compareTo(DoseTime other) => (hour * 60 + minute) - (other.hour * 60 + other.minute);

  @override
  bool operator ==(Object other) =>
      other is DoseTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => format();
}

/// users/{uid}/medications/{medId}
class Medication {
  const Medication({
    required this.id,
    required this.name,
    required this.strength,
    required this.form,
    required this.times,
    required this.startDate,
    this.endDate,
    this.stockCount = 0,
    this.unitsPerDose = 1,
    this.photoUrl,
    this.active = true,
    this.scheduleSince,
    this.stoppedAt,
  });

  final String id;
  final String name;
  final String strength;
  final MedicineForm form;
  final List<DoseTime> times;
  final DateTime startDate;
  final DateTime? endDate;
  final int stockCount;
  final int unitsPerDose;
  final String? photoUrl;
  final bool active;

  /// When the current [times] were set. Reports do not expect doses from
  /// before then, so changing the times never rewrites the past. Null for
  /// medicines saved before this was recorded.
  final DateTime? scheduleSince;

  /// When the medicine was stopped (it is then no longer [active]).
  final DateTime? stoppedAt;

  int get dosesPerDay => times.length;

  factory Medication.fromJson(String id, Map<String, dynamic> json) {
    return Medication(
      id: id,
      name: json['name'] as String,
      strength: json['strength'] as String? ?? '',
      form: MedicineForm.values.byName(json['form'] as String? ?? 'tablet'),
      times: (json['times'] as List? ?? const [])
          .map((t) => DoseTime.parse(t as String))
          .toList()
        ..sort(),
      startDate: _toDate(json['startDate'])!,
      endDate: _toDate(json['endDate']),
      stockCount: (json['stockCount'] as num?)?.toInt() ?? 0,
      unitsPerDose: (json['unitsPerDose'] as num?)?.toInt() ?? 1,
      photoUrl: json['photoUrl'] as String?,
      active: json['active'] as bool? ?? true,
      scheduleSince: _toDate(json['scheduleSince']),
      stoppedAt: _toDate(json['stoppedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'strength': strength,
        'form': form.name,
        'times': times.map((t) => t.format()).toList(),
        'startDate': Timestamp.fromDate(startDate),
        'endDate': endDate == null ? null : Timestamp.fromDate(endDate!),
        'stockCount': stockCount,
        'unitsPerDose': unitsPerDose,
        'photoUrl': photoUrl,
        'active': active,
        'scheduleSince': scheduleSince == null ? null : Timestamp.fromDate(scheduleSince!),
        // stoppedAt is only written by the repository, when stopping.
      };

  Medication copyWith({int? stockCount, bool? active, String? photoUrl}) => Medication(
        id: id,
        name: name,
        strength: strength,
        form: form,
        times: times,
        startDate: startDate,
        endDate: endDate,
        stockCount: stockCount ?? this.stockCount,
        unitsPerDose: unitsPerDose,
        photoUrl: photoUrl ?? this.photoUrl,
        active: active ?? this.active,
        scheduleSince: scheduleSince,
        stoppedAt: stoppedAt,
      );

  static DateTime? _toDate(Object? v) {
    if (v == null) return null;
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    if (v is String) return DateTime.parse(v);
    throw FormatException('Unsupported date value: $v');
  }
}
