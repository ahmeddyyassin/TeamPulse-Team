import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'app.dart';
import 'core/config/env.dart';
import 'core/services/notification_service.dart';
import 'core/services/preferences_service.dart';
import 'core/services/supabase_service.dart';

/// Shared file: changes need team approval.
///
/// Starts the app: connects to Supabase, loads the saved settings, sets up
/// notifications, then shows TeamPulseApp.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Started without env.json: show how to fix it instead of crashing.
  if (!Env.isConfigured) {
    runApp(const MissingConfigApp());
    return;
  }

  // Connect to Supabase once. A saved login is restored automatically, so a
  // user who logged in before goes straight to their projects.
  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
  );

  // Neither of these can fail: see PreferencesService.load() and
  // NotificationService.init().
  final preferences = await PreferencesService.load();
  final notifications = NotificationService();
  await notifications.init();

  runApp(
    TeamPulseApp(
      supabase: SupabaseService(Supabase.instance.client),
      preferences: preferences,
      notifications: notifications,
    ),
  );
}
