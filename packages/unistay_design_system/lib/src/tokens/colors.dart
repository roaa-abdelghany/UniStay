import 'package:flutter/material.dart';

/// Raw colours used by the prototype (Tailwind slate/emerald/amber/rose + brand).
abstract final class AppColors {
  // Brand
  static const primary = Color(0xFF1D6FE0);
  static const primaryHover = Color(0xFF175EC2);
  static const navy = Color(0xFF144272);
  static const brightBlue = Color(0xFF2B82F6);
  static const logoDark = Color(0xFF184E82);
  static const logoLight = Color(0xFF2E72B2);

  // Slate
  static const slate50 = Color(0xFFF8FAFC);
  static const slate100 = Color(0xFFF1F5F9);
  static const slate200 = Color(0xFFE2E8F0);
  static const slate300 = Color(0xFFCBD5E1);
  static const slate400 = Color(0xFF94A3B8);
  static const slate500 = Color(0xFF64748B);
  static const slate600 = Color(0xFF475569);
  static const slate700 = Color(0xFF334155);
  static const slate800 = Color(0xFF1E293B);
  static const slate900 = Color(0xFF0F172A);
  static const slate950 = Color(0xFF020617);

  // Blue tints
  static const blue50 = Color(0xFFEFF6FF);
  static const blue100 = Color(0xFFDBEAFE);
  static const blue200 = Color(0xFFBFDBFE);
  static const blue400 = Color(0xFF60A5FA);
  static const blue950 = Color(0xFF172554);

  // Status
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald300 = Color(0xFF6EE7B7);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const emerald900 = Color(0xFF064E3B);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber100 = Color(0xFFFEF3C7);
  static const amber200 = Color(0xFFFDE68A);
  static const amber300 = Color(0xFFFCD34D);
  static const amber400 = Color(0xFFFBBF24);
  static const amber500 = Color(0xFFF59E0B);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);
  static const amber900 = Color(0xFF78350F);
  static const rose50 = Color(0xFFFFF1F2);
  static const rose100 = Color(0xFFFFE4E6);
  static const rose200 = Color(0xFFFECDD3);
  static const rose300 = Color(0xFFFDA4AF);
  static const rose400 = Color(0xFFFB7185);
  static const rose500 = Color(0xFFF43F5E);
  static const rose600 = Color(0xFFE11D48);
  static const rose700 = Color(0xFFBE123C);
  static const rose950 = Color(0xFF4C0519);

  // Map
  static const mapBg = Color(0xFFEEF2F6);
  static const mapCampus = Color(0xFFE2EBF6);
  static const mapPark = Color(0xFFE4EFE9);
}

/// Semantic colours that switch between light and dark mode.
/// Read with `context.palette`.
@immutable
class UniPalette extends ThemeExtension<UniPalette> {
  const UniPalette({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.chip,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textBody,
    required this.textSecondary,
    required this.textMuted,
    required this.primaryText,
    required this.primarySoft,
    required this.dangerSoft,
    required this.dangerText,
    required this.mapBg,
    required this.mapRoad,
  });

  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color chip;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textBody;
  final Color textSecondary;
  final Color textMuted;

  /// Brand blue used for text/icons (lighter in dark mode).
  final Color primaryText;
  final Color primarySoft;
  final Color dangerSoft;

  /// Red used for text and icons that warn (lighter in dark mode).
  final Color dangerText;
  final Color mapBg;
  final Color mapRoad;

  static const light = UniPalette(
    background: AppColors.slate50,
    surface: Colors.white,
    surfaceMuted: AppColors.slate50,
    chip: AppColors.slate100,
    border: AppColors.slate100,
    borderStrong: AppColors.slate200,
    textPrimary: AppColors.slate900,
    textBody: AppColors.slate600,
    // The text colours are at least 4.5 to 1 against the surfaces they are written on.
    textSecondary: AppColors.slate600,
    textMuted: Color(0xFF5A6A80),
    primaryText: AppColors.primaryHover,
    primarySoft: AppColors.blue50,
    dangerSoft: AppColors.rose50,
    dangerText: AppColors.rose700,
    mapBg: AppColors.mapBg,
    mapRoad: Colors.white,
  );

  static const dark = UniPalette(
    background: AppColors.slate950,
    surface: AppColors.slate900,
    surfaceMuted: AppColors.slate900,
    chip: AppColors.slate800,
    border: AppColors.slate800,
    borderStrong: AppColors.slate700,
    textPrimary: Colors.white,
    textBody: AppColors.slate300,
    textSecondary: AppColors.slate400,
    textMuted: Color(0xFF8291A8),
    primaryText: AppColors.blue400,
    primarySoft: AppColors.slate800,
    dangerSoft: Color(0x664C0519),
    dangerText: AppColors.rose400,
    mapBg: AppColors.slate900,
    mapRoad: AppColors.slate800,
  );

  @override
  UniPalette copyWith() => this;

  @override
  UniPalette lerp(ThemeExtension<UniPalette>? other, double t) =>
      other is UniPalette && t > 0.5 ? other : this;
}

extension PaletteX on BuildContext {
  UniPalette get palette => Theme.of(this).extension<UniPalette>() ?? UniPalette.light;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
