import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

typedef TtsVoiceItem = ({String name, String locale});

typedef _RolePreset = ({
  String id,
  String displayName,
  String profileName,
  String gender,
  String description,
});

const List<_RolePreset> _edgeRolePresets = <_RolePreset>[
  (
    id: 'zh-CN-XiaoxiaoNeural',
    displayName: '晓晓 (女声)',
    profileName: '大声朗读-晓晓(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaoxiaoNeural — 默认推荐女声，温柔明亮，阅读通用场景',
  ),
  (
    id: 'zh-CN-XiaoyiNeural',
    displayName: '晓伊 (女声)',
    profileName: '大声朗读-晓伊(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaoyiNeural — 成熟知性女声',
  ),
  (
    id: 'zh-CN-YunxiNeural',
    displayName: '云希 (男声)',
    profileName: '大声朗读-云希(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunxiNeural — 男声推荐，温润青年感，叙事自然',
  ),
  (
    id: 'zh-CN-YunyangNeural',
    displayName: '云扬 (男声)',
    profileName: '大声朗读-云扬(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunyangNeural — 标准新闻播报腔，咬字清晰',
  ),
  (
    id: 'zh-CN-YunjianNeural',
    displayName: '云健 (男声)',
    profileName: '大声朗读-云健(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunjianNeural — 稳健成熟男声',
  ),
  (
    id: 'zh-CN-YunxiaNeural',
    displayName: '云夏 (男声)',
    profileName: '大声朗读-云夏(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunxiaNeural — 活泼少年音色',
  ),
  (
    id: 'zh-CN-XiaomoNeural',
    displayName: '晓墨 (女声)',
    profileName: '大声朗读-晓墨(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaomoNeural — 情感细腻，适合小说叙事',
  ),
  (
    id: 'zh-CN-XiaoqiuNeural',
    displayName: '晓秋 (女声)',
    profileName: '大声朗读-晓秋(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaoqiuNeural — 温和知性，适合慢读散文',
  ),
  (
    id: 'zh-CN-XiaohanNeural',
    displayName: '晓涵 (女声)',
    profileName: '大声朗读-晓涵(女声)',
    gender: 'female',
    description: '普通话 · zh-CN-XiaohanNeural — 抒情甜美，情感表现丰富',
  ),
  (
    id: 'zh-CN-YunfengNeural',
    displayName: '云枫 (男声)',
    profileName: '大声朗读-云枫(男声)',
    gender: 'male',
    description: '普通话 · zh-CN-YunfengNeural — 沉稳醇厚男声',
  ),
  (
    id: 'zh-CN-liaoning-XiaobeiNeural',
    displayName: '晓北 (东北话)',
    profileName: '大声朗读-晓北(东北话)',
    gender: 'female',
    description: '方言 · zh-CN-liaoning-XiaobeiNeural — 轻松生动东北方言音色',
  ),
];

const List<_RolePreset> _mimoRolePresets = <_RolePreset>[
  (
    id: 'mimo_default',
    displayName: 'MiMo 默认',
    profileName: 'MiMo-默认',
    gender: 'neutral',
    description: 'mimo_default — 小米 MiMo 官方默认音色，支持风格提示词控制',
  ),
  (
    id: '冰糖',
    displayName: '冰糖 (女声)',
    profileName: 'MiMo-冰糖',
    gender: 'female',
    description: '预设音色 · 冰糖 — 清亮甜美声线',
  ),
  (
    id: '茉莉',
    displayName: '茉莉 (女声)',
    profileName: 'MiMo-茉莉',
    gender: 'female',
    description: '预设音色 · 茉莉 — 温柔舒缓声线',
  ),
  (
    id: '苏打',
    displayName: '苏打',
    profileName: 'MiMo-苏打',
    gender: 'neutral',
    description: '预设音色 · 苏打 — 轻快明朗声线',
  ),
  (
    id: '白桦',
    displayName: '白桦 (男声)',
    profileName: 'MiMo-白桦',
    gender: 'male',
    description: '预设音色 · 白桦 — 沉稳温暖男声',
  ),
  (
    id: 'Mia',
    displayName: 'Mia',
    profileName: 'MiMo-Mia',
    gender: 'female',
    description: '预设音色 · Mia — 自然流畅双语女声',
  ),
  (
    id: 'Chloe',
    displayName: 'Chloe',
    profileName: 'MiMo-Chloe',
    gender: 'female',
    description: '预设音色 · Chloe — 知性清晰声线',
  ),
  (
    id: 'Milo',
    displayName: 'Milo',
    profileName: 'MiMo-Milo',
    gender: 'male',
    description: '预设音色 · Milo — 温和青年男声',
  ),
  (
    id: 'Dean',
    displayName: 'Dean',
    profileName: 'MiMo-Dean',
    gender: 'male',
    description: '预设音色 · Dean — 稳重旁白男声',
  ),
];

const List<String> _mimoModels = <String>[
  'mimo-v2.5-tts',
  'mimo-v2-tts',
  'mimo-v2.5-tts-voicedesign',
];

enum _TopMenuAction { builtIn, importOnline, newHttp, restoreDefaults }

enum _RowMenuAction { activate, preview, duplicate, delete }

enum _BatchMenuAction {
  addBuiltIn,
  importOnline,
  activateSelected,
  deleteSelected,
}

class TtsManageScreen extends StatefulWidget {
  const TtsManageScreen({
    super.key,
    required this.settings,
    required this.onUpdateTtsSettings,
    this.onLoadSystemVoices,
    this.onTestSpeak,
    this.onStopTestSpeak,
    this.onFetchOnlineTtsUrl,
    this.onPickOnlineTtsFile,
  });

  final TtsSettings settings;
  final ValueChanged<TtsSettings> onUpdateTtsSettings;
  final Future<List<TtsVoiceItem>> Function()? onLoadSystemVoices;
  final Future<void> Function(TtsSettings previewSettings, String sampleText)?
  onTestSpeak;
  final Future<void> Function()? onStopTestSpeak;
  final Future<String> Function(String url)? onFetchOnlineTtsUrl;
  final Future<String?> Function()? onPickOnlineTtsFile;

  @override
  State<TtsManageScreen> createState() => _TtsManageScreenState();
}

class _TtsManageScreenState extends State<TtsManageScreen> {
  static const String _defaultSampleText =
      '这是听书语音测试，当前朗读引擎工作正常。';

  final TextEditingController _searchC = TextEditingController();
  final GlobalKey _topMenuKey = GlobalKey();
  final GlobalKey _batchMoreKey = GlobalKey();
  final Set<String> _checkedIds = <String>{};

  String _searchQuery = '';
  List<TtsVoiceItem> _systemVoices = const <TtsVoiceItem>[];
  bool _loadingVoices = false;

  List<TtsProfile> get _profiles => widget.settings.effectiveProfiles;

  List<TtsProfile> get _filteredProfiles {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _profiles;
    return _profiles
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.voice.toLowerCase().contains(q) ||
              p.engine.label.toLowerCase().contains(q),
        )
        .toList(growable: false);
  }

  @override
  void didUpdateWidget(covariant TtsManageScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final validIds = _profiles.map((p) => p.id).toSet();
    _checkedIds.removeWhere((id) => !validIds.contains(id));
  }

  @override
  void dispose() {
    unawaited(widget.onStopTestSpeak?.call());
    _searchC.dispose();
    super.dispose();
  }

  void _commitProfiles(
    List<TtsProfile> nextProfiles, {
    TtsProfile? activate,
  }) {
    if (activate != null) {
      widget.onUpdateTtsSettings(
        widget.settings.applyProfile(
          activate,
          updatedProfiles: nextProfiles,
          customized: true,
        ),
      );
      return;
    }

    final currentActive = _findActiveProfile(nextProfiles);
    if (currentActive != null) {
      widget.onUpdateTtsSettings(
        widget.settings.applyProfile(
          currentActive,
          updatedProfiles: nextProfiles,
          customized: true,
        ),
      );
    } else {
      widget.onUpdateTtsSettings(
        widget.settings.copyWith(
          profiles: nextProfiles,
          activeProfileId: '',
          profilesCustomized: true,
        ),
      );
    }
  }

  TtsProfile? _findActiveProfile(List<TtsProfile> list) {
    for (final p in list) {
      if (widget.settings.isProfileActive(p)) return p;
    }
    return null;
  }

  void _addProfile(TtsProfile profile, {bool activateIfSingle = false}) {
    final list = List<TtsProfile>.from(_profiles);
    if (list.any((p) => p.id == profile.id)) return;
    list.add(profile);
    _commitProfiles(
      list,
      activate: (activateIfSingle && list.length == 1) ? profile : null,
    );
  }

  void _addAllMissing(List<TtsProfile> candidates) {
    final list = List<TtsProfile>.from(_profiles);
    final existing = list.map((p) => p.id).toSet();
    var added = 0;
    for (final item in candidates) {
      if (existing.add(item.id)) {
        list.add(item);
        added++;
      }
    }
    if (added > 0) {
      _commitProfiles(list);
    }
  }

  void _upsertProfile(TtsProfile updated, {bool activate = false}) {
    final list = List<TtsProfile>.from(_profiles);
    final idx = list.indexWhere((p) => p.id == updated.id);
    if (idx >= 0) {
      list[idx] = updated;
    } else {
      list.add(updated);
    }
    final isCurrent = widget.settings.isProfileActive(updated);
    _commitProfiles(
      list,
      activate: (activate || isCurrent) ? updated : null,
    );
  }

  void _deleteProfiles(Set<String> ids) {
    if (ids.isEmpty) return;
    final list = _profiles.where((p) => !ids.contains(p.id)).toList();
    setState(() => _checkedIds.removeAll(ids));
    final fallback = list.isNotEmpty ? _findActiveProfile(list) ?? list.first : null;
    _commitProfiles(list, activate: fallback);
  }

  Future<void> _previewProfile(TtsProfile profile, [String? customText]) async {
    final tester = widget.onTestSpeak;
    if (tester == null) return;
    final previewSettings = widget.settings.applyProfile(profile);
    final sample = (customText != null && customText.trim().isNotEmpty)
        ? customText.trim()
        : _defaultSampleText;
    try {
      await tester(previewSettings, sample);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$error')),
        );
      }
    }
  }

  Future<void> _refreshSystemVoices([VoidCallback? refreshSheet]) async {
    final loader = widget.onLoadSystemVoices;
    if (loader == null || _loadingVoices) return;
    setState(() => _loadingVoices = true);
    refreshSheet?.call();
    try {
      final voices = await loader();
      if (mounted) {
        setState(() {
          _systemVoices = voices;
          _loadingVoices = false;
        });
        refreshSheet?.call();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingVoices = false);
        refreshSheet?.call();
      }
    }
  }

  Future<void> _openTopMenu() async {
    final action = await showFloatingMenu<_TopMenuAction>(
      context: context,
      anchorKey: _topMenuKey,
      items: const <FloatingMenuItem<_TopMenuAction>>[
        FloatingMenuItem(
          value: _TopMenuAction.builtIn,
          label: '添加内置引擎',
          icon: Icons.auto_awesome_rounded,
        ),
        FloatingMenuItem(
          value: _TopMenuAction.importOnline,
          label: '导入在线 TTS 规则',
          icon: Icons.download_rounded,
        ),
        FloatingMenuItem(
          value: _TopMenuAction.newHttp,
          label: '新建在线 HTTP 规则',
          icon: Icons.add_link_rounded,
        ),
        FloatingMenuItem(
          value: _TopMenuAction.restoreDefaults,
          label: '恢复默认列表',
          icon: Icons.restart_alt_rounded,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _TopMenuAction.builtIn:
        await _showBuiltInEngineSheet();
      case _TopMenuAction.importOnline:
        await _showImportOnlineRulesSheet();
      case _TopMenuAction.newHttp:
        final custom = TtsProfile(
          id: 'http_${DateTime.now().millisecondsSinceEpoch}',
          name: '在线-HTTP朗读',
          engine: TtsEngineType.readAloud,
          readAloudMode: ReadAloudMode.httpTemplate,
          urlTemplate: widget.settings.httpUrlTemplate,
          headersJson: widget.settings.httpHeadersJson,
          contentType: widget.settings.httpContentType,
        );
        await _showEditProfileSheet(custom, isNew: true);
      case _TopMenuAction.restoreDefaults:
        setState(() => _checkedIds.clear());
        widget.onUpdateTtsSettings(
          widget.settings.copyWith(
            profiles: const <TtsProfile>[],
            activeProfileId: '',
            profilesCustomized: false,
          ),
        );
    }
  }

  Future<void> _openRowMenu(GlobalKey anchorKey, TtsProfile profile) async {
    final action = await showFloatingMenu<_RowMenuAction>(
      context: context,
      anchorKey: anchorKey,
      items: const <FloatingMenuItem<_RowMenuAction>>[
        FloatingMenuItem(
          value: _RowMenuAction.activate,
          label: '设为当前默认',
          icon: Icons.check_circle_outline_rounded,
        ),
        FloatingMenuItem(
          value: _RowMenuAction.preview,
          label: '试听当前音色',
          icon: Icons.volume_up_rounded,
        ),
        FloatingMenuItem(
          value: _RowMenuAction.duplicate,
          label: '复制一条配置',
          icon: Icons.copy_rounded,
        ),
        FloatingMenuItem(
          value: _RowMenuAction.delete,
          label: '删除',
          icon: Icons.delete_outline_rounded,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _RowMenuAction.activate:
        _commitProfiles(_profiles, activate: profile);
      case _RowMenuAction.preview:
        await _previewProfile(profile);
      case _RowMenuAction.duplicate:
        final copy = profile.copyWith(
          id: '${profile.id}_copy_${DateTime.now().millisecondsSinceEpoch}',
          name: '${profile.name} 副本',
        );
        _upsertProfile(copy);
      case _RowMenuAction.delete:
        _deleteProfiles(<String>{profile.id});
    }
  }

  Future<void> _openBatchMoreMenu() async {
    final count = _checkedIds.length;
    final action = await showFloatingMenu<_BatchMenuAction>(
      context: context,
      anchorKey: _batchMoreKey,
      items: <FloatingMenuItem<_BatchMenuAction>>[
        const FloatingMenuItem(
          value: _BatchMenuAction.addBuiltIn,
          label: '添加内置引擎',
          icon: Icons.add_rounded,
        ),
        const FloatingMenuItem(
          value: _BatchMenuAction.importOnline,
          label: '导入在线 TTS 规则',
          icon: Icons.download_rounded,
        ),
        if (count == 1)
          const FloatingMenuItem(
            value: _BatchMenuAction.activateSelected,
            label: '设为当前默认',
            icon: Icons.check_circle_outline_rounded,
          ),
        if (count > 0)
          FloatingMenuItem(
            value: _BatchMenuAction.deleteSelected,
            label: '删除所选 ($count)',
            icon: Icons.delete_outline_rounded,
          ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _BatchMenuAction.addBuiltIn:
        await _showBuiltInEngineSheet();
      case _BatchMenuAction.importOnline:
        await _showImportOnlineRulesSheet();
      case _BatchMenuAction.activateSelected:
        final targetId = _checkedIds.first;
        for (final p in _profiles) {
          if (p.id == targetId) {
            _commitProfiles(_profiles, activate: p);
            break;
          }
        }
      case _BatchMenuAction.deleteSelected:
        _deleteProfiles(Set<String>.from(_checkedIds));
    }
  }

  Future<void> _showBuiltInEngineSheet() async {
    await showFloatingSheet<void>(
      context: context,
      title: '内置引擎',
      builder: (sheetCtx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _EngineBannerCard(
              icon: Icons.record_voice_over_rounded,
              title: '大声朗读',
              subtitle: '大声朗读 · 中文角色（微软 Edge）',
              color: const Color(0xFF1E88E5),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                unawaited(_showEdgeVoicesSheet());
              },
            ),
            const SizedBox(height: 12),
            _EngineBannerCard(
              icon: Icons.mic_rounded,
              title: 'MiMo 引擎',
              subtitle: '小米 MiMo · 预设 / 音色设计',
              color: const Color(0xFF8E24AA),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                unawaited(_showMimoVoicesSheet());
              },
            ),
            const SizedBox(height: 12),
            _EngineBannerCard(
              icon: Icons.smartphone_rounded,
              title: '原生 TTS',
              subtitle: '系统内置语音 · 离线免配置',
              color: const Color(0xFF009688),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                unawaited(_showSystemVoicesSheet());
              },
            ),
          ],
        );
      },
    );
  }

  TtsProfile _edgeProfileFromPreset(_RolePreset preset) => TtsProfile(
    id: 'edge_${preset.id}',
    name: preset.profileName,
    engine: TtsEngineType.readAloud,
    readAloudMode: ReadAloudMode.edgeWebSocket,
    voice: preset.id,
    pitch: widget.settings.edgePitch,
    speechRate: widget.settings.speechRate,
  );

  TtsProfile _mimoProfileFromPreset(_RolePreset preset) => TtsProfile(
    id: 'mimo_${preset.id}',
    name: preset.profileName,
    engine: TtsEngineType.mimo,
    voice: preset.id,
    baseUrl: widget.settings.mimoBaseUrl,
    apiKey: widget.settings.mimoApiKey,
    model: widget.settings.mimoModel,
    stylePrompt: widget.settings.mimoStylePrompt,
    audioFormat: widget.settings.mimoAudioFormat,
    speechRate: widget.settings.speechRate,
  );

  Future<void> _showEdgeVoicesSheet() async {
    await showFloatingSheet<void>(
      context: context,
      title: '大声朗读 · 中文角色',
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final addedIds = _profiles.map((p) => p.id).toSet();
            final missing = _edgeRolePresets
                .where((r) => !addedIds.contains('edge_${r.id}'))
                .toList(growable: false);
            return _VoicePickerSheetBody(
              remainingCount: missing.length,
              onImportAll: missing.isEmpty
                  ? null
                  : () {
                      _addAllMissing(
                        missing.map(_edgeProfileFromPreset).toList(),
                      );
                      setSheetState(() {});
                    },
              items: _edgeRolePresets,
              isAdded: (r) => addedIds.contains('edge_${r.id}'),
              onTapItem: (r) {
                if (addedIds.contains('edge_${r.id}')) return;
                _addProfile(_edgeProfileFromPreset(r));
                setSheetState(() {});
              },
            );
          },
        );
      },
    );
  }

  Future<void> _showMimoVoicesSheet() async {
    await showFloatingSheet<void>(
      context: context,
      title: 'MiMo 引擎 · 音色选择',
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final tokens = context.tokens;
            final addedIds = _profiles.map((p) => p.id).toSet();
            final missing = _mimoRolePresets
                .where((r) => !addedIds.contains('mimo_${r.id}'))
                .toList(growable: false);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.settings.mimoApiKey.trim().isEmpty) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '提示：添加音色后，点击列表右侧编辑图标填入小米 MiMo API Key 即可播放。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                _VoicePickerSheetBody(
                  remainingCount: missing.length,
                  onImportAll: missing.isEmpty
                      ? null
                      : () {
                          _addAllMissing(
                            missing.map(_mimoProfileFromPreset).toList(),
                          );
                          setSheetState(() {});
                        },
                  items: _mimoRolePresets,
                  isAdded: (r) => addedIds.contains('mimo_${r.id}'),
                  onTapItem: (r) {
                    if (addedIds.contains('mimo_${r.id}')) return;
                    _addProfile(_mimoProfileFromPreset(r));
                    setSheetState(() {});
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showSystemVoicesSheet() async {
    await showFloatingSheet<void>(
      context: context,
      title: '原生 TTS · 系统音色',
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final tokens = context.tokens;
            final addedIds = _profiles.map((p) => p.id).toSet();
            final defaultAdded = addedIds.contains('system_default');
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '使用设备系统自带 TTS 离线朗读',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ),
                    MinimalPill(
                      label: _loadingVoices ? '扫描中...' : '扫描系统音色',
                      onTap: widget.onLoadSystemVoices == null || _loadingVoices
                          ? null
                          : () => unawaited(
                              _refreshSystemVoices(() => setSheetState(() {})),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _RoleCardRow(
                  title: '系统默认语音',
                  subtitle: '跟随设备当前默认 TTS 引擎与音色，无需额外配置',
                  gender: 'neutral',
                  added: defaultAdded,
                  onTap: () {
                    if (defaultAdded) return;
                    _addProfile(
                      const TtsProfile(
                        id: 'system_default',
                        name: '原生-系统语音',
                        engine: TtsEngineType.system,
                        voiceLocale: 'zh-CN',
                        pitch: '1.0',
                      ),
                    );
                    setSheetState(() {});
                  },
                ),
                for (final v in _systemVoices) ...<Widget>[
                  const SizedBox(height: 8),
                  _RoleCardRow(
                    title: v.name,
                    subtitle: v.locale.isEmpty ? '系统音色' : '语言区域 · ${v.locale}',
                    gender: 'neutral',
                    added: addedIds.contains('system_${v.name}'),
                    onTap: () {
                      final id = 'system_${v.name}';
                      if (addedIds.contains(id)) return;
                      _addProfile(
                        TtsProfile(
                          id: id,
                          name: '原生-${v.name}',
                          engine: TtsEngineType.system,
                          voice: v.name,
                          voiceLocale: v.locale,
                          pitch: '1.0',
                        ),
                      );
                      setSheetState(() {});
                    },
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  int _importLegadoJson(String rawJson) {
    final parsed = TtsProfile.parseLegadoHttpTtsJson(rawJson);
    if (parsed.isEmpty) return 0;
    final list = List<TtsProfile>.from(_profiles);
    for (final item in parsed) {
      final idx = list.indexWhere((p) => p.id == item.id);
      if (idx >= 0) {
        list[idx] = item;
      } else {
        list.add(item);
      }
    }
    _commitProfiles(list, activate: parsed.first);
    return parsed.length;
  }

  Future<void> _showImportOnlineRulesSheet() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await showFloatingSheet<void>(
      context: context,
      title: '导入在线 TTS 规则',
      builder: (sheetCtx) => _ImportOnlineRulesSheetBody(
        onImportJson: _importLegadoJson,
        onFetchUrl: widget.onFetchOnlineTtsUrl,
        onPickFile: widget.onPickOnlineTtsFile,
        onDone: (count) {
          Navigator.of(sheetCtx).pop();
          messenger?.showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('已导入 $count 条在线 TTS 规则'),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showEditProfileSheet(
    TtsProfile initial, {
    bool isNew = false,
  }) async {
    await showFloatingSheet<void>(
      context: context,
      title: isNew ? '新建 TTS 引擎' : '编辑 TTS 引擎',
      builder: (sheetCtx) => _EditProfileSheetBody(
        initial: initial,
        defaultSampleText: _defaultSampleText,
        canTestSpeak: widget.onTestSpeak != null,
        onTestSpeak: (edited, sample) async {
          final preview = widget.settings.applyProfile(edited);
          await widget.onTestSpeak!(preview, sample);
        },
        onStopTestSpeak: widget.onStopTestSpeak,
        onSave: (saved) {
          _upsertProfile(saved, activate: isNew);
          Navigator.of(sheetCtx).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final profiles = _profiles;
    final filtered = _filteredProfiles;
    final totalCount = profiles.length;
    final selectedCount = _checkedIds.length;
    final allChecked = totalCount > 0 && selectedCount == totalCount;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(
                finish.pageGutter,
                10,
                finish.pageGutter,
                10,
              ),
              child: Row(
                children: <Widget>[
                  _CircleHeaderButton(
                    tooltip: '返回',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FloatingCard(
                      elevated: false,
                      role: AppSurfaceRole.input,
                      borderRadius: 99,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchC,
                              onChanged: (v) => setState(() => _searchQuery = v),
                              style: TextStyle(
                                color: tokens.inkPrimary,
                                fontSize: 13.5,
                              ),
                              decoration: InputDecoration(
                                hintText: '搜索TTS引擎',
                                hintStyle: TextStyle(
                                  color: tokens.inkMuted,
                                  fontSize: 13,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _CircleHeaderButton(
                    tooltip: '添加内置引擎',
                    icon: Icons.add_rounded,
                    onTap: _showBuiltInEngineSheet,
                  ),
                  const SizedBox(width: 6),
                  _CircleHeaderButton(
                    key: _topMenuKey,
                    tooltip: '更多选项',
                    icon: Icons.more_vert_rounded,
                    onTap: _openTopMenu,
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.record_voice_over_outlined,
                              size: 40,
                              color: tokens.inkMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              profiles.isEmpty
                                  ? '暂无朗读引擎配置'
                                  : '未找到匹配的 TTS 引擎',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: tokens.inkSecondary),
                            ),
                            const SizedBox(height: 14),
                            MinimalPill(
                              label: '添加内置引擎',
                              selected: true,
                              onTap: _showBuiltInEngineSheet,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        finish.pageGutter,
                        4,
                        finish.pageGutter,
                        16,
                      ),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final profile = filtered[index];
                        final active = widget.settings.isProfileActive(profile);
                        final checked = _checkedIds.contains(profile.id);
                        return _TtsProfileRow(
                          profile: profile,
                          active: active,
                          checked: checked,
                          onToggleChecked: () => setState(() {
                            if (checked) {
                              _checkedIds.remove(profile.id);
                            } else {
                              _checkedIds.add(profile.id);
                            }
                          }),
                          onActivate: () =>
                              _commitProfiles(profiles, activate: profile),
                          onEdit: () => unawaited(_showEditProfileSheet(profile)),
                          onOpenMenu: (rowKey) =>
                              unawaited(_openRowMenu(rowKey, profile)),
                        );
                      },
                    ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                finish.pageGutter,
                8,
                finish.pageGutter,
                12,
              ),
              child: Row(
                children: <Widget>[
                  MinimalPill(
                    label: '全选 ($selectedCount/$totalCount)',
                    selected: allChecked,
                    onTap: totalCount == 0
                        ? null
                        : () => setState(() {
                            if (allChecked) {
                              _checkedIds.clear();
                            } else {
                              _checkedIds
                                ..clear()
                                ..addAll(profiles.map((p) => p.id));
                            }
                          }),
                  ),
                  const Spacer(),
                  MinimalPill(
                    label: '反选',
                    onTap: totalCount == 0
                        ? null
                        : () => setState(() {
                            final all = profiles.map((p) => p.id).toSet();
                            final next = all.difference(_checkedIds);
                            _checkedIds
                              ..clear()
                              ..addAll(next);
                          }),
                  ),
                  const SizedBox(width: 8),
                  MinimalPill(
                    key: _batchMoreKey,
                    label: '更多',
                    onTap: _openBatchMoreMenu,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleHeaderButton extends StatelessWidget {
  const _CircleHeaderButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.cardSurface,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 20, color: tokens.inkPrimary),
          ),
        ),
      ),
    );
  }
}

class _TtsProfileRow extends StatefulWidget {
  const _TtsProfileRow({
    required this.profile,
    required this.active,
    required this.checked,
    required this.onToggleChecked,
    required this.onActivate,
    required this.onEdit,
    required this.onOpenMenu,
  });

  final TtsProfile profile;
  final bool active;
  final bool checked;
  final VoidCallback onToggleChecked;
  final VoidCallback onActivate;
  final VoidCallback onEdit;
  final void Function(GlobalKey anchorKey) onOpenMenu;

  @override
  State<_TtsProfileRow> createState() => _TtsProfileRowState();
}

class _TtsProfileRowState extends State<_TtsProfileRow> {
  final GlobalKey _menuKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final profile = widget.profile;

    return Material(
      color: widget.active
          ? tokens.accent.withValues(alpha: 0.08)
          : tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: widget.active ? tokens.accent : tokens.hairlineBorder,
          width: widget.active ? 1.2 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onActivate,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: <Widget>[
              Checkbox(
                value: widget.checked,
                onChanged: (_) => widget.onToggleChecked(),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontWeight: widget.active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: tokens.inkPrimary,
                                ),
                          ),
                        ),
                        if (widget.active) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '使用中',
                              style: TextStyle(
                                color: tokens.accent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (profile.engine == TtsEngineType.mimo &&
                        profile.apiKey.trim().isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '需配置 API Key',
                          style: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '编辑',
                onPressed: widget.onEdit,
                icon: Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: tokens.inkSecondary,
                ),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                key: _menuKey,
                tooltip: '更多',
                onPressed: () => widget.onOpenMenu(_menuKey),
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: tokens.inkSecondary,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EngineBannerCard extends StatelessWidget {
  const _EngineBannerCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: <Widget>[
              Icon(icon, color: Colors.white, size: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoicePickerSheetBody extends StatelessWidget {
  const _VoicePickerSheetBody({
    required this.remainingCount,
    required this.onImportAll,
    required this.items,
    required this.isAdded,
    required this.onTapItem,
  });

  final int remainingCount;
  final VoidCallback? onImportAll;
  final List<_RolePreset> items;
  final bool Function(_RolePreset item) isAdded;
  final void Function(_RolePreset item) onTapItem;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                remainingCount == 0
                    ? '全部角色均已添加'
                    : '可一键批量导入，剩余未添加：$remainingCount 个',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: onImportAll,
              icon: const Icon(Icons.done_all_rounded, size: 16),
              label: Text(onImportAll == null ? '已全部导入' : '一键导入全部'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                shape: const StadiumBorder(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final item in items) ...<Widget>[
          _RoleCardRow(
            title: item.displayName,
            subtitle: item.description,
            gender: item.gender,
            added: isAdded(item),
            onTap: () => onTapItem(item),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 4),
        Text(
          '点击单个角色可添加对应引擎；右上角按钮可一键导入全部。',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: tokens.inkMuted,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}

class _RoleCardRow extends StatelessWidget {
  const _RoleCardRow({
    required this.title,
    required this.subtitle,
    required this.gender,
    required this.added,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String gender;
  final bool added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final IconData genderIcon;
    final Color genderColor;
    switch (gender) {
      case 'female':
        genderIcon = Icons.female_rounded;
        genderColor = const Color(0xFFE91E63);
      case 'male':
        genderIcon = Icons.male_rounded;
        genderColor = const Color(0xFF1E88E5);
      default:
        genderIcon = Icons.graphic_eq_rounded;
        genderColor = tokens.accent;
    }

    return Material(
      color: tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: tokens.hairlineBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: added ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(genderIcon, size: 20, color: genderColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: tokens.inkPrimary,
                                ),
                          ),
                        ),
                        if (added) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '已添加',
                              style: TextStyle(
                                color: tokens.accent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.inkSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportOnlineRulesSheetBody extends StatefulWidget {
  const _ImportOnlineRulesSheetBody({
    required this.onImportJson,
    required this.onFetchUrl,
    required this.onPickFile,
    required this.onDone,
  });

  final int Function(String rawJson) onImportJson;
  final Future<String> Function(String url)? onFetchUrl;
  final Future<String?> Function()? onPickFile;
  final ValueChanged<int> onDone;

  @override
  State<_ImportOnlineRulesSheetBody> createState() =>
      _ImportOnlineRulesSheetBodyState();
}

class _ImportOnlineRulesSheetBodyState
    extends State<_ImportOnlineRulesSheetBody> {
  final TextEditingController _inputC = TextEditingController();
  bool _importing = false;
  String? _errorText;

  @override
  void dispose() {
    _inputC.dispose();
    super.dispose();
  }

  Future<void> _runImport(Future<String?> Function() loadRaw) async {
    setState(() {
      _importing = true;
      _errorText = null;
    });
    try {
      final raw = await loadRaw();
      if (!mounted) return;
      if (raw == null || raw.trim().isEmpty) {
        setState(() => _importing = false);
        return;
      }
      final count = widget.onImportJson(raw);
      if (!mounted) return;
      if (count == 0) {
        setState(() {
          _importing = false;
          _errorText = '未识别到有效的 Legado HttpTTS 规则（需包含 name 与 url）';
        });
        return;
      }
      widget.onDone(count);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _errorText = '导入失败: $err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FloatingInput(
          controller: _inputC,
          label: '粘贴规则 JSON 或规则链接',
          hint:
              '支持开源阅读 HttpTTS JSON 数组/对象（含 name、url、header、contentType），或 http(s)://... 订阅链接',
          literal: true,
          minLines: 4,
          maxLines: 7,
        ),
        if (_errorText != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            _errorText!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (widget.onPickFile != null)
              MinimalPill(
                label: '本地 JSON 文件',
                icon: Icons.folder_open_outlined,
                onTap: _importing
                    ? null
                    : () => unawaited(_runImport(() => widget.onPickFile!())),
              ),
            MinimalPill(
              label: _importing ? '导入中...' : '解析并导入',
              icon: Icons.check_rounded,
              selected: true,
              onTap: _importing
                  ? null
                  : () => unawaited(
                      _runImport(() async {
                        final text = _inputC.text.trim();
                        if (text.isEmpty) {
                          throw StateError('请先粘贴 JSON 或输入规则网址');
                        }
                        if (text.startsWith('http://') ||
                            text.startsWith('https://')) {
                          final fetcher = widget.onFetchUrl;
                          if (fetcher == null) {
                            throw StateError('当前环境不支持网络链接拉取，请直接粘贴 JSON');
                          }
                          return fetcher(text);
                        }
                        return text;
                      }),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

class _EditProfileSheetBody extends StatefulWidget {
  const _EditProfileSheetBody({
    required this.initial,
    required this.defaultSampleText,
    required this.canTestSpeak,
    required this.onTestSpeak,
    required this.onStopTestSpeak,
    required this.onSave,
  });

  final TtsProfile initial;
  final String defaultSampleText;
  final bool canTestSpeak;
  final Future<void> Function(TtsProfile edited, String sampleText) onTestSpeak;
  final Future<void> Function()? onStopTestSpeak;
  final ValueChanged<TtsProfile> onSave;

  @override
  State<_EditProfileSheetBody> createState() => _EditProfileSheetBodyState();
}

class _EditProfileSheetBodyState extends State<_EditProfileSheetBody> {
  late final TextEditingController _nameC;
  late final TextEditingController _voiceC;
  late final TextEditingController _pitchC;
  late final TextEditingController _baseUrlC;
  late final TextEditingController _apiKeyC;
  late final TextEditingController _modelC;
  late final TextEditingController _styleC;
  late final TextEditingController _urlTemplateC;
  late final TextEditingController _headersC;
  late final TextEditingController _contentTypeC;
  late final TextEditingController _sampleC;

  late double _rate;
  bool _testing = false;
  String? _statusMsg;
  bool _statusError = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _nameC = TextEditingController(text: p.name);
    _voiceC = TextEditingController(text: p.voice);
    _pitchC = TextEditingController(
      text: p.pitch.isEmpty
          ? (p.engine == TtsEngineType.system ? '1.0' : '+0Hz')
          : p.pitch,
    );
    _baseUrlC = TextEditingController(
      text: p.baseUrl.isEmpty
          ? (p.engine == TtsEngineType.mimo
                ? TtsSettings.defaultMimoBaseUrl
                : TtsSettings.defaultLocalOpenAiBaseUrl)
          : p.baseUrl,
    );
    _apiKeyC = TextEditingController(text: p.apiKey);
    _modelC = TextEditingController(
      text: p.model.isEmpty
          ? (p.engine == TtsEngineType.mimo
                ? TtsSettings.defaultMimoModel
                : TtsSettings.defaultLocalOpenAiModel)
          : p.model,
    );
    _styleC = TextEditingController(text: p.stylePrompt);
    _urlTemplateC = TextEditingController(text: p.urlTemplate);
    _headersC = TextEditingController(text: p.headersJson);
    _contentTypeC = TextEditingController(text: p.contentType);
    _sampleC = TextEditingController(text: widget.defaultSampleText);
    _rate = p.speechRate;
  }

  @override
  void dispose() {
    _nameC.dispose();
    _voiceC.dispose();
    _pitchC.dispose();
    _baseUrlC.dispose();
    _apiKeyC.dispose();
    _modelC.dispose();
    _styleC.dispose();
    _urlTemplateC.dispose();
    _headersC.dispose();
    _contentTypeC.dispose();
    _sampleC.dispose();
    super.dispose();
  }

  TtsProfile _buildEdited() => widget.initial.copyWith(
    name: _nameC.text.trim().isEmpty ? widget.initial.name : _nameC.text.trim(),
    voice: _voiceC.text.trim(),
    pitch: _pitchC.text.trim(),
    speechRate: _rate,
    baseUrl: _baseUrlC.text.trim(),
    apiKey: _apiKeyC.text.trim(),
    model: _modelC.text.trim(),
    stylePrompt: _styleC.text.trim(),
    urlTemplate: _urlTemplateC.text.trim(),
    headersJson: _headersC.text.trim(),
    contentType: _contentTypeC.text.trim(),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final initial = widget.initial;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FloatingInput(
          controller: _nameC,
          label: '显示名称',
          hint: '例如：大声朗读-晓晓(女声)',
        ),
        const SizedBox(height: 12),
        if (initial.engine == TtsEngineType.readAloud &&
            initial.readAloudMode == ReadAloudMode.edgeWebSocket) ...<Widget>[
          FloatingInput(
            controller: _voiceC,
            label: '音色名称（Voice）',
            hint: 'zh-CN-XiaoxiaoNeural',
            literal: true,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _pitchC,
            label: '音调偏移（Pitch）',
            hint: '+0Hz',
            literal: true,
          ),
        ] else if (initial.engine == TtsEngineType.mimo) ...<Widget>[
          FloatingInput(
            controller: _apiKeyC,
            label: 'MiMo API Key',
            hint: '输入小米 MiMo API Key',
            literal: true,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _baseUrlC,
            label: 'API Base URL',
            hint: TtsSettings.defaultMimoBaseUrl,
            literal: true,
          ),
          const SizedBox(height: 10),
          Text('模型', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final m in _mimoModels)
                MinimalPill(
                  label: m,
                  selected: _modelC.text.trim() == m,
                  onTap: () => setState(() => _modelC.text = m),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _voiceC,
            label: '音色（Voice）',
            hint: 'mimo_default / 冰糖 / 茉莉',
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _styleC,
            label: '风格提示词（可选）',
            hint: '自然流畅、清晰沉稳的有声书旁白语气',
            maxLines: 2,
          ),
        ] else if (initial.engine == TtsEngineType.readAloud &&
            initial.readAloudMode == ReadAloudMode.openAiSpeech) ...<Widget>[
          FloatingInput(
            controller: _baseUrlC,
            label: '服务地址（Base URL）',
            hint: 'http://192.168.1.x:8880/v1',
            literal: true,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _modelC,
            label: '模型名称（Model）',
            hint: 'kokoro',
            literal: true,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _voiceC,
            label: '音色名称（Voice）',
            hint: 'zf_xiaoxiao',
            literal: true,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _apiKeyC,
            label: 'API Key（可留空）',
            literal: true,
          ),
        ] else if (initial.engine == TtsEngineType.readAloud &&
            initial.readAloudMode == ReadAloudMode.httpTemplate) ...<Widget>[
          FloatingInput(
            controller: _urlTemplateC,
            label: 'HTTP 请求规则（url）',
            hint:
                'https://api.example.com/tts,{"method":"POST","body":"text={{java.encodeURI(speakText)}}&speed={{speakSpeed}}"}',
            literal: true,
            maxLines: 3,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _headersC,
            label: '请求头 JSON（header，可选）',
            hint: '{"Authorization": "Bearer ..."}',
            literal: true,
            maxLines: 2,
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _contentTypeC,
            label: '音频类型（contentType，可选）',
            hint: 'audio/mpeg',
            literal: true,
          ),
        ] else ...<Widget>[
          FloatingInput(
            controller: _voiceC,
            label: '系统音色名（留空使用设备默认）',
            hint: '系统默认语音',
          ),
          const SizedBox(height: 10),
          FloatingInput(
            controller: _pitchC,
            label: '音调（0.5 ~ 2.0）',
            hint: '1.0',
            literal: true,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Text(
              '语速',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Expanded(
              child: Slider(
                value: _rate,
                min: 0.5,
                max: 2.5,
                divisions: 20,
                label: '${_rate.toStringAsFixed(1)}x',
                onChanged: (v) => setState(() {
                  _rate = (v * 10).round() / 10.0;
                }),
              ),
            ),
            Text('${_rate.toStringAsFixed(1)}x'),
          ],
        ),
        const SizedBox(height: 8),
        FloatingInput(
          controller: _sampleC,
          label: '试听文本',
          maxLines: 2,
        ),
        if (_statusMsg != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            _statusMsg!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _statusError
                  ? Theme.of(context).colorScheme.error
                  : tokens.accent,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            MinimalPill(
              label: _testing ? '停止试听' : '试听',
              onTap: !widget.canTestSpeak
                  ? null
                  : () async {
                      if (_testing) {
                        await widget.onStopTestSpeak?.call();
                        if (!mounted) return;
                        setState(() {
                          _testing = false;
                          _statusError = false;
                          _statusMsg = '已停止试听';
                        });
                        return;
                      }
                      setState(() {
                        _testing = true;
                        _statusError = false;
                        _statusMsg = '正在合成试听...';
                      });
                      try {
                        await widget.onTestSpeak(
                          _buildEdited(),
                          _sampleC.text.trim().isEmpty
                              ? widget.defaultSampleText
                              : _sampleC.text.trim(),
                        );
                        if (mounted) {
                          setState(() {
                            _testing = false;
                            _statusError = false;
                            _statusMsg = '已开始播放';
                          });
                        }
                      } catch (err) {
                        if (mounted) {
                          setState(() {
                            _testing = false;
                            _statusError = true;
                            _statusMsg = '$err';
                          });
                        }
                      }
                    },
            ),
            const Spacer(),
            MinimalPill(
              label: '保存',
              selected: true,
              onTap: () => widget.onSave(_buildEdited()),
            ),
          ],
        ),
      ],
    );
  }
}
