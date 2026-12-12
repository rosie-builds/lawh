import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/store.dart';
import 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.load();
  final store = await Store.open();
  runApp(LawhApp(store: store));
}
