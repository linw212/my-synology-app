part of 'theme_bloc.dart';

@freezed
class ThemeState with _$ThemeState {
  const factory ThemeState({
    @Default(ThemeMode.system) ThemeMode themeMode,
  }) = _ThemeState;

  const ThemeState._();

  ThemeData get lightTheme => SynoTheme.lightTheme;
  ThemeData get darkTheme => SynoTheme.darkTheme;
}
