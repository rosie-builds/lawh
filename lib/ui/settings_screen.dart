import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import '../strings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(context, tr('language')),
          Card(
            child: Column(
              children: [
                _option(
                  icon: Icons.translate,
                  label: tr('arabic'),
                  selected: settings.arabic,
                  onTap: () async {
                    await settings.setArabic(true);
                    setState(() {});
                  },
                ),
                const Divider(height: 1),
                _option(
                  icon: Icons.language,
                  label: tr('english'),
                  selected: !settings.arabic,
                  onTap: () async {
                    await settings.setArabic(false);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, tr('theme')),
          Card(
            child: Column(
              children: [
                for (final mode in <ThemeMode>[
                  ThemeMode.light,
                  ThemeMode.dark,
                  ThemeMode.system,
                ]) ...[
                  _option(
                    icon: mode == ThemeMode.light
                        ? Icons.light_mode_outlined
                        : mode == ThemeMode.dark
                            ? Icons.dark_mode_outlined
                            : Icons.brightness_auto_outlined,
                    label: tr(mode == ThemeMode.light
                        ? 'light'
                        : mode == ThemeMode.dark
                            ? 'dark'
                            : 'system'),
                    selected: settings.themeMode == mode,
                    onTap: () async {
                      await settings.setThemeMode(mode);
                      setState(() {});
                    },
                  ),
                  if (mode != ThemeMode.system) const Divider(height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          _sectionTitle(context, tr('about')),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(tr('app_name'),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(width: 8),
                      Text(
                        '1.0.0',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(tr('app_desc'),
                      style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _option({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: scheme.onSurfaceVariant),
      title: Text(label),
      trailing: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        color: selected ? scheme.primary : scheme.outlineVariant,
      ),
      onTap: onTap,
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}
