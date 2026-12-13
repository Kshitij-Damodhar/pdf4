import 'dart:io';

import 'store.dart';

const List<int> coverColors = [
  0xFF2196F3, 0xFF26A69A, 0xFF43A047, 0xFF9CCC65, 0xFFFDD835,
  0xFFFF9800, 0xFFF44336, 0xFFEC407A, 0xFF8E24AA, 0xFF3F51B5,
];

class ShelfFolder {
  ShelfFolder(this.id, this.name, this.color);
  final String id;
  String name;
  int color;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};

  factory ShelfFolder.fromJson(Map<String, dynamic> j) => ShelfFolder(
        j['id'] as String,
        j['name'] as String,
        (j['color'] as num).toInt(),
      );
}

class ShelfCollection {
  ShelfCollection(this.id, this.name, {this.expanded = true, List<ShelfFolder>? folders})
      : folders = folders ?? [];
  final String id;
  String name;
  bool expanded;
  final List<ShelfFolder> folders;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'expanded': expanded,
        'folders': [for (final f in folders) f.toJson()],
      };

  factory ShelfCollection.fromJson(Map<String, dynamic> j) => ShelfCollection(
        j['id'] as String,
        j['name'] as String,
        expanded: (j['expanded'] as bool?) ?? true,
        folders: [
          for (final f in (j['folders'] as List? ?? const []))
            ShelfFolder.fromJson(f as Map<String, dynamic>)
        ],
      );
}

class ShelfMeta {
  ShelfMeta({this.folder, required this.cover, this.trashed = false, required this.added});
  String? folder;
  int cover;
  bool trashed;
  int added;

  Map<String, dynamic> toJson() => {
        if (folder != null) 'folder': folder,
        'cover': cover,
        'trashed': trashed,
        'added': added,
      };

  factory ShelfMeta.fromJson(Map<String, dynamic> j) => ShelfMeta(
        folder: j['folder'] as String?,
        cover: (j['cover'] as num).toInt(),
        trashed: (j['trashed'] as bool?) ?? false,
        added: (j['added'] as num?)?.toInt() ?? 0,
      );
}

/// One notebook or PDF shown on the home screen.
class ShelfEntry {
  ShelfEntry(this.kind, this.file, this.meta);
  final String kind; // 'nb' notebook, 'pdf' imported PDF
  final File file;
  final ShelfMeta meta;

  bool get isNotebook => kind == 'nb';
  String get fileName => Store.baseName(file.path);
  String get key => '$kind/$fileName';
  String get title {
    final n = fileName;
    return n.toLowerCase().endsWith('.pdf') ? n.substring(0, n.length - 4) : n;
  }

  DateTime get modified => file.lastModifiedSync();
}

/// Collections, folders and per-item settings (cover colour, trash).
class Shelf {
  final List<ShelfCollection> collections = [];
  final Map<String, ShelfMeta> _meta = {};

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  static int defaultCover(String name) =>
      coverColors[fnv(name) % coverColors.length];

  Future<void> load() async {
    final j = await Store.readJson('shelf.json');
    collections.clear();
    _meta.clear();
    try {
      for (final c in (j['collections'] as List? ?? const [])) {
        collections.add(ShelfCollection.fromJson(c as Map<String, dynamic>));
      }
      final m = j['meta'] as Map<String, dynamic>? ?? {};
      for (final e in m.entries) {
        _meta[e.key] = ShelfMeta.fromJson(e.value as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  Future<void> save() => Store.writeJson('shelf.json', {
        'collections': [for (final c in collections) c.toJson()],
        'meta': {for (final e in _meta.entries) e.key: e.value.toJson()},
      });

  /// Every PDF and notebook currently stored in the app.
  Future<List<ShelfEntry>> scan() async {
    final out = <ShelfEntry>[];
    for (final (kind, dir) in [
      ('pdf', await Store.library()),
      ('nb', await Store.notebooks()),
    ]) {
      await for (final e in dir.list()) {
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          final key = '$kind/${Store.baseName(e.path)}';
          final meta = _meta.putIfAbsent(
            key,
            () => ShelfMeta(
              cover: defaultCover(Store.baseName(e.path)),
              added: e.lastModifiedSync().millisecondsSinceEpoch,
            ),
          );
          out.add(ShelfEntry(kind, e, meta));
        }
      }
    }
    return out;
  }

  ShelfFolder? folderById(String? id) {
    if (id == null) return null;
    for (final c in collections) {
      for (final f in c.folders) {
        if (f.id == id) return f;
      }
    }
    return null;
  }

  Future<ShelfCollection> addCollection(String name) async {
    final c = ShelfCollection(newId(), name);
    collections.add(c);
    await save();
    return c;
  }

  Future<ShelfFolder> addFolder(ShelfCollection c, String name, int color) async {
    final f = ShelfFolder(newId(), name, color);
    c.folders.add(f);
    c.expanded = true;
    await save();
    return f;
  }

  Future<void> deleteCollection(ShelfCollection c) async {
    for (final f in c.folders) {
      _unfile(f.id);
    }
    collections.remove(c);
    await save();
  }

  Future<void> deleteFolder(ShelfCollection c, ShelfFolder f) async {
    _unfile(f.id);
    c.folders.remove(f);
    await save();
  }

  void _unfile(String folderId) {
    for (final m in _meta.values) {
      if (m.folder == folderId) m.folder = null;
    }
  }

  Future<void> moveTo(ShelfEntry e, String? folderId) async {
    e.meta.folder = folderId;
    await save();
  }

  Future<void> setCover(ShelfEntry e, int color) async {
    e.meta.cover = color;
    await save();
  }

  Future<void> trash(ShelfEntry e, bool value) async {
    e.meta.trashed = value;
    await save();
  }

  /// Notebook was renamed: keep its cover/folder under the new file name.
  Future<void> renamed(ShelfEntry old, String newFileName) async {
    final m = _meta.remove(old.key);
    if (m != null) _meta['${old.kind}/$newFileName'] = m;
    await save();
  }

  Future<void> deleteForever(ShelfEntry e) async {
    try {
      if (e.isNotebook) await Store.deleteNotes(e.file.path);
      await e.file.delete();
    } catch (_) {}
    _meta.remove(e.key);
    await save();
  }

  /// Sets cover/folder for something just created.
  Future<void> register(String kind, String path, {String? folder, int? cover}) async {
    final name = Store.baseName(path);
    _meta['$kind/$name'] = ShelfMeta(
      folder: folder,
      cover: cover ?? defaultCover(name),
      added: DateTime.now().millisecondsSinceEpoch,
    );
    await save();
  }
}
