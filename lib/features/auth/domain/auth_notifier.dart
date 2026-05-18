import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../data/repository/auth_repository.dart';
import '../data/models/login_response.dart';
import 'auth_state.dart';
export 'auth_state.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(authRepositoryProvider));
});
const _storage = FlutterSecureStorage();
class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _repository;

  AuthNotifier(this._repository) : super(const AuthState.initial()) {
    _restoreSession();
   // _checkAuthStatus();
  }
  Future<void> _restoreSession() async {
    try {
      final userJson = await _storage.read(key: 'auth_user');
      if (userJson != null) {
        final user = User.fromJson(jsonDecode(userJson));
        state = AuthState.authenticated(user: user);
      } else {
        state = const AuthState.unauthenticated();
      }
    } catch (e) {
      state = const AuthState.unauthenticated();
    }
  }

  Future<void> login(String email, String password) async {
    try {
      state = const AuthState.loading();
      final response = await _repository.login(email, password);
      final user = await _repository.getUserProfile();

      // persist user so next launch skips login
      await _storage.write(key: 'auth_user', value: jsonEncode(user.toJson()));

      state = AuthState.authenticated(user: user);
    } on AuthException catch (e) {
      state = AuthState.error(e.message);
    } catch (e) {
      state = const AuthState.error('An unexpected error occurred. Please try again.');
    }
  }

  Future<void> logout() async {
    try {
      state = const AuthState.loading();
      await _repository.logout();

      // clear persisted session
      await _storage.delete(key: 'auth_user');

      state = const AuthState.unauthenticated();
    } catch (e) {
      state = AuthState.error('Logout failed: ${e.toString()}');
    }
  }
  Future<void> _checkAuthStatus() async {
    try {
      state = const AuthState.loading();
      final isAuthenticated = await _repository.isAuthenticated();
      if (isAuthenticated) {
        // Fetch user profile to get complete user data
        final user = await _repository.getUserProfile();
        state = AuthState.authenticated(user: user);
      } else {
        state = const AuthState.unauthenticated();
      }
    } catch (e) {
      state = const AuthState.unauthenticated();
    }
  }

  // Future<void> logout() async {
  //   try {
  //     state = const AuthState.loading();
  //     await _repository.logout();
  //     state = const AuthState.unauthenticated();
  //   } catch (e) {
  //     state = AuthState.error('Logout failed: ${e.toString()}');
  //   }
  // }
  //
  // Future<void> login(String email, String password) async {
  //   try {
  //     state = const AuthState.loading();
  //     final response = await _repository.login(email, password);
  //     // Fetch complete user profile after login
  //     final user = await _repository.getUserProfile();
  //     state = AuthState.authenticated(user: user);
  //   } on AuthException catch (e) {
  //     state = AuthState.error(e.message);
  //   } catch (e) {
  //     state = const AuthState.error('An unexpected error occurred. Please try again.');
  //   }
  // }
}