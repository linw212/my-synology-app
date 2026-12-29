import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SynoTheme {
  SynoTheme._();
  static final lightTheme = _build(false);
  static final darkTheme = _build(true);

  static ThemeData _build(bool dark) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final ink = dark ? const Color(0xfff5f5f7) : const Color(0xff1c1c1e);
    final muted = dark ? const Color(0xffbcbcc3) : const Color(0xff595960);
    final accent = dark ? const Color(0xff8fc7ff) : const Color(0xff005fcc);
    final base = dark ? const Color(0xff29292d) : const Color(0xffffffff);
    final edge = dark ? Colors.white10 : Colors.black.withValues(alpha: .05);
    final line = dark ? Colors.white12 : const Color(0x18203e6b);
    final pane = dark ? const Color(0xff303034) : const Color(0xffffffff);
    final modal = dark ? const Color(0xff29292d) : const Color(0xfffafafa);
    final colors = ColorScheme.fromSeed(
            seedColor: const Color(0xff007aff), brightness: brightness)
        .copyWith(
            primary: accent,
            onPrimary: dark ? const Color(0xff042441) : Colors.white,
            primaryContainer:
                dark ? const Color(0xff234c77) : const Color(0xffd8ebff),
            surface: base,
            surfaceContainerLow: pane,
            onSurface: ink,
            onSurfaceVariant: muted,
            outlineVariant: line,
            surfaceTint: Colors.transparent,
            error: dark ? const Color(0xffff9994) : const Color(0xffbd2837));
    final text = ThemeData(brightness: brightness)
        .textTheme
        .apply(bodyColor: ink, displayColor: ink);
    RoundedRectangleBorder shape(double radius) => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: edge));
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: color, width: width));
    return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: colors,
        dividerColor: line,
        actionIconTheme: ActionIconThemeData(
            backButtonIconBuilder: (_) =>
                const Icon(CupertinoIcons.chevron_back),
            closeButtonIconBuilder: (_) => const Icon(CupertinoIcons.xmark)),
        splashFactory: NoSplash.splashFactory,
        highlightColor: accent.withValues(alpha: .08),
        scaffoldBackgroundColor: Colors.transparent,
        cardColor: pane,
        iconTheme: IconThemeData(size: 22, color: ink),
        iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
                minimumSize: const Size.square(46),
                iconSize: 22,
                overlayColor: accent,
                shape: const CircleBorder())),
        textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                textStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    letterSpacing: 0))),
        textTheme: text.copyWith(
          headlineLarge: text.headlineLarge?.copyWith(
              fontSize: 32,
              height: 1.18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.8,
              fontFeatures: const [FontFeature.tabularFigures()]),
          headlineMedium: text.headlineMedium?.copyWith(
              fontSize: 31,
              height: 1.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -.7),
          titleLarge: text.titleLarge?.copyWith(
              fontSize: 22,
              height: 1.24,
              fontWeight: FontWeight.w700,
              letterSpacing: -.45,
              fontFeatures: const [FontFeature.tabularFigures()]),
          titleMedium: text.titleMedium?.copyWith(
              fontSize: 17,
              height: 1.32,
              fontWeight: FontWeight.w600,
              letterSpacing: -.15),
          titleSmall: text.titleSmall?.copyWith(
              fontSize: 15,
              height: 1.36,
              fontWeight: FontWeight.w600,
              letterSpacing: 0),
          bodyLarge: text.bodyLarge
              ?.copyWith(fontSize: 16, height: 1.4, letterSpacing: 0),
          bodyMedium: text.bodyMedium
              ?.copyWith(fontSize: 15, height: 1.4, letterSpacing: 0),
          bodySmall: text.bodySmall?.copyWith(
              fontSize: 13, height: 1.38, letterSpacing: 0, color: muted),
          labelMedium: text.labelMedium?.copyWith(
              fontSize: 13,
              height: 1.28,
              letterSpacing: 0,
              fontWeight: FontWeight.w600),
        ),
        appBarTheme: AppBarTheme(
            systemOverlayStyle:
                dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            backgroundColor: Colors.transparent,
            foregroundColor: ink,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: true,
            titleTextStyle: TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -.2)),
        cardTheme: CardThemeData(
            color: pane,
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            elevation: 0,
            shape: shape(24)),
        dialogTheme: DialogThemeData(
            backgroundColor: modal, shape: shape(30), elevation: 0),
        popupMenuTheme: PopupMenuThemeData(
            color: modal,
            shape: shape(22),
            textStyle: TextStyle(color: ink, fontSize: 15),
            elevation: 4,
            shadowColor: Colors.black26),
        bottomSheetTheme: BottomSheetThemeData(
            modalBackgroundColor: modal,
            backgroundColor: modal,
            shape: RoundedRectangleBorder(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                side: BorderSide(color: edge)),
            clipBehavior: Clip.antiAlias,
            showDragHandle: true,
            elevation: 0),
        snackBarTheme: SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            shape: shape(20),
            elevation: 2,
            backgroundColor:
                dark ? const Color(0xffe4eeff) : const Color(0xff182d4b)),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xff096aec),
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 46),
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                textStyle: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600))),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
            shape: CircleBorder(),
            backgroundColor: Color(0xff096aec),
            foregroundColor: Colors.white,
            elevation: 3),
        checkboxTheme: CheckboxThemeData(
            shape: const CircleBorder(),
            side: BorderSide(color: muted, width: 1.4)),
        chipTheme: ChipThemeData(
            backgroundColor: pane,
            selectedColor: colors.primaryContainer,
            shape: const StadiumBorder(),
            side: BorderSide(color: edge),
            labelStyle: TextStyle(color: ink, fontSize: 13)),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: dark ? const Color(0xff353539) : const Color(0xfff0f0f3),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: field(edge),
            enabledBorder: field(edge),
            focusedBorder: field(accent, 1.6),
            errorBorder: field(colors.error),
            focusedErrorBorder: field(colors.error, 1.6),
            hintStyle: TextStyle(color: muted, fontSize: 14),
            labelStyle: TextStyle(color: muted, fontSize: 15),
            prefixIconColor: muted,
            suffixIconColor: muted),
        progressIndicatorTheme: ProgressIndicatorThemeData(
            color: accent,
            linearTrackColor: line,
            borderRadius: BorderRadius.circular(12)),
        dividerTheme: DividerThemeData(color: line, space: 1, thickness: .7),
        listTileTheme: ListTileThemeData(
            iconColor: accent,
            minVerticalPadding: 12,
            horizontalTitleGap: 12,
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            titleTextStyle: TextStyle(
                color: ink,
                fontWeight: FontWeight.w500,
                fontSize: 16,
                height: 1.35),
            subtitleTextStyle:
                TextStyle(color: muted, fontSize: 13, height: 1.4)),
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        }));
  }
}
