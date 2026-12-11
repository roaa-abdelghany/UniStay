import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage { en, ar }

class SettingsState {
  const SettingsState({
    this.language = AppLanguage.en,
    this.darkMode = false,
    this.loaded = false,
    this.languageChosen = false,
  });

  final AppLanguage language;
  final bool darkMode;

  /// False until the saved preferences have been read. Until then [language] is only the default, so it must
  /// not be written back to the profile (the language sync waits for this).
  final bool loaded;

  /// Whether the user picked [language] on this device. Otherwise it is the default, or the one adopted from
  /// a signed-in profile, and it follows the profile.
  final bool languageChosen;

  Locale get locale => Locale(language.name);
  ThemeMode get themeMode => darkMode ? ThemeMode.dark : ThemeMode.light;
  bool get isArabic => language == AppLanguage.ar;

  SettingsState copyWith({AppLanguage? language, bool? darkMode, bool? loaded, bool? languageChosen}) =>
      SettingsState(
        language: language ?? this.language,
        darkMode: darkMode ?? this.darkMode,
        loaded: loaded ?? this.loaded,
        languageChosen: languageChosen ?? this.languageChosen,
      );
}

/// Language and dark mode, persisted on the device.
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit() : super(const SettingsState()) {
    _load();
  }

  /// The language the user picked on this device.
  static const _kLang = 'unistay_language';

  /// The language last taken from a signed-in profile, used while the user has picked none.
  static const _kProfileLang = 'unistay_profile_language';
  static const _kDark = 'unistay_dark_mode';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chosen = prefs.getString(_kLang);
      final saved = chosen ?? prefs.getString(_kProfileLang);
      // A choice made while the preferences were being read stands.
      final choseNow = state.languageChosen;
      emit(SettingsState(
        language: choseNow ? state.language : (saved == 'ar' ? AppLanguage.ar : AppLanguage.en),
        darkMode: prefs.getBool(_kDark) ?? false,
        loaded: true,
        languageChosen: choseNow || chosen != null,
      ));
    } catch (_) {
      // Storage is unavailable: keep the defaults, but still report the settings as loaded.
      emit(state.copyWith(loaded: true));
    }
  }

  Future<void> toggleLanguage() async {
    final next = state.isArabic ? AppLanguage.en : AppLanguage.ar;
    emit(state.copyWith(language: next, languageChosen: true));
    try {
      (await SharedPreferences.getInstance()).setString(_kLang, next.name);
    } catch (_) {}
  }

  /// Takes on a signed-in profile's [language], unless the user has picked one on this device. Does nothing
  /// until the saved preferences have been read.
  Future<void> adoptLanguage(AppLanguage language) async {
    if (!state.loaded || state.languageChosen || state.language == language) return;
    emit(state.copyWith(language: language));
    try {
      (await SharedPreferences.getInstance()).setString(_kProfileLang, language.name);
    } catch (_) {}
  }

  Future<void> toggleDarkMode() async {
    final next = !state.darkMode;
    emit(state.copyWith(darkMode: next));
    try {
      (await SharedPreferences.getInstance()).setBool(_kDark, next);
    } catch (_) {}
  }
}
