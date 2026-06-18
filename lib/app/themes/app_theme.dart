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
          color: Colors.black.withOpacity(0.05),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get shadowMd => [
        BoxShadow(
          color: Colors.black.withOpacity(0.07),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get shadowLg => [
        BoxShadow(
          color: Colors.black.withOpacity(0.1),
          blurRadius: 15,
          offset: const Offset(0, 10),
        ),
      ];

  static List<BoxShadow> get shadowXl => [
        BoxShadow(
          color: Colors.black.withOpacity(0.1),
          blurRadius: 25,
          offset: const Offset(0, 20),
        ),
      ];

  // ===== 深色模式阴影 =====
  static List<BoxShadow> get darkShadowSm => [
        BoxShadow(
          color: Colors.black.withOpacity(0.3),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get darkShadowMd => [
        BoxShadow(
          color: Colors.black.withOpacity(0.4),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get darkShadowLg => [
        BoxShadow(
          color: Colors.black.withOpacity(0.4),
          blurRadius: 15,
          offset: const Offset(0, 10),
        ),
      ];

  static List<BoxShadow> get darkShadowXl => [
        BoxShadow(
          color: Colors.black.withOpacity(0.5),
          blurRadius: 25,
          offset: const Offset(0, 20),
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
      cardTheme: CardTheme(
        color: SynoColors.lightCard,
        elevation: 0,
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
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SynoColors.primary600,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing4,
            vertical: spacing2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          side: const BorderSide(
            color: SynoColors.primary600,
            width: 1,
          ),
          textStyle: SynoTypography.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: SynoColors.lightTextSecondary,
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.error,
            width: 1,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.error,
            width: 2,
          ),
        ),
        hintStyle: SynoTypography.body.copyWith(
          color: SynoColors.lightTextTertiary,
        ),
        labelStyle: SynoTypography.label.copyWith(
          color: SynoColors.lightTextSecondary,
        ),
        errorStyle: SynoTypography.small.copyWith(
          color: SynoColors.error,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: SynoColors.lightBackground,
        selectedItemColor: SynoColors.primary600,
        unselectedItemColor: SynoColors.lightTextTertiary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeXs,
          fontWeight: SynoTypography.fontWeightMedium,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeXs,
          fontWeight: SynoTypography.fontWeightNormal,
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: SynoColors.lightBackground,
        indicatorColor: SynoColors.primary100,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: SynoTypography.fontFamily,
            fontSize: SynoTypography.fontSizeXs,
            fontWeight: SynoTypography.fontWeightMedium,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: SynoColors.lightBorderPrimary,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: SynoColors.lightBackgroundTertiary,
        selectedColor: SynoColors.primary100,
        disabledColor: SynoColors.lightBackgroundTertiary,
        labelStyle: SynoTypography.small.copyWith(
          color: SynoColors.lightTextSecondary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusFull),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: spacing3,
          vertical: spacing1,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: SynoColors.primary600,
        linearTrackColor: SynoColors.lightBackgroundTertiary,
        circularTrackColor: SynoColors.lightBackgroundTertiary,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: SynoColors.gray900,
          borderRadius: BorderRadius.circular(radiusMd),
        ),
        textStyle: SynoTypography.small.copyWith(
          color: SynoColors.lightTextInverse,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: SynoColors.gray900,
        contentTextStyle: SynoTypography.body.copyWith(
          color: SynoColors.lightTextInverse,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogTheme(
        backgroundColor: SynoColors.lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
        ),
        titleTextStyle: SynoTypography.title.copyWith(
          color: SynoColors.lightTextPrimary,
        ),
        contentTextStyle: SynoTypography.body.copyWith(
          color: SynoColors.lightTextSecondary,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: SynoColors.lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusXl),
          ),
        ),
      ),
      tabBarTheme: const TabBarTheme(
        labelColor: SynoColors.primary600,
        unselectedLabelColor: SynoColors.lightTextTertiary,
        indicatorColor: SynoColors.primary600,
        labelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeSm,
          fontWeight: SynoTypography.fontWeightMedium,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeSm,
          fontWeight: SynoTypography.fontWeightNormal,
        ),
      ),
    );
  }

  // ===== OTP 输入框样式 =====
  static InputDecoration otpInputDecoration({
    bool isError = false,
  }) {
    return InputDecoration(
      filled: true,
      fillColor: SynoColors.lightCard,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: spacing2,
        vertical: spacing3,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusMd),
        borderSide: BorderSide(
          color: isError ? SynoColors.error : SynoColors.lightBorderPrimary,
          width: 1,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusMd),
        borderSide: BorderSide(
          color: isError ? SynoColors.error : SynoColors.lightBorderPrimary,
          width: 1,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusMd),
        borderSide: BorderSide(
          color: isError ? SynoColors.error : SynoColors.lightBorderFocus,
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusMd),
        borderSide: const BorderSide(
          color: SynoColors.error,
          width: 1,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusMd),
        borderSide: const BorderSide(
          color: SynoColors.error,
          width: 2,
        ),
      ),
    );
  }

  // ===== 登录流程步骤样式 =====
  static BoxDecoration loginStepDecoration({
    required bool isActive,
    required bool isCompleted,
  }) {
    return BoxDecoration(
      color: isCompleted
          ? SynoColors.success
          : isActive
              ? SynoColors.primary600
              : SynoColors.lightBackgroundTertiary,
      borderRadius: BorderRadius.circular(radiusFull),
    );
  }

  static TextStyle loginStepTextStyle({
    required bool isActive,
    required bool isCompleted,
  }) {
    return TextStyle(
      fontFamily: SynoTypography.fontFamily,
      fontSize: SynoTypography.fontSizeSm,
      fontWeight: isActive || isCompleted
          ? SynoTypography.fontWeightMedium
          : SynoTypography.fontWeightNormal,
      color: isActive || isCompleted
          ? SynoColors.lightTextInverse
          : SynoColors.lightTextTertiary,
    );
  }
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
      cardTheme: CardTheme(
        color: SynoColors.darkCard,
        elevation: 0,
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
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SynoColors.primary500,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: spacing4,
            vertical: spacing2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          side: const BorderSide(
            color: SynoColors.primary500,
            width: 1,
          ),
          textStyle: SynoTypography.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: SynoColors.darkTextSecondary,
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.error,
            width: 1,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(
            color: SynoColors.error,
            width: 2,
          ),
        ),
        hintStyle: SynoTypography.body.copyWith(
          color: SynoColors.darkTextTertiary,
        ),
        labelStyle: SynoTypography.label.copyWith(
          color: SynoColors.darkTextSecondary,
        ),
        errorStyle: SynoTypography.small.copyWith(
          color: SynoColors.error,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: SynoColors.darkBackground,
        selectedItemColor: SynoColors.primary500,
        unselectedItemColor: SynoColors.darkTextTertiary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeXs,
          fontWeight: SynoTypography.fontWeightMedium,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeXs,
          fontWeight: SynoTypography.fontWeightNormal,
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: SynoColors.darkBackground,
        indicatorColor: SynoColors.primary700,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: SynoTypography.fontFamily,
            fontSize: SynoTypography.fontSizeXs,
            fontWeight: SynoTypography.fontWeightMedium,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: SynoColors.darkBorderPrimary,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: SynoColors.darkBackgroundTertiary,
        selectedColor: SynoColors.primary700,
        disabledColor: SynoColors.darkBackgroundTertiary,
        labelStyle: SynoTypography.small.copyWith(
          color: SynoColors.darkTextSecondary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusFull),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: spacing3,
          vertical: spacing1,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: SynoColors.primary500,
        linearTrackColor: SynoColors.darkBackgroundTertiary,
        circularTrackColor: SynoColors.darkBackgroundTertiary,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: SynoColors.gray100,
          borderRadius: BorderRadius.circular(radiusMd),
        ),
        textStyle: SynoTypography.small.copyWith(
          color: SynoColors.darkTextInverse,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: SynoColors.gray100,
        contentTextStyle: SynoTypography.body.copyWith(
          color: SynoColors.darkTextInverse,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogTheme(
        backgroundColor: SynoColors.darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
        ),
        titleTextStyle: SynoTypography.title.copyWith(
          color: SynoColors.darkTextPrimary,
        ),
        contentTextStyle: SynoTypography.body.copyWith(
          color: SynoColors.darkTextSecondary,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: SynoColors.darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusXl),
          ),
        ),
      ),
      tabBarTheme: const TabBarTheme(
        labelColor: SynoColors.primary500,
        unselectedLabelColor: SynoColors.darkTextTertiary,
        indicatorColor: SynoColors.primary500,
        labelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeSm,
          fontWeight: SynoTypography.fontWeightMedium,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: SynoTypography.fontFamily,
          fontSize: SynoTypography.fontSizeSm,
          fontWeight: SynoTypography.fontWeightNormal,
        ),
      ),
    );
  }
}