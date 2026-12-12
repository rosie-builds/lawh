import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lawh/data/store.dart';
import 'package:lawh/models/note_object.dart';
import 'package:lawh/models/notebook.dart';
import 'package:lawh/models/tool.dart';
import 'package:lawh/render/renderer.dart';
import 'package:lawh/services/pdf_service.dart';
import 'package:lawh/services/transfer.dart';
import 'package:path/path.dart' as p;

StrokeObject inkSample() {
  final points = <Offset>[];
  for (var i = 0; i < 60; i++) {
    final t = i / 59;
    points.add(Offset(200 + t * 700, 400 + math.sin(t * math.pi * 2) * 120));
  }
  return StrokeObject('s1',
      points: points, width: 5, color: 0xFF241D16, highlighter: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('objects survive a JSON round trip', () {
    final objects = <NoteObject>[
      inkSample(),
      TextObject('t1',
          pos: const Offset(120, 200),
          width: 800,
          text: 'مرحبا بالعالم Lawh',
          fontSize: 40),
      ShapeObject('sh1',
          kind: ShapeKind.arrow,
          p1: const Offset(100, 100),
          p2: const Offset(400, 300),
          width: 4,
          color: 0xFFB23B2E),
    ];
    for (final object in objects) {
      final restored = NoteObject.fromJson(object.toJson())!;
      expect(restored.type, object.type);
      expect(restored.id, object.id);
      expect(restored.bounds.left, closeTo(object.bounds.left, 0.01));
      expect(restored.bounds.width, closeTo(object.bounds.width, 0.01));
    }
  });

  test('stroke scaling moves and resizes geometry', () {
    final stroke = inkSample();
    final before = stroke.bounds;
    stroke.transform(before, Rect.fromLTWH(0, 0, before.width * 2, before.height));
    final after = stroke.bounds;
    expect(after.width, closeTo(before.width * 2, 8));
    expect(after.left, closeTo(0, 8));
  });

  test('eraser hit testing finds a stroke on its path only', () {
    final stroke = inkSample();
    expect(stroke.hitTest(stroke.points[10], 4), isTrue);
    expect(stroke.hitTest(const Offset(1200, 1600), 4), isFalse);
  });

  test('arabic and latin text resolve their own direction', () {
    expect(directionOfText('لوح'), TextDirection.rtl);
    expect(directionOfText('Lawh'), TextDirection.ltr);
  });

  test('store creates, saves, reloads and deletes notebooks', () async {
    final dir = await Directory.systemTemp.createTemp('lawh_store');
    final store = Store(Directory(p.join(dir.path, 'lawh')));
    await store.init();

    final nb = await store.create(title: 'دفتر الاختبار', paper: PaperStyle.grid);
    nb.pages.first.objects.add(inkSample());
    await store.save(nb);

    final reopened = Store(Directory(p.join(dir.path, 'lawh')));
    await reopened.init();
    expect(reopened.notebooks.length, 1);
    expect(reopened.notebooks.first.title, 'دفتر الاختبار');
    expect(reopened.notebooks.first.pages.first.objects.length, 1);
    expect(reopened.notebooks.first.paper, PaperStyle.grid);

    await reopened.delete(reopened.notebooks.first);
    expect(reopened.notebooks, isEmpty);
    await dir.delete(recursive: true);
  });

  test('page renders to a PNG and exports a real PDF', () async {
    final dir = await Directory.systemTemp.createTemp('lawh_export');
    final store = Store(Directory(p.join(dir.path, 'lawh')));
    await store.init();
    final nb = await store.create(title: 'Export');
    final page = nb.pages.first;
    page.paper = PaperStyle.lined;
    page.objects.add(inkSample());
    page.objects.add(TextObject('t1',
        pos: const Offset(160, 250),
        width: 900,
        text: 'لوح — دفتر ملاحظات',
        fontSize: 44));

    final png = await renderPagePng(page, colors: PaperColors.light, scale: 1.5);
    expect(png.length, greaterThan(5000));
    final out = Directory('/tmp/lawh_test_out');
    await out.create(recursive: true);
    await File(p.join(out.path, 'page.png')).writeAsBytes(png);

    final pdf = await PdfService.exportPdf(notebook: nb, store: store);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(pdf.length, greaterThan(10000));
    await File(p.join(out.path, 'note.pdf')).writeAsBytes(pdf);

    final thumb = await renderPagePng(page, colors: PaperColors.light, scale: 0.3);
    await store.saveThumb(nb, thumb);
    expect(await store.thumbFile(nb.id).exists(), isTrue);

    await dir.delete(recursive: true);
  });

  test('.lawh export and import round trips a notebook with media', () async {
    final dir = await Directory.systemTemp.createTemp('lawh_lawh');
    final store = Store(Directory(p.join(dir.path, 'lawh')));
    await store.init();
    final nb = await store.create(title: 'Shared');
    nb.pages.first.objects.add(inkSample());
    final media = await store.writeMedia(
      nb.id,
      'pdf_1.png',
      Uint8List.fromList(List<int>.generate(64, (i) => i)),
    );
    nb.pages.add(NotePage(id: 'p2', background: media));
    await store.save(nb);

    final bytes = await Transfer.exportLawh(nb, store);
    expect(bytes.length, greaterThan(100));

    final imported = await Transfer.importLawh(bytes, store);
    expect(imported.id, isNot(nb.id));
    expect(imported.title, 'Shared');
    expect(imported.pages.length, 2);
    expect(imported.pages.first.objects.length, 1);
    expect(imported.pages[1].background, 'pdf_1.png');
    expect(await store.mediaFile(imported.id, 'pdf_1.png').exists(), isTrue);
    await dir.delete(recursive: true);
  });
}
