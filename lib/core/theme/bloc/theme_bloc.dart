import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/themes/app_theme.dart';

part 'theme_bloc.freezed.dart';
part 'theme_event.dart';
part 'theme_state.dart';

@injectable
class ThemeBloc extends Bloc<ThemeEvent, ThemeState> {
  final SharedPreferences _prefs;

  ThemeBloc(this._prefs) : super(const ThemeState()) {
    on<_Started>(_onStarted);
    on<_ThemeChanged>(_onThemeChanged);
  }

  void _onStarted(_Started event, Emitter<ThemeState> emit) {
    final themeIndex = _prefs.getInt('theme_mode') ?? 0;
    final themeMode = ThemeMode.values[themeIndex];
    emit(state.copyWith(themeMode: themeMode));
  }

  void _onThemeChanged(_ThemeChanged event, Emitter<ThemeState> emit) {
    _prefs.setInt('theme_mode', event.themeMode.index);
    emit(state.copyWith(themeMode: event.themeMode));
  }
}
