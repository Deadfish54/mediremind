import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/dose_log.dart';
import '../domain/medication.dart';

/// Firestore access for one patient's medicines and dose logs.
class MedicationRepository {
  MedicationRepository(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _meds(String uid) =>
      _db.collection('users').doc(uid).collection('medications');

  CollectionReference<Map<String, dynamic>> _logs(String uid) =>
      _db.collection('users').doc(uid).collection('doseLogs');

  Stream<List<Medication>> watchMedications(String uid) {
    return _meds(uid).where('active', isEqualTo: true).snapshots().map(
          (snap) => snap.docs.map((d) => Medication.fromJson(d.id, d.data())).toList(),
        );
  }

  Stream<List<DoseLog>> watchLogsForDay(String uid, DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    return _logs(uid)
        .where('scheduledAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('scheduledAt', isLessThan: Timestamp.fromDate(end))
        .snapshots()
        .map((snap) => snap.docs.map((d) => DoseLog.fromJson(d.id, d.data())).toList());
  }

  Future<void> addMedication(String uid, Medication med) =>
      _meds(uid).add(med.toJson());

  Future<void> updateMedication(String uid, Medication med) =>
      _meds(uid).doc(med.id).set(med.toJson(), SetOptions(merge: true));

  /// Soft delete so dose history stays intact.
  Future<void> archiveMedication(String uid, String medId) =>
      _meds(uid).doc(medId).update({'active': false});

  /// Marks a dose taken and lowers the stock count in one transaction.
  Future<void> markTaken(String uid, DoseLog dose, Medication med) {
    return _db.runTransaction((tx) async {
      tx.set(
        _logs(uid).doc(dose.id),
        dose.copyWith(status: DoseStatus.taken, takenAt: DateTime.now()).toJson(),
      );
      tx.update(_meds(uid).doc(med.id), {'stockCount': FieldValue.increment(-med.unitsPerDose)});
    });
  }

  Future<void> markSkipped(String uid, DoseLog dose) =>
      _logs(uid).doc(dose.id).set(dose.copyWith(status: DoseStatus.skipped).toJson());
}
