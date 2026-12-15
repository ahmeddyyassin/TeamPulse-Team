import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/auth_repository.dart';

/// Work area A (see ARCHITECTURE.md section 9).
///
/// Login and register screen state: whether a request is running, and the
/// error message to show, if any.
class AuthController extends ChangeNotifier {
  AuthController(this._repository);

  final AuthRepository _repository;

  bool isLoading = false;
  String? error;

  // The screen closes as soon as the router sees the login, which can be
  // before our request finishes, so don't notify a disposed controller.
  bool _disposed = false;

  Future<void> logIn({required String email, required String password}) {
    return _run(() => _repository.logIn(email: email, password: password));
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String password,
  }) {
    return _run(() async {
      final loggedIn = await _repository.register(
        fullName: fullName,
        email: email,
        password: password,
      );
      if (!loggedIn) {
        error = 'Account created. Please log in.';
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    isLoading = true;
    error = null;
    _notify();
    try {
      await action();
    } on AuthException catch (e) {
      error = messageFor(e);
    } catch (_) {
      error = 'Something went wrong. Please try again.';
    }
    isLoading = false;
    _notify();
  }

  /// A short message for the user, based on Supabase's error.
  static String messageFor(AuthException e) {
    if (e is AuthRetryableFetchException) {
      return "Can't reach the server. Check your internet connection.";
    }
    switch (e.code) {
      case 'invalid_credentials':
        return 'Wrong email or password.';
      case 'user_already_exists':
      case 'email_exists':
        return 'An account with this email already exists.';
      case 'weak_password':
        return 'This password is too weak. Try a longer one.';
      case 'email_address_invalid':
        return 'Enter a valid email address.';
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return 'Too many attempts. Please wait a minute and try again.';
    }
    return e.message;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
