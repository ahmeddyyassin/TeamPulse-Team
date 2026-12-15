import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';

/// A fake login state, for tests only. Tests switch it with [logIn] and
/// [logOut]; there are no accounts, passwords or tokens.
///
/// Its [client] points at a dummy local address and never reaches a real
/// server.
class FakeAuth extends ChangeNotifier implements SupabaseService {
  bool _loggedIn = false;

  @override
  final SupabaseClient client = SupabaseClient(
    'http://localhost:1',
    'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  @override
  bool get isLoggedIn => _loggedIn;

  @override
  String? get currentUserId => _loggedIn ? 'test-user' : null;

  void logIn() {
    _loggedIn = true;
    notifyListeners();
  }

  void logOut() {
    _loggedIn = false;
    notifyListeners();
  }
}
