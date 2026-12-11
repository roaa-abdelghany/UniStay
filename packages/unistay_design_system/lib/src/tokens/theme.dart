import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../widgets/motion.dart';
import 'colors.dart';
import 'layout_sizes.dart';

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light, UniPalette.light);
  static ThemeData get dark => _build(Brightness.dark, UniPalette.dark);

  static ThemeData _build(Brightness b, UniPalette p) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: b,
      primary: AppColors.primary,
      surface: p.surface,
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.background,
      extensions: [p],
      // Touch targets of 48 px on every platform, the web on a desktop included.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: UniPageTransitionsBuilder(),
          // Keeps the swipe back.
          TargetPlatform.iOS: UniPageTransitionsBuilder(base: CupertinoPageTransitionsBuilder()),
          TargetPlatform.macOS: UniPageTransitionsBuilder(base: CupertinoPageTransitionsBuilder()),
          TargetPlatform.windows: UniPageTransitionsBuilder(),
          TargetPlatform.linux: UniPageTransitionsBuilder(),
          TargetPlatform.fuchsia: UniPageTransitionsBuilder(),
        },
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: p.textPrimary, displayColor: p.textPrimary),
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dividerColor: p.border,
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.primaryText)),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: AppColors.primary,
        thumbColor: AppColors.primary,
        inactiveTrackColor: p.borderStrong,
        overlayColor: AppColors.primary.withValues(alpha: 0.12),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        // A field is something to touch.
        constraints: const BoxConstraints(minHeight: AppLayout.minTouchTarget),
        hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface),
      datePickerTheme: DatePickerThemeData(backgroundColor: p.surface),
    );
  }
}
