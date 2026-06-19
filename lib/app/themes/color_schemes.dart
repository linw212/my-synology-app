import 'package:flutter/material.dart';

/// My Synology NAS - 色彩方案
/// 飞牛风格（简洁高级）
class SynoColors {
  // 私有构造函数，防止实例化
  SynoColors._();

  // ===== 主色调 =====
  static const Color primary50 = Color(0xFFEFF6FF);
  static const Color primary100 = Color(0xFFDBEAFE);
  static const Color primary200 = Color(0xFFBFDBFE);
  static const Color primary300 = Color(0xFF93C5FD);
  static const Color primary400 = Color(0xFF60A5FA);
  static const Color primary500 = Color(0xFF3B82F6);
  static const Color primary600 = Color(0xFF2563EB);
  static const Color primary700 = Color(0xFF1D4ED8);
  static const Color primary800 = Color(0xFF1E40AF);
  static const Color primary900 = Color(0xFF1E3A8A);

  // ===== 语义色彩 =====
  static const Color success = Color(0xFF10B981);
  static const Color successLight = Color(0xFFD1FAE5);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFEF4444);
  static const Color errorLight = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoLight = Color(0xFFDBEAFE);

  // ===== 中性色 =====
  static const Color gray50 = Color(0xFFF8FAFC);
  static const Color gray100 = Color(0xFFF1F5F9);
  static const Color gray200 = Color(0xFFE2E8F0);
  static const Color gray300 = Color(0xFFCBD5E1);
  static const Color gray400 = Color(0xFF94A3B8);
  static const Color gray500 = Color(0xFF64748B);
  static const Color gray600 = Color(0xFF475569);
  static const Color gray700 = Color(0xFF334155);
  static const Color gray800 = Color(0xFF1E293B);
  static const Color gray900 = Color(0xFF0F172A);

  // ===== 浅色模式色彩 =====
  static const Color lightBackground = Color(0xFFF8FAFC);  // 浅灰背景
  static const Color lightBackgroundSecondary = Color(0xFFF1F5F9);
  static const Color lightBackgroundTertiary = Color(0xFFE2E8F0);
  static const Color lightCard = Color(0xFFFFFFFF);  // 白色卡片
  static const Color lightCardHover = Color(0xFFF8FAFC);

  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextTertiary = Color(0xFF94A3B8);
  static const Color lightTextInverse = Color(0xFFFFFFFF);

  static const Color lightBorderPrimary = Color(0xFFE2E8F0);
  static const Color lightBorderSecondary = Color(0xFFF1F5F9);
  static const Color lightBorderFocus = Color(0xFF2563EB);

  // ===== 深色模式色彩 =====
  static const Color darkBackground = Color(0xFF0F172A);
  static const Color darkBackgroundSecondary = Color(0xFF1E293B);
  static const Color darkBackgroundTertiary = Color(0xFF334155);
  static const Color darkCard = Color(0xFF1E293B);
  static const Color darkCardHover = Color(0xFF334155);

  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkTextTertiary = Color(0xFF64748B);
  static const Color darkTextInverse = Color(0xFF0F172A);

  static const Color darkBorderPrimary = Color(0xFF334155);
  static const Color darkBorderSecondary = Color(0xFF1E293B);
  static const Color darkBorderFocus = Color(0xFF3B82F6);
}

/// 浅色色彩方案
class SynoLightColorScheme {
  static const ColorScheme colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: SynoColors.primary600,
    onPrimary: SynoColors.lightTextInverse,
    primaryContainer: SynoColors.primary100,
    onPrimaryContainer: SynoColors.primary900,
    secondary: SynoColors.gray500,
    onSecondary: SynoColors.lightTextInverse,
    secondaryContainer: SynoColors.gray100,
    onSecondaryContainer: SynoColors.gray900,
    tertiary: SynoColors.success,
    onTertiary: SynoColors.lightTextInverse,
    tertiaryContainer: SynoColors.successLight,
    onTertiaryContainer: Color(0xFF065F46),
    error: SynoColors.error,
    onError: SynoColors.lightTextInverse,
    errorContainer: SynoColors.errorLight,
    onErrorContainer: Color(0xFF991B1B),
    background: SynoColors.lightBackground,
    onBackground: SynoColors.lightTextPrimary,
    surface: SynoColors.lightCard,
    onSurface: SynoColors.lightTextPrimary,
    surfaceVariant: SynoColors.lightBackgroundSecondary,
    onSurfaceVariant: SynoColors.lightTextSecondary,
    outline: SynoColors.lightBorderPrimary,
    outlineVariant: SynoColors.lightBorderSecondary,
    shadow: Colors.black,
    scrim: Colors.black54,
    inverseSurface: SynoColors.gray900,
    onInverseSurface: SynoColors.gray50,
    inversePrimary: SynoColors.primary200,
  );
}

/// 深色色彩方案
class SynoDarkColorScheme {
  static const ColorScheme colorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: SynoColors.primary500,
    onPrimary: SynoColors.darkTextInverse,
    primaryContainer: SynoColors.primary700,
    onPrimaryContainer: SynoColors.primary100,
    secondary: SynoColors.gray400,
    onSecondary: SynoColors.darkTextInverse,
    secondaryContainer: SynoColors.gray700,
    onSecondaryContainer: SynoColors.gray100,
    tertiary: SynoColors.success,
    onTertiary: SynoColors.darkTextInverse,
    tertiaryContainer: Color(0xFF065F46),
    onTertiaryContainer: SynoColors.successLight,
    error: SynoColors.error,
    onError: SynoColors.darkTextInverse,
    errorContainer: Color(0xFF991B1B),
    onErrorContainer: SynoColors.errorLight,
    background: SynoColors.darkBackground,
    onBackground: SynoColors.darkTextPrimary,
    surface: SynoColors.darkCard,
    onSurface: SynoColors.darkTextPrimary,
    surfaceVariant: SynoColors.darkBackgroundSecondary,
    onSurfaceVariant: SynoColors.darkTextSecondary,
    outline: SynoColors.darkBorderPrimary,
    outlineVariant: SynoColors.darkBorderSecondary,
    shadow: Colors.black,
    scrim: Colors.black87,
    inverseSurface: SynoColors.gray50,
    onInverseSurface: SynoColors.gray900,
    inversePrimary: SynoColors.primary700,
  );
}