import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared file: changes need team approval.
///
/// The one Supabase client the whole app uses, plus the login state.
///
/// - Repositories use [client] to read and write data.
/// - The router listens to this service (it's a [ChangeNotifier]), so it
///   sends the user to /login or /projects whenever they log in or out.
///
/// Logging in, registering and logging out are done by the auth feature
/// through `client.auth` (work area A).
class SupabaseService extends ChangeNotifier {
  SupabaseService(this.client) {
    // Tell listeners (the router) about every login, logout or token refresh.
    _authSubscription = client.auth.onAuthStateChange.listen(
      (_) => notifyListeners(),
      // A failed background token refresh shouldn't crash the app;
      // the session simply ends and the user logs in again.
      onError: (Object _) => notifyListeners(),
    );
  }

  final SupabaseClient client;
  late final StreamSubscription<AuthState> _authSubscription;

  /// True when someone is logged in.
  bool get isLoggedIn => client.auth.currentSession != null;

  /// The logged-in user's id (the same as their `profiles.id`), or null.
  String? get currentUserId => client.auth.currentUser?.id;

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}
