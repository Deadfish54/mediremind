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

  /// Stopped medicines too, so reports can name them.
  Stream<List<Medication>> watchAllMedications(String uid) => _meds(uid).snapshots().map(
        (snap) => snap.docs.map((d) => Medication.fromJson(d.id, d.data())).toList(),
      );

  Stream<List<DoseLog>> watchLogsForDay(String uid, DateTime day) =>
      watchLogsBetween(uid, day, DateTime(day.year, day.month, day.day + 1));

  /// Logs from the start of [first] up to, not including, the start of [end].
  Stream<List<DoseLog>> watchLogsBetween(String uid, DateTime first, DateTime end) {
    final start = DateTime(first.year, first.month, first.day);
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
      _meds(uid).doc(medId).update({'active': false, 'stoppedAt': Timestamp.now()});

  /// Sets how many units are left, e.g. after buying a new box.
  Future<void> updateStock(String uid, String medId, int count) =>
      _meds(uid).doc(medId).update({'stockCount': count});

  /// Brings an archived medicine back (Undo after "Stop this medicine").
  Future<void> restoreMedication(String uid, String medId) =>
      _meds(uid).doc(medId).update({'active': true, 'stoppedAt': null});

  /// Marks a dose taken and lowers the stock count, atomically.
  ///
  /// A batched write, not a transaction: nothing needs to be read first, and
  /// unlike transactions a batch also works offline (Firestore queues it and
  /// syncs later), so patients can tick a dose without internet.
  Future<void> markTaken(String uid, DoseLog dose, Medication med) {
    return (_db.batch()
          ..set(
            _logs(uid).doc(dose.id),
            dose.copyWith(status: DoseStatus.taken, takenAt: DateTime.now()).toJson(),
          )
          ..update(
            _meds(uid).doc(med.id),
            {'stockCount': FieldValue.increment(-med.unitsPerDose)},
          ))
        .commit();
  }

  Future<void> markSkipped(String uid, DoseLog dose) =>
      _logs(uid).doc(dose.id).set(dose.copyWith(status: DoseStatus.skipped).toJson());

  /// Undoes a Taken or Skipped tap: the dose goes back to pending and, after
  /// a Taken, the stock is given back ([restoreStock]). Security rules forbid
  /// deleting dose logs, so the log is reset rather than removed.
  Future<void> undoDose(String uid, DoseLog dose, Medication med, {required bool restoreStock}) {
    final pending = DoseLog(id: dose.id, medId: dose.medId, scheduledAt: dose.scheduledAt);
    final batch = _db.batch()..set(_logs(uid).doc(dose.id), pending.toJson());
    if (restoreStock) {
      batch.update(_meds(uid).doc(med.id), {'stockCount': FieldValue.increment(med.unitsPerDose)});
    }
    return batch.commit();
  }
}
