import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/router/app_router.dart';
import 'core/services/location_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/preferences_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/supabase_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';

/// Shared file: changes need team approval.
///
/// The root widget. It:
/// 1. shares the services with every screen (Provider), so a screen can use
///    `context.read<SupabaseService>()`, `context.read<StorageService>()`,
///    and so on;
/// 2. applies the light/dark theme from [ThemeController];
/// 3. starts the router, which shows /login or /projects.
///
/// `main.dart` creates the services and passes them in.
class TeamPulseApp extends StatefulWidget {
  const TeamPulseApp({
    super.key,
    required this.supabase,
    required this.preferences,
    required this.notifications,
  });

  final SupabaseService supabase;
  final PreferencesService preferences;
  final NotificationService notifications;

  @override
  State<TeamPulseApp> createState() => _TeamPulseAppState();
}

class _TeamPulseAppState extends State<TeamPulseApp> {
  // Created once, when the app starts (not on every rebuild).
  late final GoRouter _router = AppRouter.create(widget.supabase);
  late final ThemeController _themeController =
      ThemeController(widget.preferences);
  late final StorageService _storage = StorageService(widget.supabase.client);
  final LocationService _location = LocationService();

  @override
  void dispose() {
    _router.dispose();
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.supabase),
        ChangeNotifierProvider.value(value: _themeController),
        Provider.value(value: widget.notifications),
        Provider.value(value: _storage),
        Provider.value(value: _location),
      ],
      // Rebuilds the app when the theme mode changes.
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (context, _) => MaterialApp.router(
          title: 'TeamPulse',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _themeController.themeMode,
          routerConfig: _router,
        ),
      ),
    );
  }
}

/// Shown instead of the app when it was started without env.json, so the
/// developer sees how to fix it instead of a crash.
class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'TeamPulse',
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Supabase settings are missing.\n\n'
              'Create env.json from env.example.json, then start the app with:\n'
              'flutter run --dart-define-from-file=env.json\n\n'
              'See README.md, "First-time setup".',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
