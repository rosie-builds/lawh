import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'tool.dart';

int _nextId = 0;
String newObjectId() {
  _nextId++;
  return 'o${DateTime.now().microsecondsSinceEpoch}_$_nextId';
}

/// Detect the writing direction of a text so Arabic and English both render
/// the way the writer expects.
TextDirection directionOfText(String text) {
  for (final rune in text.runes) {
    if ((rune >= 0x0590 && rune <= 0x08FF) ||
        (rune >= 0xFB50 && rune <= 0xFDFF) ||
        (rune >= 0xFE70 && rune <= 0xFEFF)) {
      return TextDirection.rtl;
    }
    if ((rune >= 0x0041 && rune <= 0x005A) ||
        (rune >= 0x0061 && rune <= 0x007A)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.rtl;
}

abstract class NoteObject {
  NoteObject(this.id);

  final String id;

  String get type;

  Rect get bounds;

  Map<String, dynamic> toJson();

  NoteObject copy();

  void translate(Offset delta);

  /// Rescale this object so that its bounding box moves from [from] to [to].
  void transform(Rect from, Rect to);

  bool hitTest(Offset point, double tolerance);

  static NoteObject? fromJson(Map<String, dynamic> json) {
    switch (json['t']) {
      case 'stroke':
        return StrokeObject.fromJson(json);
      case 'text':
        return TextObject.fromJson(json);
      case 'shape':
        return ShapeObject.fromJson(json);
    }
    return null;
  }
}

class StrokeObject extends NoteObject {
  StrokeObject(
    super.id, {
    required this.points,
    required this.width,
    required this.color,
    this.highlighter = false,
  });

  List<Offset> points;
  double width;
  int color;
  bool highlighter;

  @override
  String get type => 'stroke';

  @override
  Rect get bounds {
    if (points.isEmpty) return Rect.zero;
    double minX = points.first.dx, maxX = points.first.dx;
    double minY = points.first.dy, maxY = points.first.dy;
    for (final p in points) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    final pad = width / 2;
    return Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);
  }

  @override
  Map<String, dynamic> toJson() => {
        't': 'stroke',
        'id': id,
        'w': width,
        'c': color,
        'h': highlighter,
        'p': points.expand((p) => [p.dx, p.dy]).toList(),
      };

  static StrokeObject fromJson(Map<String, dynamic> json) {
    final raw = (json['p'] as List).cast<num>();
    final pts = <Offset>[];
    for (var i = 0; i + 1 < raw.length; i += 2) {
      pts.add(Offset(raw[i].toDouble(), raw[i + 1].toDouble()));
    }
    return StrokeObject(
      json['id'] as String,
      points: pts,
      width: (json['w'] as num).toDouble(),
      color: (json['c'] as num).toInt(),
      highlighter: json['h'] == true,
    );
  }

  @override
  NoteObject copy() => StrokeObject(
        id,
        points: List<Offset>.from(points),
        width: width,
        color: color,
        highlighter: highlighter,
      );

  @override
  void translate(Offset delta) {
    for (var i = 0; i < points.length; i++) {
      points[i] = points[i] + delta;
    }
  }

  @override
  void transform(Rect from, Rect to) {
    final sx = from.width.abs() < 0.001 ? 1.0 : to.width / from.width;
    final sy = from.height.abs() < 0.001 ? 1.0 : to.height / from.height;
    for (var i = 0; i < points.length; i++) {
      points[i] = Offset(
        to.left + (points[i].dx - from.left) * sx,
        to.top + (points[i].dy - from.top) * sy,
      );
    }
    width = (width * ((sx.abs() + sy.abs()) / 2)).clamp(0.5, 200.0);
  }

  @override
  bool hitTest(Offset point, double tolerance) {
    final reach = tolerance + width / 2 + 2;
    if (!bounds.inflate(reach).contains(point)) return false;
    if (points.length == 1) return (points.first - point).distance <= reach;
    for (var i = 0; i < points.length - 1; i++) {
      if (_distanceToSegment(point, points[i], points[i + 1]) <= reach) {
        return true;
      }
    }
    return false;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
    t = t.clamp(0.0, 1.0);
    final proj = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
    return (p - proj).distance;
  }
}

class TextObject extends NoteObject {
  TextObject(
    super.id, {
    required this.pos,
    required this.width,
    required this.text,
    this.fontSize = 34,
    this.color = 0xFF241D16,
    this.align = TextAlign.right,
  });

  Offset pos;
  double width;
  String text;
  double fontSize;
  int color;
  TextAlign align;

  @override
  String get type => 'text';

  TextPainter buildPainter() {
    final tp = TextPainter(
      text: TextSpan(
        text: text.isEmpty ? ' ' : text,
        style: TextStyle(
          fontSize: fontSize,
          color: Color(color),
          height: 1.35,
          fontFamily: 'Amiri',
        ),
      ),
      textDirection: directionOfText(text),
      textAlign: align,
    )..layout(maxWidth: width);
    return tp;
  }

  double get height => buildPainter().height;

  @override
  Rect get bounds => Rect.fromLTWH(pos.dx, pos.dy, width, math.max(height, fontSize));

  @override
  Map<String, dynamic> toJson() => {
        't': 'text',
        'id': id,
        'x': pos.dx,
        'y': pos.dy,
        'w': width,
        's': fontSize,
        'c': color,
        'a': align.index,
        'txt': text,
      };

  static TextObject fromJson(Map<String, dynamic> json) => TextObject(
        json['id'] as String,
        pos: Offset((json['x'] as num).toDouble(), (json['y'] as num).toDouble()),
        width: (json['w'] as num).toDouble(),
        text: (json['txt'] as String?) ?? '',
        fontSize: (json['s'] as num).toDouble(),
        color: (json['c'] as num).toInt(),
        align: TextAlign.values[(json['a'] as num?)?.toInt() ?? 1],
      );

  @override
  NoteObject copy() => TextObject(
        id,
        pos: pos,
        width: width,
        text: text,
        fontSize: fontSize,
        color: color,
        align: align,
      );

  @override
  void translate(Offset delta) => pos += delta;

  @override
  void transform(Rect from, Rect to) {
    final sx = from.width.abs() < 0.001 ? 1.0 : to.width / from.width;
    final sy = from.height.abs() < 0.001 ? 1.0 : to.height / from.height;
    pos = Offset(
      to.left + (pos.dx - from.left) * sx,
      to.top + (pos.dy - from.top) * sy,
    );
    width = (width * sx).clamp(60.0, 4000.0);
    fontSize = (fontSize * sy).clamp(8.0, 240.0);
  }

  @override
  bool hitTest(Offset point, double tolerance) =>
      bounds.inflate(tolerance).contains(point);
}

class ShapeObject extends NoteObject {
  ShapeObject(
    super.id, {
    required this.kind,
    required this.p1,
    required this.p2,
    required this.width,
    required this.color,
  });

  ShapeKind kind;
  Offset p1;
  Offset p2;
  double width;
  int color;

  @override
  String get type => 'shape';

  @override
  Rect get bounds => Rect.fromPoints(p1, p2).inflate(width / 2 + 2);

  @override
  Map<String, dynamic> toJson() => {
        't': 'shape',
        'id': id,
        'k': kind.index,
        'x1': p1.dx,
        'y1': p1.dy,
        'x2': p2.dx,
        'y2': p2.dy,
        'w': width,
        'c': color,
      };

  static ShapeObject fromJson(Map<String, dynamic> json) => ShapeObject(
        json['id'] as String,
        kind: ShapeKind.values[(json['k'] as num).toInt()],
        p1: Offset((json['x1'] as num).toDouble(), (json['y1'] as num).toDouble()),
        p2: Offset((json['x2'] as num).toDouble(), (json['y2'] as num).toDouble()),
        width: (json['w'] as num).toDouble(),
        color: (json['c'] as num).toInt(),
      );

  @override
  NoteObject copy() => ShapeObject(
        id,
        kind: kind,
        p1: p1,
        p2: p2,
        width: width,
        color: color,
      );

  @override
  void translate(Offset delta) {
    p1 += delta;
    p2 += delta;
  }

  @override
  void transform(Rect from, Rect to) {
    final sx = from.width.abs() < 0.001 ? 1.0 : to.width / from.width;
    final sy = from.height.abs() < 0.001 ? 1.0 : to.height / from.height;
    p1 = Offset(to.left + (p1.dx - from.left) * sx, to.top + (p1.dy - from.top) * sy);
    p2 = Offset(to.left + (p2.dx - from.left) * sx, to.top + (p2.dy - from.top) * sy);
    width = (width * ((sx.abs() + sy.abs()) / 2)).clamp(0.5, 60.0);
  }

  @override
  bool hitTest(Offset point, double tolerance) {
    final tol = tolerance + width / 2 + 4;
    final r = Rect.fromPoints(p1, p2);
    switch (kind) {
      case ShapeKind.line:
      case ShapeKind.arrow:
        return StrokeObject._distanceToSegment(point, p1, p2) <= tol;
      case ShapeKind.rect:
        final outer = r.inflate(tol);
        final inner = r.deflate(tol);
        return outer.contains(point) && !inner.contains(point);
      case ShapeKind.ellipse:
        final cx = r.center.dx, cy = r.center.dy;
        final rx = math.max(r.width / 2, 1.0), ry = math.max(r.height / 2, 1.0);
        final dx = (point.dx - cx) / rx, dy = (point.dy - cy) / ry;
        final d = dx * dx + dy * dy;
        final outer = 1 + tol / math.min(rx, ry);
        final inner = 1 - tol / math.min(rx, ry);
        return d <= outer * outer && d >= inner * inner;
    }
  }
}
