import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'store.dart';

/// Packs every PDF, notebook, pen stroke, bookmark and setting into one zip.
Future<Uint8List> createBackup() async {
  final docs = await Store.docs();
  final archive = Archive();

  for (final sub in ['library', 'notebooks']) {
    final dir = Directory('${docs.path}/$sub');
    if (!await dir.exists()) continue;
    await for (final e in dir.list()) {
      if (e is File) {
        archive.add(ArchiveFile.bytes(
            '$sub/${Store.baseName(e.path)}', await e.readAsBytes()));
      }
    }
  }

  await for (final e in docs.list()) {
    if (e is! File) continue;
    final n = Store.baseName(e.path);
    final wanted = n.endsWith('.json') &&
        (n.startsWith('ink_') ||
            n.startsWith('meta_') ||
            n == 'shelf.json' ||
            n == 'settings.json');
    if (wanted) archive.add(ArchiveFile.bytes(n, await e.readAsBytes()));
  }

  return ZipEncoder().encodeBytes(archive);
}

/// Puts a backup back. Returns how many files were restored.
Future<int> restoreBackup(Uint8List bytes) async {
  final archive = ZipDecoder().decodeBytes(bytes);
  final docs = await Store.docs();
  var count = 0;
  for (final f in archive.files) {
    if (!f.isFile) continue;
    final name = f.name.replaceAll('\\', '/');
    if (name.contains('..') || name.startsWith('/')) continue;
    final ok = name.startsWith('library/') ||
        name.startsWith('notebooks/') ||
        (!name.contains('/') && name.endsWith('.json'));
    if (!ok) continue;
    final out = File('${docs.path}/$name');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(f.content, flush: true);
    count++;
  }
  return count;
}
