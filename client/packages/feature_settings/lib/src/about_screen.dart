import 'package:design_system/design_system.dart';
import 'package:feature_settings/src/reading_re_logo.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({
    super.key,
    required this.onOpenAgreement,
    required this.onOpenPrivacy,
  });

  final VoidCallback onOpenAgreement;
  final VoidCallback onOpenPrivacy;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<String?> _version = _loadVersion();

  Future<String?> _loadVersion() async {
    try {
      const platform = MethodChannel('io.legado.reader_app/reader_platform');
      final version = await platform.invokeMethod<String>('getAppVersion');
      if (version == null || version.isEmpty) return null;
      final components = version.split('.');
      if (components.length != 3) return version;
      // iOS direct Debug builds can use the canonical pubspec form.
      return '${components[0]}.${components[1].padLeft(2, '0')}.'
          '${components[2].padLeft(6, '0')}';
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('关于阅读 Re')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: ReadingReLogo()),
                const SizedBox(height: 8),
                Text(
                  '阅读 Re',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                FutureBuilder<String?>(
                  future: _version,
                  builder: (context, snapshot) {
                    final version = snapshot.data;
                    if (version == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Center(child: MinimalPill(label: '版本 $version')),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  '阅读 Re 从阅读 R 演变而来，使用 Flutter 重构，旨在还原最原本的阅读体验。',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const FloatingCard(
            child: Column(
              children: [
                MinimalSettingRow(
                  icon: Icons.devices_outlined,
                  title: '多平台',
                  subtitle: '目标平台：Android、iOS、Windows。',
                ),
                HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.auto_stories_outlined,
                  title: '功能变更',
                  subtitle: '精简阅读 R 中日益繁重的极客功能，保留完整的书籍阅读功能。',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FloatingCard(
            child: Column(
              children: [
                MinimalSettingRow(
                  icon: Icons.description_outlined,
                  title: '用户协议',
                  onTap: widget.onOpenAgreement,
                ),
                const HairlineDivider(),
                MinimalSettingRow(
                  icon: Icons.privacy_tip_outlined,
                  title: '隐私声明',
                  onTap: widget.onOpenPrivacy,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class UserAgreementScreen extends StatelessWidget {
  const UserAgreementScreen({super.key});

  @override
  Widget build(BuildContext context) => const _AboutDocumentScreen(
    title: '用户协议',
    sections: [
      (
        title: '阅读工具',
        body:
            '阅读 Re 用于整理和阅读你自行导入或通过书源访问的内容。软件本身不授予任何作品的访问、复制或分发权。请只使用你有权访问的文件、书源和服务，并遵守适用法律及第三方服务的规则。',
      ),
      (
        title: '第三方书源与服务',
        body:
            '书源、词典、远程解析、AI 和 WebDAV 可能由第三方运营。其内容、可用性、收费及数据处理受对应服务规则约束。导入书源或规则前请核对来源，不要在不可信的配置中填入账号、密钥或其他敏感信息。',
      ),
      (
        title: '本地数据与备份',
        body:
            '请自行备份重要的书籍、笔记和设置。清除应用数据、卸载、外部服务变化或同步失败，可能导致资料不可用；WebDAV 同步不替代备份。',
      ),
      (
        title: '开源许可',
        body:
            '阅读 Re 源自阅读 R，项目源代码的使用、修改和分发遵循仓库中的 GPLv3 许可及适用的第三方许可。本协议不限制开源许可证赋予的权利，也不限制依法不可放弃的权利。',
      ),
      (
        title: '反馈',
        body:
            '可通过项目仓库反馈问题：\nhttps://github.com/lateautumn2/legado-Re/issues\n公开反馈中请勿附上密码、密钥、Cookie 或私人备份。',
      ),
    ],
  );
}

class PrivacyStatementScreen extends StatelessWidget {
  const PrivacyStatementScreen({super.key});

  @override
  Widget build(BuildContext context) => const _AboutDocumentScreen(
    title: '隐私声明',
    sections: [
      (
        title: '适用范围',
        body:
            '本声明说明阅读 Re Flutter 版如何在设备上保存数据，以及启用联网功能时哪些数据会交给外部服务。第三方网站和服务的数据处理方式以其自身说明为准。',
      ),
      (
        title: '保存在设备上的数据',
        body:
            '导入的书籍、书架、阅读进度与记录、书签、笔记、书源、历史搜索及偏好用于提供阅读功能。应用还会在设备上保存你主动配置的服务地址、账号或密钥，以及联网阅读所需的站点会话和缓存。应用内不要求注册阅读 Re 账号。',
      ),
      (
        title: '在线阅读、查词与 AI',
        body:
            '搜索和在线阅读会访问所选书源、封面或媒体站点；打开站点页面时，其服务器可能收到你的 IP、请求及该站点的会话信息。打开字典时，若汉典已启用，所选词句会发给汉典；切换字典会发给对应站点。使用远程解析或 AI 时，请求会发送给你配置的服务，可能包含词句、问题、阅读上下文或你主动提供的数据。',
      ),
      (
        title: 'WebDAV 同步与备份',
        body:
            '使用 WebDAV 时，应用向你配置的服务器发送认证信息并同步勾选的数据。应用设置、WebDAV 密码和书源运行时会话不会作为常规同步内容上传。本机导出的 JSON 备份可能含有个人数据及配置，请妥善保管。',
      ),
      (
        title: '管理和删除数据',
        body:
            '可在应用内移除书籍、书签、笔记和书源，或通过缓存管理清理可重建的缓存及应用管理的本机备份。未删除的应用数据通常保留在设备上；使用系统设置清除应用数据前请先备份。关闭联网功能可以停止相应请求，但不会删除已上传或已被第三方保存的数据；云端备份和外部导出文件需到相应位置单独管理。',
      ),
      (
        title: '隐私反馈',
        body:
            '可通过项目仓库反馈隐私问题：\nhttps://github.com/lateautumn2/legado-Re/issues\n请勿在公开 issue 中提交个人信息、账号凭证或私人备份。',
      ),
    ],
  );
}

class _AboutDocumentScreen extends StatelessWidget {
  const _AboutDocumentScreen({required this.title, required this.sections});

  final String title;
  final List<({String title, String body})> sections;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.tokens.canvasBg,
    appBar: AppBar(title: Text(title)),
    body: ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      itemCount: sections.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final section = sections[index];
        return FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MinimalSectionHeader(title: section.title),
              const SizedBox(height: 8),
              SelectableText(
                section.body,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.55),
              ),
            ],
          ),
        );
      },
    ),
  );
}
