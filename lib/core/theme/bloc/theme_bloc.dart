import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/themes/app_theme.dart';

// Events
abstract class ThemeEvent {
  const ThemeEvent();
}

class ThemeStarted extends ThemeEvent {
  const ThemeStarted();
}

class ThemeChanged extends ThemeEvent {
  final ThemeMode themeMode;
  const ThemeChanged(this.themeMode);
}

// State
class ThemeState {
  final ThemeMode themeMode;

  const ThemeState({this.themeMode = ThemeMode.system});

  ThemeState copyWith({ThemeMode? themeMode}) {
    return ThemeState(
      themeMode: themeMode ?? this.themeMode,
    );
  }

  ThemeData get lightTheme => SynoTheme.lightTheme;
  ThemeData get darkTheme => SynoTheme.darkTheme;
}

class ThemeBloc extends Bloc<ThemeEvent, ThemeState> {
  final SharedPreferences _prefs;

  ThemeBloc(this._prefs) : super(const ThemeState()) {
    on<ThemeStarted>(_onStarted);
    on<ThemeChanged>(_onThemeChanged);
  }

  void _onStarted(ThemeStarted event, Emitter<ThemeState> emit) {
    final themeIndex = _prefs.getInt('theme_mode') ?? 0;
    final themeMode = themeIndex >= 0 && themeIndex < ThemeMode.values.length
        ? ThemeMode.values[themeIndex]
        : ThemeMode.system;
    emit(state.copyWith(themeMode: themeMode));
  }

  void _onThemeChanged(ThemeChanged event, Emitter<ThemeState> emit) {
    _prefs.setInt('theme_mode', event.themeMode.index);
    emit(state.copyWith(themeMode: event.themeMode));
  }
}
