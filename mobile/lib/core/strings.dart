import 'package:flutter/foundation.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tamil.dart';

/// The languages the app can show. English is the source text; every other
/// language is a table keyed by the English words.
enum AppLanguage {
  english('en', 'English'),
  tamil('ta', 'தமிழ்');

  const AppLanguage(this.code, this.nativeName);

  /// Two-letter code, also used for dates.
  final String code;

  /// The language's name written in that language, for the picker.
  final String nativeName;

  static AppLanguage fromCode(String? code) => AppLanguage.values.firstWhere(
    (l) => l.code == code,
    orElse: () => AppLanguage.english,
  );
}

/// The language the app is showing now. The app rebuilds every screen when
/// it changes, so nothing has to be reopened.
final appLanguage = ValueNotifier<AppLanguage>(AppLanguage.english);

const _kLanguage = 'app_language';

const Map<AppLanguage, Map<String, String>> _tables = {
  AppLanguage.tamil: tamilStrings,
};

/// Reads the language chosen on this phone. Safe to call more than once.
Future<void> loadLanguage() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final lang = AppLanguage.fromCode(prefs.getString(_kLanguage));
    if (lang != AppLanguage.english) await initializeDateFormatting(lang.code);
    appLanguage.value = lang;
  } catch (_) {}
}

/// Switches the app's language and remembers it on this phone.
Future<void> setLanguage(AppLanguage lang) async {
  if (lang != AppLanguage.english) await initializeDateFormatting(lang.code);

  appLanguage.value = lang;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLanguage, lang.code);
  } catch (_) {}
}

/// Locale for dates and times, e.g. "16 டிச." in Tamil. English uses the
/// built-in date names, which need no loading.
String? get dateLocale =>
    appLanguage.value == AppLanguage.english ? null : appLanguage.value.code;

/// The words to show for [english] in the current language.
///
/// [english] is both the source text and the lookup key. Names in braces,
/// such as `{name}`, are filled from [args] after the lookup, so a
/// translation can put them wherever its grammar needs. A phrase with no
/// translation yet shows in English rather than leaving a gap.
String t(String english, [Map<String, Object?> args = const {}]) {
  final table = _tables[appLanguage.value];
  var text = table?[english] ?? english;
  args.forEach((key, value) => text = text.replaceAll('{$key}', '$value'));
  return text;
}

/// Picks the one or many form, e.g. "1 bill" and "3 bills". [count] fills
/// `{n}` in either.
String plural(
  num count,
  String one,
  String many, [
  Map<String, Object?> args = const {},
]) => t(count == 1 ? one : many, {'n': _count(count), ...args});

String _count(num n) =>
    n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);

/// Every phrase the given language is missing, for tests.
@visibleForTesting
Iterable<String> missingIn(AppLanguage lang, Iterable<String> english) =>
    english.where((e) => !(_tables[lang]?.containsKey(e) ?? true));
