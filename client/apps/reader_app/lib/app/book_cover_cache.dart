import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final bookCoverCacheProvider = Provider<BookCoverCache>((ref) {
  final cache = BookCoverCache();
  ref.onDispose(cache.dispose);
  return cache;
});

/// Cover art is immutable until its URL changes or the user refreshes it.
/// This is independent of the Flutter decoded-image LRU and the chapter cache.
class BookCoverCache extends BookCoverImages {
  BookCoverCache({
    Future<Directory> Function()? baseDirectory,
    Future<Uint8List?> Function(Uri)? download,
    this.maxCacheBytes = 128 * 1024 * 1024,
  }) : _baseDirectory = baseDirectory ?? getApplicationSupportDirectory,
       _download = download;

  static const maxImageBytes = 6 * 1024 * 1024;
  static const _hotByteLimit = 8 * 1024 * 1024;
  static const _hotEntryLimit = 48;
  static final _cacheName = RegExp(r'^[a-f0-9]{64}\.cover(?:\.pending)?$');
  static const _requestBudget = Duration(seconds: 16);

  final Future<Directory> Function() _baseDirectory;
  final Future<Uint8List?> Function(Uri)? _download;
  final int maxCacheBytes;
  final _inFlight = <String, Future<Uint8List?>>{};
  final _refreshing = <String, Future<bool>>{};
  final _failed = LinkedHashSet<String>();
  final _revisions = <String, int>{};
  final _hot = LinkedHashMap<String, Uint8List>();
  int _hotBytes = 0;

  int get memorySizeBytes => _hotBytes;
  final _waiters = Queue<Completer<void>>();
  Future<void> _mutation = Future<void>.value();
  HttpClient? _httpClient;
  int? _knownBytes;
  int _active = 0;
  int _generation = 0;
  bool _disposed = false;
  String? _defaultCoverUrl;
  bool _applyUnifiedCoverToUnadded = false;

  @override
  String? get defaultCoverUrl => _defaultCoverUrl;

  @override
  bool get applyUnifiedCoverToUnadded => _applyUnifiedCoverToUnadded;

  void setUnifiedCoverConfig({
    required String? path,
    required bool applyToUnadded,
    bool notify = true,
  }) {
    final normalized = (path != null && hasAnyBookCover(path))
        ? path.trim()
        : null;
    if (_defaultCoverUrl == normalized &&
        _applyUnifiedCoverToUnadded == applyToUnadded) {
      return;
    }
    _defaultCoverUrl = normalized;
    _applyUnifiedCoverToUnadded = applyToUnadded;
    if (notify && !_disposed) notifyListeners();
  }

  void setDefaultCoverUrl(String? path, {bool notify = true}) =>
      setUnifiedCoverConfig(
        path: path,
        applyToUnadded: _applyUnifiedCoverToUnadded,
        notify: notify,
      );

  static String? _localFilePath(String raw) {
    final trimmed = raw.trim();
    if (!hasLocalBookCover(trimmed)) return null;
    if (trimmed.startsWith('file://')) {
      try {
        return p.normalize(Uri.parse(trimmed).toFilePath());
      } catch (_) {
        return null;
      }
    }
    return p.normalize(trimmed);
  }

  static String? _key(String raw) {
    if (hasRemoteBookCover(raw)) {
      return Uri.parse(raw.trim()).removeFragment().toString();
    }
    final localPath = _localFilePath(raw);
    if (localPath != null) {
      return 'local:$localPath';
    }
    return null;
  }

  void invalidateLocal(String path) {
    final key = _key(path);
    if (key == null || _disposed) return;
    final old = _hot.remove(key);
    _hotBytes -= old?.lengthInBytes ?? 0;
    _failed.remove(key);
    _revisions[key] = (_revisions[key] ?? 0) + 1;
    notifyListeners();
  }

  @override
  int revisionFor(String url) => _revisions[_key(url)] ?? 0;

  @override
  Uint8List? peek(String url) {
    final key = _key(url);
    if (key == null || _disposed) return null;
    final recent = _hot.remove(key);
    if (recent == null) return null;
    _hot[key] = recent;
    return recent;
  }

  @override
  Future<Uint8List?> load(String url) {
    final key = _key(url);
    if (key == null || _disposed) return Future<Uint8List?>.value();
    final existing = _inFlight[key];
    if (existing != null) return existing;
    final recent = _hot.remove(key);
    if (recent != null) {
      _hot[key] = recent;
      return Future<Uint8List?>.value(recent);
    }
    final generation = _generation;
    final localPath = _localFilePath(url);
    if (localPath != null && _failed.contains(key)) {
      return Future<Uint8List?>.value();
    }
    late final Future<Uint8List?> job;
    job = (localPath != null
            ? _loadLocal(key, localPath, generation)
            : _load(key, generation, _refreshing[key]))
        .then((bytes) {
          if (generation != _generation || _disposed) return null;
          if (bytes != null) _storeHot(key, bytes);
          return bytes;
        })
        .whenComplete(() {
          if (identical(_inFlight[key], job)) _inFlight.remove(key);
        });
    return _inFlight[key] = job;
  }

  Future<Uint8List?> _loadLocal(
    String key,
    String filePath,
    int generation,
  ) async {
    if (generation != _generation || _disposed) return null;
    final file = File(filePath);
    final bytes = await _read(file);
    if (generation != _generation || _disposed) return null;
    if (bytes == null) {
      _rememberFailure(key, generation);
    } else {
      _failed.remove(key);
    }
    return bytes;
  }

  void _storeHot(String key, Uint8List bytes) {
    // Reuse the same bytes (and Flutter image key) after a list item remount.
    final old = _hot.remove(key);
    _hotBytes -= old?.lengthInBytes ?? 0;
    if (bytes.lengthInBytes > _hotByteLimit) return;
    _hot[key] = bytes;
    _hotBytes += bytes.lengthInBytes;
    while (_hotBytes > _hotByteLimit || _hot.length > _hotEntryLimit) {
      _hotBytes -= _hot.remove(_hot.keys.first)!.lengthInBytes;
    }
  }

  Future<Uint8List?> _load(
    String key,
    int generation,
    Future<bool>? refreshing,
  ) async {
    await _mutation;
    if (generation != _generation) return null;
    final root = await _directory();
    // No plugin (e.g. a widget test) or no writable application directory.
    // Don't fire an uncached background request for every remount.
    if (root == null || generation != _generation) return null;
    final file = _fileFor(root, key);
    final cached = await _read(file);
    if (generation != _generation) return null;
    if (cached != null) return cached;
    if (refreshing != null) {
      return await refreshing ? _read(file) : null;
    }
    if (_failed.contains(key)) return null;
    return _fetchAndStore(key, file, generation);
  }

  Future<bool> refresh(String url) {
    final key = _key(url);
    if (key == null || _disposed) return Future.value(false);
    final existing = _refreshing[key];
    if (existing != null) return existing;
    final pendingLoad = _inFlight[key];
    final generation = _generation;
    late final Future<bool> job;
    job = _refresh(key, generation, pendingLoad).whenComplete(() {
      if (identical(_refreshing[key], job)) _refreshing.remove(key);
    });
    return _refreshing[key] = job;
  }

  Future<bool> _refresh(
    String key,
    int generation,
    Future<Uint8List?>? pendingLoad,
  ) async {
    // A load already in progress can use its existing fallback. Don't allow
    // an older initial download to overwrite a successful manual refresh.
    await pendingLoad;
    await _mutation;
    if (generation != _generation) return false;
    final root = await _directory();
    if (root == null || generation != _generation) return false;
    final file = _fileFor(root, key);
    final bytes = await _fetchAndStore(
      key,
      file,
      generation,
      requireDisk: true,
    );
    if (bytes == null || generation != _generation || _disposed) return false;
    _storeHot(key, bytes);
    _revisions[key] = (_revisions[key] ?? 0) + 1;
    notifyListeners();
    return true;
  }

  Future<Directory?> _directory() async {
    try {
      final base = await _baseDirectory();
      await base.create(recursive: true);
      final canonical = await base.resolveSymbolicLinks();
      final root = Directory(p.join(canonical, 'book_covers_v1'));
      final type = await FileSystemEntity.type(root.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        await root.create();
      } else if (type != FileSystemEntityType.directory) {
        return null;
      }
      return p.equals(root.path, await root.resolveSymbolicLinks())
          ? root
          : null;
    } catch (_) {
      return null;
    }
  }

  File _fileFor(Directory root, String key) =>
      File(p.join(root.path, '${sha256.convert(utf8.encode(key))}.cover'));

  Future<Uint8List?> _read(File file) async {
    try {
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return null;
      }
      final length = await file.length();
      if (length < 1 || length > maxImageBytes) return null;
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  Future<Uint8List?> _fetchAndStore(
    String key,
    File target,
    int generation, {
    bool requireDisk = false,
  }) async {
    await _acquire();
    try {
      return await _fetchBounded(key, target, generation, requireDisk);
    } finally {
      _release();
    }
  }

  Future<Uint8List?> _fetchBounded(
    String key,
    File target,
    int generation,
    bool requireDisk,
  ) async {
    Uint8List? bytes;
    try {
      if (_disposed || generation != _generation) return null;
      final uri = Uri.parse(key);
      final download = _download;
      bytes = await (download == null ? _request(uri) : download(uri)).timeout(
        _requestBudget,
      );
      if (bytes == null ||
          bytes.lengthInBytes > maxImageBytes ||
          !await _isDecodableImage(bytes)) {
        _rememberFailure(key, generation);
        return null;
      }
    } catch (_) {
      _rememberFailure(key, generation);
      return null;
    }
    if (generation != _generation || _disposed) return null;
    _failed.remove(key);
    final bytesToWrite = bytes;
    if (bytesToWrite.lengthInBytes > maxCacheBytes) {
      return requireDisk ? null : bytesToWrite;
    }
    var stored = false;
    await _serialize(() async {
      if (generation != _generation || _disposed) return;
      final pending = File('${target.path}.pending');
      try {
        if (await FileSystemEntity.type(pending.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          await pending.delete();
        }
        await pending.writeAsBytes(bytesToWrite, flush: true);
        if (generation != _generation || _disposed) return;
        final known = _knownBytes;
        final replaced = known != null && await target.exists()
            ? await target.length()
            : 0;
        await pending.rename(target.path);
        stored = true;
        final total = known == null
            ? null
            : known - replaced + bytesToWrite.lengthInBytes;
        // Most writes fit; avoid rescanning the whole directory every time.
        if (total == null || total > maxCacheBytes) {
          _knownBytes = await _trim(target);
        } else {
          _knownBytes = total;
        }
      } on FileSystemException {
        _knownBytes = null;
        // A failed manual write must leave the old image usable.
      } finally {
        try {
          if (await pending.exists()) await pending.delete();
        } on FileSystemException {
          // Cache I/O is best effort.
        }
      }
    });
    if (generation != _generation || _disposed || (requireDisk && !stored)) {
      return null;
    }
    return bytes;
  }

  void _rememberFailure(String key, int generation) {
    if (generation != _generation || _disposed) return;
    _failed.add(key);
    if (_failed.length > 1024) _failed.remove(_failed.first);
  }

  Future<void> _serialize(Future<void> Function() action) {
    final next = _mutation.then((_) => action());
    _mutation = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<void> _acquire() async {
    if (_active < 4) {
      _active++;
      return;
    }
    final ready = Completer<void>();
    _waiters.addLast(ready);
    await ready.future;
  }

  void _release() {
    if (_waiters.isEmpty) {
      _active--;
    } else {
      _waiters.removeFirst().complete();
    }
  }

  Future<Uint8List?> _request(Uri uri) async {
    final client = _httpClient ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..idleTimeout = const Duration(seconds: 12);
    final sw = Stopwatch()..start();
    HttpClientRequest? request;
    try {
      request = await client.getUrl(uri).timeout(_requestBudget);
      request.headers.set(HttpHeaders.acceptHeader, 'image/*');
      final response = await request.close().timeout(_requestBudget);
      if (response.statusCode != HttpStatus.ok ||
          response.contentLength > maxImageBytes) {
        request.abort();
        // Cancel without draining an arbitrarily large error response.
        await response.listen(null).cancel();
        return null;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 6))) {
        if (sw.elapsed >= _requestBudget ||
            bytes.length + chunk.length > maxImageBytes) {
          request.abort();
          return null;
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    } finally {
      request?.abort();
    }
  }

  Future<bool> _isDecodableImage(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final w = descriptor.width;
        final h = descriptor.height;
        return w > 0 && h > 0 && w * h <= 24 * 1024 * 1024 && h <= 8192;
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  Future<int> _trim(File keep) async {
    final uses = <({File file, FileStat stat})>[];
    var remaining = 0;
    await for (final file in _entries(keep.parent)) {
      if (file.path.endsWith('.pending')) continue;
      final stat = await file.stat();
      uses.add((file: file, stat: stat));
      remaining += stat.size;
    }
    uses.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    for (final item in uses) {
      if (remaining <= maxCacheBytes) break;
      if (p.equals(item.file.path, keep.path)) continue;
      try {
        await item.file.delete();
        remaining -= item.stat.size;
      } on FileSystemException {
        // Continue with the next oldest entry.
      }
    }
    return remaining;
  }

  Stream<File> _entries(Directory root) => root
      .list(followLinks: false)
      .where(
        (file) => file is File && _cacheName.hasMatch(p.basename(file.path)),
      )
      .cast<File>();

  Future<int> sizeBytes() async {
    final root = await _directory();
    if (root == null) return 0;
    try {
      var bytes = 0;
      await for (final file in _entries(root)) {
        if (!file.path.endsWith('.pending')) bytes += await file.length();
      }
      return bytes;
    } on FileSystemException {
      return 0;
    }
  }

  Future<void> clear() async {
    _generation++;
    _inFlight.clear();
    _refreshing.clear();
    _failed.clear();
    _revisions.clear();
    _hot.clear();
    _hotBytes = 0;
    // Do not invalidate visible covers immediately; that would download them
    // again just as the user finishes clearing the cache.
    await _serialize(() async {
      _knownBytes = null;
      final root = await _directory();
      if (root == null) return;
      await for (final file in _entries(root)) {
        try {
          await file.delete();
        } on FileSystemException {
          // Skip files locked by the OS and continue clearing remaining cache.
        }
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _hot.clear();
    _hotBytes = 0;
    _httpClient?.close(force: true);
    super.dispose();
  }
}
