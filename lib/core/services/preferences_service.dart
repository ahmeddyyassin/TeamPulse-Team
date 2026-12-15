import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared file: changes need team approval.
///
/// Settings saved on the phone. For the MVP it only saves the light/dark
/// mode choice. Reminder times are fixed (24 h and 1 h before a deadline;
/// see NotificationService), so they aren't saved here.
class PreferencesService {
  PreferencesService(this._prefs);

  /// Null if the phone's storage couldn't be opened. Then settings still
  /// work while the app is open, but aren't remembered.
  final SharedPreferences? _prefs;

  static const _themeModeKey = 'theme_mode';

  /// Opens the phone's storage. Never throws, so it can't stop the app
  /// from starting.
  static Future<PreferencesService> load() async {
    try {
      return PreferencesService(await SharedPreferences.getInstance());
    } catch (error) {
      debugPrint('PreferencesService: storage unavailable ($error)');
      return PreferencesService(null);
    }
  }

  /// The saved theme mode, or [ThemeMode.system] if nothing was saved.
  ThemeMode get themeMode {
    final saved = _prefs?.getString(_themeModeKey);
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == saved,
      orElse: () => ThemeMode.system,
    );
  }

  /// Saves the theme mode. Never throws: if saving fails, the choice still
  /// applies while the app is open.
  Future<void> setThemeMode(ThemeMode mode) async {
    try {
      await _prefs?.setString(_themeModeKey, mode.name);
    } catch (error) {
      debugPrint('PreferencesService: could not save theme ($error)');
    }
  }
}
