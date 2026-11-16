import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/features/medications/domain/medication.dart';
import 'package:mediremind/features/scan/domain/medicine_text_parser.dart';

void main() {
  group('MedicineTextParser', () {
    test('reads a Napa tablet box: brand, strength, type, generic as alternative', () {
      final r = MedicineTextParser.parse(const [
        OcrLine('NAPA', 60),
        OcrLine('Paracetamol BP 500 mg', 20),
        OcrLine('Tablet', 18),
        OcrLine('Beximco Pharmaceuticals Ltd.', 12),
        OcrLine('Mfg. Lic. No. 123', 10),
      ]);

      expect(r.name, 'Napa');
      expect(r.strength, '500 mg');
      expect(r.form, MedicineForm.tablet);
      expect(r.alternatives, contains('Paracetamol'));
    });

    test('reads a capsule strip with the strength stuck to the unit', () {
      final r = MedicineTextParser.parse(const [
        OcrLine('Seclo 20mg', 40),
        OcrLine('Omeprazole Capsule USP', 16),
        OcrLine('Square Pharmaceuticals PLC', 10),
      ]);

      expect(r.name, 'Seclo');
      expect(r.strength, '20 mg');
      expect(r.form, MedicineForm.capsule);
    });

    test('recognises a syrup and keeps the first strength of mg/ml', () {
      final r = MedicineTextParser.parse(const [
        OcrLine('Napa Syrup', 30),
        OcrLine('Paracetamol 120 mg/5 ml', 14),
      ]);

      expect(r.name, 'Napa');
      expect(r.strength, '120 mg');
      expect(r.form, MedicineForm.syrup);
    });

    test('company and small-print lines are never chosen as the name', () {
      final r = MedicineTextParser.parse(const [
        OcrLine('Incepta Pharmaceuticals Ltd', 80),
        OcrLine('Batch No. 4512 Exp 12/27', 70),
        OcrLine('Monas', 30),
      ]);

      expect(r.name, 'Monas');
    });

    test('nothing readable gives an empty result', () {
      expect(MedicineTextParser.parse(const []).isEmpty, isTrue);
      expect(
        MedicineTextParser.parse(const [OcrLine('12345', 20), OcrLine('Tablet', 20)]).name,
        isNull,
      );
    });

    test('IU and percent strengths are formatted nicely', () {
      expect(MedicineTextParser.parse(const [OcrLine('D-Rise 2000 iu', 30)]).strength, '2000 IU');
      expect(MedicineTextParser.parse(const [OcrLine('Betameson 0.05%', 30)]).strength, '0.05%');
    });
  });
}
