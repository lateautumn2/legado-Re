import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:feature_discover/src/discover_models.dart';

class ExplorePrimaryGroup {
  const ExplorePrimaryGroup({
    required this.title,
    required this.children,
  });

  final String title;
  final List<ExploreKind> children;
}

typedef PartitionedExploreKinds = ({
  List<String> banners,
  List<ExploreKind> actions,
  List<ExplorePrimaryGroup> groups,
});

const int _fnvPrime32 = 0x01000193;
const int _fnvOffsetBasisA = 0x811c9dc5;
const int _fnvOffsetBasisB = 0x050c5d1f;

int _mul32(int a, int b) {
  final aLo = a & 0xFFFF;
  final aHi = (a >>> 16) & 0xFFFF;
  final bLo = b & 0xFFFF;
  final bHi = (b >>> 16) & 0xFFFF;
  final lo = aLo * bLo;
  final mid = (aHi * bLo + aLo * bHi) & 0xFFFF;
  return (lo + (mid << 16)) & 0xFFFFFFFF;
}

String _stableDigest(String? value) {
  if (value == null) {
    return 'null';
  }
  var hashA = _fnvOffsetBasisA;
  var hashB = _fnvOffsetBasisB;
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    final lo = unit & 0xFF;
    final hi = (unit >>> 8) & 0xFF;

    hashA = _mul32(hashA ^ lo, _fnvPrime32);
    hashA = _mul32(hashA ^ hi, _fnvPrime32);

    hashB = _mul32(hashB ^ hi, _fnvPrime32);
    hashB = _mul32(hashB ^ lo, _fnvPrime32);
  }
  final hexA = hashA.toRadixString(16).padLeft(8, '0');
  final hexB = hashB.toRadixString(16).padLeft(8, '0');
  return '${value.length}:$hexA$hexB';
}

/// Deterministic, collision-resistant cache key for a discovery [BookSource].
String computeDiscoverSourceKey(BookSource source) => jsonEncode(<Object?>[
  source.url,
  source.format.name,
  source.exploreUrl,
  source.loginUi,
  source.variable,
  _stableDigest(source.qysgHtml),
  _stableDigest(source.jsLib),
  _stableDigest(source.header),
]);

String cleanDiscoverTabLabel(String raw) =>
    raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

String resolveDiscoverHttpUrl(BookSource source, String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final baseUri = Uri.tryParse(source.url.trim());
  if (baseUri != null && baseUri.hasScheme && trimmed.isNotEmpty) {
    return baseUri.resolve(trimmed).toString();
  }
  return trimmed;
}

Map<String, Object?> decodeDiscoverVariableMap(String raw) {
  final trimmed = raw.trim();
  if (!trimmed.startsWith('{')) {
    return <String, Object?>{};
  }
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map) {
      final result = <String, Object?>{};
      for (final entry in decoded.entries) {
        if (entry.key is String) {
          result[entry.key as String] = entry.value;
        }
      }
      return result;
    }
  } catch (_) {}
  return <String, Object?>{};
}

Map<String, String> decodeDiscoverVariableStrings(String raw) {
  final decoded = decodeDiscoverVariableMap(raw);
  return <String, String>{
    for (final entry in decoded.entries)
      if (entry.value != null) entry.key: entry.value.toString(),
  };
}

String formatDiscoverActionLabel(ExploreKind actionKind) {
  final cleanTitle = cleanDiscoverTabLabel(actionKind.title);
  final base = cleanTitle.isEmpty ? '操作' : cleanTitle;
  if (actionKind.isSelectControl ||
      actionKind.isToggleControl ||
      actionKind.isTextControl) {
    final rawDef = actionKind.defaultValue?.trim() ?? '';
    if (rawDef.isNotEmpty) {
      var displayVal = rawDef;
      if (rawDef.startsWith('http://') || rawDef.startsWith('https://')) {
        displayVal = Uri.tryParse(rawDef)?.host ?? rawDef;
      }
      if (displayVal.length > 16) {
        displayVal = '${displayVal.substring(0, 15)}…';
      }
      return '$base: $displayVal';
    }
  }
  return base;
}

PartitionedExploreKinds partitionExploreKinds(
  BookSource? source,
  List<ExploreKind> raw,
) {
  if (source == null || raw.isEmpty) {
    return (
      banners: const <String>[],
      actions: const <ExploreKind>[],
      groups: const <ExplorePrimaryGroup>[],
    );
  }

  final actions = <ExploreKind>[];
  final browseItems = <ExploreKind>[];
  for (final item in raw) {
    if (item.isSpacer) {
      continue;
    }
    if (item.isInteractiveControl || item.isWebView) {
      actions.add(item);
    } else {
      browseItems.add(item);
    }
  }

  if (browseItems.isEmpty) {
    return (
      banners: const <String>[],
      actions: actions,
      groups: const <ExplorePrimaryGroup>[],
    );
  }

  final hasHeaders = browseItems.any((k) => !k.hasUrl);
  if (!hasHeaders) {
    return (
      banners: const <String>[],
      actions: actions,
      groups: <ExplorePrimaryGroup>[
        ExplorePrimaryGroup(title: '', children: browseItems),
      ],
    );
  }

  final banners = <String>[];
  final groups = <ExplorePrimaryGroup>[];
  var currentTitle = '默认';
  var currentChildren = <ExploreKind>[];
  var seenHeader = false;

  void recordBanner(String title) {
    final clean = title.replaceAll(RegExp(r'^[-─=*]+|[-─=*]+$'), '').trim();
    if (clean.isEmpty) {
      return;
    }
    if (clean != '书库' && banners.length < 2) {
      banners.add(cleanDiscoverTabLabel(title));
    }
  }

  for (final item in browseItems) {
    if (!item.hasUrl) {
      if (currentChildren.isNotEmpty) {
        groups.add(
          ExplorePrimaryGroup(
            title: currentTitle,
            children: currentChildren,
          ),
        );
      } else if (seenHeader) {
        recordBanner(currentTitle);
      }
      seenHeader = true;
      final cleaned = cleanDiscoverTabLabel(item.title);
      currentTitle = cleaned.isEmpty ? '分组' : cleaned;
      currentChildren = <ExploreKind>[];
    } else {
      currentChildren.add(item);
    }
  }
  if (currentChildren.isNotEmpty) {
    groups.add(
      ExplorePrimaryGroup(
        title: currentTitle,
        children: currentChildren,
      ),
    );
  } else if (seenHeader) {
    recordBanner(currentTitle);
  }
  return (banners: banners, actions: actions, groups: groups);
}

ExploreKind? currentExploreKind(
  List<ExplorePrimaryGroup> groups,
  int primaryIdx,
  int kindIdx,
) {
  if (groups.isEmpty) {
    return null;
  }
  final pIdx = primaryIdx.clamp(0, groups.length - 1);
  final children = groups[pIdx].children;
  if (children.isEmpty) {
    return null;
  }
  final kIdx = kindIdx.clamp(0, children.length - 1);
  return children[kIdx];
}

int countBrowseableKinds(List<ExploreKind>? kinds) {
  if (kinds == null) {
    return 0;
  }
  return kinds
      .where((k) => k.hasUrl && !k.isInteractiveControl && !k.isSpacer)
      .length;
}

String discoverSourceMediaLabel(BookSource source) => switch (source.type) {
  BookSourceType.text => '小说',
  BookSourceType.audio => '听书',
  BookSourceType.manga => '漫画',
  BookSourceType.video => '视频',
};

String discoverSourceCleanHost(BookSource source) {
  final hostUri = Uri.tryParse(source.url.trim());
  return (hostUri != null &&
          (hostUri.scheme == 'http' || hostUri.scheme == 'https') &&
          hostUri.host.trim().isNotEmpty)
      ? hostUri.host.trim().replaceFirst(RegExp(r'^www\.'), '')
      : '';
}

class DiscoverPageSnapshot {
  DiscoverPageSnapshot({
    required List<DiscoverSearchBook> books,
    required this.page,
    required this.hasMore,
    this.scrollOffset = 0,
  }) : books = List<DiscoverSearchBook>.unmodifiable(books);

  final List<DiscoverSearchBook> books;
  final int page;
  final bool hasMore;
  final double scrollOffset;

  DiscoverPageSnapshot copyWith({
    List<DiscoverSearchBook>? books,
    int? page,
    bool? hasMore,
    double? scrollOffset,
  }) => DiscoverPageSnapshot(
    books: books ?? this.books,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    scrollOffset: scrollOffset ?? this.scrollOffset,
  );
}

class DiscoverSnapshotCache {
  DiscoverSnapshotCache({this.maxEntries = 6}) : assert(maxEntries > 0);

  final int maxEntries;
  final Map<(String, String), DiscoverPageSnapshot> _entries =
      <(String, String), DiscoverPageSnapshot>{};

  int get length => _entries.length;

  DiscoverPageSnapshot? get(String sourceKey, String kindUrl) {
    final key = (sourceKey, kindUrl);
    final value = _entries.remove(key);
    if (value != null) {
      _entries[key] = value;
    }
    return value;
  }

  void put(
    String sourceKey,
    String kindUrl,
    DiscoverPageSnapshot snapshot,
  ) {
    final key = (sourceKey, kindUrl);
    _entries.remove(key);
    _entries[key] = snapshot;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void updateScrollOffset(
    String sourceKey,
    String kindUrl,
    double scrollOffset,
  ) {
    final key = (sourceKey, kindUrl);
    final existing = _entries.remove(key);
    if (existing == null) {
      return;
    }
    _entries[key] = existing.copyWith(scrollOffset: scrollOffset);
  }

  void removeForSource(String sourceKey) {
    _entries.removeWhere((key, _) => key.$1 == sourceKey);
  }

  void clear() {
    _entries.clear();
  }
}
