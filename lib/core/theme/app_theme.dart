import 'package:material_ui/material_ui.dart';

/// Shared file: changes need team approval.
///
/// The app's light and dark themes (Material 3). Every screen gets its look
/// from here: colours, text weights, rounded cards, buttons, inputs and the
/// navigation bar. In widgets, use the theme's colours
/// (`Theme.of(context).colorScheme`) instead of fixed colours, so every
/// screen works in light and dark mode.
class AppTheme {
  AppTheme._(); // only static members

  /// The brand colour (violet) every other colour is calculated from.
  static const seedColor = Color(0xFF6C4BF4);

  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    // The few colours the design picks by hand; the rest come from the seed.
    final background = isDark ? const Color(0xFF0B1020) : const Color(0xFFF6F7FB);
    final surface = isDark ? const Color(0xFF131A30) : Colors.white;
    final surfaceAlt = isDark ? const Color(0xFF1B2240) : const Color(0xFFF0F1F8);
    final border = isDark ? const Color(0xFF262F52) : const Color(0xFFE3E6F0);
    final text = isDark ? const Color(0xFFEEF0FA) : const Color(0xFF13173A);
    final mutedText = isDark ? const Color(0xFF9AA3C2) : const Color(0xFF636A86);
    final primary = isDark ? const Color(0xFF8C74FF) : seedColor;
    final error = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

    final colors = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: mutedText,
      outline: border,
      outlineVariant: border,
      error: error,
      surfaceContainerLowest: background,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceAlt,
      surfaceContainerHighest: surfaceAlt,
    );

    // Bolder titles; everything else keeps Material's default sizes.
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final textTheme = base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleLarge: base.textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium:
          base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall:
          base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge:
          base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );

    final rounded = BorderRadius.circular(14);
    OutlineInputBorder inputBorder(Color? color) => OutlineInputBorder(
          borderRadius: rounded,
          borderSide: color == null
              ? BorderSide.none
              : BorderSide(color: color, width: 1.6),
        );

    return base.copyWith(
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        // A small gap, so cards in a list don't touch.
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        border: inputBorder(null),
        enabledBorder: inputBorder(null),
        focusedBorder: inputBorder(primary),
        errorBorder: inputBorder(error),
        focusedErrorBorder: inputBorder(error),
        hintStyle: TextStyle(color: mutedText),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(borderRadius: rounded),
          textStyle:
              const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: text,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: rounded),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        side: BorderSide(color: border),
        shape: const StadiumBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primary.withValues(alpha: 0.16),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : mutedText,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? primary : mutedText,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: primary.withValues(alpha: 0.16),
        selectedIconTheme: IconThemeData(color: primary),
        unselectedIconTheme: IconThemeData(color: mutedText),
        selectedLabelTextStyle: TextStyle(
            color: primary, fontWeight: FontWeight.w700, fontSize: 12),
        unselectedLabelTextStyle: TextStyle(color: mutedText, fontSize: 12),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: rounded),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: rounded),
      ),
    );
  }
}
