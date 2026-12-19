import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

typedef ProviderModelFetcher =
    Future<List<String>> Function(String baseUrl, String apiKey);

/// Opens a floating sheet to create or edit an [AiProviderConfig].
Future<void> showAiProviderEditorSheet({
  required BuildContext context,
  AiProviderConfig? initialProvider,
  ProviderModelFetcher? onFetchModels,
  required ValueChanged<AiProviderConfig> onSave,
}) {
  return showFloatingSheet<void>(
    context: context,
    title: initialProvider == null ? '新增 Provider 配置' : '编辑 Provider 配置',
    builder: (sheetContext) => _AiProviderEditorSheetBody(
      initialProvider: initialProvider,
      onFetchModels: onFetchModels,
      onSave: (provider) {
        onSave(provider);
        Navigator.of(sheetContext).pop();
      },
    ),
  );
}

/// Infers a readable provider label from [baseUrl] when none was typed.
String inferProviderName(String baseUrl, {String fallback = '默认 Provider'}) {
  final uri = Uri.tryParse(baseUrl.trim());
  if (uri != null && uri.host.trim().isNotEmpty) {
    return uri.host.trim();
  }
  return fallback;
}

class _AiProviderEditorSheetBody extends StatefulWidget {
  const _AiProviderEditorSheetBody({
    this.initialProvider,
    this.onFetchModels,
    required this.onSave,
  });

  final AiProviderConfig? initialProvider;
  final ProviderModelFetcher? onFetchModels;
  final ValueChanged<AiProviderConfig> onSave;

  @override
  State<_AiProviderEditorSheetBody> createState() =>
      _AiProviderEditorSheetBodyState();
}

class _AiProviderEditorSheetBodyState
    extends State<_AiProviderEditorSheetBody> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _apiKeyCtrl;
  late final TextEditingController _modelCtrl;
  bool _obscureKey = true;
  bool _fetchingModels = false;
  List<String> _fetchedModels = const <String>[];
  String? _statusText;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProvider;
    _nameCtrl = TextEditingController(text: initial?.name ?? '');
    _baseUrlCtrl = TextEditingController(text: initial?.baseUrl ?? '');
    _apiKeyCtrl = TextEditingController(text: initial?.apiKey ?? '');
    _modelCtrl = TextEditingController(text: initial?.model ?? 'gpt-4o-mini');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchModels() async {
    final fetcher = widget.onFetchModels;
    if (fetcher == null) {
      return;
    }
    final baseUrl = _baseUrlCtrl.text.trim();
    final apiKey = _apiKeyCtrl.text.trim();
    if (baseUrl.isEmpty) {
      setState(() {
        _statusText = '请先填写 Base URL';
        _isError = true;
      });
      return;
    }
    setState(() {
      _fetchingModels = true;
      _statusText = null;
      _isError = false;
    });
    try {
      final models = await fetcher(baseUrl, apiKey);
      if (!mounted) {
        return;
      }
      setState(() {
        _fetchingModels = false;
        _fetchedModels = models;
        _statusText = models.isEmpty
            ? '服务端未返回可用模型列表'
            : '已获取 ${models.length} 个模型，点击下方标签即可选用';
        _isError = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _fetchingModels = false;
        _statusText = '获取模型失败: $error';
        _isError = true;
      });
    }
  }

  void _submit() {
    final baseUrl = _baseUrlCtrl.text.trim();
    if (baseUrl.isEmpty) {
      setState(() {
        _statusText = '请先填写 Base URL';
        _isError = true;
      });
      return;
    }
    final parsed = Uri.tryParse(baseUrl);
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty) {
      setState(() {
        _statusText = 'Base URL 必须是有效的 http:// 或 https:// 地址';
        _isError = true;
      });
      return;
    }
    final rawModel = _modelCtrl.text.trim();
    final name = _nameCtrl.text.trim().isEmpty
        ? inferProviderName(baseUrl)
        : _nameCtrl.text.trim();
    final existingId = widget.initialProvider?.id.trim() ?? '';
    widget.onSave(
      AiProviderConfig(
        id: existingId.isNotEmpty
            ? existingId
            : 'provider-${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        baseUrl: baseUrl,
        apiKey: _apiKeyCtrl.text.trim(),
        model: rawModel.isEmpty ? 'gpt-4o-mini' : rawModel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 520),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: '配置名称',
                hintText: '例如：DeepSeek / OpenAI / Gemini 中转',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _baseUrlCtrl,
              decoration: const InputDecoration(
                labelText: 'OpenAI 兼容 Base URL',
                hintText: 'https://api.openai.com/v1',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) {
                if (_isError && _statusText != null) {
                  setState(() => _statusText = null);
                }
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _apiKeyCtrl,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'API Key',
                hintText: 'sk-...',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _modelCtrl,
                    decoration: const InputDecoration(
                      labelText: '默认模型名称',
                      hintText: 'gpt-4o-mini',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) {
                      if (_fetchedModels.isNotEmpty) {
                        setState(() {});
                      }
                    },
                  ),
                ),
                if (widget.onFetchModels != null) ...<Widget>[
                  const SizedBox(width: 8),
                  MinimalPill(
                    label: _fetchingModels ? '获取中...' : '获取模型列表',
                    selected: true,
                    onTap: _fetchingModels ? null : () => unawaited(_fetchModels()),
                  ),
                ],
              ],
            ),
            if (_fetchedModels.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final model in _fetchedModels)
                    MinimalPill(
                      label: model,
                      selected: _modelCtrl.text.trim() == model,
                      onTap: () => setState(() => _modelCtrl.text = model),
                    ),
                ],
              ),
            ],
            if (_statusText != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _statusText!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _isError ? Colors.redAccent : tokens.accent,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                MinimalPill(
                  label: '取消',
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 8),
                MinimalPill(label: '保存配置', selected: true, onTap: _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
