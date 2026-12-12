import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Color, CustomPainter, Listenable;

import '../models/note_object.dart';
import '../models/notebook.dart';
import '../models/tool.dart';

class PaperColors {
  const PaperColors({required this.paper, required this.rule, required this.ink});

  final Color paper;
  final Color rule;
  final Color ink;

  static const light = PaperColors(
    paper: Color(0xFFFCF8EE),
    rule: Color(0x2E6E7B52),
    ink: Color(0xFF241D16),
  );

  static const dark = PaperColors(
    paper: Color(0xFF1E1B17),
    rule: Color(0x33B9AE93),
    ink: Color(0xFFEDE6D8),
  );

  static PaperColors of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// Smooth path through the sampled points of a stroke.
Path strokePath(List<Offset> pts) {
  final path = Path();
  if (pts.isEmpty) return path;
  if (pts.length == 1) {
    final p0 = pts.first;
    return path..addOval(Rect.fromCircle(center: p0, radius: 0.6));
  }
  path.moveTo(pts.first.dx, pts.first.dy);
  if (pts.length == 2) {
    path.lineTo(pts[1].dx, pts[1].dy);
    return path;
  }
  for (var i = 1; i < pts.length - 1; i++) {
    final c = pts[i];
    final next = pts[i + 1];
    final mid = Offset((c.dx + next.dx) / 2, (c.dy + next.dy) / 2);
    path.quadraticBezierTo(c.dx, c.dy, mid.dx, mid.dy);
  }
  path.lineTo(pts.last.dx, pts.last.dy);
  return path;
}

void paintPaper(Canvas canvas, NotePage page, PaperColors colors) {
  final rect = Rect.fromLTWH(0, 0, page.width, page.height);
  canvas.drawRect(rect, Paint()..color = colors.paper);

  final line = Paint()
    ..color = colors.rule
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke;

  switch (page.paper) {
    case PaperStyle.plain:
      break;
    case PaperStyle.lined:
      const gap = 64.0;
      for (var y = 128.0; y < page.height; y += gap) {
        canvas.drawLine(Offset(40, y), Offset(page.width - 40, y), line);
      }
      break;
    case PaperStyle.grid:
      const gap = 64.0;
      for (var y = 64.0; y < page.height; y += gap) {
        canvas.drawLine(Offset(32, y), Offset(page.width - 32, y), line);
      }
      for (var x = 64.0; x < page.width; x += gap) {
        canvas.drawLine(Offset(x, 32), Offset(x, page.height - 32), line);
      }
      break;
    case PaperStyle.dotted:
      const gap = 48.0;
      final dot = Paint()..color = colors.rule;
      for (var y = 48.0; y < page.height; y += gap) {
        for (var x = 48.0; x < page.width; x += gap) {
          canvas.drawCircle(Offset(x, y), 2.0, dot);
        }
      }
      break;
  }
}

void paintObject(Canvas canvas, NoteObject object) {
  switch (object) {
    case StrokeObject s:
      if (s.points.isEmpty) return;
      final paint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = s.highlighter ? StrokeCap.square : StrokeCap.round;
      if (s.highlighter) {
        paint.color = Color(s.color).withValues(alpha: 0.34);
      } else {
        paint.color = Color(s.color);
      }
      canvas.drawPath(strokePath(s.points), paint);
      break;
    case TextObject t:
      if (t.text.trim().isEmpty) return;
      t.buildPainter().paint(canvas, t.pos);
      break;
    case ShapeObject sh:
      final paint = Paint()
        ..isAntiAlias = true
        ..color = Color(sh.color)
        ..strokeWidth = sh.width
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final rect = Rect.fromPoints(sh.p1, sh.p2);
      switch (sh.kind) {
        case ShapeKind.line:
          canvas.drawLine(sh.p1, sh.p2, paint);
          break;
        case ShapeKind.arrow:
          canvas.drawLine(sh.p1, sh.p2, paint);
          final angle = math.atan2(sh.p2.dy - sh.p1.dy, sh.p2.dx - sh.p1.dx);
          final len = math.max(18.0, sh.width * 3.2);
          for (final sign in [-1.0, 1.0]) {
            final a = angle + sign * 0.45;
            canvas.drawLine(
              sh.p2,
              Offset(sh.p2.dx - len * math.cos(a), sh.p2.dy - len * math.sin(a)),
              paint,
            );
          }
          break;
        case ShapeKind.rect:
          canvas.drawRect(rect, paint);
          break;
        case ShapeKind.ellipse:
          canvas.drawOval(rect, paint);
          break;
      }
      break;
  }
}

void paintPageContent(
  Canvas canvas,
  NotePage page, {
  required PaperColors colors,
  ui.Image? background,
  List<NoteObject>? objects,
  NoteObject? live,
}) {
  paintPaper(canvas, page, colors);
  if (background != null) {
    final dst = Rect.fromLTWH(0, 0, page.width, page.height);
    canvas.drawImageRect(
      background,
      Rect.fromLTWH(0, 0, background.width.toDouble(), background.height.toDouble()),
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }
  for (final object in objects ?? page.objects) {
    paintObject(canvas, object);
  }
  if (live != null) paintObject(canvas, live);
}

/// Builds a resolution independent picture of the page's objects only; the
/// painter draws the paper and any PDF background underneath it.
ui.Picture buildPagePicture(NotePage page) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (final object in page.objects) {
    paintObject(canvas, object);
  }
  return recorder.endRecording();
}

Future<ui.Image> decodeUiImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

Future<Uint8List> renderPagePng(
  NotePage page, {
  required PaperColors colors,
  ui.Image? background,
  double scale = 2.0,
}) async {
  final width = (page.width * scale).round();
  final height = (page.height * scale).round();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(scale);
  paintPageContent(canvas, page, colors: colors, background: background);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class PagePainter extends CustomPainter {
  PagePainter({
    required this.page,
    required this.scale,
    required this.colors,
    this.background,
    this.picture,
    this.live,
    this.marquee,
    this.selectedBounds,
    this.repaintListenable,
  }) : super(repaint: repaintListenable);

  final NotePage page;
  final double scale;
  final PaperColors colors;
  final ui.Image? background;
  final ui.Picture? picture;
  final NoteObject? Function()? live;
  final Rect? marquee;
  final Rect? selectedBounds;
  final Listenable? repaintListenable;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final pageRect = Rect.fromLTWH(0, 0, page.width, page.height);
    canvas.save();
    canvas.clipRect(pageRect);
    paintPaper(canvas, page, colors);
    if (background != null) {
      canvas.drawImageRect(
        background!,
        Rect.fromLTWH(0, 0, background!.width.toDouble(), background!.height.toDouble()),
        pageRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    if (picture != null) {
      canvas.drawPicture(picture!);
    } else {
      for (final object in page.objects) {
        paintObject(canvas, object);
      }
    }
    final liveObject = live?.call();
    if (liveObject != null) paintObject(canvas, liveObject);
    if (marquee != null) {
      canvas.drawRect(
        marquee!,
        Paint()..color = const Color(0x552E7D5B),
      );
      canvas.drawRect(
        marquee!,
        Paint()
          ..color = const Color(0xFF2E7D5B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / scale,
      );
    }
    canvas.restore();
    canvas.restore();

    if (selectedBounds != null) {
      final r = Rect.fromLTRB(
        selectedBounds!.left * scale,
        selectedBounds!.top * scale,
        selectedBounds!.right * scale,
        selectedBounds!.bottom * scale,
      );
      final stroke = Paint()
        ..color = const Color(0xFFB4653C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      _dashedRect(canvas, r.inflate(6), stroke);
      for (final corner in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
        canvas.drawCircle(corner, 7, Paint()..color = const Color(0xFFFCF8EE));
        canvas.drawCircle(corner, 7, stroke);
        canvas.drawCircle(corner, 3.2, Paint()..color = const Color(0xFFB4653C));
      }
    }
  }

  void _dashedRect(Canvas canvas, Rect rect, Paint paint) {
    const dash = 8.0;
    const gap = 6.0;
    void line(Offset a, Offset b) {
      final total = (b - a).distance;
      if (total == 0) return;
      final dir = (b - a) / total;
      var t = 0.0;
      while (t < total) {
        final end = math.min(t + dash, total);
        canvas.drawLine(a + dir * t, a + dir * end, paint);
        t = end + gap;
      }
    }

    line(rect.topLeft, rect.topRight);
    line(rect.topRight, rect.bottomRight);
    line(rect.bottomRight, rect.bottomLeft);
    line(rect.bottomLeft, rect.topLeft);
  }

  @override
  bool shouldRepaint(covariant PagePainter old) =>
      old.page != page ||
      old.scale != scale ||
      old.picture != picture ||
      old.background != background ||
      old.marquee != marquee ||
      old.selectedBounds != selectedBounds;
}
