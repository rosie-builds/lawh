import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../models/note_object.dart';
import '../../models/notebook.dart';
import '../../models/tool.dart';
import '../../render/renderer.dart';

enum _Gesture { none, draw, erase, move, resize, marquee }

/// One page of a notebook, painted and driven by direct touch input.
class PageCanvas extends StatefulWidget {
  const PageCanvas({
    super.key,
    required this.page,
    required this.scale,
    required this.colors,
    required this.tool,
    required this.revision,
    required this.onBeforeEdit,
    required this.onChanged,
    required this.onSelectionChanged,
    required this.onEditText,
    this.background,
    this.selected = const <String>{},
    this.interactive = true,
  });

  final NotePage page;
  final double scale;
  final PaperColors colors;
  final ToolSettings tool;
  final int revision;
  final ui.Image? background;
  final Set<String> selected;
  final bool interactive;
  final VoidCallback onBeforeEdit;
  final VoidCallback onChanged;
  final ValueChanged<Set<String>> onSelectionChanged;
  final void Function(TextObject? existing, Offset at) onEditText;

  @override
  State<PageCanvas> createState() => PageCanvasState();
}

class PageCanvasState extends State<PageCanvas> {
  ui.Picture? _picture;
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);

  NoteObject? _live;
  Rect? _marquee;
  int _pointers = 0;
  _Gesture _gesture = _Gesture.none;
  Offset _lastPagePoint = Offset.zero;
  Rect? _transformFrom;
  List<NoteObject> _transformSource = <NoteObject>[];
  bool _snapshotTaken = false;

  @override
  void initState() {
    super.initState();
    _rebuildPicture();
  }

  @override
  void didUpdateWidget(covariant PageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision ||
        oldWidget.page != widget.page ||
        oldWidget.background != widget.background) {
      _rebuildPicture();
    }
  }

  @override
  void dispose() {
    _picture?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _rebuildPicture() {
    _picture?.dispose();
    _picture = buildPagePicture(widget.page);
  }

  Offset _toPage(Offset local) => local / widget.scale;

  Rect? get _selectionBounds {
    if (widget.selected.isEmpty) return null;
    Rect? box;
    for (final object in widget.page.objects) {
      if (!widget.selected.contains(object.id)) continue;
      box = box == null ? object.bounds : box.expandToInclude(object.bounds);
    }
    return box;
  }

  void _takeSnapshotOnce() {
    if (_snapshotTaken) return;
    _snapshotTaken = true;
    widget.onBeforeEdit();
  }

  void _cancelLive() {
    _live = null;
    _marquee = null;
    _gesture = _Gesture.none;
    _repaint.value++;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.interactive) return;
    _pointers++;
    if (_pointers > 1) {
      // Second finger: this is a zoom, drop whatever was being drawn.
      _cancelLive();
      return;
    }
    final point = _toPage(event.localPosition);
    _lastPagePoint = point;
    _snapshotTaken = false;

    switch (widget.tool.type) {
      case ToolType.pen:
      case ToolType.highlighter:
        _live = StrokeObject(
          newObjectId(),
          points: <Offset>[point],
          width: widget.tool.width,
          color: widget.tool.color,
          highlighter: widget.tool.type == ToolType.highlighter,
        );
        _gesture = _Gesture.draw;
        break;
      case ToolType.shape:
        _live = ShapeObject(
          newObjectId(),
          kind: widget.tool.shape,
          p1: point,
          p2: point,
          width: widget.tool.width,
          color: widget.tool.color,
        );
        _gesture = _Gesture.draw;
        break;
      case ToolType.eraser:
        _gesture = _Gesture.erase;
        _eraseAt(point);
        break;
      case ToolType.text:
        _handleTextTap(point);
        break;
      case ToolType.select:
        _handleSelectDown(point);
        break;
    }
    _repaint.value++;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!widget.interactive) return;
    if (_pointers != 1) return;
    final point = _toPage(event.localPosition);
    switch (_gesture) {
      case _Gesture.draw:
        final live = _live;
        if (live is StrokeObject) {
          final pts = live.points;
          if (pts.isNotEmpty) {
            final last = pts.last;
            if ((point - last).distance < 1.2) return;
          }
          pts.add(point);
        } else if (live is ShapeObject) {
          live.p2 = point;
        }
        break;
      case _Gesture.erase:
        _eraseAt(point);
        break;
      case _Gesture.move:
        final delta = point - _lastPagePoint;
        if (delta == Offset.zero) return;
        _takeSnapshotOnce();
        for (final object in widget.page.objects) {
          if (widget.selected.contains(object.id)) object.translate(delta);
        }
        widget.onChanged();
        break;
      case _Gesture.resize:
        final from = _transformFrom;
        if (from == null) return;
        _takeSnapshotOnce();
        final anchor = _resizeAnchor(from, point);
        final target = Rect.fromPoints(anchor, point);
        if (target.width < 6 || target.height < 6) return;
        for (final source in _transformSource) {
          final fresh = source.copy();
          fresh.transform(from, target);
          final index =
              widget.page.objects.indexWhere((o) => o.id == source.id);
          if (index >= 0) widget.page.objects[index] = fresh;
        }
        widget.onChanged();
        break;
      case _Gesture.marquee:
        _marquee = Rect.fromPoints(_marqueeStart, point);
        break;
      case _Gesture.none:
        return;
    }
    _lastPagePoint = point;
    _repaint.value++;
  }

  Offset _marqueeStart = Offset.zero;

  Offset _resizeAnchor(Rect from, Offset moving) {
    // Anchor the corner diagonally opposite the one being dragged.
    final nearLeft = (moving.dx - from.left).abs() < (moving.dx - from.right).abs();
    final nearTop = (moving.dy - from.top).abs() < (moving.dy - from.bottom).abs();
    return Offset(nearLeft ? from.right : from.left, nearTop ? from.bottom : from.top);
  }

  void _onPointerUp(PointerUpEvent event) {
    if (!widget.interactive) return;
    _pointers = (_pointers - 1).clamp(0, 10);
    if (_pointers > 0) return;
    switch (_gesture) {
      case _Gesture.draw:
        final live = _live;
        if (live is StrokeObject && live.points.isNotEmpty) {
          _takeSnapshotOnce();
          widget.page.objects.add(live);
          widget.onChanged();
        } else if (live is ShapeObject) {
          final rect = Rect.fromPoints(live.p1, live.p2);
          if (rect.width > 4 || rect.height > 4) {
            _takeSnapshotOnce();
            widget.page.objects.add(live);
            widget.onChanged();
          }
        }
        break;
      case _Gesture.marquee:
        final box = _marquee;
        if (box != null && box.width > 4 && box.height > 4) {
          final hits = <String>{};
          for (final object in widget.page.objects) {
            if (object.bounds.overlaps(box)) hits.add(object.id);
          }
          widget.onSelectionChanged(hits);
        }
        break;
      default:
        break;
    }
    _live = null;
    _marquee = null;
    _gesture = _Gesture.none;
    _repaint.value++;
  }

  void _handleTextTap(Offset point) {
    final tolerance = 24 / widget.scale;
    for (final object in widget.page.objects.reversed) {
      if (object is TextObject && object.bounds.inflate(tolerance).contains(point)) {
        widget.onEditText(object, point);
        return;
      }
    }
    widget.onEditText(null, point);
  }

  void _handleSelectDown(Offset point) {
    final tolerance = 26 / widget.scale;
    final box = _selectionBounds;
    if (box != null) {
      for (final corner in [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight]) {
        if ((corner - point).distance <= tolerance) {
          _gesture = _Gesture.resize;
          _transformFrom = box;
          _transformSource = widget.page.objects
              .where((o) => widget.selected.contains(o.id))
              .map((o) => o.copy())
              .toList();
          return;
        }
      }
      if (box.inflate(tolerance).contains(point)) {
        _gesture = _Gesture.move;
        return;
      }
    }
    NoteObject? hit;
    for (final object in widget.page.objects.reversed) {
      if (object.hitTest(point, tolerance)) {
        hit = object;
        break;
      }
    }
    if (hit != null) {
      widget.onSelectionChanged(<String>{hit.id});
      _gesture = _Gesture.move;
    } else {
      widget.onSelectionChanged(<String>{});
      _gesture = _Gesture.marquee;
      _marqueeStart = point;
      _marquee = Rect.fromPoints(point, point);
    }
  }

  void _eraseAt(Offset point) {
    final radius = 22 / widget.scale;
    if (widget.tool.eraser == EraserMode.stroke) {
      for (final object in widget.page.objects.reversed) {
        if (object is StrokeObject && object.hitTest(point, radius)) {
          _takeSnapshotOnce();
          widget.page.objects.remove(object);
          widget.onChanged();
          return;
        }
      }
      return;
    }

    // Area eraser: cut points out of strokes and keep the remaining runs.
    final removals = <NoteObject>[];
    final additions = <StrokeObject>[];
    for (final object in widget.page.objects) {
      if (object is! StrokeObject) continue;
      if (!object.bounds.inflate(radius).contains(point)) continue;
      final runs = <List<Offset>>[];
      var run = <Offset>[];
      var touched = false;
      for (final p in object.points) {
        if ((p - point).distance <= radius) {
          touched = true;
          if (run.length > 1) runs.add(run);
          run = <Offset>[];
        } else {
          run.add(p);
        }
      }
      if (run.length > 1) runs.add(run);
      if (!touched) continue;
      removals.add(object);
      for (final r in runs) {
        additions.add(StrokeObject(
          newObjectId(),
          points: r,
          width: object.width,
          color: object.color,
          highlighter: object.highlighter,
        ));
      }
    }
    if (removals.isEmpty) return;
    _takeSnapshotOnce();
    for (final object in removals) {
      widget.page.objects.remove(object);
    }
    widget.page.objects.addAll(additions);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: (_) {
        _pointers = 0;
        _cancelLive();
      },
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(page.width * widget.scale, page.height * widget.scale),
          painter: PagePainter(
            page: page,
            scale: widget.scale,
            colors: widget.colors,
            background: widget.background,
            picture: _picture,
            live: () => _live,
            marquee: _marquee,
            selectedBounds: _selectionBounds,
            repaintListenable: _repaint,
          ),
        ),
      ),
    );
  }
}
