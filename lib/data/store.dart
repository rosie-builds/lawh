import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/notebook.dart';

/// Filesystem-backed store: one folder per notebook holding notebook.json,
/// a thumbnail and a media folder (PDF page images).
class Store extends ChangeNotifier {
  Store(this.root);

  final Directory root;

  final List<Notebook> notebooks = <Notebook>[];

  static Future<Store> open() async {
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(docs.path, 'lawh'));
    final store = Store(root);
    await store.init();
    return store;
  }

  Directory get notebooksDir => Directory(p.join(root.path, 'notebooks'));

  Directory notebookDir(String id) => Directory(p.join(notebooksDir.path, id));

  Directory mediaDir(String id) =>
      Directory(p.join(notebookDir(id).path, 'media'));

  File notebookFile(String id) =>
      File(p.join(notebookDir(id).path, 'notebook.json'));

  File thumbFile(String id) => File(p.join(notebookDir(id).path, 'thumb.png'));

  File mediaFile(String notebookId, String name) =>
      File(p.join(mediaDir(notebookId).path, name));

  Future<void> init() async {
    await root.create(recursive: true);
    await notebooksDir.create(recursive: true);
    await load();
  }

  Future<void> load() async {
    notebooks.clear();
    if (!await notebooksDir.exists()) return;
    final entries = await notebooksDir.list().toList();
    for (final entry in entries) {
      if (entry is! Directory) continue;
      final file = File(p.join(entry.path, 'notebook.json'));
      if (!await file.exists()) continue;
      try {
        final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        notebooks.add(Notebook.fromJson(json));
      } catch (_) {
        // Skip unreadable notebooks rather than breaking the whole list.
      }
    }
    notebooks.sort((a, b) => b.updated.compareTo(a.updated));
    notifyListeners();
  }

  List<String> get folders {
    final set = <String>{};
    for (final nb in notebooks) {
      final f = nb.folder;
      if (f != null && f.trim().isNotEmpty) set.add(f.trim());
    }
    final list = set.toList()..sort();
    return list;
  }

  Future<Notebook> create({
    required String title,
    String? folder,
    PaperStyle paper = PaperStyle.plain,
  }) async {
    final nb = Notebook(
      id: newNotebookId(),
      title: title.trim().isEmpty ? 'لوح' : title.trim(),
      folder: folder,
      paper: paper,
    );
    for (final page in nb.pages) {
      page.paper = paper;
    }
    notebooks.insert(0, nb);
    await save(nb);
    return nb;
  }

  Future<void> save(Notebook nb) async {
    nb.updated = DateTime.now();
    await notebookDir(nb.id).create(recursive: true);
    await mediaDir(nb.id).create(recursive: true);
    await notebookFile(nb.id).writeAsString(jsonEncode(nb.toJson()));
    notebooks.sort((a, b) => b.updated.compareTo(a.updated));
    notifyListeners();
  }

  Future<void> delete(Notebook nb) async {
    notebooks.removeWhere((n) => n.id == nb.id);
    final dir = notebookDir(nb.id);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    notifyListeners();
  }

  Future<String> writeMedia(String notebookId, String name, Uint8List bytes) async {
    await mediaDir(notebookId).create(recursive: true);
    final file = mediaFile(notebookId, name);
    await file.writeAsBytes(bytes, flush: true);
    return name;
  }

  Future<void> saveThumb(Notebook nb, Uint8List png) async {
    await notebookDir(nb.id).create(recursive: true);
    await thumbFile(nb.id).writeAsBytes(png, flush: true);
    nb.thumbRev++;
  }

  Notebook? byId(String id) {
    for (final nb in notebooks) {
      if (nb.id == id) return nb;
    }
    return null;
  }
}
