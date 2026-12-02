import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/validators.dart';
import '../../../core/widgets/brand_backdrop.dart';
import '../../../core/widgets/medi_buddy.dart';
import '../../auth/auth_providers.dart';
import '../../scan/data/text_scanner.dart';
import '../../scan/domain/medicine_text_parser.dart';
import '../domain/medication.dart';
import '../medication_providers.dart';
import 'medicine_labels.dart';

/// Screen 6 in the proposal: add a medicine with its schedule and stock.
/// Given a [medication], the same form edits it instead.
///
/// Laid out as four numbered steps, each on its own card with clear
/// spacing, so elderly users always know where they are in the form.
class AddMedicineScreen extends ConsumerStatefulWidget {
  const AddMedicineScreen({super.key, this.medication});

  /// The medicine to edit, or null to add a new one.
  final Medication? medication;

  @override
  ConsumerState<AddMedicineScreen> createState() => _AddMedicineScreenState();
}

class _AddMedicineScreenState extends ConsumerState<AddMedicineScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _strength = TextEditingController();
  final _stock = TextEditingController(text: '30');

  MedicineForm _form = MedicineForm.tablet;
  final Set<DoseTime> _times = {};
  DateTime _start = DateUtils.dateOnly(DateTime.now());
  DateTime? _end;
  int _unitsPerDose = 1;

  bool _saving = false;
  String? _timesError;

  // Scan-to-add state.
  String? _photoPath;
  bool _scanning = false;
  bool _scanned = false;
  List<String> _suggestions = const [];

  static const _presets = [
    (label: 'Morning', time: DoseTime(8, 0), icon: Icons.wb_sunny_rounded),
    (label: 'Afternoon', time: DoseTime(14, 0), icon: Icons.light_mode_rounded),
    (label: 'Night', time: DoseTime(21, 0), icon: Icons.nightlight_round),
  ];

  static const _gap = SizedBox(height: 24); // space between the step cards

  bool get _editing => widget.medication != null;

  @override
  void initState() {
    super.initState();
    final m = widget.medication;
    if (m != null) {
      _name.text = m.name;
      _strength.text = m.strength;
      _stock.text = '${m.stockCount}';
      _form = m.form;
      _times.addAll(m.times);
      _start = DateUtils.dateOnly(m.startDate);
      _end = m.endDate == null ? null : DateUtils.dateOnly(m.endDate!);
      _unitsPerDose = m.unitsPerDose;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _strength.dispose();
    _stock.dispose();
    super.dispose();
  }

  // --- Scan to add ---------------------------------------------------------

  Future<void> _chooseScanSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Scan the medicine', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              const Text('Show the side of the box or strip where the name is printed.'),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, ImageSource.camera),
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('Take a photo'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, ImageSource.gallery),
                icon: const Icon(Icons.photo_library_rounded),
                label: const Text('Choose from gallery'),
              ),
            ],
          ),
        ),
      ),
    );
    if (source != null) await _scan(source);
  }

  Future<void> _scan(ImageSource source) async {
    final messenger = ScaffoldMessenger.of(context);
    final XFile? photo;
    try {
      photo = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 90);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not open the camera.')));
      return;
    }
    if (photo == null) return;
    final path = photo.path; // plain non-null local, safe to use in closures

    setState(() {
      _photoPath = path;
      _scanning = true;
      _suggestions = const [];
    });

    try {
      final lines = await ref.read(textScannerProvider).readLines(path);
      final result = MedicineTextParser.parse(lines);
      if (!mounted) return;

      if (result.isEmpty) {
        messenger.showSnackBar(const SnackBar(
          content: Text("I couldn't read the box. Try a closer, brighter photo, or type the name."),
        ));
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() {
        if (result.name != null) _name.text = result.name!;
        if (result.strength != null) _strength.text = result.strength!;
        if (result.form != null) _form = result.form!;
        _suggestions = result.alternatives;
        _scanned = true;
      });
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(
        content: Text('Something went wrong while reading the photo. Please try again.'),
      ));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  // --- Actions -------------------------------------------------------------

  void _toggleTime(DoseTime t) {
    HapticFeedback.selectionClick();
    setState(() {
      _times.contains(t) ? _times.remove(t) : _times.add(t);
      _timesError = null;
    });
  }

  Future<void> _pickCustomTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Pick a dose time',
    );
    if (picked == null) return;
    setState(() {
      _times.add(DoseTime(picked.hour, picked.minute));
      _timesError = null;
    });
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      // An edited medicine may have started more than a year ago.
      firstDate: [_start, DateTime.now().subtract(const Duration(days: 365))]
          .reduce((a, b) => a.isBefore(b) ? a : b),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      helpText: 'Start date',
    );
    if (picked == null) return;
    setState(() {
      _start = picked;
      if (_end != null && _end!.isBefore(_start)) _end = _start;
    });
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end ?? _start.add(const Duration(days: 7)),
      firstDate: _start,
      lastDate: _start.add(const Duration(days: 365 * 2)),
      helpText: 'Last day',
    );
    if (picked == null) return;
    setState(() => _end = picked);
  }

  Future<void> _save() async {
    final formOk = _formKey.currentState!.validate();
    if (_times.isEmpty) setState(() => _timesError = 'Pick at least one time');
    if (!formOk || _times.isEmpty) return;

    final uid = ref.read(authStateProvider).valueOrNull?.uid;
    if (uid == null) return;

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final original = widget.medication;
    final times = _times.toList()..sort();
    final med = Medication(
      id: original?.id ?? '',
      name: _name.text.trim(),
      strength: _strength.text.trim(),
      form: _form,
      times: times,
      startDate: _start,
      endDate: _end,
      stockCount: int.parse(_stock.text.trim()),
      unitsPerDose: _unitsPerDose,
      photoUrl: original?.photoUrl,
      scheduleSince: original != null && listEquals(original.times, times)
          ? original.scheduleSince
          : DateTime.now(),
    );

    final repo = ref.read(medicationRepositoryProvider);
    final write = original == null ? repo.addMedication(uid, med) : repo.updateMedication(uid, med);

    // Firestore saves to its local cache at once and syncs later (offline
    // too), so close straight away instead of waiting for the server; only
    // a real failure (e.g. a rule rejecting the data) is reported.
    write.catchError((Object e) {
      debugPrint('Add medicine: save failed: $e');
      messenger.showSnackBar(const SnackBar(
        content: Text('Could not save that medicine. Please try again.'),
      ));
    });
    HapticFeedback.mediumImpact();
    navigator.pop();
    messenger.showSnackBar(SnackBar(
      content: Text(original == null ? '${med.name} added' : '${med.name} updated'),
    ));
  }

  // --- UI ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sortedTimes = _times.toList()..sort();
    final customTimes = sortedTimes.where((t) => !_presets.any((p) => p.time == t)).toList();

    return AppBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent, // AppBackdrop paints the page
        appBar: AppBar(title: Text(_editing ? 'Edit medicine' : 'Add medicine')),
        bottomNavigationBar: _SaveBar(
          summary: _summary(),
          saving: _saving,
          label: _editing ? 'Save changes' : 'Save medicine',
          onSave: _save,
        ),
        body: Form(
          key: _formKey,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  BuddySays(
                    message: _buddyMessage(),
                    mood: _times.isNotEmpty && _name.text.trim().isNotEmpty
                        ? BuddyMood.happy
                        : BuddyMood.waving,
                  ),
                  const SizedBox(height: 20),
                  // ---- Step 1 ------------------------------------------------
                  _StepCard(
                    step: 1,
                    title: 'Which medicine?',
                    hint: 'Scan the box, or type the name yourself.',
                    children: [
                      _ScanTile(
                        photoPath: _photoPath,
                        scanning: _scanning,
                        scanned: _scanned,
                        onTap: _scanning ? null : _chooseScanSource,
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        key: const Key('med_name'),
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Name',
                          hintText: 'e.g. Napa',
                          prefixIcon: Icon(Icons.edit_rounded),
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (v) => Validators.requiredField(v, label: 'Medicine name'),
                      ),
                      if (_suggestions.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Not the right name? Tap one I also found:',
                          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in _suggestions)
                              ActionChip(
                                avatar: const Icon(Icons.swap_horiz_rounded, size: 18),
                                label: Text(s),
                                onPressed: () => setState(() {
                                  final current = _name.text.trim();
                                  _name.text = s;
                                  _suggestions = [
                                    if (current.isNotEmpty) current,
                                    ..._suggestions.where((x) => x != s),
                                  ];
                                }),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _strength,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Strength (optional)',
                          hintText: 'e.g. 500 mg',
                          prefixIcon: Icon(Icons.straighten_rounded),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 28),
                      const _SubLabel('What type is it?'),
                      const SizedBox(height: 12),
                      _TileGrid(
                        children: [
                          for (final f in MedicineForm.values)
                            _SelectTile(
                              icon: MedicineLabels.icon(f),
                              label: MedicineLabels.form(f),
                              selected: _form == f,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _form = f);
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                  _gap,

                  // ---- Step 2 ------------------------------------------------
                  _StepCard(
                    step: 2,
                    title: 'When do you take it?',
                    hint: 'Tap all the times that apply.',
                    children: [
                      _TileGrid(
                        children: [
                          for (final p in _presets)
                            _SelectTile(
                              icon: p.icon,
                              label: p.label,
                              caption: _formatTime(p.time),
                              selected: _times.contains(p.time),
                              onTap: () => _toggleTime(p.time),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final t in customTimes)
                            InputChip(
                              avatar: const Icon(Icons.schedule_rounded, size: 20),
                              label: Text(_formatTime(t)),
                              selected: true,
                              showCheckmark: false,
                              onDeleted: () => _toggleTime(t),
                              deleteButtonTooltipMessage: 'Remove',
                            ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                            onPressed: _pickCustomTime,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Other time'),
                          ),
                        ],
                      ),
                      if (_timesError != null) ...[
                        const SizedBox(height: 12),
                        _InlineError(_timesError!),
                      ],
                    ],
                  ),
                  _gap,

                  // ---- Step 3 ------------------------------------------------
                  _StepCard(
                    step: 3,
                    title: 'For how long?',
                    children: [
                      _DateRow(label: 'Starts', value: _prettyDate(_start), onTap: _pickStart),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Every day, no end date'),
                        subtitle: const Text('Turn off for a short course, like antibiotics'),
                        value: _end == null,
                        onChanged: (ongoing) => setState(() {
                          _end = ongoing ? null : _start.add(const Duration(days: 7));
                        }),
                      ),
                      if (_end != null) ...[
                        const SizedBox(height: 8),
                        _DateRow(label: 'Last day', value: _prettyDate(_end!), onTap: _pickEnd),
                      ],
                    ],
                  ),
                  _gap,

                  // ---- Step 4 ------------------------------------------------
                  _StepCard(
                    step: 4,
                    title: 'How many do you have?',
                    hint: 'We will warn you when less than 5 days are left.',
                    children: [
                      TextFormField(
                        key: const Key('med_stock'),
                        controller: _stock,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          labelText: '${MedicineLabels.units(_form)} left',
                          prefixIcon: const Icon(Icons.inventory_2_rounded),
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null) return 'Enter a number';
                          if (n > 10000) return 'That looks too high';
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${MedicineLabels.units(_form)} per dose',
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                          _Stepper(
                            value: _unitsPerDose,
                            onChanged: (v) => setState(() => _unitsPerDose = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Medi cheers the user on as the form fills up.
  String _buddyMessage() {
    final name = _name.text.trim();
    if (_scanning) return 'Reading the box…';
    if (_editing) return 'Change what you need, then save.';
    if (name.isEmpty) return "Hi! Let's add a medicine together.";
    if (_scanned && _times.isEmpty) return 'I read the box! Check the name, then pick times.';
    if (_times.isEmpty) return 'Nice. When do you take $name?';
    return "All set! I'll remind you on time.";
  }

  /// Live one-line summary shown above the save button.
  String _summary() {
    final name = _name.text.trim().isEmpty ? 'New medicine' : _name.text.trim();
    final strength = _strength.text.trim();
    final count = _times.length;
    final perDay = switch (count) {
      0 => 'no times picked yet',
      1 => 'once a day',
      2 => 'twice a day',
      _ => '$count times a day',
    };
    return '${strength.isEmpty ? name : '$name $strength'} · $perDay';
  }

  String _formatTime(DoseTime t) =>
      DateFormat.jm().format(DateTime(2000, 1, 1, t.hour, t.minute));

  String _prettyDate(DateTime d) {
    final today = DateUtils.dateOnly(DateTime.now());
    if (DateUtils.isSameDay(d, today)) return 'Today';
    return DateFormat('EEE, d MMM yyyy').format(d);
  }
}

// --- Building blocks ----------------------------------------------------------

/// A numbered step on its own white card.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.step,
    required this.title,
    this.hint,
    required this.children,
  });

  final int step;
  final String title;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Shadow on a DecoratedBox, surface on a Material, so list tiles inside
    // (the "no end date" switch) can paint their ink on the card.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: scheme.brightness == Brightness.dark ? scheme.surfaceContainerHigh : Colors.white,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                    child: Text(
                      '$step',
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                ],
              ),
              if (hint != null) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 48),
                  child: Text(
                    hint!,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// The big "Scan the medicine box" button, with the photo once taken.
class _ScanTile extends StatelessWidget {
  const _ScanTile({
    required this.photoPath,
    required this.scanning,
    required this.scanned,
    required this.onTap,
  });

  final String? photoPath;
  final bool scanning;
  final bool scanned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final String title;
    final String subtitle;
    if (scanning) {
      title = 'Reading the box…';
      subtitle = 'This takes a second.';
    } else if (scanned) {
      title = 'Scanned!';
      subtitle = 'Check the details below. Tap to scan again.';
    } else {
      title = 'Scan the medicine box';
      subtitle = 'Take a photo and Medi reads the name for you.';
    }

    return Material(
      color: scheme.primary.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const Key('scan_medicine'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.35), width: 1.5),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 64,
                      child: photoPath != null
                          ? Image.file(File(photoPath!), fit: BoxFit.cover)
                          : ColoredBox(
                              color: scheme.primary,
                              child: Icon(
                                Icons.document_scanner_rounded,
                                size: 34,
                                color: scheme.onPrimary,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    scanned ? Icons.check_circle_rounded : Icons.photo_camera_rounded,
                    color: scanned ? const Color(0xFF16A34A) : scheme.primary,
                    size: 28,
                  ),
                ],
              ),
              if (scanning) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: const LinearProgressIndicator(minHeight: 6),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SubLabel extends StatelessWidget {
  const _SubLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.titleMedium);
}

/// Lays tiles out three per row with even gaps.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const spacing = 12.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - spacing * 2) / 3;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final c in children) SizedBox(width: width, child: c)],
        );
      },
    );
  }
}

/// Big tappable choice tile: icon, label and optional caption.
class _SelectTile extends StatelessWidget {
  const _SelectTile({
    required this.icon,
    required this.label,
    this.caption,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: caption == null ? label : '$label, $caption',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? scheme.primary : scheme.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? scheme.primary : scheme.primary.withValues(alpha: 0.25),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 30, color: selected ? scheme.onPrimary : scheme.primary),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: fg),
                ),
                if (caption != null)
                  Text(
                    caption!,
                    style: TextStyle(fontSize: 13, color: fg.withValues(alpha: 0.75)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(Icons.error_outline_rounded, color: scheme.error, size: 20),
        const SizedBox(width: 8),
        Text(message, style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.primary.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Icon(Icons.event_rounded, color: scheme.primary),
              const SizedBox(width: 12),
              Text(label, style: theme.textTheme.bodyLarge),
              const Spacer(),
              Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: 'Less',
          iconSize: 26,
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_rounded),
        ),
        SizedBox(
          width: 44,
          child: Text('$value', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        ),
        IconButton.filledTonal(
          tooltip: 'More',
          iconSize: 26,
          onPressed: value < 10 ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}

/// Bottom bar: live summary of what will be saved + the save button.
class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.summary,
    required this.saving,
    required this.label,
    required this.onSave,
  });

  final String summary;
  final bool saving;
  final String label;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.brightness == Brightness.dark ? scheme.surfaceContainer : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('save_medicine'),
              onPressed: saving ? null : onSave,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(label),
            ),
          ],
        ),
      ),
    );
  }
}
