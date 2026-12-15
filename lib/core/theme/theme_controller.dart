import 'package:material_ui/material_ui.dart';

import '../services/preferences_service.dart';

/// Shared file: changes need team approval.
///
/// Holds the light/dark mode choice: system (follows the phone), light or
/// dark. `app.dart` gives it to `MaterialApp.router(themeMode: ...)`, and the
/// settings screen (work area A) changes it with [setThemeMode].
class ThemeController extends ChangeNotifier {
  ThemeController(this._preferences) : _themeMode = _preferences.themeMode;

  final PreferencesService _preferences;
  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  /// Switches the theme straight away and remembers the choice.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _preferences.setThemeMode(mode);
  }
}
