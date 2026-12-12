import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models/notebook.dart';
import '../render/renderer.dart';
import '../services/pdf_service.dart';
import '../services/transfer.dart';
import '../strings.dart';
import 'editor_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final Store store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _grid = true;
  bool _searching = false;
  String _query = '';
  String? _folder;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Notebook> get _visible {
    final query = _query.trim().toLowerCase();
    return widget.store.notebooks.where((nb) {
      if (_folder != null && (nb.folder ?? '') != _folder) return false;
      if (query.isEmpty) return true;
      return nb.title.toLowerCase().contains(query);
    }).toList();
  }

  void _open(Notebook nb) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(
          builder: (_) => EditorScreen(store: widget.store, notebook: nb),
        ))
        .then((_) => setState(() {}));
  }

  Future<void> _newNotebook() async {
    final controller = TextEditingController();
    var paper = PaperStyle.plain;
    final created = await showModalBottomSheet<Notebook>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx, setLocal) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('new_notebook'),
                    style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(hintText: tr('title_hint')),
                ),
                const SizedBox(height: 18),
                Text(tr('paper'),
                    style: Theme.of(ctx).textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final style in PaperStyle.values)
                      ChoiceChip(
                        label: Text(tr(style.name)),
                        selected: paper == style,
                        onSelected: (_) => setLocal(() => paper = style),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: () async {
                    final nb = await widget.store.create(
                      title: controller.text.trim().isEmpty
                          ? tr('untitled')
                          : controller.text.trim(),
                      folder: _folder,
                      paper: paper,
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop(nb);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr('new_notebook')),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (created != null) {
      setState(() {});
      _open(created);
    }
  }

  Future<void> _rename(Notebook nb) async {
    final controller = TextEditingController(text: nb.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('rename')),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (ok == true && controller.text.trim().isNotEmpty) {
      nb.title = controller.text.trim();
      await widget.store.save(nb);
      setState(() {});
    }
  }

  Future<void> _moveToFolder(Notebook nb) async {
    final controller = TextEditingController(text: nb.folder ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('move_to_folder')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: tr('folder_name')),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final folder in widget.store.folders)
                  ActionChip(
                    label: Text(folder),
                    onPressed: () => Navigator.of(ctx).pop(folder),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(''),
            child: Text(tr('remove_from_folder')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (result == null) return;
    nb.folder = result.isEmpty ? null : result;
    await widget.store.save(nb);
    setState(() {});
  }

  Future<void> _delete(Notebook nb) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('delete_notebook_q')),
        content: Text(tr('delete_note_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.store.delete(nb);
      setState(() {});
    }
  }

  Future<void> _duplicate(Notebook nb) async {
    final copy = nb.duplicate();
    final media = widget.store.mediaDir(nb.id);
    if (await media.exists()) {
      for (final entity in await media.list().toList()) {
        if (entity is! File) continue;
        await widget.store.writeMedia(
          copy.id,
          entity.uri.pathSegments.last,
          await entity.readAsBytes(),
        );
      }
    }
    final thumb = widget.store.thumbFile(nb.id);
    await widget.store.save(copy);
    if (await thumb.exists()) {
      await widget.store.saveThumb(copy, await thumb.readAsBytes());
      await widget.store.save(copy);
    }
    setState(() {});
  }

  Future<void> _exportPdf(Notebook nb) async {
    _snack(tr('exporting'));
    try {
      final bytes = await PdfService.exportPdf(notebook: nb, store: widget.store);
      final file = await Transfer.writeTemp('${nb.title}.pdf', bytes);
      await Transfer.shareFile(file, mime: 'application/pdf');
    } catch (error) {
      _snack('${tr('export_failed')}: $error');
    }
  }

  Future<void> _share(Notebook nb) async {
    try {
      final bytes = await Transfer.exportLawh(nb, widget.store);
      final file = await Transfer.writeTemp('${nb.title}.lawh', bytes);
      await Transfer.shareFile(file, mime: 'application/zip', text: nb.title);
    } catch (error) {
      _snack('${tr('export_failed')}: $error');
    }
  }

  Future<void> _importPdf() async {
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: <String>['pdf'],
        dialogTitle: tr('import_pdf'),
      );
    } catch (_) {
      picked = null;
    }
    if (picked == null) return;
    _snack(tr('importing_pdf'));
    final title =
        picked.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    final nb = await widget.store.create(title: title, paper: PaperStyle.plain);
    try {
      final pages = await PdfService.importPdfPages(
        bytes: await picked.readAsBytes(),
        store: widget.store,
        notebookId: nb.id,
      );
      if (pages.isEmpty) {
        _snack(tr('import_failed'));
        return;
      }
      nb.pages = pages;
      await widget.store.save(nb);
      setState(() {});
      _open(nb);
    } catch (_) {
      _snack(tr('import_failed'));
    }
  }

  Future<void> _importLawh() async {
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.any,
        dialogTitle: tr('share_note'),
      );
    } catch (_) {
      picked = null;
    }
    if (picked == null) return;
    try {
      await Transfer.importLawh(await picked.readAsBytes(), widget.store);
      await widget.store.load();
      setState(() {});
    } catch (_) {
      _snack(tr('import_failed'));
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _notebookSheet(Notebook nb) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(nb.title, style: Theme.of(ctx).textTheme.titleMedium),
              subtitle: Text('${nb.pageCount} ${tr('pages')}'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(tr('rename')),
              onTap: () {
                Navigator.of(ctx).pop();
                _rename(nb);
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(tr('move_to_folder')),
              onTap: () {
                Navigator.of(ctx).pop();
                _moveToFolder(nb);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: Text(tr('duplicate')),
              onTap: () {
                Navigator.of(ctx).pop();
                _duplicate(nb);
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: Text(tr('export_pdf')),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportPdf(nb);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(tr('share_note')),
              onTap: () {
                Navigator.of(ctx).pop();
                _share(nb);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline,
                  color: Theme.of(ctx).colorScheme.error),
              title: Text(tr('delete'),
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () {
                Navigator.of(ctx).pop();
                _delete(nb);
              },
            ),
          ],
        ),
      ),
    );
  }

  String _relative(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return tr('just_now');
    if (diff.inMinutes < 60) return '${diff.inMinutes} ${tr('minutes_ago')}';
    if (diff.inHours < 24) return '${diff.inHours} ${tr('hours_ago')}';
    return '${diff.inDays} ${tr('days_ago')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _visible;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 16,
        title: Row(
          children: [
            const _LogoMark(),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(tr('app_name'),
                    style: Theme.of(context).textTheme.headlineSmall),
                Text(
                  tr('tagline'),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('search'),
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _query = '';
                _searchController.clear();
              }
            }),
          ),
          IconButton(
            tooltip: _grid ? tr('list_view') : tr('grid_view'),
            icon: Icon(
                _grid ? Icons.view_agenda_outlined : Icons.grid_view_rounded),
            onPressed: () => setState(() => _grid = !_grid),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'import_pdf') _importPdf();
              if (value == 'import_lawh') _importLawh();
              if (value == 'settings') {
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const SettingsScreen(),
                ));
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'import_pdf',
                child: Row(children: [
                  const Icon(Icons.picture_as_pdf_outlined, size: 20),
                  const SizedBox(width: 12),
                  Text(tr('import_pdf')),
                ]),
              ),
              PopupMenuItem(
                value: 'import_lawh',
                child: Row(children: [
                  const Icon(Icons.file_open_outlined, size: 20),
                  const SizedBox(width: 12),
                  Text(tr('share_note')),
                ]),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'settings',
                child: Row(children: [
                  const Icon(Icons.tune, size: 20),
                  const SizedBox(width: 12),
                  Text(tr('settings')),
                ]),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: tr('search_hint'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
          if (widget.store.folders.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tr('all')),
                      selected: _folder == null,
                      onSelected: (_) => setState(() => _folder = null),
                    ),
                  ),
                  for (final folder in widget.store.folders)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: const Icon(Icons.folder_outlined, size: 16),
                        label: Text(folder),
                        selected: _folder == folder,
                        onSelected: (_) => setState(() => _folder = folder),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: items.isEmpty
                ? _emptyState()
                : (_grid ? _gridView(items) : _listView(items)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newNotebook,
        icon: const Icon(Icons.add),
        label: Text(tr('new_notebook')),
      ),
    );
  }

  Widget _emptyState() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 150,
              height: 150,
              child: CustomPaint(painter: _EmptyIllustration(scheme)),
            ),
            const SizedBox(height: 24),
            Text(tr('no_notes'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              tr('no_notes_hint'),
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _newNotebook,
              icon: const Icon(Icons.edit_outlined),
              label: Text(tr('create_first')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gridView(List<Notebook> items) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.68,
      ),
      itemCount: items.length,
      itemBuilder: (ctx, index) => _card(items[index]),
    );
  }

  Widget _listView(List<Notebook> items) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, index) {
        final nb = items[index];
        return Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            leading: _thumb(nb, width: 46, height: 62),
            title: Text(nb.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                '${nb.pageCount} ${tr('pages')} · ${_relative(nb.updated)}'),
            trailing: const Icon(Icons.more_vert, size: 18),
            onTap: () => _open(nb),
            onLongPress: () => _notebookSheet(nb),
          ),
        );
      },
    );
  }

  Widget _card(Notebook nb) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(nb),
        onLongPress: () => _notebookSheet(nb),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: scheme.surfaceContainerHigh,
                padding: const EdgeInsets.all(10),
                child: Center(child: _thumb(nb)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nb.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${nb.pageCount} ${tr('pages')} · ${_relative(nb.updated)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      InkWell(
                        onTap: () => _notebookSheet(nb),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.more_horiz,
                              size: 18, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumb(Notebook nb, {double? width, double? height}) {
    final file = widget.store.thumbFile(nb.id);
    final scheme = Theme.of(context).colorScheme;
    Widget child;
    if (file.existsSync()) {
      child = Image.file(
        file,
        key: ValueKey<String>('${nb.id}_${nb.thumbRev}'),
        fit: BoxFit.contain,
        alignment: Alignment.topCenter,
        gaplessPlayback: true,
      );
    } else {
      child = AspectRatio(
        aspectRatio: 1240 / 1754,
        child: Container(
          decoration: BoxDecoration(
            color: PaperColors.of(Theme.of(context).brightness).paper,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Center(
            child: Icon(Icons.edit_note,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5)),
          ),
        ),
      );
    }
    return SizedBox(width: width, height: height, child: child);
  }
}

class _LogoMark extends StatelessWidget {
  const _LogoMark();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            Color.lerp(scheme.primary, scheme.secondary, 0.6)!,
          ],
        ),
      ),
      child: Center(
        child: Text(
          'ل',
          style: TextStyle(
            color: scheme.onPrimary,
            fontSize: 26,
            fontWeight: FontWeight.w700,
            fontFamily: 'Amiri',
            height: 1,
          ),
        ),
      ),
    );
  }
}

class _EmptyIllustration extends CustomPainter {
  _EmptyIllustration(this.scheme);

  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final paper = Paint()..color = scheme.surfaceContainerHigh;
    final border = Paint()
      ..color = scheme.outlineVariant
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final sheet = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.16, size.height * 0.08, size.width * 0.68,
          size.height * 0.84),
      const Radius.circular(14),
    );
    canvas.drawRRect(sheet, paper);
    canvas.drawRRect(sheet, border);
    final line = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final y = size.height * (0.28 + i * 0.14);
      canvas.drawLine(
        Offset(size.width * 0.28, y),
        Offset(size.width * (0.72 - i * 0.06), y),
        line,
      );
    }
    final pen = Paint()
      ..color = scheme.primary
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(size.width * 0.30, size.height * 0.82)
      ..quadraticBezierTo(size.width * 0.52, size.height * 0.42,
          size.width * 0.78, size.height * 0.30);
    canvas.drawPath(path, pen);
    canvas.drawCircle(Offset(size.width * 0.30, size.height * 0.82), 5,
        Paint()..color = scheme.primary);
    canvas.drawCircle(
        Offset(size.width * 0.78, size.height * 0.30),
        4,
        Paint()..color = scheme.primary.withValues(alpha: 0.5));
  }

  @override
  bool shouldRepaint(covariant _EmptyIllustration old) => old.scheme != scheme;
}
