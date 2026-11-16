import '../../medications/domain/medication.dart';

/// One line of text read from a photo, with its on-screen height.
/// Bigger text on a medicine box is usually the brand name.
class OcrLine {
  const OcrLine(this.text, this.height);
  final String text;
  final double height;
}

/// What we could work out from a photo of a medicine box or strip.
class MedicineScanResult {
  const MedicineScanResult({this.name, this.strength, this.form, this.alternatives = const []});

  final String? name;
  final String? strength;
  final MedicineForm? form;

  /// Other names that might be right (generic name, second brand line...).
  final List<String> alternatives;

  bool get isEmpty => name == null && strength == null;
}

/// Turns raw OCR text from a medicine pack into name, strength and type.
///
/// Pure Dart (no ML Kit, no Flutter) so it can be unit tested with
/// made-up box text.
class MedicineTextParser {
  MedicineTextParser._();

  // 500 mg, 500mg, 2.5 mg, 125 mg/5 ml, 0.05%, 1000 IU ...
  static final _strength = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(mcg|µg|mg|ml|iu|g|%)(?![a-z])',
    caseSensitive: false,
  );

  // Words that are on most boxes but are never the medicine's name.
  static const _stopWords = {
    'tablet', 'tablets', 'tab', 'tabs', 'capsule', 'capsules', 'cap', 'caps',
    'syrup', 'suspension', 'injection', 'inj', 'drops', 'drop', 'cream',
    'bp', 'usp', 'ip', 'rx', 'only', 'each', 'contains', 'film', 'coated',
    'mfd', 'mfg', 'manufactured', 'marketed', 'by', 'batch', 'no', 'lic',
    'exp', 'dar', 'price', 'tk', 'mrp', 'store', 'keep', 'use', 'dose',
    'dosage', 'see', 'leaflet', 'for', 'oral', 'children', 'adults',
    'sugar', 'free', 'and', 'of', 'the', 'in', 'with', 'per', 'strip',
    'dt', 'er', 'sr', 'xr', 'mr', 'plus', 'reg', 'date', 'pack',
  };

  // Lines mentioning these are the company or the small print.
  static const _companyWords = {
    'ltd', 'limited', 'plc', 'pharma', 'pharmaceuticals', 'pharmaceutical',
    'laboratories', 'industries', 'inc', 'healthcare', 'bangladesh',
  };

  static MedicineScanResult parse(List<OcrLine> lines) {
    if (lines.isEmpty) return const MedicineScanResult();
    final allText = lines.map((l) => l.text).join('\n');

    final strength = _findStrength(allText);
    final form = _findForm(allText.toLowerCase());

    // Score every line that could be a name.
    final scored = <({String name, double score})>[];
    final seen = <String>{};
    for (final line in lines) {
      final candidate = _cleanCandidate(line.text);
      if (candidate == null) continue;
      if (!seen.add(candidate.toLowerCase())) continue;
      final words = candidate.split(' ').length;
      // Big text wins; short lines (1-2 words) are more likely brand names.
      final score = line.height * (words <= 2 ? 1.2 : 1.0);
      scored.add((name: candidate, score: score));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));

    return MedicineScanResult(
      name: scored.isEmpty ? null : scored.first.name,
      strength: strength,
      form: form,
      alternatives: scored.skip(1).take(3).map((s) => s.name).toList(),
    );
  }

  static String? _findStrength(String text) {
    final m = _strength.firstMatch(text);
    if (m == null) return null;
    final number = m.group(1)!.replaceAll(',', '.');
    var unit = m.group(2)!.toLowerCase();
    if (unit == 'iu') unit = 'IU';
    if (unit == 'µg') unit = 'mcg';
    return unit == '%' ? '$number%' : '$number $unit';
  }

  static MedicineForm? _findForm(String lower) {
    bool has(String pattern) => RegExp('\\b(?:$pattern)\\b').hasMatch(lower);
    if (has('syrup|suspension|elixir')) return MedicineForm.syrup;
    if (has('injection|inj|vial|ampoule')) return MedicineForm.injection;
    if (has('drops|drop|eye drop|ear drop')) return MedicineForm.drops;
    if (has('capsule|capsules|cap|caps')) return MedicineForm.capsule;
    if (has('tablet|tablets|tab|tabs')) return MedicineForm.tablet;
    return null;
  }

  /// Strips strength, numbers and box words from a line; returns what is
  /// left if it still looks like a name.
  static String? _cleanCandidate(String raw) {
    final lower = raw.toLowerCase();
    final words = lower.split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty);
    if (words.any(_companyWords.contains)) return null;

    final withoutStrength = raw.replaceAll(_strength, ' ');
    final kept = withoutStrength
        .split(RegExp(r'[^A-Za-z\-]+'))
        .where((w) => w.length >= 2)
        .where((w) => !_stopWords.contains(w.toLowerCase()))
        .take(3)
        .toList();
    if (kept.isEmpty) return null;

    final name = kept.map(_titleCase).join(' ');
    if (name.length < 3 || name.length > 30) return null;
    return name;
  }

  /// NAPA -> Napa, but keeps mixed case like "Ace-Plus" as printed.
  static String _titleCase(String w) {
    final isAllCaps = w == w.toUpperCase();
    if (!isAllCaps) return w;
    return w[0] + w.substring(1).toLowerCase();
  }
}
