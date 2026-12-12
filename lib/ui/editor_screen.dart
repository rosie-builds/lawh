import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models/note_object.dart';
import '../models/notebook.dart';
import '../models/tool.dart';
import '../render/renderer.dart';
import '../services/pdf_service.dart';
import '../services/transfer.dart';
import '../strings.dart';
import 'widgets/page_canvas.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.store,
    required this.notebook,
  });

  final Store store;
  final Notebook notebook;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late Notebook nb = widget.notebook;
  int _pageIndex = 0;
  final ToolSettings _tool = ToolSettings();
  Set<String> _selection = <String>{};
  int _rev = 0;
  ui.Image? _background;
  double _zoom = 1;
  Offset _pan = Offset.zero;
  double _zoomStart = 1;
  Offset _panStart = Offset.zero;
  Offset _focalStart = Offset.zero;
  Timer? _saveTimer;
  bool _dirty = false;
  bool _busy = false;

  final Map<String, List<List<NoteObject>>> _undo = {};
  final Map<String, List<List<NoteObject>>> _redo = {};

  NotePage get _page => nb.pages[_pageIndex];

  PaperColors get _colors =>
      PaperColors.of(Theme.of(context).brightness);

  @override
  void initState() {
    super.initState();
    _loadBackground();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_dirty) {
      widget.store.save(nb);
    }
    _background?.dispose();
    super.dispose();
  }

  Future<void> _loadBackground() async {
    final name = _page.background;
    ui.Image? image;
    if (name != null) {
      final file = widget.store.mediaFile(nb.id, name);
      if (await file.exists()) {
        try {
          image = await decodeUiImage(await file.readAsBytes());
        } catch (_) {
          image = null;
        }
      }
    }
    if (!mounted) {
      image?.dispose();
      return;
    }
    final old = _background;
    setState(() => _background = image);
    old?.dispose();
  }

  void _goTo(int index) {
    if (index < 0 || index >= nb.pages.length) return;
    _saveNow();
    setState(() {
      _pageIndex = index;
      _selection = <String>{};
      _zoom = 1;
      _pan = Offset.zero;
      _rev++;
    });
    _loadBackground();
  }

  void _beforeEdit() {
    final stack = _undo.putIfAbsent(_page.id, () => <List<NoteObject>>[]);
    stack.add(_page.objects.map((o) => o.copy()).toList());
    if (stack.length > 60) stack.removeAt(0);
    _redo.putIfAbsent(_page.id, () => <List<NoteObject>>[]).clear();
  }

  void _changed() {
    setState(() => _rev++);
    _scheduleSave();
  }

  void _scheduleSave() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _saveNow);
  }

  Future<void> _saveNow() async {
    if (!_dirty) return;
    _dirty = false;
    try {
      await widget.store.save(nb);
    } catch (_) {}
  }

  bool get _canUndo => (_undo[_page.id] ?? const []).isNotEmpty;
  bool get _canRedo => (_redo[_page.id] ?? const []).isNotEmpty;

  void _undoAction() {
    final stack = _undo[_page.id];
    if (stack == null || stack.isEmpty) return;
    final snapshot = stack.removeLast();
    _redo.putIfAbsent(_page.id, () => <List<NoteObject>>[])
        .add(_page.objects.map((o) => o.copy()).toList());
    setState(() {
      _page.objects = snapshot.map((o) => o.copy()).toList();
      _selection = <String>{};
      _rev++;
    });
    _scheduleSave();
  }

  void _redoAction() {
    final stack = _redo[_page.id];
    if (stack == null || stack.isEmpty) return;
    final snapshot = stack.removeLast();
    _undo.putIfAbsent(_page.id, () => <List<NoteObject>>[])
        .add(_page.objects.map((o) => o.copy()).toList());
    setState(() {
      _page.objects = snapshot.map((o) => o.copy()).toList();
      _selection = <String>{};
      _rev++;
    });
    _scheduleSave();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String get _safeTitle {
    final cleaned = nb.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'lawh' : cleaned;
  }

  Future<void> _close() async {
    await _saveNow();
    await _updateThumb();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _updateThumb() async {
    try {
      final page = nb.pages.first;
      ui.Image? bg;
      if (page.background != null) {
        final file = widget.store.mediaFile(nb.id, page.background!);
        if (await file.exists()) bg = await decodeUiImage(await file.readAsBytes());
      }
      final png = await renderPagePng(
        page,
        colors: PaperColors.light,
        background: bg,
        scale: 0.32,
      );
      bg?.dispose();
      await widget.store.saveThumb(nb, png);
      await widget.store.save(nb);
    } catch (_) {}
  }

  // ---------------------------------------------------------------- actions

  Future<void> _rename() async {
    final controller = TextEditingController(text: nb.title);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('rename')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: tr('title_hint')),
        ),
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
    if (result == true && controller.text.trim().isNotEmpty) {
      setState(() => nb.title = controller.text.trim());
      _scheduleSave();
    }
  }

  Future<void> _pickPaper() async {
    final selected = await showModalBottomSheet<PaperStyle>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  Text(tr('paper'), style: Theme.of(ctx).textTheme.titleMedium),
                ],
              ),
            ),
            for (final style in PaperStyle.values)
              ListTile(
                leading: Icon(
                  style == _page.paper
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
                title: Text(tr(style.name)),
                onTap: () => Navigator.of(ctx).pop(style),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (selected != null) {
      setState(() {
        _page.paper = selected;
        _rev++;
      });
      _scheduleSave();
    }
  }

  void _addPage() {
    final page = NotePage(id: newPageId(), paper: _page.paper);
    setState(() {
      nb.pages.add(page);
      _pageIndex = nb.pages.length - 1;
      _selection = <String>{};
      _rev++;
    });
    _loadBackground();
    _scheduleSave();
  }

  void _deletePage() {
    if (nb.pages.length <= 1) {
      _snack(tr('empty_page'));
      return;
    }
    setState(() {
      nb.pages.removeAt(_pageIndex);
      _pageIndex = math.min(_pageIndex, nb.pages.length - 1);
      _selection = <String>{};
      _rev++;
    });
    _loadBackground();
    _scheduleSave();
  }

  void _clearPage() {
    _beforeEdit();
    setState(() {
      _page.objects.clear();
      _selection = <String>{};
      _rev++;
    });
    _scheduleSave();
  }

  void _deleteSelection() {
    if (_selection.isEmpty) return;
    _beforeEdit();
    setState(() {
      _page.objects.removeWhere((o) => _selection.contains(o.id));
      _selection = <String>{};
      _rev++;
    });
    _scheduleSave();
  }

  void _duplicateSelection() {
    if (_selection.isEmpty) return;
    _beforeEdit();
    final copies = <NoteObject>[];
    for (final object in _page.objects) {
      if (!_selection.contains(object.id)) continue;
      final copy = object.copy();
      final fresh = NoteObject.fromJson({
        ...copy.toJson(),
        'id': newObjectId(),
      });
      if (fresh == null) continue;
      fresh.translate(const Offset(28, 28));
      copies.add(fresh);
    }
    setState(() {
      _page.objects.addAll(copies);
      _selection = copies.map((o) => o.id).toSet();
      _rev++;
    });
    _scheduleSave();
  }

  Future<void> _editText(TextObject? existing, Offset at) async {
    final controller = TextEditingController(text: existing?.text ?? '');
    double size = existing?.fontSize ?? 34;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(tr('writing_text')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 3,
                maxLines: 8,
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                decoration: InputDecoration(hintText: tr('text_hint')),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(tr('font_size')),
                  Expanded(
                    child: Slider(
                      value: size,
                      min: 16,
                      max: 84,
                      divisions: 34,
                      label: size.round().toString(),
                      onChanged: (v) => setLocal(() => size = v),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
      ),
    );
    if (result != true) return;
    final text = controller.text;
    if (text.trim().isEmpty) {
      if (existing != null) {
        _beforeEdit();
        setState(() {
          _page.objects.removeWhere((o) => o.id == existing.id);
          _selection = <String>{};
          _rev++;
        });
        _scheduleSave();
      }
      return;
    }
    if (existing != null) {
      _beforeEdit();
      setState(() {
        existing.text = text;
        existing.fontSize = size;
        _rev++;
      });
      _scheduleSave();
      return;
    }
    _beforeEdit();
    final width = math.max(240.0, math.min(_page.width - at.dx - 32, _page.width * 0.72));
    final object = TextObject(
      newObjectId(),
      pos: at,
      width: width,
      text: text,
      fontSize: size,
      align: rtl ? TextAlign.right : TextAlign.left,
    );
    setState(() {
      _page.objects.add(object);
      _tool.type = ToolType.select;
      _selection = <String>{object.id};
      _rev++;
    });
    _scheduleSave();
  }

  Future<void> _importPdf() async {
    if (_busy) return;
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
    setState(() => _busy = true);
    _snack(tr('importing_pdf'));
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
      setState(() {
        nb.pages.addAll(pages);
        _pageIndex = nb.pages.length - pages.length;
        _selection = <String>{};
        _rev++;
      });
      await widget.store.save(nb);
      await _loadBackground();
      _snack('${pages.length} ${tr('pages')}');
    } catch (_) {
      _snack(tr('import_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    _snack(tr('exporting'));
    try {
      final bytes = await PdfService.exportPdf(
        notebook: nb,
        store: widget.store,
        colors: _colors,
      );
      final file = await Transfer.writeTemp('$_safeTitle.pdf', bytes);
      await Transfer.shareFile(file, mime: 'application/pdf');
    } catch (error) {
      _snack('${tr('export_failed')}: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPng() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await renderPagePng(
        _page,
        colors: _colors,
        background: _background,
        scale: 2,
      );
      final file = await Transfer.writeTemp(
        '${_safeTitle}_${_pageIndex + 1}.png',
        png,
      );
      await Transfer.shareFile(file, mime: 'image/png');
    } catch (error) {
      _snack('${tr('export_failed')}: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareNotebook() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _saveNow();
      final bytes = await Transfer.exportLawh(nb, widget.store);
      final file = await Transfer.writeTemp('$_safeTitle.lawh', bytes);
      await Transfer.shareFile(
        file,
        mime: 'application/zip',
        text: nb.title,
      );
    } catch (error) {
      _snack('${tr('export_failed')}: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _close,
          tooltip: tr('done'),
        ),
        title: InkWell(
          onTap: _rename,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    nb.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.edit_outlined, size: 15, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: tr('undo'),
            onPressed: _canUndo ? _undoAction : null,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: tr('redo'),
            onPressed: _canRedo ? _redoAction : null,
            icon: const Icon(Icons.redo),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              switch (value) {
                case 'paper':
                  _pickPaper();
                  break;
                case 'add':
                  _addPage();
                  break;
                case 'delete_page':
                  _deletePage();
                  break;
                case 'clear':
                  _clearPage();
                  break;
                case 'import':
                  _importPdf();
                  break;
                case 'pdf':
                  _exportPdf();
                  break;
                case 'png':
                  _exportPng();
                  break;
                case 'share':
                  _shareNotebook();
                  break;
                case 'rename':
                  _rename();
                  break;
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'paper',
                child: _menuRow(Icons.texture, tr('paper')),
              ),
              PopupMenuItem(
                value: 'add',
                child: _menuRow(Icons.add, tr('add_page')),
              ),
              PopupMenuItem(
                value: 'delete_page',
                child: _menuRow(Icons.delete_outline, tr('delete_page')),
              ),
              PopupMenuItem(
                value: 'clear',
                child: _menuRow(Icons.layers_clear_outlined, tr('clear_page')),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'import',
                child: _menuRow(Icons.picture_as_pdf_outlined, tr('import_pdf')),
              ),
              PopupMenuItem(
                value: 'pdf',
                child: _menuRow(Icons.ios_share, tr('export_pdf')),
              ),
              PopupMenuItem(
                value: 'png',
                child: _menuRow(Icons.image_outlined, tr('export_png')),
              ),
              PopupMenuItem(
                value: 'share',
                child: _menuRow(Icons.share_outlined, tr('share_note')),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'rename',
                child: _menuRow(Icons.drive_file_rename_outline, tr('rename')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _canvasArea()),
          _pageBar(),
          _optionsBar(),
          _toolDock(),
        ],
      ),
    );
  }

  Widget _menuRow(IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Text(label),
      ],
    );
  }

  Widget _canvasArea() {
    final page = _page;
    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = math.min(
              constraints.maxWidth / page.width,
              constraints.maxHeight / page.height,
            ) *
            0.97;
        return ClipRect(
          child: GestureDetector(
            onScaleStart: (details) {
              _zoomStart = _zoom;
              _panStart = _pan;
              _focalStart = details.localFocalPoint;
            },
            onScaleUpdate: (details) {
              if (details.pointerCount < 2) return;
              setState(() {
                _zoom = (_zoomStart * details.scale).clamp(1.0, 6.0);
                _pan = _panStart + (details.localFocalPoint - _focalStart);
              });
            },
            onScaleEnd: (_) {
              if (_zoom <= 1.02) {
                setState(() {
                  _zoom = 1;
                  _pan = Offset.zero;
                });
              }
            },
            child: Stack(
              children: [
                Center(
                  child: Transform.translate(
                    offset: _pan,
                    child: Transform.scale(
                      scale: _zoom,
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: SizedBox(
                          width: page.width * fit,
                          height: page.height * fit,
                          child: PageCanvas(
                            page: page,
                            scale: fit,
                            colors: _colors,
                            tool: _tool,
                            revision: _rev,
                            background: _background,
                            selected: _selection,
                            onBeforeEdit: _beforeEdit,
                            onChanged: _changed,
                            onSelectionChanged: (ids) =>
                                setState(() => _selection = ids),
                            onEditText: _editText,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_zoom > 1.02)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      shape: const CircleBorder(),
                      child: IconButton(
                        icon: const Icon(Icons.zoom_out_map),
                        tooltip: '1:1',
                        onPressed: () => setState(() {
                          _zoom = 1;
                          _pan = Offset.zero;
                        }),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _pageBar() {
    final scheme = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      color: scheme.surface,
      child: Row(
        children: [
          IconButton(
            onPressed: _pageIndex > 0 ? () => _goTo(_pageIndex - 1) : null,
            icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left),
            tooltip: tr('page'),
          ),
          Text(
            '${_pageIndex + 1} / ${nb.pages.length}',
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          IconButton(
            onPressed: _pageIndex < nb.pages.length - 1
                ? () => _goTo(_pageIndex + 1)
                : null,
            icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
            tooltip: tr('page'),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _addPage,
            icon: const Icon(Icons.add, size: 18),
            label: Text(tr('add_page')),
          ),
        ],
      ),
    );
  }

  Widget _optionsBar() {
    final scheme = Theme.of(context).colorScheme;
    Widget content;
    switch (_tool.type) {
      case ToolType.pen:
        content = _inkOptions(kPenPalette, kPenWidths);
        break;
      case ToolType.highlighter:
        content = _inkOptions(kHighlighterPalette, kHighlighterWidths);
        break;
      case ToolType.eraser:
        content = Row(
          children: [
            _choiceChip(
              tr('stroke_eraser'),
              _tool.eraser == EraserMode.stroke,
              () => setState(() => _tool.eraser = EraserMode.stroke),
            ),
            const SizedBox(width: 8),
            _choiceChip(
              tr('area_eraser'),
              _tool.eraser == EraserMode.area,
              () => setState(() => _tool.eraser = EraserMode.area),
            ),
          ],
        );
        break;
      case ToolType.shape:
        content = Row(
          children: [
            for (final kind in ShapeKind.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _shapeChip(kind),
              ),
            const SizedBox(width: 6),
            Expanded(child: _inkOptions(kPenPalette, kPenWidths, compact: true)),
          ],
        );
        break;
      case ToolType.text:
        content = Row(
          children: [
            Icon(Icons.touch_app_outlined, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('add_text'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        );
        break;
      case ToolType.select:
        content = Row(
          children: [
            if (_selection.isEmpty)
              Expanded(
                child: Text(
                  tr('select'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else ...[
              TextButton.icon(
                onPressed: _duplicateSelection,
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: Text(tr('duplicate_selection')),
              ),
              TextButton.icon(
                onPressed: _deleteSelection,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(tr('delete_selection')),
              ),
            ],
          ],
        );
        break;
    }
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Center(child: content),
    );
  }

  Widget _inkOptions(List<int> palette, List<double> widths, {bool compact = false}) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: palette.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, index) {
                final value = palette[index];
                final active = _tool.color == value;
                return GestureDetector(
                  onTap: () => setState(() => _tool.color = value),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(value),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: active
                            ? Theme.of(ctx).colorScheme.primary
                            : Theme.of(ctx).colorScheme.outlineVariant,
                        width: active ? 3 : 1,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        for (final w in widths)
          GestureDetector(
            onTap: () => setState(() => _tool.width = w),
            child: Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.only(left: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _tool.width == w
                    ? Theme.of(context).colorScheme.surfaceContainerHighest
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Container(
                width: math.min(22, 4 + w),
                height: math.min(22, 4 + w),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _choiceChip(String label, bool active, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: active,
      onSelected: (_) => onTap(),
    );
  }

  Widget _shapeChip(ShapeKind kind) {
    final icons = {
      ShapeKind.line: Icons.remove,
      ShapeKind.arrow: Icons.arrow_forward,
      ShapeKind.rect: Icons.crop_square,
      ShapeKind.ellipse: Icons.circle_outlined,
    };
    final active = _tool.shape == kind;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _tool.shape = kind),
      child: Container(
        width: 38,
        height: 34,
        decoration: BoxDecoration(
          color: active ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        child: Icon(
          icons[kind],
          size: 18,
          color: active ? scheme.onPrimary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _toolDock() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.only(
        left: 8,
        right: 8,
        top: 6,
        bottom: 6 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _toolButton(ToolType.pen, Icons.edit, tr('pen')),
          _toolButton(ToolType.highlighter, Icons.brush, tr('highlighter')),
          _toolButton(ToolType.eraser, Icons.auto_fix_normal, tr('eraser')),
          _toolButton(ToolType.text, Icons.text_fields, tr('text')),
          _toolButton(ToolType.shape, Icons.category_outlined, tr('shapes')),
          _toolButton(ToolType.select, Icons.crop_free, tr('select')),
        ],
      ),
    );
  }

  Widget _toolButton(ToolType type, IconData icon, String label) {
    final active = _tool.type == type;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      selected: active,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() {
          _tool.type = type;
          if (type != ToolType.select) _selection = <String>{};
          if (type == ToolType.highlighter &&
              !kHighlighterPalette.contains(_tool.color)) {
            _tool.color = kHighlighterPalette.first;
            _tool.width = kHighlighterWidths[1];
          }
          if (type == ToolType.pen && !kPenPalette.contains(_tool.color)) {
            _tool.color = kPenPalette.first;
            _tool.width = kPenWidths[1];
          }
        }),
        child: Container(
          width: 52,
          height: 46,
          decoration: BoxDecoration(
            color: active ? scheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icon,
            size: 22,
            color: active ? scheme.onPrimary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
