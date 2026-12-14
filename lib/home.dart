import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'main.dart' show ReaderPage, showAppThemeDialog;
import 'backup.dart';
import 'notebooks.dart';
import 'shelf.dart';
import 'store.dart';
import 'tools.dart';

/// Home screen: shelf of collections and folders on the left, notebooks and
/// PDFs as cards on the right.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final Shelf _shelf = Shelf();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  List<ShelfEntry> _entries = [];
  bool _loading = true;
  String _view = 'all'; // all | trash | folder:<id>
  bool _grid = true;
  bool _byName = false;
  bool _sidebarOpen = true;
  bool _searching = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    await _shelf.load();
    final list = await _shelf.scan();
    await _shelf.save();
    if (!mounted) return;
    setState(() {
      _entries = list;
      _loading = false;
    });
  }

  String? get _folderId =>
      _view.startsWith('folder:') ? _view.substring(7) : null;

  String get _viewTitle {
    if (_view == 'all') return 'All notes';
    if (_view == 'trash') return 'Trash';
    return _shelf.folderById(_folderId)?.name ?? 'All notes';
  }

  List<ShelfEntry> get _visible {
    var list = _entries.where((e) {
      if (_view == 'trash') return e.meta.trashed;
      if (e.meta.trashed) return false;
      if (_view == 'all') return true;
      return e.meta.folder == _folderId;
    }).toList();
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list.where((e) => e.title.toLowerCase().contains(q)).toList();
    }
    if (_byName) {
      list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else {
      list.sort((a, b) => b.modified.compareTo(a.modified));
    }
    return list;
  }

  // ----- actions -----

  Future<void> _open(String path) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReaderPage(path: path)),
    );
    if (mounted) _reload();
  }

  Future<void> _newNotebook() async {
    final spec = await showNewNotebookDialog(context);
    if (spec == null) return;
    try {
      final path = await createNotebookFile(spec);
      await _shelf.register('nb', path, folder: _folderId, cover: spec.cover);
      if (!mounted) return;
      await _open(path);
    } catch (e) {
      _snack('Could not create it: $e');
    }
  }

  Future<void> _import() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final src = result?.files.single.path;
    if (src == null) return;
    final name = result!.files.single.name;
    final lib = await Store.library();
    final existing = File('${lib.path}/$name');
    String dest;
    if (await existing.exists() &&
        await existing.length() == await File(src).length()) {
      dest = existing.path;
    } else {
      dest = await Store.uniqueLibraryPath(name);
      await File(src).copy(dest);
      await _shelf.register('pdf', dest, folder: _folderId);
    }
    if (!mounted) return;
    await _open(dest);
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<String?> _askName(String title, String initial, {String action = 'OK'}) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<void> _newCollection() async {
    final name = await _askName('New collection', '', action: 'Create');
    if (name == null || name.trim().isEmpty) return;
    await _shelf.addCollection(name.trim());
    setState(() {});
  }

  Future<void> _newFolder([ShelfCollection? into]) async {
    var coll = into;
    if (coll == null) {
      if (_shelf.collections.isEmpty) {
        coll = await _shelf.addCollection('My collection');
      } else if (_shelf.collections.length == 1) {
        coll = _shelf.collections.first;
      } else {
        coll = await showDialog<ShelfCollection>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Put the folder in...'),
            children: [
              for (final c in _shelf.collections)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, c),
                  child: Text(c.name),
                ),
            ],
          ),
        );
      }
    }
    if (coll == null || !mounted) return;
    final name = await _askName('New folder', '', action: 'Create');
    if (name == null || name.trim().isEmpty) return;
    final f = await _shelf.addFolder(coll, name.trim(), coverColors[coll.folders.length % coverColors.length]);
    setState(() => _view = 'folder:${f.id}');
  }

  Future<void> _collectionMenu(ShelfCollection c, String v) async {
    if (v == 'rename') {
      final n = await _askName('Rename collection', c.name, action: 'Rename');
      if (n != null && n.trim().isNotEmpty) {
        c.name = n.trim();
        await _shelf.save();
      }
    } else if (v == 'folder') {
      await _newFolder(c);
    } else if (v == 'delete') {
      await _shelf.deleteCollection(c);
      if (_folderId != null && _shelf.folderById(_folderId) == null) _view = 'all';
    }
    if (mounted) setState(() {});
  }

  Future<void> _folderMenu(ShelfCollection c, ShelfFolder f, String v) async {
    if (v == 'rename') {
      final n = await _askName('Rename folder', f.name, action: 'Rename');
      if (n != null && n.trim().isNotEmpty) {
        f.name = n.trim();
        await _shelf.save();
      }
    } else if (v == 'color') {
      final col = await _pickColor(f.color);
      if (col != null) {
        f.color = col;
        await _shelf.save();
      }
    } else if (v == 'delete') {
      await _shelf.deleteFolder(c, f);
      if (_folderId == f.id) _view = 'all';
      await _reload();
    }
    if (mounted) setState(() {});
  }

  Future<int?> _pickColor(int current) {
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Colour'),
        content: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in coverColors)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, c),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c == current
                          ? Theme.of(ctx).colorScheme.primary
                          : Colors.grey,
                      width: c == current ? 3 : 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _itemMenu(ShelfEntry e) async {
    final trashed = e.meta.trashed;
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(e.title,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            if (!trashed) ...[
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: const Text('Open'),
                onTap: () => Navigator.pop(ctx, 'open'),
              ),
              if (e.isNotebook) ...[
                ListTile(
                  leading: const Icon(Icons.drive_file_rename_outline),
                  title: const Text('Rename'),
                  onTap: () => Navigator.pop(ctx, 'rename'),
                ),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Change cover colour'),
                  onTap: () => Navigator.pop(ctx, 'cover'),
                ),
              ],
              ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Move to folder'),
                onTap: () => Navigator.pop(ctx, 'move'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Move to trash'),
                onTap: () => Navigator.pop(ctx, 'trash'),
              ),
            ] else ...[
              ListTile(
                leading: const Icon(Icons.restore_from_trash),
                title: const Text('Restore'),
                onTap: () => Navigator.pop(ctx, 'restore'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined),
                title: const Text('Delete forever'),
                onTap: () => Navigator.pop(ctx, 'forever'),
              ),
            ],
          ],
        ),
      ),
    );
    if (v == null || !mounted) return;
    switch (v) {
      case 'open':
        await _open(e.file.path);
        return;
      case 'rename':
        final n = await _askName('Rename notebook', e.title, action: 'Rename');
        if (n == null) return;
        final clean = n.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        if (clean.isEmpty || clean == e.title) return;
        final dir = await Store.notebooks();
        final newPath = await Store.uniquePathIn(dir, '$clean.pdf');
        await Store.copyNotes(e.file.path, newPath);
        await e.file.rename(newPath);
        await _shelf.renamed(e, Store.baseName(newPath));
        break;
      case 'cover':
        final c = await _pickColor(e.meta.cover);
        if (c != null) await _shelf.setCover(e, c);
        break;
      case 'move':
        await _moveDialog(e);
        break;
      case 'trash':
        await _shelf.trash(e, true);
        break;
      case 'restore':
        await _shelf.trash(e, false);
        break;
      case 'forever':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete forever?'),
            content: Text(e.isNotebook
                ? '"${e.title}" and everything you wrote in it will be deleted.'
                : '"${e.title}" will be removed from the app. Your original file is not touched.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete')),
            ],
          ),
        );
        if (ok == true) await _shelf.deleteForever(e);
        break;
    }
    await _reload();
  }

  Future<void> _moveDialog(ShelfEntry e) async {
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Move to...'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const Text('No folder'),
          ),
          for (final c in _shelf.collections)
            for (final f in c.folders)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, f.id),
                child: Row(
                  children: [
                    Icon(Icons.folder, color: Color(f.color)),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${c.name}  /  ${f.name}')),
                  ],
                ),
              ),
        ],
      ),
    );
    if (r == null) return;
    await _shelf.moveTo(e, r.isEmpty ? null : r);
  }

  void _busy(String text) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }

  void _unbusy() {
    if (mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  Future<void> _backup() async {
    _busy('Packing everything into one file...');
    List<int> bytes;
    try {
      bytes = await createBackup();
    } catch (e) {
      _unbusy();
      _snack('Backup failed: $e');
      return;
    }
    _unbusy();
    final day = DateTime.now().toString().substring(0, 10);
    final saved = await FilePicker.platform.saveFile(
      dialogTitle: 'Save backup',
      fileName: 'PDF Notes backup $day.zip',
      type: FileType.custom,
      allowedExtensions: ['zip'],
      bytes: Uint8List.fromList(bytes),
    );
    _snack(saved == null ? 'Backup not saved.' : 'Backup saved.');
  }

  Future<void> _restore() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: const Text(
            'Everything in the backup is put back. Items with the same name are replaced by the backup.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Restore')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _busy('Restoring...');
    try {
      final n = await restoreBackup(await File(path).readAsBytes());
      _unbusy();
      await _reload();
      _snack('Restored $n files.');
    } catch (e) {
      _unbusy();
      _snack('Restore failed: $e');
    }
  }

  Future<void> _emptyTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Empty the trash?'),
        content: const Text('Everything in the trash is deleted for good.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Empty')),
        ],
      ),
    );
    if (ok != true) return;
    for (final e in _entries.where((e) => e.meta.trashed).toList()) {
      await _shelf.deleteForever(e);
    }
    await _reload();
  }

  // ----- sidebar -----

  Widget _navTile(IconData icon, String label, String view, {Color? color}) {
    final cs = Theme.of(context).colorScheme;
    final sel = _view == view;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: sel ? cs.primary.withAlpha(35) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() => _view = view);
            if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
              Navigator.pop(context);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebar() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 290,
      color: cs.surfaceContainerLow,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Notes',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Add collection or folder',
                    icon: const Icon(Icons.add),
                    onSelected: (v) =>
                        v == 'collection' ? _newCollection() : _newFolder(),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'collection', child: Text('New collection')),
                      PopupMenuItem(value: 'folder', child: Text('New folder')),
                    ],
                  ),
                ],
              ),
            ),
            _navTile(Icons.notes, 'All notes', 'all'),
            _navTile(Icons.delete_outline, 'Trash', 'trash'),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                children: [
                  for (final c in _shelf.collections) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 4, 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => c.expanded = !c.expanded),
                              child: Text(
                                c.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(c.expanded
                                ? Icons.keyboard_arrow_down
                                : Icons.keyboard_arrow_right),
                            onPressed: () async {
                              setState(() => c.expanded = !c.expanded);
                              await _shelf.save();
                            },
                          ),
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.more_horiz, size: 20),
                            onSelected: (v) => _collectionMenu(c, v),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'folder', child: Text('Add folder')),
                              PopupMenuItem(value: 'rename', child: Text('Rename')),
                              PopupMenuItem(value: 'delete', child: Text('Delete collection')),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (c.expanded)
                      for (final f in c.folders)
                        Row(
                          children: [
                            Expanded(
                              child: _navTile(Icons.folder, f.name, 'folder:${f.id}',
                                  color: Color(f.color)),
                            ),
                            PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.more_vert, size: 18),
                              onSelected: (v) => _folderMenu(c, f, v),
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'rename', child: Text('Rename')),
                                PopupMenuItem(value: 'color', child: Text('Colour')),
                                PopupMenuItem(value: 'delete', child: Text('Delete folder')),
                              ],
                            ),
                          ],
                        ),
                  ],
                  if (_shelf.collections.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'Tap + to make a collection (a shelf) and folders for your subjects.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----- content -----

  Widget _header(bool wide) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Shelf',
            icon: const Icon(Icons.view_sidebar_outlined),
            onPressed: () {
              if (wide) {
                setState(() => _sidebarOpen = !_sidebarOpen);
              } else {
                _scaffoldKey.currentState?.openDrawer();
              }
            },
          ),
          Expanded(
            child: _searching
                ? TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Search by name',
                      border: InputBorder.none,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  )
                : Text(
                    _viewTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                  ),
          ),
          if (_view != 'trash')
            PopupMenuButton<String>(
              tooltip: 'Create',
              onSelected: (v) => v == 'nb' ? _newNotebook() : _import(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'nb',
                  child: ListTile(
                    leading: Icon(Icons.menu_book),
                    title: Text('Notebook'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'pdf',
                  child: ListTile(
                    leading: Icon(Icons.picture_as_pdf),
                    title: Text('Open PDF'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, color: cs.onPrimary, size: 20),
                    const SizedBox(width: 4),
                    Text('Create',
                        style: TextStyle(
                            color: cs.onPrimary, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          IconButton(
            tooltip: 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query = '';
            }),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz),
            onSelected: (v) {
              setState(() {
                if (v == 'grid') _grid = true;
                if (v == 'list') _grid = false;
                if (v == 'name') _byName = true;
                if (v == 'date') _byName = false;
              });
              if (v == 'theme') showAppThemeDialog(context);
              if (v == 'empty') _emptyTrash();
              if (v == 'backup') _backup();
              if (v == 'restore') _restore();
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(value: 'grid', checked: _grid, child: const Text('Grid view')),
              CheckedPopupMenuItem(value: 'list', checked: !_grid, child: const Text('List view')),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(value: 'date', checked: !_byName, child: const Text('Sort by date')),
              CheckedPopupMenuItem(value: 'name', checked: _byName, child: const Text('Sort by name')),
              const PopupMenuDivider(),
              if (_view == 'trash')
                const PopupMenuItem(value: 'empty', child: Text('Empty trash')),
              const PopupMenuItem(value: 'backup', child: Text('Back up everything...')),
              const PopupMenuItem(value: 'restore', child: Text('Restore from a backup...')),
              const PopupMenuItem(value: 'theme', child: Text('App theme (light / dark)...')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(ShelfEntry e) {
    final cs = Theme.of(context).colorScheme;
    final date = e.modified.toString().substring(0, 16);
    return GestureDetector(
      onTap: () => e.meta.trashed ? _itemMenu(e) : _open(e.file.path),
      onLongPress: () => _itemMenu(e),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: e.isNotebook
                  ? NotebookCover(color: e.meta.cover, width: 118, height: 158)
                  : _PdfCover(path: e.file.path),
            ),
          ),
          const SizedBox(height: 8),
          Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text(date, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _content() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final items = _visible;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            _view == 'trash'
                ? 'The trash is empty.'
                : 'Nothing here yet.\nTap Create to start a notebook or open a PDF.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (_grid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 30),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 190,
          childAspectRatio: 0.66,
          crossAxisSpacing: 18,
          mainAxisSpacing: 22,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => _card(items[i]),
      );
    }
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final e = items[i];
        return ListTile(
          leading: e.isNotebook
              ? NotebookCover(color: e.meta.cover, width: 30, height: 40)
              : const Icon(Icons.picture_as_pdf),
          title: Text(e.title),
          subtitle: Text(e.modified.toString().substring(0, 16)),
          onTap: () => e.meta.trashed ? _itemMenu(e) : _open(e.file.path),
          trailing: IconButton(
            icon: const Icon(Icons.more_horiz),
            onPressed: () => _itemMenu(e),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 760;
        return Scaffold(
          key: _scaffoldKey,
          drawer: wide ? null : Drawer(width: 290, child: _sidebar()),
          body: SafeArea(
            child: Row(
              children: [
                if (wide && _sidebarOpen) _sidebar(),
                Expanded(
                  child: Column(
                    children: [
                      _header(wide),
                      Expanded(child: _content()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// First page of a PDF as a small card.
class _PdfCover extends StatefulWidget {
  const _PdfCover({required this.path});
  final String path;

  @override
  State<_PdfCover> createState() => _PdfCoverState();
}

class _PdfCoverState extends State<_PdfCover> {
  static final Map<String, ui.Image> _cache = {};
  ui.Image? _img;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final len = await File(widget.path).length();
      final key = '${widget.path}:$len';
      var img = _cache[key];
      if (img == null) {
        final doc = await PdfDocument.openFile(widget.path);
        try {
          final page = doc.pages[0];
          const w = 240;
          final h = (w * page.height / page.width).round().clamp(60, 480).toInt();
          final pdfImg = await page.render(
            x: 0,
            y: 0,
            width: w,
            height: h,
            fullWidth: w.toDouble(),
            fullHeight: h.toDouble(),
            backgroundColor: 0xFFFFFFFF,
          );
          if (pdfImg != null) {
            img = await toUiImage(pdfImg);
            pdfImg.dispose();
            _cache[key] = img;
          }
        } finally {
          doc.dispose();
        }
      }
      if (mounted && img != null) setState(() => _img = img);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final img = _img;
    final shape = BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      boxShadow: const [
        BoxShadow(blurRadius: 8, offset: Offset(0, 3), color: Colors.black26),
      ],
    );
    if (img == null) {
      return Container(
        width: 112,
        height: 150,
        decoration: shape,
        child: const Icon(Icons.picture_as_pdf, color: Colors.black38),
      );
    }
    return AspectRatio(
      aspectRatio: img.width / img.height,
      child: DecoratedBox(
        decoration: shape,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: RawImage(image: img, fit: BoxFit.fill),
        ),
      ),
    );
  }
}
