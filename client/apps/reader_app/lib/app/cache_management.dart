import 'dart:async';
import 'dart:io';

import 'package:core_storage/core_storage.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reader_app/app/app_log_store.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/discover_kinds_cache.dart';

typedef CacheFileStat = ({int count, int bytes});

/// Uses only app-owned locations. Does not clear the whole OS cache or the
/// WebView profile, nor does it touch imported EPUB/TXT files.
class AppCacheManagement {
  AppCacheManagement({
    required this.chapters,
    this.bookCovers,
    this.discoverKinds,
    Future<Directory> Function()? documentsDirectory,
    Future<Directory> Function()? temporaryDirectory,
    Future<void> Function()? clearWebResources,
    bool? android,
    bool? ios,
    bool? windows,
  }) : _documentsDirectory =
           documentsDirectory ?? getApplicationDocumentsDirectory,
       _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
       _clearWebResources =
           clearWebResources ??
           ((windows ?? Platform.isWindows)
               ? _clearWindowsWebResources
               : InAppWebViewController.clearAllCache),
       _android = android ?? Platform.isAndroid,
       _ios = ios ?? Platform.isIOS,
       _windows = windows ?? Platform.isWindows;

  final ChapterRepository chapters;
  final BookCoverCache? bookCovers;
  final DiscoverKindsCache? discoverKinds;
  final Future<Directory> Function() _documentsDirectory;
  final Future<Directory> Function() _temporaryDirectory;
  final Future<void> Function() _clearWebResources;
  final bool _android;
  final bool _ios;
  final bool _windows;

  bool get _webViewClearSupported => _android || _ios || _windows;

  static const _webViewOperationTimeout = Duration(seconds: 5);

  static Future<void> _clearWindowsWebResources() async {
    final ready = Completer<InAppWebViewController>();
    final webView = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri('about:blank')),
      onWebViewCreated: (controller) {
        if (!ready.isCompleted) ready.complete(controller);
      },
    );
    try {
      await webView.run().timeout(_webViewOperationTimeout);
      final controller = await ready.future.timeout(_webViewOperationTimeout);
      // WebView2's stable CDP action clears browser cache only. In particular
      // it is distinct from Network.clearBrowserCookies and site data APIs.
      await controller
          .callDevToolsProtocolMethod(
            methodName: 'Network.clearBrowserCache',
            parameters: const {},
          )
          .timeout(_webViewOperationTimeout);
    } finally {
      await webView.dispose().timeout(_webViewOperationTimeout);
    }
  }

  static final _backupName = RegExp(r'^legado_backup_[0-9]{13}\.json$');

  static const List<({IconData icon, String title, String detail})>
      protectedHints = <({IconData icon, String title, String detail})>[
    (
      icon: Icons.library_books_outlined,
      title: '本地书籍与下载文件',
      detail: 'books 目录或自定义下载目录中的 TXT / EPUB 文件不会被删除',
    ),
    (
      icon: Icons.collections_outlined,
      title: '自定义书封图片',
      detail: '用户上传的封面保存在独立目录，请在「阅读设置 · 书封管理」中手动管理',
    ),
    (
      icon: Icons.storage_outlined,
      title: '书架、进度与配置数据',
      detail: '书架、目录、阅读统计、书源、替换规则、书签笔记及 AI/TTS 配置受保护',
    ),
    (
      icon: Icons.verified_user_outlined,
      title: 'Cookie 与登录验证状态',
      detail: '网站登录态与人机验证 Cookie 不随 WebView 资源缓存清理',
    ),
  ];

  Future<int> _measureImageCacheBytes() async =>
      await bookCovers?.sizeBytes() ?? 0;

  List<CacheCategory> get categories => [
    CacheCategory(
      title: '图片缓存',
      description: '在线封面磁盘缓存（不含自定义上传封面）',
      icon: Icons.image_outlined,
      group: CacheGroup.safe,
      measureBytes: _measureImageCacheBytes,
      measure: () async => formatSize(await _measureImageCacheBytes()),
      clear: () async {
        await bookCovers?.clear();
        AppLogStore.instance.event('清除图片磁盘缓存');
        return '已清理图片磁盘缓存';
      },
    ),
    CacheCategory(
      title: '书本缓存',
      description: '仅清理在线章节正文，不影响本地书、书架、目录或阅读进度',
      icon: Icons.menu_book_outlined,
      group: CacheGroup.safe,
      measure: () async => '${await chapters.countCachedOnlineChapters()} 章',
      clear: () async {
        final count = await chapters.clearCachedOnlineChapters();
        AppLogStore.instance.event('清除在线章节缓存（$count 章）');
        return '已清理 $count 章在线正文';
      },
    ),
    if (discoverKinds != null)
      CacheCategory(
        title: '发现页分类',
        description: '书源发现页的分类与筛选控件快照，清理后进入发现页自动重新解析',
        icon: Icons.explore_outlined,
        group: CacheGroup.safe,
        measureBytes: () async => discoverKinds!.inspect().bytes,
        measure: () async {
          final stat = discoverKinds!.inspect();
          return '${stat.count} 个书源 · ${formatSize(stat.bytes)}';
        },
        clear: () async {
          final count = discoverKinds!.clear();
          AppLogStore.instance.event('清除发现页分类缓存（$count 个书源）');
          return '已清理 $count 个书源分类缓存';
        },
      ),
    CacheCategory(
      title: '数据备份',
      description: '本应用导出的本地 JSON 备份，不含 WebDAV 云端文件',
      icon: Icons.backup_outlined,
      group: CacheGroup.caution,
      measure: () async {
        final stat = await inspectBackups();
        return '${stat.count} 份 · ${formatSize(stat.bytes)}';
      },
      clear: () async {
        final count = (await clearBackups()).count;
        AppLogStore.instance.event('删除本地备份（$count 份）');
        return '已删除 $count 份本地备份';
      },
      confirmClear: '只删除本应用备份目录内的导出文件，删除后不可恢复。当前数据和云端备份不会受影响。',
    ),
    const CacheCategory(
      title: '系统缓存',
      description: '由操作系统管理，不在应用内清理',
      icon: Icons.settings_outlined,
      group: CacheGroup.protected,
      unavailableLabel: '系统管理',
    ),
    CacheCategory(
      title: 'WebView 缓存',
      description: '网页静态资源缓存，不清除 Cookie、登录状态或网站存储',
      icon: Icons.public_outlined,
      group: _webViewClearSupported ? CacheGroup.safe : CacheGroup.protected,
      unavailableLabel: _webViewClearSupported ? '系统未提供用量' : '当前平台不支持单独清理',
      clear: _webViewClearSupported
          ? () async {
              await _clearWebResources();
              AppLogStore.instance.event('清除 WebView 网页资源缓存');
              return '已清理 WebView 资源缓存';
            }
          : null,
    ),
    CacheCategory(
      title: 'Cache 缓存',
      description: '选择文件时生成的临时副本，不包含已导入书籍',
      icon: Icons.folder_outlined,
      group: _android ? CacheGroup.safe : CacheGroup.protected,
      unavailableLabel: _android ? null : '当前平台未提供安全的清理范围',
      measureBytes: _android
          ? () async => (await inspectPickerCache()).bytes
          : null,
      measure: _android
          ? () async => formatSize((await inspectPickerCache()).bytes)
          : null,
      clear: _android
          ? () async {
              final count = (await clearPickerCache()).count;
              AppLogStore.instance.event('清除临时文件缓存（$count 个）');
              return '已清理 $count 个临时文件';
            }
          : null,
    ),
  ];

  Future<CacheFileStat> inspectBackups() => _visitOwnedFiles(
    _documentsDirectory,
    'backups',
    accepts: (name) => _backupName.hasMatch(name),
  );

  Future<CacheFileStat> clearBackups() => _visitOwnedFiles(
    _documentsDirectory,
    'backups',
    accepts: (name) => _backupName.hasMatch(name),
    remove: true,
  );

  Future<CacheFileStat> inspectPickerCache() =>
      _visitOwnedFiles(_temporaryDirectory, 'file_picker', recursive: true);

  Future<CacheFileStat> clearPickerCache() => _visitOwnedFiles(
    _temporaryDirectory,
    'file_picker',
    recursive: true,
    remove: true,
  );

  Future<CacheFileStat> _visitOwnedFiles(
    Future<Directory> Function() base,
    String subdirectory, {
    bool recursive = false,
    bool remove = false,
    bool Function(String name)? accepts,
  }) async {
    final baseDir = await base();
    if (!await baseDir.exists()) {
      return (count: 0, bytes: 0);
    }
    final parent = await baseDir.resolveSymbolicLinks();
    final root = p.join(parent, subdirectory);
    // A link here could point into Documents or out of the app sandbox.
    if (await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        !p.equals(root, await Directory(root).resolveSymbolicLinks())) {
      return (count: 0, bytes: 0);
    }
    var count = 0;
    var bytes = 0;
    await for (final entity in Directory(
      root,
    ).list(recursive: recursive, followLinks: false)) {
      if (entity is! File ||
          !(accepts?.call(p.basename(entity.path)) ?? true)) {
        continue;
      }
      final canonical = await entity.resolveSymbolicLinks();
      if (!p.isWithin(root, canonical) ||
          !p.equals(entity.path, canonical) ||
          await FileSystemEntity.type(entity.path, followLinks: false) !=
              FileSystemEntityType.file) {
        continue;
      }
      final length = await entity.length();
      if (remove) {
        try {
          await entity.delete();
        } on FileSystemException {
          continue;
        }
      }
      bytes += length;
      count++;
    }
    return (count: count, bytes: bytes);
  }

  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB';
  }
}
