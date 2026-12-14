import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../medications/medication_providers.dart';
import '../../reminders/reminder_providers.dart';

/// The frame around the four main tabs: Today, Medicines, Report, Settings.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _today = 0;
  static const _medicines = 1;

  /// Re-checks reminder permissions (the user may have changed them in
  /// Settings) and re-plans reminders whenever the app comes back.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref
        ..invalidate(remindersEnabledProvider)
        ..invalidate(remindersOnTimeProvider)
        ..invalidate(reminderSyncProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _select(int index) => widget.shell.goBranch(
        index,
        initialLocation: index == widget.shell.currentIndex,
      );

  @override
  Widget build(BuildContext context) {
    final index = widget.shell.currentIndex;
    // Empty lists have their own big "Add a medicine" button.
    final hasMedicines = ref.watch(medicationsProvider).valueOrNull?.isNotEmpty ?? false;
    final showAdd = hasMedicines && (index == _today || index == _medicines);

    return PopScope(
      // Back returns to Today first, and only then leaves the app.
      canPop: index == _today,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(_today);
      },
      child: Scaffold(
        body: widget.shell,
        floatingActionButton: showAdd
            ? FloatingActionButton.extended(
                key: const Key('add_medicine_fab'),
                onPressed: () => context.push(AppRoutes.addMedicine),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add medicine'),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today_rounded),
              label: 'Today',
            ),
            NavigationDestination(
              icon: Icon(Icons.medication_outlined),
              selectedIcon: Icon(Icons.medication_rounded),
              label: 'Medicines',
            ),
            NavigationDestination(
              icon: Icon(Icons.insert_chart_outlined_rounded),
              selectedIcon: Icon(Icons.insert_chart_rounded),
              label: 'Report',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
