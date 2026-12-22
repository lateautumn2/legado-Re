import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/providers.dart';

class CustomCoverException implements Exception {
  const CustomCoverException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CustomCoverEntry {
  const CustomCoverEntry({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String path;
  final String fileName;
  final int sizeBytes;
  final DateTime modifiedAt;
}

/// Manages user-uploaded cover images inside `<appSupportDir>/custom_covers_v1`.
/// Enforces image format validation (extension + magic bytes + codec decode) and
/// the 3 MB size limit.
class CustomCoverStorage {
  CustomCoverStorage({Future<Directory> Function()? baseDirectory})
    : _baseDirectory = baseDirectory ?? getApplicationSupportDirectory;

  static const int maxBytes = 3 * 1024 * 1024;
  static const List<String> allowedExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
  ];
  static final Set<String> _allowedExtSet = allowedExtensions.toSet();
  static const String _dirName = 'custom_covers_v1';

  final Future<Directory> Function() _baseDirectory;

  Future<Directory> _ensureDir() async {
    final base = await _baseDirectory();
    await base.create(recursive: true);
    final dir = Directory(p.join(base.path, _dirName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Lists all uploaded cover images sorted newest-first.
  Future<List<CustomCoverEntry>> listCovers() async {
    final dir = await _ensureDir();
    final entries = <CustomCoverEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final ext = p.extension(entity.path).toLowerCase().replaceFirst('.', '');
      if (!_allowedExtSet.contains(ext)) continue;
      try {
        final stat = await entity.stat();
        if (stat.size <= 0 || stat.size > maxBytes) continue;
        entries.add(
          CustomCoverEntry(
            path: p.normalize(entity.path),
            fileName: p.basename(entity.path),
            sizeBytes: stat.size,
            modifiedAt: stat.modified,
          ),
        );
      } on FileSystemException {
        // Ignore files concurrently removed.
      }
    }
    entries.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return entries;
  }

  /// Opens the system file picker restricted to supported image formats,
  /// validates size & real image decoding, and persists it into the library.
  /// Returns `null` when the user cancels picking.
  Future<CustomCoverEntry?> pickAndSave() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.first;
    final ext = p.extension(picked.name).toLowerCase().replaceFirst('.', '');
    if (!_allowedExtSet.contains(ext)) {
      throw const CustomCoverException(
        '仅支持上传 JPG、PNG、WebP、GIF 或 BMP 格式的图片',
      );
    }
    if (picked.size > maxBytes) {
      throw const CustomCoverException('图片大小不能超过 3MB');
    }
    Uint8List? bytes = picked.bytes;
    if (bytes == null && picked.path != null && picked.path!.isNotEmpty) {
      final source = File(picked.path!);
      final len = await source.length();
      if (len > maxBytes) {
        throw const CustomCoverException('图片大小不能超过 3MB');
      }
      bytes = await source.readAsBytes();
    }
    if (bytes == null || bytes.isEmpty) {
      throw const CustomCoverException('无法读取所选图片文件');
    }
    return saveBytes(bytes, fileName: picked.name);
  }

  Future<CustomCoverEntry> saveBytes(
    Uint8List bytes, {
    required String fileName,
  }) async {
    if (bytes.isEmpty) {
      throw const CustomCoverException('图片内容为空');
    }
    if (bytes.lengthInBytes > maxBytes) {
      throw const CustomCoverException('图片大小不能超过 3MB');
    }

    var ext = p.extension(fileName).toLowerCase().replaceFirst('.', '');
    final detectedExt = detectImageExtension(bytes);
    if (detectedExt == null) {
      throw const CustomCoverException(
        '所选文件不是有效的图片格式（仅支持 JPG/PNG/WebP/GIF/BMP）',
      );
    }
    if (!_allowedExtSet.contains(ext)) {
      ext = detectedExt;
    }

    final decodable = await _isDecodableImage(bytes);
    if (!decodable) {
      throw const CustomCoverException('图片文件已损坏或无法解码');
    }

    final dir = await _ensureDir();
    final digest = sha256.convert(bytes).toString().substring(0, 24);
    final normalizedExt = ext == 'jpeg' ? 'jpg' : ext;
    final target = File(p.join(dir.path, '$digest.$normalizedExt'));
    if (!await target.exists()) {
      await target.writeAsBytes(bytes, flush: true);
    } else {
      // Touch mtime so re-uploaded images bubble to the top of the library.
      try {
        await target.setLastModified(DateTime.now());
      } catch (_) {}
    }
    final stat = await target.stat();
    return CustomCoverEntry(
      path: p.normalize(target.path),
      fileName: p.basename(target.path),
      sizeBytes: stat.size,
      modifiedAt: stat.modified,
    );
  }

  Future<bool> deleteCover(String path) async {
    final dir = await _ensureDir();
    final normalizedTarget = p.normalize(path);
    if (!p.isWithin(p.normalize(dir.path), normalizedTarget)) {
      return false;
    }
    final file = File(normalizedTarget);
    if (!await file.exists()) return false;
    await file.delete();
    return true;
  }

  /// Checks common raster image magic headers to reject renamed non-images.
  static String? detectImageExtension(Uint8List bytes) {
    if (bytes.length < 4) return null;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'jpg';
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    // GIF: GIF87a / GIF89a
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38 &&
        (bytes[4] == 0x37 || bytes[4] == 0x39) &&
        bytes[5] == 0x61) {
      return 'gif';
    }
    // WebP: RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    // BMP: BM
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return 'bmp';
    }
    return null;
  }

  Future<bool> _isDecodableImage(Uint8List bytes) async {
    try {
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
    } catch (_) {
      return false;
    }
  }
}

final customCoverStorageProvider = Provider<CustomCoverStorage>(
  (ref) => CustomCoverStorage(),
);

final customCoversProvider =
    AsyncNotifierProvider<CustomCoversNotifier, List<CustomCoverEntry>>(
      CustomCoversNotifier.new,
    );

class CustomCoversNotifier extends AsyncNotifier<List<CustomCoverEntry>> {
  @override
  Future<List<CustomCoverEntry>> build() =>
      ref.read(customCoverStorageProvider).listCovers();

  Future<void> refresh() async {
    state = AsyncData(await ref.read(customCoverStorageProvider).listCovers());
  }

  Future<CustomCoverEntry?> uploadFromPicker() async {
    final entry = await ref.read(customCoverStorageProvider).pickAndSave();
    if (entry != null) {
      ref.read(bookCoverCacheProvider).invalidateLocal(entry.path);
      await refresh();
    }
    return entry;
  }

  Future<bool> delete(String path) async {
    final deleted = await ref.read(customCoverStorageProvider).deleteCover(path);
    if (deleted) {
      final normalized = p.normalize(path);
      ref.read(bookCoverCacheProvider).invalidateLocal(path);
      final settings = ref.read(appSettingsProvider);
      if (settings.unifiedCoverPath != null &&
          p.equals(p.normalize(settings.unifiedCoverPath!), normalized)) {
        ref
            .read(appSettingsProvider.notifier)
            .updateSettings(
              settings.copyWith(
                useUnifiedCover: false,
                clearUnifiedCoverPath: true,
              ),
            );
      }
      await ref.read(booksProvider.notifier).clearCustomCoverForPath(path);
      await refresh();
    }
    return deleted;
  }
}
