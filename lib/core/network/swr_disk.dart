import 'dart:io';

/// Where [SwrCache] keeps its entries between app runs: one JSON document per entry plus an
/// index. Implementations never throw: a broken disk behaves like an empty one.
abstract interface class SwrDisk {
  Future<String?> read(String name);
  Future<void> write(String name, String content);
  Future<void> delete(String name);

  /// Removes everything this store owns.
  Future<void> wipe();
}

/// Tests and previews.
class MemorySwrDisk implements SwrDisk {
  final Map<String, String> files;
  MemorySwrDisk([Map<String, String>? seed]) : files = {...?seed};

  @override
  Future<String?> read(String name) async => files[name];
  @override
  Future<void> write(String name, String content) async =>
      files[name] = content;
  @override
  Future<void> delete(String name) async => files.remove(name);
  @override
  Future<void> wipe() async => files.clear();
}

/// Plain files under [dir] (the app's support directory, resolved on first use).
class FileSwrDisk implements SwrDisk {
  final Future<Directory> Function() _dir;
  Directory? _resolved;
  FileSwrDisk(this._dir);

  Future<File?> _file(String name) async {
    try {
      final d = _resolved ??= await _dir();
      if (!await d.exists()) await d.create(recursive: true);
      return File('${d.path}/$name');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> read(String name) async {
    try {
      final f = await _file(name);
      if (f == null || !await f.exists()) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String name, String content) async {
    try {
      final f = await _file(name);
      if (f == null) return;
      // Write then rename: a kill in the middle never leaves a half file.
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  @override
  Future<void> delete(String name) async {
    try {
      final f = await _file(name);
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
  }

  @override
  Future<void> wipe() async {
    try {
      final d = _resolved ??= await _dir();
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }
}
