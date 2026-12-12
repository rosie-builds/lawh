import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'settings.dart';
import 'theme.dart';
import 'ui/home_screen.dart';

class LawhApp extends StatelessWidget {
  const LawhApp({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => MaterialApp(
        title: 'لوح',
        debugShowCheckedModeBanner: false,
        theme: buildLawhTheme(Brightness.light),
        darkTheme: buildLawhTheme(Brightness.dark),
        themeMode: settings.themeMode,
        locale: settings.locale,
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => Directionality(
          textDirection:
              settings.arabic ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        ),
        home: HomeScreen(store: store),
      ),
    );
  }
}
