import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/auth_repository.dart';

/// Dependency injection through Riverpod: tests can override these providers.
final firebaseAuthProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);
final firestoreProvider = Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(firebaseAuthProvider), ref.watch(firestoreProvider));
});

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Runs an auth action and exposes loading / error to the UI.
/// state: AsyncData(null) idle, AsyncLoading busy, AsyncError failed.
class AuthController extends AutoDisposeNotifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> run(Future<void> Function(AuthRepository repo) action) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => action(ref.read(authRepositoryProvider)));
    return !state.hasError;
  }
}

final authControllerProvider =
    AutoDisposeNotifierProvider<AuthController, AsyncValue<void>>(AuthController.new);
