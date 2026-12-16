import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Small JSON documents kept on the phone: the item list for offline
/// billing, sales waiting to be sent, and the chosen printer.
abstract class LocalStore {
  Future<Object?> read(String key);
  Future<void> write(String key, Object? value);
  Future<void> delete(String key);
}

/// Keeps each document as a file in the app's private folder. Writes go to
/// a temporary file first and are then renamed, so a crash mid-write never
/// leaves half a queue behind.
class FileStore implements LocalStore {
  FileStore([this._dir]);

  Directory? _dir;

  Future<Directory> _folder() async {
    final d = _dir ??= Directory(
      '${(await getApplicationSupportDirectory()).path}/offline',
    );
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static String _safe(String key) =>
      key.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

  Future<File> _file(String key) async =>
      File('${(await _folder()).path}/${_safe(key)}.json');

  @override
  Future<Object?> read(String key) async {
    try {
      final f = await _file(key);
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Object? value) async {
    final f = await _file(key);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> delete(String key) async {
    final f = await _file(key);
    if (await f.exists()) await f.delete();
  }
}

/// In-memory store for tests.
class MemoryStore implements LocalStore {
  final data = <String, String>{};

  @override
  Future<Object?> read(String key) async =>
      data[key] == null ? null : jsonDecode(data[key]!);

  @override
  Future<void> write(String key, Object? value) async =>
      data[key] = jsonEncode(value);

  @override
  Future<void> delete(String key) async => data.remove(key);
}
