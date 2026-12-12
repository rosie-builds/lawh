enum ToolType { pen, highlighter, eraser, text, shape, select }

enum EraserMode { stroke, area }

enum ShapeKind { line, arrow, rect, ellipse }

const List<int> kPenPalette = [
  0xFF241D16, // ink
  0xFF1F4E9C, // blue
  0xFFB23B2E, // red
  0xFF2E7D5B, // green
  0xFFC2703D, // terracotta
  0xFF6B4C9A, // purple
  0xFF000000, // black
  0xFFFFFFFF, // white
];

const List<int> kHighlighterPalette = [
  0xFFFFE066,
  0xFF9BE38A,
  0xFF8FD3F4,
  0xFFFFB4A2,
  0xFFD8B4F8,
];

class ToolSettings {
  ToolSettings({
    this.type = ToolType.pen,
    this.color = 0xFF241D16,
    this.width = 4.0,
    this.eraser = EraserMode.stroke,
    this.shape = ShapeKind.line,
  });

  ToolType type;
  int color;
  double width;
  EraserMode eraser;
  ShapeKind shape;

  bool get isDrawing =>
      type == ToolType.pen ||
      type == ToolType.highlighter ||
      type == ToolType.eraser ||
      type == ToolType.shape ||
      type == ToolType.select ||
      type == ToolType.text;

  ToolSettings copy() => ToolSettings(
        type: type,
        color: color,
        width: width,
        eraser: eraser,
        shape: shape,
      );
}

/// Stroke widths offered for the pen.
const List<double> kPenWidths = [2.0, 4.0, 7.0, 12.0];

/// Stroke widths offered for the highlighter.
const List<double> kHighlighterWidths = [18.0, 26.0, 38.0];
