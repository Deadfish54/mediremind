import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_providers.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/medications/domain/medication.dart';
import '../../features/medications/presentation/add_medicine_screen.dart';
import '../../features/medications/presentation/medicines_screen.dart';
import '../../features/medications/presentation/today_screen.dart';
import '../../features/reports/presentation/report_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/shell/presentation/app_shell.dart';

class AppRoutes {
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const today = '/';
  static const medicines = '/medicines';
  static const report = '/report';
  static const settings = '/settings';
  static const addMedicine = '/medicines/add';

  /// Push with `extra: medication`.
  static const editMedicine = '/medicines/edit';
}

/// The four main tabs. Each keeps its own state while another one is shown.
StatefulShellRoute mainTabs() => StatefulShellRoute.indexedStack(
  builder: (_, __, shell) => AppShell(shell: shell),
  branches: [
    StatefulShellBranch(
      routes: [GoRoute(path: AppRoutes.today, builder: (_, __) => const TodayScreen())],
    ),
    StatefulShellBranch(
      routes: [GoRoute(path: AppRoutes.medicines, builder: (_, __) => const MedicinesScreen())],
    ),
    StatefulShellBranch(
      routes: [GoRoute(path: AppRoutes.report, builder: (_, __) => const ReportScreen())],
    ),
    StatefulShellBranch(
      routes: [GoRoute(path: AppRoutes.settings, builder: (_, __) => const SettingsScreen())],
    ),
  ],
);

/// Sends signed-out users to /login and signed-in users away from auth pages.
/// Because Firebase keeps the session on disk, users stay logged in after
/// closing the app (CSE 464 §2.3 session persistence).
final routerProvider = Provider<GoRouter>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  const authPages = {AppRoutes.login, AppRoutes.register, AppRoutes.forgotPassword};

  return GoRouter(
    initialLocation: AppRoutes.today,
    refreshListenable: _StreamListenable(repo.authStateChanges()),
    redirect: (context, state) {
      final loggedIn = repo.currentUser != null;
      final onAuthPage = authPages.contains(state.matchedLocation);
      if (!loggedIn && !onAuthPage) return AppRoutes.login;
      if (loggedIn && onAuthPage) return AppRoutes.today;
      return null;
    },
    routes: [
      GoRoute(path: AppRoutes.login, builder: (_, __) => const LoginScreen()),
      GoRoute(path: AppRoutes.register, builder: (_, __) => const RegisterScreen()),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, __) => const ForgotPasswordScreen(),
      ),
      mainTabs(),
      GoRoute(path: AppRoutes.addMedicine, builder: (_, __) => const AddMedicineScreen()),
      GoRoute(
        path: AppRoutes.editMedicine,
        // Without a medicine (e.g. a restored route) fall back to adding one.
        builder: (_, state) => AddMedicineScreen(medication: state.extra as Medication?),
      ),
    ],
  );
});

/// Lets GoRouter re-run `redirect` whenever the auth stream emits.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }
  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
