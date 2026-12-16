import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import 'save_codec.dart';

/// Save slots stored in SQLite. Each save is split into chunks (Android
/// cursors cannot read rows larger than ~2 MB). Writes are atomic: the new
/// data and the swap happen in one transaction, and the previous version is
/// kept as a backup slot ("<slot>~bak") that is used automatically if the
/// primary copy is ever found damaged.
class SaveStore {
  static const chunkSize = 512 * 1024;
  static const backupSuffix = '~bak';
  final DatabaseFactory factory;
  final String path;
  Database? _db;

  SaveStore(this.factory, this.path);

  Future<Database> get db async {
    return _db ??= await factory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, v) async {
            await d.execute('CREATE TABLE saves (slot TEXT PRIMARY KEY, meta TEXT NOT NULL, '
                'size INTEGER NOT NULL, chunks INTEGER NOT NULL, updated INTEGER NOT NULL)');
            await d.execute('CREATE TABLE chunks (slot TEXT NOT NULL, idx INTEGER NOT NULL, '
                'data BLOB NOT NULL, PRIMARY KEY (slot, idx))');
          },
        ));
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<List<SaveMeta>> list({bool includeBackups = false}) async {
    final d = await db;
    final rows = await d.query('saves', orderBy: 'updated DESC');
    return rows
        .where((r) => includeBackups || !(r['slot'] as String).endsWith(backupSuffix))
        .map((r) => SaveMeta.fromJson(jsonDecode(r['meta'] as String)))
        .toList();
  }

  Future<bool> exists(String slot) async {
    final d = await db;
    final rows = await d.query('saves', columns: ['slot'], where: 'slot = ?', whereArgs: [slot]);
    return rows.isNotEmpty;
  }

  /// Writes encoded save bytes into [slot], keeping the previous version as backup.
  Future<void> write(String slot, Uint8List bytes, SaveMeta meta, {bool keepBackup = true}) async {
    final d = await db;
    final metaJson = jsonEncode(SaveMeta(slot: slot, name: meta.name, version: meta.version, day: meta.day,
        managerName: meta.managerName, teamName: meta.teamName, mode: meta.mode,
        updatedMs: meta.updatedMs, sizeBytes: bytes.length).toJson());
    final n = (bytes.length / chunkSize).ceil();
    await d.transaction((t) async {
      final bak = '$slot$backupSuffix';
      if (keepBackup) {
        final existing = await t.query('saves', where: 'slot = ?', whereArgs: [slot]);
        if (existing.isNotEmpty) {
          await t.delete('chunks', where: 'slot = ?', whereArgs: [bak]);
          await t.delete('saves', where: 'slot = ?', whereArgs: [bak]);
          await t.rawUpdate('UPDATE chunks SET slot = ? WHERE slot = ?', [bak, slot]);
          final m = SaveMeta.fromJson(jsonDecode(existing.first['meta'] as String));
          await t.insert('saves', {
            'slot': bak,
            'meta': jsonEncode(SaveMeta(slot: bak, name: '${m.name} (backup)', version: m.version, day: m.day,
                managerName: m.managerName, teamName: m.teamName, mode: m.mode,
                updatedMs: m.updatedMs, sizeBytes: m.sizeBytes).toJson()),
            'size': existing.first['size'], 'chunks': existing.first['chunks'],
            'updated': existing.first['updated'],
          });
        }
      }
      await t.delete('chunks', where: 'slot = ?', whereArgs: [slot]);
      for (var i = 0; i < n; i++) {
        final end = (i + 1) * chunkSize > bytes.length ? bytes.length : (i + 1) * chunkSize;
        await t.insert('chunks', {'slot': slot, 'idx': i, 'data': Uint8List.sublistView(bytes, i * chunkSize, end)});
      }
      await t.insert('saves', {
        'slot': slot, 'meta': metaJson, 'size': bytes.length, 'chunks': n, 'updated': meta.updatedMs,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<Uint8List?> readBytes(String slot) async {
    final d = await db;
    final rows = await d.query('saves', where: 'slot = ?', whereArgs: [slot]);
    if (rows.isEmpty) return null;
    final size = rows.first['size'] as int;
    final n = rows.first['chunks'] as int;
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < n; i++) {
      final c = await d.query('chunks', columns: ['data'], where: 'slot = ? AND idx = ?', whereArgs: [slot, i]);
      if (c.isEmpty) return null;
      out.add(c.first['data'] as Uint8List);
    }
    final bytes = out.toBytes();
    if (bytes.length != size) return null;
    return bytes;
  }

  /// Reads a slot, falling back to its backup when the primary is damaged.
  /// Returns the bytes and whether the backup had to be used.
  Future<(Uint8List, bool)> readVerified(String slot, bool Function(Uint8List) check) async {
    final primary = await readBytes(slot);
    if (primary != null && check(primary)) return (primary, false);
    final backup = await readBytes('$slot$backupSuffix');
    if (backup != null && check(backup)) return (backup, true);
    throw SaveFormatException('The save "$slot" and its backup could not be read.');
  }

  Future<void> delete(String slot) async {
    final d = await db;
    await d.transaction((t) async {
      for (final s in [slot, '$slot$backupSuffix']) {
        await t.delete('chunks', where: 'slot = ?', whereArgs: [s]);
        await t.delete('saves', where: 'slot = ?', whereArgs: [s]);
      }
    });
  }

  Future<void> rename(String slot, String newName) async {
    final d = await db;
    final rows = await d.query('saves', where: 'slot = ?', whereArgs: [slot]);
    if (rows.isEmpty) return;
    final m = SaveMeta.fromJson(jsonDecode(rows.first['meta'] as String));
    final nm = SaveMeta(slot: m.slot, name: newName, version: m.version, day: m.day,
        managerName: m.managerName, teamName: m.teamName, mode: m.mode, updatedMs: m.updatedMs, sizeBytes: m.sizeBytes);
    await d.update('saves', {'meta': jsonEncode(nm.toJson())}, where: 'slot = ?', whereArgs: [slot]);
  }
}
