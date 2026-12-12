import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/store.dart';
import '../models/notebook.dart';

/// Sharing, saving and the portable `.lawh` notebook file (a zip).
class Transfer {
  static Future<File> writeTemp(String name, Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File(p.join(dir.path, safe));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> shareFile(File file, {String? text, String? mime}) async {
    await SharePlus.instance.share(ShareParams(
      files: <XFile>[XFile(file.path, mimeType: mime)],
      text: text,
    ));
  }

  static Future<Uint8List> exportLawh(Notebook notebook, Store store) async {
    final archive = Archive();
    archive.addFile(
      ArchiveFile.string('notebook.json', jsonEncode(notebook.toJson())),
    );
    final media = store.mediaDir(notebook.id);
    if (await media.exists()) {
      for (final entity in await media.list().toList()) {
        if (entity is! File) continue;
        archive.addFile(ArchiveFile.bytes(
          'media/${p.basename(entity.path)}',
          await entity.readAsBytes(),
        ));
      }
    }
    final thumb = store.thumbFile(notebook.id);
    if (await thumb.exists()) {
      archive.addFile(
        ArchiveFile.bytes('thumb.png', await thumb.readAsBytes()),
      );
    }
    return ZipEncoder().encodeBytes(archive);
  }

  static Future<Notebook> importLawh(Uint8List bytes, Store store) async {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? manifest;
    for (final file in archive.files) {
      if (file.name == 'notebook.json') manifest = file;
    }
    if (manifest == null) {
      throw const FormatException('missing notebook.json');
    }
    final json =
        jsonDecode(utf8.decode(manifest.content as List<int>)) as Map<String, dynamic>;
    final parsed = Notebook.fromJson(json);
    final id = newNotebookId();
    final copy = Notebook(
      id: id,
      title: parsed.title,
      folder: parsed.folder,
      pageWidth: parsed.pageWidth,
      pageHeight: parsed.pageHeight,
      paper: parsed.paper,
      pages: parsed.pages,
    );
    for (final file in archive.files) {
      if (!file.name.startsWith('media/')) continue;
      await store.writeMedia(
        id,
        file.name.substring('media/'.length),
        Uint8List.fromList(file.content as List<int>),
      );
    }
    final thumb = archive.files
        .where((f) => f.name == 'thumb.png')
        .map((f) => Uint8List.fromList(f.content as List<int>))
        .toList();
    await store.save(copy);
    if (thumb.isNotEmpty) await store.saveThumb(copy, thumb.first);
    await store.save(copy);
    return copy;
  }
}
