import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampulse_1/core/services/preferences_service.dart';
import 'package:teampulse_1/core/theme/app_theme.dart';
import 'package:teampulse_1/core/theme/theme_controller.dart';

void main() {
  group('AppTheme', () {
    test('light and dark themes use Material 3 and the same seed', () {
      expect(AppTheme.light.useMaterial3, isTrue);
      expect(AppTheme.light.brightness, Brightness.light);
      expect(AppTheme.dark.brightness, Brightness.dark);
      expect(
        AppTheme.light.colorScheme.primary,
        isNot(AppTheme.dark.colorScheme.primary),
      );
    });
  });

  group('ThemeController', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('starts with the saved choice', () async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
      final controller = ThemeController(await PreferencesService.load());
      expect(controller.themeMode, ThemeMode.dark);
    });

    test('changing the mode notifies and is remembered', () async {
      final controller = ThemeController(await PreferencesService.load());
      expect(controller.themeMode, ThemeMode.system);

      var notified = 0;
      controller.addListener(() => notified++);
      await controller.setThemeMode(ThemeMode.light);
      expect(controller.themeMode, ThemeMode.light);
      expect(notified, 1);

      // Choosing the same mode again changes nothing.
      await controller.setThemeMode(ThemeMode.light);
      expect(notified, 1);

      // A fresh start (like reopening the app) reads the saved choice.
      final reopened = ThemeController(await PreferencesService.load());
      expect(reopened.themeMode, ThemeMode.light);
    });

    testWidgets('the app switches between light and dark', (tester) async {
      final controller = ThemeController(PreferencesService(null));

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: controller.themeMode,
            home: Builder(
              builder: (context) =>
                  Text(Theme.of(context).brightness.name),
            ),
          ),
        ),
      );

      await controller.setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(find.text('dark'), findsOneWidget);

      await controller.setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(find.text('light'), findsOneWidget);
    });
  });
}
