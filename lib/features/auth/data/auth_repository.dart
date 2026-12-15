import 'package:supabase_flutter/supabase_flutter.dart';

/// Work area A (see ARCHITECTURE.md section 9).
///
/// Sign up, log in and log out through Supabase Auth.
///
/// The router listens to SupabaseService, so after any of these succeed it
/// opens /projects or /login by itself. Errors are thrown as Supabase's
/// [AuthException]; AuthController turns them into messages.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Future<void> logIn({required String email, required String password}) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Creates the account. The database trigger creates the `profiles` row
  /// from `full_name`. Email confirmation is off, so this also logs in.
  ///
  /// Returns false if Supabase made the account but didn't log in (only if
  /// email confirmation were turned back on).
  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
    return response.session != null;
  }

  Future<void> logOut() async {
    await _client.auth.signOut();
  }
}
