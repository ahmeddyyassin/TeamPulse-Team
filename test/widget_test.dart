import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampulse_1/app.dart';
import 'package:teampulse_1/core/services/notification_service.dart';
import 'package:teampulse_1/core/services/preferences_service.dart';
import 'package:teampulse_1/core/services/storage_service.dart';
import 'package:teampulse_1/core/theme/theme_controller.dart';
import 'package:teampulse_1/features/auth/screens/login_screen.dart';

import 'helpers/fake_auth.dart';
import 'package:teampulse_1/features/projects/screens/project_list_screen.dart';

/// Starts the whole app with a fake login (see helpers/fake_auth.dart).
Future<FakeAuth> _startApp(
  WidgetTester tester, {
  Map<String, Object> savedSettings = const {},
}) async {
  SharedPreferences.setMockInitialValues(savedSettings);
  final auth = FakeAuth();
  await tester.pumpWidget(
    TeamPulseApp(
      supabase: auth,
      preferences: await PreferencesService.load(),
      notifications: NotificationService(),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('starts on the login screen when logged out', (tester) async {
    await _startApp(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('shows the Projects tab after logging in', (tester) async {
    final auth = await _startApp(tester);
    auth.logIn();
    await tester.pumpAndSettle();
    expect(find.byType(ProjectListScreen), findsOneWidget);
  });

  testWidgets('screens can read the shared services', (tester) async {
    final auth = await _startApp(tester);
    auth.logIn();
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(ProjectListScreen));
    expect(context.read<StorageService>(), isNotNull);
    expect(context.read<NotificationService>(), isNotNull);
    expect(context.read<ThemeController>().themeMode, ThemeMode.system);
  });

  testWidgets('uses the saved dark mode, and switches theme live',
      (tester) async {
    await _startApp(tester, savedSettings: {'theme_mode': 'dark'});
    final context = tester.element(find.byType(LoginScreen));
    expect(Theme.of(context).brightness, Brightness.dark);

    await context.read<ThemeController>().setThemeMode(ThemeMode.light);
    await tester.pumpAndSettle();
    final updated = tester.element(find.byType(LoginScreen));
    expect(Theme.of(updated).brightness, Brightness.light);
  });

  testWidgets('MissingConfigApp explains how to add env.json', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MissingConfigApp());

    expect(find.textContaining('Supabase settings are missing'), findsOneWidget);
    expect(find.textContaining('--dart-define-from-file=env.json'), findsOneWidget);
  });
}
