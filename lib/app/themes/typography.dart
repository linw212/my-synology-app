import 'package:flutter/material.dart';

/// My Synology NAS - 字体配置
/// 飞牛风格（简洁高级）
class SynoTypography {
  // 私有构造函数，防止实例化
  SynoTypography._();

  // ===== 字体族 =====
  static const String fontFamily = 'SF Pro Display';
  static const String fontFamilyCn = 'Noto Sans SC';
  static const String fontFamilyMono = 'SF Mono';

  // ===== 字号 =====
  static const double fontSizeXs = 12.0;
  static const double fontSizeSm = 14.0;
  static const double fontSizeBase = 16.0;
  static const double fontSizeLg = 18.0;
  static const double fontSizeXl = 20.0;
  static const double fontSize2xl = 24.0;
  static const double fontSize3xl = 30.0;
  static const double fontSize4xl = 36.0;

  // ===== 字重 =====
  static const FontWeight fontWeightNormal = FontWeight.w400;
  static const FontWeight fontWeightMedium = FontWeight.w500;
  static const FontWeight fontWeightSemibold = FontWeight.w600;
  static const FontWeight fontWeightBold = FontWeight.w700;

  // ===== 行高 =====
  static const double lineHeightTight = 1.25;
  static const double lineHeightNormal = 1.5;
  static const double lineHeightRelaxed = 1.75;

  // ===== 字体样式 =====

  /// Display - 大标题、数字展示
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSize4xl,
    fontWeight: fontWeightBold,
    height: lineHeightTight,
    letterSpacing: -0.5,
  );

  /// Headline - 页面标题
  static const TextStyle headline = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSize3xl,
    fontWeight: fontWeightBold,
    height: lineHeightTight,
    letterSpacing: -0.3,
  );

  /// Title - 卡片标题
  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSize2xl,
    fontWeight: fontWeightSemibold,
    height: lineHeightTight,
    letterSpacing: -0.2,
  );

  /// Subtitle - 副标题
  static const TextStyle subtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeXl,
    fontWeight: fontWeightMedium,
    height: lineHeightNormal,
    letterSpacing: -0.1,
  );

  /// Body Large - 大段正文
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeLg,
    fontWeight: fontWeightNormal,
    height: lineHeightNormal,
    letterSpacing: 0,
  );

  /// Body - 正文内容
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeBase,
    fontWeight: fontWeightNormal,
    height: lineHeightNormal,
    letterSpacing: 0,
  );

  /// Body Small - 小段正文
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeSm,
    fontWeight: fontWeightNormal,
    height: lineHeightNormal,
    letterSpacing: 0.1,
  );

  /// Caption - 辅助说明
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeSm,
    fontWeight: fontWeightNormal,
    height: lineHeightNormal,
    letterSpacing: 0.1,
  );

  /// Small - 时间戳、状态
  static const TextStyle small = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeXs,
    fontWeight: fontWeightNormal,
    height: lineHeightNormal,
    letterSpacing: 0.2,
  );

  /// Label - 标签文字
  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeSm,
    fontWeight: fontWeightMedium,
    height: lineHeightNormal,
    letterSpacing: 0.1,
  );

  /// Button - 按钮文字
  static const TextStyle button = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeSm,
    fontWeight: fontWeightMedium,
    height: lineHeightNormal,
    letterSpacing: 0.1,
  );

  /// Button Large - 大按钮文字
  static const TextStyle buttonLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeBase,
    fontWeight: fontWeightMedium,
    height: lineHeightNormal,
    letterSpacing: 0,
  );

  /// Button Small - 小按钮文字
  static const TextStyle buttonSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeXs,
    fontWeight: fontWeightMedium,
    height: lineHeightNormal,
    letterSpacing: 0.2,
  );

  /// Overline - 上划线文字
  static const TextStyle overline = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSizeXs,
    fontWeight: fontWeightSemibold,
    height: lineHeightNormal,
    letterSpacing: 1.5,
  );

  /// Code - 代码文字
  static const TextStyle code = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: fontSizeSm,
    fontWeight: fontWeightNormal,
    height: lineHeightNormal,
    letterSpacing: 0,
  );

  /// Number - 数字展示
  static const TextStyle number = TextStyle(
    fontFamily: fontFamily,
    fontSize: fontSize4xl,
    fontWeight: fontWeightBold,
    height: lineHeightTight,
    letterSpacing: -1.0,
  );

  /// Number Large - 大数字展示
  static const TextStyle numberLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 48.0,
    fontWeight: fontWeightBold,
    height: lineHeightTight,
    letterSpacing: -1.5,
  );

  // ===== 文字主题 =====
  static TextTheme get lightTextTheme => const TextTheme(
        displayLarge: display,
        displayMedium: headline,
        displaySmall: title,
        headlineLarge: headline,
        headlineMedium: title,
        headlineSmall: subtitle,
        titleLarge: title,
        titleMedium: subtitle,
        titleSmall: bodyLarge,
        bodyLarge: bodyLarge,
        bodyMedium: body,
        bodySmall: bodySmall,
        labelLarge: buttonLarge,
        labelMedium: button,
        labelSmall: buttonSmall,
      );

  static TextTheme get darkTextTheme => const TextTheme(
        displayLarge: display,
        displayMedium: headline,
        displaySmall: title,
        headlineLarge: headline,
        headlineMedium: title,
        headlineSmall: subtitle,
        titleLarge: title,
        titleMedium: subtitle,
        titleSmall: bodyLarge,
        bodyLarge: bodyLarge,
        bodyMedium: body,
        bodySmall: bodySmall,
        labelLarge: buttonLarge,
        labelMedium: button,
        labelSmall: buttonSmall,
      );
}