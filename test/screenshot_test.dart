import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawh/app.dart';
import 'package:lawh/data/store.dart';
import 'package:lawh/models/note_object.dart';
import 'package:lawh/models/notebook.dart';
import 'package:lawh/models/tool.dart';
import 'package:lawh/render/renderer.dart';
import 'package:lawh/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

const _shotKey = ValueKey<String>('shot');
final Directory _out = Directory('/tmp/shots');

Future<void> _loadFonts() async {
  for (final entry in <String, List<String>>{
    'Amiri': <String>[
      'assets/fonts/Amiri-Regular.ttf',
      'assets/fonts/Amiri-Bold.ttf',
    ],
    'MaterialIcons': <String>[
      '${Platform.environment['FLUTTER_ROOT'] ?? '/home/sandbox/sdk/flutter'}'
          '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ],
  }.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      // A font this machine does not ship (the icon font lives inside the SDK
      // cache) is skipped instead of failing the whole screenshot test.
      final file = File(path);
      if (!file.existsSync()) {
        // ignore: avoid_print
        print('font not found, skipping: $path');
        continue;
      }
      final bytes = await file.readAsBytes();
      loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}

StrokeObject _stroke(List<Offset> points,
    {double width = 5, int color = 0xFF241D16, bool highlighter = false}) {
  return StrokeObject(newObjectId(),
      points: points, width: width, color: color, highlighter: highlighter);
}

List<Offset> _curve(Offset start, Offset control, Offset end, int n) {
  final pts = <Offset>[];
  for (var i = 0; i <= n; i++) {
    final t = i / n;
    final mt = 1 - t;
    pts.add(Offset(
      mt * mt * start.dx + 2 * mt * t * control.dx + t * t * end.dx,
      mt * mt * start.dy + 2 * mt * t * control.dy + t * t * end.dy,
    ));
  }
  return pts;
}

List<Offset> _arabicLine(double x, double y, double width, double height, int seed) {
  final rnd = math.Random(seed);
  final pts = <Offset>[];
  var cursor = x;
  while (cursor < x + width) {
    final h = height * (0.45 + rnd.nextDouble() * 0.55);
    final w = 18 + rnd.nextDouble() * 26;
    pts.addAll(_curve(
      Offset(cursor, y),
      Offset(cursor + w * 0.5, y - h),
      Offset(cursor + w, y),
      7,
    ));
    cursor += w + 4 + rnd.nextDouble() * 6;
  }
  return pts;
}

void _fillPage(NotePage page, {required bool withText}) {
  final ink = 0xFF241D16;
  final blue = 0xFF1F4E9C;
  // A handwritten title line in ink.
  page.objects.add(_stroke(_arabicLine(150, 210, 700, 70, 3), width: 6));
  // Body lines.
  page.objects.add(_stroke(_arabicLine(150, 340, 900, 46, 7), width: 4.6, color: blue));
  page.objects.add(_stroke(_arabicLine(150, 420, 860, 44, 11), width: 4.6, color: blue));
  page.objects.add(_stroke(_arabicLine(150, 500, 900, 48, 17), width: 4.6, color: blue));
  // Highlighter band.
  page.objects.add(_stroke(
    _curve(const Offset(150, 350), const Offset(500, 330), const Offset(940, 352), 12),
    width: 30,
    color: 0xFFFFE066,
    highlighter: true,
  ));
  // A quick diagram: box and arrow.
  page.objects.add(ShapeObject(newObjectId(),
      kind: ShapeKind.rect,
      p1: const Offset(180, 720),
      p2: const Offset(470, 900),
      width: 4,
      color: ink));
  page.objects.add(ShapeObject(newObjectId(),
      kind: ShapeKind.arrow,
      p1: const Offset(480, 810),
      p2: const Offset(700, 810),
      width: 4,
      color: 0xFFB23B2E));
  page.objects.add(ShapeObject(newObjectId(),
      kind: ShapeKind.ellipse,
      p1: const Offset(720, 730),
      p2: const Offset(960, 890),
      width: 4,
      color: 0xFF2E7D5B));
  if (withText) {
    page.objects.add(TextObject(newObjectId(),
        pos: const Offset(160, 980),
        width: 900,
        text: 'لوح: دفتر ملاحظات عربي — كتابة يدوية، نص، أشكال، و PDF.',
        fontSize: 38,
        color: ink));
    page.objects.add(TextObject(newObjectId(),
        pos: const Offset(160, 1120),
        width: 900,
        text: 'كل حاجة بتتحفظ على الجهاز.',
        fontSize: 34,
        color: 0xFF6E7B52));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
    find.byKey(_shotKey),
  );
  final image = await boundary.toImage(pixelRatio: 3);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  await _out.create(recursive: true);
  await File(p.join(_out.path, '$name.png'))
      .writeAsBytes(data!.buffer.asUint8List());
  image.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app renders home, editor, selection and dark mode',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettings.persist = false;
    debugPrint('STEP fonts');
    await tester.runAsync(_loadFonts);
    debugPrint('STEP settings');
    await AppSettings.load();
    await AppSettings.instance.setArabic(true);
    await AppSettings.instance.setThemeMode(ThemeMode.light);

    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final Store store = (await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('lawh_shots');
      final store = Store(Directory(p.join(root.path, 'lawh')));
      await store.init();

      final first = await store.create(
        title: 'أفكار التطبيق',
        paper: PaperStyle.lined,
      );
      _fillPage(first.pages.first, withText: true);
      first.pages.add(NotePage(id: newPageId(), paper: PaperStyle.lined)
        ..objects.add(_stroke(_arabicLine(150, 260, 800, 60, 21), width: 5)));
      first.pages.add(NotePage(id: newPageId(), paper: PaperStyle.lined));
      await store.save(first);
      await store.saveThumb(
        first,
        await renderPagePng(first.pages.first,
            colors: PaperColors.light, scale: 0.32),
      );
      await store.save(first);

      final second = await store.create(
        title: 'محاضرة الفيزياء',
        paper: PaperStyle.grid,
      );
      _fillPage(second.pages.first, withText: false);
      second.pages.first.paper = PaperStyle.grid;
      await store.save(second);
      await store.saveThumb(
        second,
        await renderPagePng(second.pages.first,
            colors: PaperColors.light, scale: 0.32),
      );
      await store.save(second);

      final third = await store.create(
        title: 'قائمة المهام',
        paper: PaperStyle.dotted,
      );
      third.pages.first.objects.add(
          _stroke(_arabicLine(180, 260, 700, 40, 33), width: 4));
      await store.save(third);
      await store.saveThumb(
        third,
        await renderPagePng(third.pages.first,
            colors: PaperColors.light, scale: 0.32),
      );
      await store.save(third);

      return store;
    }))!;

    debugPrint('STEP pump');
    await tester.pumpWidget(RepaintBoundary(
      key: _shotKey,
      child: LawhApp(store: store),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(
        const Duration(milliseconds: 400)));
    await tester.pump(const Duration(milliseconds: 100));
    debugPrint('STEP pumped');
    await tester.pumpAndSettle();
    await tester.runAsync(() => _shot(tester, '01_home'));

    // Open the first notebook.
    await tester.tap(find.text('أفكار التطبيق').first);
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(
        const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    await tester.runAsync(() => _shot(tester, '02_editor'));

    // Draw a fresh stroke with a finger gesture.
    final canvas = find.byType(CustomPaint).last;
    final rect = tester.getRect(canvas);
    final start = rect.center + const Offset(-60, 240);
    final gesture = await tester.startGesture(start);
    for (var i = 0; i < 24; i++) {
      await gesture.moveBy(Offset(6, math.sin(i / 3) * 6 + 2));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    // Select tool + tap an object to show the selection handles.
    await tester.tap(find.byIcon(Icons.crop_free));
    await tester.pumpAndSettle();
    await tester.tapAt(rect.center + const Offset(0, 200));
    await tester.pumpAndSettle();
    await tester.runAsync(() => _shot(tester, '03_selection'));

    // Dark mode home.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await AppSettings.instance.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(
        const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    await tester.runAsync(() => _shot(tester, '04_home_dark'));

    // Settings screen.
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => _shot(tester, '05_settings'));

    await store.root.parent.delete(recursive: true);
  });
}
