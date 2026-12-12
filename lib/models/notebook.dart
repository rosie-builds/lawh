import 'note_object.dart';

enum PaperStyle { plain, lined, grid, dotted }

/// A4 at 150 dpi, in canvas units.
const double kPageWidth = 1240;
const double kPageHeight = 1754;

class NotePage {
  NotePage({
    required this.id,
    List<NoteObject>? objects,
    this.background,
    this.width = kPageWidth,
    this.height = kPageHeight,
    this.paper = PaperStyle.plain,
  }) : objects = objects ?? <NoteObject>[];

  final String id;
  List<NoteObject> objects;

  /// File name (inside the notebook's media folder) of a PDF page image used
  /// as this page's background, or null for plain paper.
  String? background;

  double width;
  double height;
  PaperStyle paper;

  bool get isEmpty => objects.isEmpty && background == null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'w': width,
        'h': height,
        'paper': paper.index,
        'bg': background,
        'objects': objects.map((o) => o.toJson()).toList(),
      };

  static NotePage fromJson(Map<String, dynamic> json) => NotePage(
        id: json['id'] as String,
        width: (json['w'] as num?)?.toDouble() ?? kPageWidth,
        height: (json['h'] as num?)?.toDouble() ?? kPageHeight,
        paper: PaperStyle.values[(json['paper'] as num?)?.toInt() ?? 0],
        background: json['bg'] as String?,
        objects: ((json['objects'] as List?) ?? const [])
            .map((e) => NoteObject.fromJson((e as Map).cast<String, dynamic>()))
            .whereType<NoteObject>()
            .toList(),
      );

  NotePage copy({bool withObjects = true}) => NotePage(
        id: id,
        width: width,
        height: height,
        paper: paper,
        background: background,
        objects: withObjects
            ? objects.map((o) => o.copy()).toList()
            : <NoteObject>[],
      );
}

class Notebook {
  Notebook({
    required this.id,
    required this.title,
    this.folder,
    DateTime? created,
    DateTime? updated,
    this.pageWidth = kPageWidth,
    this.pageHeight = kPageHeight,
    this.paper = PaperStyle.plain,
    List<NotePage>? pages,
    this.thumbRev = 0,
  })  : created = created ?? DateTime.now(),
        updated = updated ?? DateTime.now(),
        pages = pages ?? [NotePage(id: 'p1')];

  final String id;
  String title;
  String? folder;
  DateTime created;
  DateTime updated;
  double pageWidth;
  double pageHeight;
  PaperStyle paper;
  List<NotePage> pages;

  /// Bumped whenever the thumbnail image is regenerated so the home grid
  /// refreshes its cached image.
  int thumbRev;

  int get pageCount => pages.length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'folder': folder,
        'created': created.toIso8601String(),
        'updated': updated.toIso8601String(),
        'pw': pageWidth,
        'ph': pageHeight,
        'paper': paper.index,
        'thumbRev': thumbRev,
        'pages': pages.map((p) => p.toJson()).toList(),
      };

  static Notebook fromJson(Map<String, dynamic> json) => Notebook(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? '',
        folder: json['folder'] as String?,
        created: DateTime.tryParse((json['created'] as String?) ?? '') ?? DateTime.now(),
        updated: DateTime.tryParse((json['updated'] as String?) ?? '') ?? DateTime.now(),
        pageWidth: (json['pw'] as num?)?.toDouble() ?? kPageWidth,
        pageHeight: (json['ph'] as num?)?.toDouble() ?? kPageHeight,
        paper: PaperStyle.values[(json['paper'] as num?)?.toInt() ?? 0],
        thumbRev: (json['thumbRev'] as num?)?.toInt() ?? 0,
        pages: ((json['pages'] as List?) ?? const [])
            .map((e) => NotePage.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );

  Notebook duplicate() {
    final now = DateTime.now();
    return Notebook(
      id: newNotebookId(),
      title: title,
      folder: folder,
      created: now,
      updated: now,
      pageWidth: pageWidth,
      pageHeight: pageHeight,
      paper: paper,
      pages: pages.map((p) => p.copy()).toList(),
    );
  }
}

int _pageCounter = 0;
String newPageId() {
  _pageCounter++;
  return 'p${DateTime.now().millisecondsSinceEpoch}_$_pageCounter';
}

int _nbCounter = 0;
String newNotebookId() {
  _nbCounter++;
  return 'nb${DateTime.now().millisecondsSinceEpoch}_$_nbCounter';
}
