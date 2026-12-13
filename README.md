<div align="center">
  <img src="client/packages/feature_settings/assets/reading_re_logo.svg" width="128" height="128" alt="阅读 Re 标志">

  <h1>阅读 Re</h1>

  <p>为阅读而做的开源客户端。用 Flutter 重构阅读 R，保留书源与本地阅读，界面回归书本。</p>

  <p>
    <a href="https://github.com/lateautumn2/legado-Re/releases">版本发布</a> ·
    <a href="client/README.md">开发说明</a> ·
    <a href="https://github.com/lateautumn2/legado-Re/issues">问题反馈</a>
  </p>
</div>

## 能做什么

- **读本地书**：导入 TXT、EPUB。TXT 支持自定义分章规则，书架支持分组、按类型筛选和按最近阅读排序。
- **用书源找书**：导入兼容的 Legado 或轻悦时光（QYSG）书源，搜索、浏览发现栏目、换源。在线小说、漫画、听书与视频是否可用，取决于书源及平台。
- **按自己的习惯读**：调整排版、主题和翻页方式，使用书签、划线笔记、阅读记录和字典；支持系统或 HTTP 朗读。可选配 AI、MCP 与远程解析服务。
- **管理自己的数据**：支持本地 JSON 备份与恢复，以及可选 WebDAV 同步，可选择书籍、书源、书签与笔记、阅读记录等同步内容。同步不替代原始书籍文件的单独备份。

阅读 Re 不内置书源或图书内容。请自行导入有权使用的文件与书源。不同站点与脚本的兼容性不保证与阅读 R 完全一致。

## 书籍存储目录和下载

导入本地书时直接使用当前目录，不要求先做设置。使用默认目录下载时，应用会建议改用公共目录，也可以继续下载。以后可在 **设置 → 阅读设置 → 书籍存储目录** 查看或更改路径。Windows 默认是系统「文档」下的 `books`，可以直接打开目录或改到其他磁盘。导入的 TXT / EPUB 会复制到这里，保留源文件；新导入和下载使用当前目录。更换目录时，Re 会迁移上一个目录里的导入副本及 TXT 下载，并同步更新数据库中的文件路径。不会移动导入前的源文件、其他文件或备份。手机上可选范围由系统文件权限决定，应用无法写入的目录不会被保存。

在线小说阅读页右上角打开 **更多设置 → 分章下载**，可勾选指定章节（支持全选）；长按书架书籍，在管理菜单点 **全文下载**，用弹窗查看进度或取消。未选存储目录时可直接选文件夹，也可以用默认目录。两种方式都生成一个 TXT，取消或失败不会留下不完整文件。暂不支持下载漫画、音频或视频。

## 安装与平台

| 平台 | 当前范围 |
| --- | --- |
| Android | 主发布平台，可与阅读 R 并存；可按下文在本地构建调试 APK。 |
| iOS | 提供 Flutter runner；需要 macOS 和 Xcode 构建，真机安装及分发需 Apple 签名。 |
| Windows | 提供 x64 便携 ZIP，完整解压后运行 reader_app.exe；书源 WebView 功能需要 WebView2 Runtime。 |

推送版本 tag 后，[多平台构建工作流](https://github.com/lateautumn2/legado-Re/actions/workflows/reading-re-mobile.yml) 会将构建成功的 **Android ARM64 签名 APK**、**iOS ARM64 未签名 IPA** 和 **Windows x64 便携 ZIP** 发布到 [Releases](https://github.com/lateautumn2/legado-Re/releases)，任一平台失败不阻挡已成功的平台发布。IPA 下载后须用你自己的 Apple ID 签名侧载。未配置 Android 签名时，只在对应 Actions 的 Artifacts 提供调试 APK。覆盖更新与安装说明见 [发布指南](client/RELEASING.md)。

## 从源码运行

安装 Flutter SDK 和目标平台工具链，再从仓库根目录运行：

~~~sh
cd client
flutter pub get
cd apps/reader_app
flutter devices
flutter run
~~~

例如，在同一目录执行 `flutter build apk --debug` 可生成本地调试 APK。工作区入口是 [client/](client/)，应用入口是 [client/apps/reader_app/lib/main.dart](client/apps/reader_app/lib/main.dart)。更多测试、品牌资源及构建信息见 [Flutter 客户端说明](client/README.md)。

## 反馈

通过 [Issues](https://github.com/lateautumn2/legado-Re/issues) 提交问题时，请注明版本、平台和复现步骤，并移除密码、访问令牌、Cookie、私人备份等敏感信息。

## 上游与许可

阅读 Re 从 [阅读 R（refgd/legado）](https://github.com/refgd/legado) 演变而来，承继 [Rimchars 维护的分支](https://github.com/rimvoid/legado) 和 [Legado（gedoor/legado）](https://github.com/gedoor/legado) 的开源工作。本仓库维护 Flutter 客户端，源码从 `client/` 构建。原生阅读 R 的历史版本、功能文档、旧版截图及致谢保留在 [上游仓库](https://github.com/refgd/legado)。

项目遵循 [GNU GPL v3](LICENSE)。第三方组件保留各自的许可与声明。
