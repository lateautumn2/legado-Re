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

[Reading Re mobile builds](../.github/workflows/reading-re-mobile.yml) 读取提交中的锁文件并验证版本规则。按提交在 `main`、`refactor/flutter` 上 push，或向这两个分支提 PR，会执行 **Android ARM64 调试 APK** 与 **iOS 真机 ARM64 无签名构建**。iOS 无签名构建仅作编译验收，不能安装。可在 Actions 中手动触发。非标签运行不需要正式签名，也不上传发布安装包。

同一提交通过检查后创建与版本匹配的 tag，并确认推送的是 [阅读 Re 仓库](https://github.com/lateautumn2/legado-Re)。推送标签会校验该提交的 `pubspec`；对应平台签名配置完整且构建通过时，在该次 Actions run 的 **Artifacts** 中获得：

| 平台 | Artifact 名 | 文件 | 安装范围 |
| --- | --- | --- | --- |
| Android `arm64-v8a` | `Reading-Re-<tag>-android-arm64` | `Reading-Re-<tag>-android-arm64.apk` | ARM64 Android 设备；不含其他 ABI |
| iOS 真机 ARM64 | `Reading-Re-<tag>-ios-arm64` | `Reading-Re-<tag>-ios-arm64.ipa` | 由描述文件允许的设备或对应分发渠道决定 |

工作流不会自动创建 GitHub Release、上传到 App Store 或修改既有 tag。缺少签名配置时，相应平台的标签构建不会发布安装产物。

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

## iOS 签名与 IPA

阅读 Re 的 iOS Bundle ID 为 `io.legado.readerApp`。必须使用同一 Apple Developer 团队、与 Bundle ID 和导出方式匹配的有效证书与描述文件。以 Ad Hoc 导出时，只有描述文件登记的设备可安装，不能将 IPA 当作通用安装包。

GitHub **Secrets**：

- `READING_RE_IOS_CERTIFICATE_BASE64`：含签名私钥的 `.p12` 文件的 Base64。
- `READING_RE_IOS_CERTIFICATE_PASSWORD`：该 `.p12` 的导入密码。
- `READING_RE_IOS_PROVISIONING_PROFILE_BASE64`：匹配的 `.mobileprovision` 文件的 Base64。

GitHub **Variables**：

- `READING_RE_IOS_TEAM_ID`：Apple Developer Team ID。
- `READING_RE_IOS_EXPORT_METHOD`：与签名材料匹配的导出方式。可选，默认为 `release-testing`（Ad Hoc，仅登记设备可安装）；也可设为 `app-store-connect`（供上传 App Store Connect，不可直接安装）。

不要把任何密钥、密码或 Base64 内容提交到仓库、贴到日志或发送到聊天里。Base64 不是加密。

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
- `ios` 是无签名真机编译检查；`ipa` 生成分发包，需要 macOS、Xcode 和签名。按需设置 `READING_RE_IOS_EXPORT_OPTIONS_PLIST` 指向本地导出配置。不要直接用默认的 `flutter build ipa` 沿用 Android 构建号。
- Windows 生成便携程序而非自动更新安装器；退出应用后替换整套程序文件，保留原数据路径。Windows 代码签名不在当前移动端 Actions 工作流中。
