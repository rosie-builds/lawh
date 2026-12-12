import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Global app settings: language (Arabic-first) and theme mode.
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static AppSettings instance = AppSettings._();

  /// Tests set this to false so settings never touch platform storage.
  static bool persist = true;

  bool arabic = true;
  ThemeMode themeMode = ThemeMode.system;

  static Future<AppSettings> load() async {
    final s = AppSettings._();
    if (!persist) {
      instance = s;
      return s;
    }
    try {
      final p = await SharedPreferences.getInstance();
      s.arabic = p.getBool('arabic') ?? true;
      final t = p.getString('theme') ?? 'system';
      s.themeMode = t == 'light'
          ? ThemeMode.light
          : (t == 'dark' ? ThemeMode.dark : ThemeMode.system);
    } catch (_) {
      // Settings are best-effort; defaults are fine.
    }
    instance = s;
    return s;
  }

  Future<void> setArabic(bool value) async {
    if (arabic == value) return;
    arabic = value;
    notifyListeners();
    if (!persist) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('arabic', value);
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    if (!persist) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        'theme',
        mode == ThemeMode.light
            ? 'light'
            : (mode == ThemeMode.dark ? 'dark' : 'system'),
      );
    } catch (_) {}
  }

  Locale get locale => Locale(arabic ? 'ar' : 'en');
}
