import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// StudyHive palette — deep midnight with violet + mint accents.
class Hive {
  static const bg = Color(0xFF0B0B14);
  static const bg2 = Color(0xFF0F0F1C);
  static const surface = Color(0xFF161626);
  static const surfaceHi = Color(0xFF1E1E33);
  static const primary = Color(0xFF7C5CFF);
  static const primarySoft = Color(0xFF2A2350);
  static const mint = Color(0xFF22C1A6);
  static const orange = Color(0xFFFF8A4C);
  static const pink = Color(0xFFFF5D8F);
  static const blue = Color(0xFF4C9AFF);
  static const gold = Color(0xFFF5C451);
  static const text = Color(0xFFF5F4FF);
  static const muted = Color(0xFF9C9BB8);
  static const line = Color(0xFF2A2A42);
  static const danger = Color(0xFFFF6B6B);

  static const gradient = LinearGradient(
    colors: [Color(0xFF7C5CFF), Color(0xFF4C3BA8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const header = LinearGradient(
    colors: [Color(0xFF221C4A), Color(0xFF121223)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static Color subjectColor(String subject) {
    const palette = [primary, mint, orange, pink, blue, gold, Color(0xFFA78BFA)];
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
      surface: Hive.surface,
      onSurface: Hive.text,
      error: Hive.danger,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: Hive.text,
      displayColor: Hive.text,
      fontFamily: 'Roboto',
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: TextStyle(
        color: Hive.text,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: Hive.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Hive.line),
      ),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Hive.surface,
      hintStyle: const TextStyle(color: Hive.muted, fontSize: 15),
      labelStyle: const TextStyle(color: Hive.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hive.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hive.primary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hive.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hive.danger),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: Hive.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Hive.text),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Hive.text,
        side: const BorderSide(color: Hive.line),
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Hive.line, thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Hive.primary),
  );
}

/// Shared page padding.
const kPage = EdgeInsets.fromLTRB(20, 8, 20, 24);
