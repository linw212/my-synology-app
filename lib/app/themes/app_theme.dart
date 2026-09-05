import 'package:flutter/material.dart';
import 'color_schemes.dart';
import 'typography.dart';

/// My Synology NAS - 主题配置
/// 飞牛风格（简洁高级）
class SynoTheme {
  // 私有构造函数，防止实例化
  SynoTheme._();

  // ===== 间距 =====
  static const double spacing1 = 4.0;
  static const double spacing2 = 8.0;
  static const double spacing3 = 12.0;
  static const double spacing4 = 16.0;
  static const double spacing5 = 20.0;
  static const double spacing6 = 24.0;
  static const double spacing8 = 32.0;
  static const double spacing10 = 40.0;
  static const double spacing12 = 48.0;
  static const double spacing16 = 64.0;

  // ===== 圆角 =====
  static const double radiusSm = 4.0;
  static const double radiusMd = 8.0;
  static const double radiusLg = 12.0;
  static const double radiusXl = 16.0;
  static const double radius2xl = 24.0;
  static const double radiusFull = 9999.0;

  // ===== 阴影 =====
  static List<BoxShadow> get shadowSm => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get shadowMd => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.07),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get shadowLg => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.1),
          blurRadius: 15,
          offset: const Offset(0, 10),
        ),
      ];

  // ===== 浅色主题 =====
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: SynoLightColorScheme.colorScheme,
      textTheme: SynoTypography.lightTextTheme,
      fontFamily: SynoTypography.fontFamily,
      scaffoldBackgroundColor: SynoColors.lightBackground,
      cardColor: SynoColors.lightCard,
      dividerColor: SynoColors.lightBorderPrimary,
      appBarTheme: const AppBarTheme(
        backgroundColor: SynoColors.lightBackground,
        foregroundColor: SynoColors.lightTextPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeXl,
          fontWeight: SynoTypography.fontWeightSemibold,
          color: SynoColors.lightTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: SynoColors.lightCard,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: SynoColors.primary600,
          foregroundColor: SynoColors.lightTextInverse,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing4,
            vertical: spacing2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: SynoTypography.button,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SynoColors.lightCard,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: spacing3,
          vertical: spacing2,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.lightBorderPrimary,
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.lightBorderPrimary,
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.lightBorderFocus,
            width: 2,
          ),
        ),
        hintStyle: SynoTypography.body.copyWith(
          color: SynoColors.lightTextTertiary,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: SynoColors.lightBackground,
        selectedItemColor: SynoColors.primary600,
        unselectedItemColor: SynoColors.lightTextTertiary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: SynoColors.lightBackground,
        indicatorColor: SynoColors.primary100,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }

  // ===== 深色主题 =====
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: SynoDarkColorScheme.colorScheme,
      textTheme: SynoTypography.darkTextTheme,
      fontFamily: SynoTypography.fontFamily,
      scaffoldBackgroundColor: SynoColors.darkBackground,
      cardColor: SynoColors.darkCard,
      dividerColor: SynoColors.darkBorderPrimary,
      appBarTheme: const AppBarTheme(
        backgroundColor: SynoColors.darkBackground,
        foregroundColor: SynoColors.darkTextPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeXl,
          fontWeight: SynoTypography.fontWeightSemibold,
          color: SynoColors.darkTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: SynoColors.darkCard,
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: SynoColors.primary500,
          foregroundColor: SynoColors.darkTextInverse,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing4,
            vertical: spacing2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: SynoTypography.button,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SynoColors.darkCard,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: spacing3,
          vertical: spacing2,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.darkBorderPrimary,
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.darkBorderPrimary,
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.darkBorderFocus,
            width: 2,
          ),
        ),
        hintStyle: SynoTypography.body.copyWith(
          color: SynoColors.darkTextTertiary,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: SynoColors.darkBackground,
        selectedItemColor: SynoColors.primary500,
        unselectedItemColor: SynoColors.darkTextTertiary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: SynoColors.darkBackground,
        indicatorColor: SynoColors.primary700,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }
}
