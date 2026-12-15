import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampulse_1/core/router/app_routes.dart';
import 'package:teampulse_1/core/services/preferences_service.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/core/theme/app_theme.dart';
import 'package:teampulse_1/core/theme/theme_controller.dart';
import 'package:teampulse_1/features/settings/screens/settings_screen.dart';

import '../../helpers/fake_auth.dart';

/// Shows the settings screen with a fake login and a real ThemeController.
/// The profile can't load (the fake client has no server), so the screen
/// falls back to the email, which is empty here.
Future<ThemeController> _show(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final themeController = ThemeController(await PreferencesService.load());
  final auth = FakeAuth()..logIn();
  final router = GoRouter(
    initialLocation: AppRoutes.settings,
    routes: [
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'notifications',
            builder: (context, state) =>
                const Scaffold(body: Text('Reminder times page')),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SupabaseService>.value(value: auth),
        ChangeNotifierProvider.value(value: themeController),
      ],
      child: ListenableBuilder(
        listenable: themeController,
        builder: (context, _) => MaterialApp.router(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeController.themeMode,
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return themeController;
}

void main() {
  testWidgets('shows the theme switch, reminders and log out',
      (tester) async {
    await _show(tester);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Reminder times'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('choosing Dark switches the app theme and remembers it',
      (tester) async {
    final themeController = await _show(tester);
    expect(themeController.themeMode, ThemeMode.system);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(themeController.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('Log out'))).brightness,
      Brightness.dark,
    );
    final saved = await SharedPreferences.getInstance();
    expect(saved.getString('theme_mode'), 'dark');

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(themeController.themeMode, ThemeMode.light);
    expect(
      Theme.of(tester.element(find.text('Log out'))).brightness,
      Brightness.light,
    );
  });

  testWidgets('Reminder times opens the notification settings',
      (tester) async {
    await _show(tester);
    await tester.tap(find.text('Reminder times'));
    await tester.pumpAndSettle();
    expect(find.text('Reminder times page'), findsOneWidget);
  });
}
