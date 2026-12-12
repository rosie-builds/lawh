import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/store.dart';
import '../models/notebook.dart';
import '../render/renderer.dart';

/// PDF import (pages become backgrounds you can write on) and export.
class PdfService {
  static const double _pdfDpi = 150;

  /// Rasterises the pages of [bytes] and stores them as page backgrounds.
  static Future<List<NotePage>> importPdfPages({
    required Uint8List bytes,
    required Store store,
    required String notebookId,
    int maxPages = 60,
    void Function(int done)? onProgress,
  }) async {
    final pages = <NotePage>[];
    final stream = Printing.raster(bytes, dpi: _pdfDpi);
    await for (final raster in stream) {
      final png = await raster.toPng();
      final name =
          'pdf_${DateTime.now().microsecondsSinceEpoch}_${pages.length}.png';
      await store.writeMedia(notebookId, name, png);
      final ratio = raster.height / raster.width;
      pages.add(NotePage(
        id: newPageId(),
        width: kPageWidth,
        height: (kPageWidth * ratio).roundToDouble(),
        background: name,
        paper: PaperStyle.plain,
      ));
      onProgress?.call(pages.length);
      if (pages.length >= maxPages) break;
    }
    return pages;
  }

  /// Renders every page (background + ink) into a PDF document.
  static Future<Uint8List> exportPdf({
    required Notebook notebook,
    required Store store,
    PaperColors colors = PaperColors.light,
    double rasterScale = 1.6,
  }) async {
    final doc = pw.Document();
    for (final page in notebook.pages) {
      ui.Image? background;
      final bgName = page.background;
      if (bgName != null) {
        final file = store.mediaFile(notebook.id, bgName);
        if (await file.exists()) {
          background = await decodeUiImage(await file.readAsBytes());
        }
      }
      final png = await renderPagePng(
        page,
        colors: colors,
        background: background,
        scale: rasterScale,
      );
      background?.dispose();
      final image = pw.MemoryImage(png);
      final format = PdfPageFormat(
        page.width * PdfPageFormat.inch / _pdfDpi,
        page.height * PdfPageFormat.inch / _pdfDpi,
      );
      doc.addPage(pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Image(image, fit: pw.BoxFit.fill),
      ));
    }
    return doc.save();
  }
}
