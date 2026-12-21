import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class AppTheme {
  static const background = Color(0xFFF6F7F9);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceElevated = Color(0xFFF0F2F6);
  static const navSurface = Color(0xFFFFFFFF);
  static const primary = Color(0xFFFF5A1F);
  static const navy = Color(0xFF13294B);
  static const border = Color(0xFFE4E7EC);
  static const textPrimary = Color(0xFF0F172A);
  static const textSecondary = Color(0xFF526075);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFDC2626);
  static const white = Colors.white;
  static const muted = Color(0xFF64748B);
  static const perforation = Color(0xFFCBD5E1);
  static const camera = Colors.black;
  static const accentSurface = Color(0xFFFFF1EB);
  static const happySurface = Color(0xFFECFDF3);
  static const lockedSurface = Color(0xFFFEF2F2);
  static const available = Color(0xFF1E293B);
  static const dangerText = Color(0xFFB91C1C);
  static const chartBar = Color(0xFFFDBA8C);
  static const double navClearance = 108;

  static final light = _buildLight();
  static final dark = light;

  static ThemeData _buildLight() {
    final colors = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      primary: primary,
      onPrimary: white,
      secondary: navy,
      onSecondary: white,
      outlineVariant: border,
      error: danger,
      onError: white,
      shadow: textPrimary,
    );
    final base = ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: background,
      dividerColor: border,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primary, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: accentSurface,
        side: const BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    final body = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
      bodyColor: textPrimary,
      displayColor: textPrimary,
    );
    TextStyle heading(
      TextStyle? style, [
      FontWeight weight = FontWeight.w700,
    ]) => GoogleFonts.outfit(
      textStyle: style,
      fontWeight: weight,
      color: textPrimary,
    );

    return base.copyWith(
      textTheme: body.copyWith(
        displayLarge: heading(body.displayLarge, FontWeight.w800),
        displayMedium: heading(body.displayMedium, FontWeight.w800),
        displaySmall: heading(body.displaySmall, FontWeight.w800),
        headlineLarge: heading(body.headlineLarge, FontWeight.w800),
        headlineMedium: heading(body.headlineMedium),
        headlineSmall: heading(body.headlineSmall),
        titleLarge: heading(body.titleLarge),
        titleMedium: heading(body.titleMedium),
        titleSmall: heading(body.titleSmall),
        labelLarge: heading(body.labelLarge).copyWith(fontSize: 16),
      ),
    );
  }
}
