import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Padhora palette — a calm "midnight library" study theme.
/// Deep ink navy, paper-white text, focus blue and a quiet mint accent.
class Hive {
  static const bg = Color(0xFF080D17);
  static const bg2 = Color(0xFF0D1524);
  static const surface = Color(0xFF121D30);
  static const surfaceHi = Color(0xFF1A2942);
  static const primary = Color(0xFF4C8DFF);
  static const primarySoft = Color(0xFF182B4A);
  static const mint = Color(0xFF2BD4A4);
  static const orange = Color(0xFFF2A93B);
  static const pink = Color(0xFFF06A8A);
  static const blue = Color(0xFF6BB3FF);
  static const gold = Color(0xFFF6C453);
  static const text = Color(0xFFF6F2E9);
  static const muted = Color(0xFF93A3BD);
  static const line = Color(0xFF22324B);
  static const danger = Color(0xFFFF6B6B);
  static const study = Color(0xFF2BD4A4);

  static const gradient = LinearGradient(
    colors: [Color(0xFF4C8DFF), Color(0xFF2A5DB0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const studyGradient = LinearGradient(
    colors: [Color(0xFF2BD4A4), Color(0xFF1B8F8A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const header = LinearGradient(
    colors: [Color(0xFF1A2B48), Color(0xFF0B1220)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Soft background wash used behind the main tabs.
  static const backdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF101D35), bg, bg],
    stops: [0.0, 0.38, 1.0],
  );

  static Color subjectColor(String subject) {
    const palette = [primary, mint, orange, pink, blue, gold, Color(0xFF9C8CFF)];
    var h = 0;
    for (final c in subject.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return palette[h % palette.length];
  }
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: Hive.bg,
    colorScheme: const ColorScheme.dark(
      primary: Hive.primary,
      onPrimary: Colors.white,
      secondary: Hive.mint,
      tertiary: Hive.gold,
      surface: Hive.surface,
      onSurface: Hive.text,
      error: Hive.danger,
      outline: Hive.line,
    ),
    textTheme: base.textTheme
        .apply(
          bodyColor: Hive.text,
          displayColor: Hive.text,
          fontFamily: 'Roboto',
        )
        .copyWith(
          headlineSmall: const TextStyle(
            fontFamily: 'Roboto',
            color: Hive.text,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
          titleMedium: const TextStyle(
            fontFamily: 'Roboto',
            color: Hive.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          bodyMedium: const TextStyle(
            fontFamily: 'Roboto',
            color: Hive.text,
            fontSize: 14,
            height: 1.45,
          ),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        color: Hive.text,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: Hive.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Hive.line),
      ),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Hive.surface,
      hintStyle: const TextStyle(color: Hive.muted, fontSize: 14.5),
      labelStyle: const TextStyle(color: Hive.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Hive.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Hive.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Hive.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Hive.danger),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: Hive.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Hive.text,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Hive.text,
        side: const BorderSide(color: Hive.line),
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Hive.primary,
      foregroundColor: Colors.white,
      elevation: 6,
      shape: StadiumBorder(),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Colors.white : Hive.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? Hive.primary : Hive.surfaceHi,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Hive.surface,
      selectedColor: Hive.primarySoft,
      side: const BorderSide(color: Hive.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Hive.surfaceHi,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: const TextStyle(
        color: Hive.text,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Hive.surfaceHi,
      contentTextStyle: const TextStyle(color: Hive.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Hive.bg2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Hive.line, thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Hive.primary),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: Hive.primary,
      inactiveTrackColor: Hive.line,
      thumbColor: Hive.primary,
    ),
  );
}

/// Shared page padding.
const kPage = EdgeInsets.fromLTRB(20, 8, 20, 24);
