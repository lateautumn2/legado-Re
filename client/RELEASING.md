# 阅读 Re 发布与覆盖更新

## 版本号

使用 `大版本.YY.MMDDNN`，不加 `v`。例如 `3.26.121101` 是 2026-12-11 当天第 01 次发布；当天再发用 `02`，次日从 `01` 开始。当天切换大版本也继续增加序号，正式发布不复用编号、不回退日期。

1. 更新 `client/apps/reader_app/pubspec.yaml` 的 `version:`。例如 `3.26.121101+26121101`，`+` 后的 `26121101` 是 Android `versionCode`（`YYMMDDNN`）。
2. 一月至九月，Dart 的 `pubspec` 第三段不能有前导零。例如 tag `3.27.010101` 对应 `3.27.10101+27010101`。构建工具仍把完整 tag 写为显示版本。iOS 使用独立构建号，例如 `2612.11.1`；Windows 数字文件版本可分为 `3,26,1211,1`，显示版本为 `3.26.121101`。
3. 在仓库根目录验证：

   ~~~sh
   dart client/tool/release_test.dart
   dart client/tool/release.dart current-tag
   dart client/tool/release.dart verify 3.26.121101
   dart client/tool/release.dart metadata 3.26.121101
   ~~~

   “关于”页显示已安装软件包的版本，不查询远端最新 tag。

## GitHub Actions

[Reading Re builds](../.github/workflows/reading-re-mobile.yml) 读取提交中的锁文件并校验版本：

- 在 Actions 中选择 `main` 手动运行，或向 `main` / `refactor/flutter` 提 PR：构建 Android ARM64 调试 APK、iOS ARM64 未签名 IPA 和 Windows x64 便携 ZIP，验证版本但不创建 Release。手动运行可在 Artifacts 下载产物。
- 推送符合格式的 tag（或在 Actions 手动选择这个 tag）：校验 tag 与 `pubspec` 一致，将成功构建的 iOS ARM64 未签名 IPA、Android ARM64 签名 APK 和 Windows x64 便携 ZIP 发布到 [GitHub Releases](https://github.com/lateautumn2/legado-Re/releases)。任一平台失败不阻挡另一平台发布，重跑后只补传缺失的安装包。未配置 Android 签名时，调试包只在 Actions 的 Artifacts 提供。

发布前，确认将要打 tag 的提交包含正确的版本号，以及本次的版本说明（如有）。完成分支检查后，再给这个提交打 tag，并确认推送的是 [阅读 Re 仓库](https://github.com/lateautumn2/legado-Re)。

| 平台 | Artifact 名 | 文件 | 安装范围 |
| --- | --- | --- | --- |
| Android `arm64-v8a` | `Reading-Re-android-arm64-release` | `Reading-Re-<tag>-android-arm64.apk` | ARM64 Android，独立签名验证通过才会公开发布 |
| Android 调试 | `Reading-Re-android-arm64-debug` | `Reading-Re-<tag>-android-arm64-debug.apk` | 仅供测试；不同构建的调试证书未必相同 |
| Windows x64 | Reading-Re-windows-x64 | Reading-Re-<tag>-windows-x64.zip | 完整解压后启动 reader_app.exe |
| iOS 真机 ARM64 | `Reading-Re-ios-arm64-unsigned` | `Reading-Re-<tag>-ios-arm64-unsigned.ipa` | 自行签名后侧载，不能直接安装 |

工作流只给已存在且指向构建提交的 tag 创建 Release，不移动旧 tag，也不覆盖已发布的文件。iOS IPA 可独立发布，不等待 Android 签名材料。工作流不上传 App Store Connect。

如果 tag 已经推送、但尚未发布 Release，可在现有运行重跑失败的任务。也可以用已认证的 GitHub CLI 手动按该 tag 运行（不需要额外输入）：

~~~sh
gh workflow run reading-re-mobile.yml --repo lateautumn2/legado-Re --ref 3.26.121101
~~~

将示例版本替换为已推送的 tag。选择分支运行可下载验证产物，不会创建 Release。已发布版本需要重新打包时，使用新的版本号和 tag。

## 版本说明

将 [模板](../release-notes/TEMPLATE.md) 复制为 `release-notes/<tag>.md`（[填写示例](../release-notes/EXAMPLE.md)），写清版本号、主要改动和适用的安装／升级说明，例如 `release-notes/3.26.121101.md`。工作流从 tag 指向的提交读取这份 Markdown 作为 Release 正文；未提供或文件为空时，由 GitHub 自动生成说明。模板与示例本身不会变成版本说明。

## Android 独立签名

阅读 R 是 `io.legado.app`，阅读 Re 继续使用 `io.legado.reader_app`。正式版使用 Re 的专属密钥，不复用阅读 R 或 debug 证书；缺少密钥时拒绝正式构建。如果阅读 Re 已经使用独立密钥发布，应继续使用原 Re 密钥，不要重新生成。

首次正式发布才生成并离线加密备份专属密钥。下面的 `keytool` 会交互式询问密码；将文件保存到仓库之外。

~~~text
keytool -genkeypair -keystore reading-re-release.p12 -storetype PKCS12 -alias reading-re -keyalg RSA -keysize 3072 -validity 10000
~~~

本地可在 Git 忽略的 `client/apps/reader_app/android/key.properties` 中配置 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`，或用以下环境变量：

- `READING_RE_ANDROID_KEYSTORE`：专属密钥文件的绝对路径。
- `READING_RE_ANDROID_STORE_PASSWORD`、`READING_RE_ANDROID_KEY_PASSWORD`：构建密码；PKCS12 通常两者相同。
- `READING_RE_ANDROID_KEY_ALIAS`：可选；默认 `reading-re`。

GitHub **Secrets** 使用同名的两个密码和可选别名；密钥文件以 `READING_RE_ANDROID_KEYSTORE_BASE64` 存入 Secrets。GitHub **Variables** 需要 `READING_RE_ANDROID_CERT_SHA256`，可使用仓库外的密钥执行 `keytool -list -v -keystore <密钥路径> -alias reading-re` 获取公开证书的 SHA-256 指纹。CI 会验证签名、包名、ABI 和版本。

**旧调试包不能覆盖升级为正式版。** Android 不允许同包名跨签名覆盖。若旧包使用 debug 证书，先导出本地备份并另行留存原始书籍，确认备份后再迁移。正式版更新需保持同一签名并递增 `versionCode`。阅读 R 不受影响。

## iOS IPA 与侧载

GitHub Actions 在 macOS 上编译 iPhone 真机 ARM64 的 Release 版，把未签名应用打包成 `Payload/Runner.app` 结构的 IPA。只需要构建工具链，不需要配置 Apple 证书、描述文件或 Apple ID。

下载 `-ios-arm64-unsigned.ipa` 后，通过 [AltStore Classic](https://faq.altstore.io/altstore-classic/your-altstore) 或 [Sideloadly](https://sideloadly.io/faq) 使用自己的 Apple ID 签名并安装。未签名 IPA 不能直接安装。普通 Apple ID 的签名需定期刷新；覆盖升级时请沿用同一账号和侧载工具配置，并先备份资料。

如确实要本地导出带分发签名的 IPA，仍可使用 `build ipa` 和你自己的 Apple 签名配置，这不是 GitHub Release 的前提。

## 本地构建

配置好对应工具链后，在仓库根目录运行：

~~~sh
dart client/tool/release.dart build apk-arm64 3.26.121101 --debug
dart client/tool/release.dart build apk-arm64 3.26.121101
dart client/tool/release.dart build ios 3.26.121101
dart client/tool/release.dart build ipa 3.26.121101
dart client/tool/release.dart build windows 3.26.121101
~~~

- `apk-arm64` 仅生成 ARM64 包。仍可以用 `apk` 或 `appbundle` 作为本地构建目标。
- `ios` 生成无签名的真机 `.app`，GitHub 通过 `client/tool/package_unsigned_ios.sh` 将它打包成 IPA；`ipa` 则用于本地签名导出，需要 macOS、Xcode 和签名。按需设置 `READING_RE_IOS_EXPORT_OPTIONS_PLIST` 指向本地导出配置。不要直接用默认的 `flutter build ipa` 沿用 Android 构建号。
- Windows 生成便携程序而非自动更新安装器；退出应用后替换整套程序文件，保留原数据路径。Windows 便携包未签名。完整解压再启动 reader_app.exe，不要只拷贝 EXE；WebView 书源需要系统的 Microsoft Edge WebView2 Runtime。
