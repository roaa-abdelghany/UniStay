import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';

/// A cubit whose saved preferences have been read.
Future<SettingsCubit> _loaded() async {
  final cubit = SettingsCubit();
  addTearDown(cubit.close);
  if (!cubit.state.loaded) await cubit.stream.firstWhere((s) => s.loaded);
  return cubit;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a fresh device has no chosen language', () async {
    SharedPreferences.setMockInitialValues({});

    final cubit = await _loaded();

    expect(cubit.state.language, AppLanguage.en);
    expect(cubit.state.languageChosen, isFalse);
  });

  test('without a choice the profile\'s language is adopted, remembered, and still not a choice', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = await _loaded();

    await cubit.adoptLanguage(AppLanguage.ar);

    expect(cubit.state.language, AppLanguage.ar);
    expect(cubit.state.languageChosen, isFalse);

    final next = await _loaded();
    expect(next.state.language, AppLanguage.ar);
    expect(next.state.languageChosen, isFalse);

    // So another account's language replaces it.
    await next.adoptLanguage(AppLanguage.en);
    expect(next.state.language, AppLanguage.en);
  });

  test('a choice on the device wins over a profile, also after a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = await _loaded();
    await cubit.toggleLanguage();
    await cubit.toggleLanguage();

    await cubit.adoptLanguage(AppLanguage.ar);

    expect(cubit.state.language, AppLanguage.en);
    expect(cubit.state.languageChosen, isTrue);
    final next = await _loaded();
    await next.adoptLanguage(AppLanguage.ar);
    expect(next.state.language, AppLanguage.en);
    expect(next.state.languageChosen, isTrue);
  });

  test('a language saved by an earlier version counts as a choice', () async {
    SharedPreferences.setMockInitialValues({'unistay_language': 'ar'});

    final cubit = await _loaded();
    await cubit.adoptLanguage(AppLanguage.en);

    expect(cubit.state.language, AppLanguage.ar);
    expect(cubit.state.languageChosen, isTrue);
  });

  test('a choice wins over an adopted language saved before it', () async {
    SharedPreferences.setMockInitialValues({'unistay_profile_language': 'ar', 'unistay_language': 'en'});

    final cubit = await _loaded();

    expect(cubit.state.language, AppLanguage.en);
  });

  test('nothing is adopted before the saved preferences are read', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = SettingsCubit();
    addTearDown(cubit.close);

    await cubit.adoptLanguage(AppLanguage.ar);

    expect(cubit.state.language, AppLanguage.en);
  });

  test('a choice made while the preferences are being read stands', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = SettingsCubit();
    addTearDown(cubit.close);

    final toggled = cubit.toggleLanguage();
    await cubit.stream.firstWhere((s) => s.loaded);
    await toggled;

    expect(cubit.state.language, AppLanguage.ar);
    expect(cubit.state.languageChosen, isTrue);
  });
}
