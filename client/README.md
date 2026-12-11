# 阅读 Re Flutter 客户端

这里是阅读 Re 的 Flutter 工作区及构建入口。Android 是主发布平台；工作区同时包含 iOS 和 Windows runner，目前未提供 Linux/macOS 应用 runner。原生阅读 R 的代码与历史资料请前往 [上游](https://github.com/refgd/legado)。

## 模块

~~~text
core_domain / core_network                  模型、网络接口
  -> core_storage / rule_engine / book_parser  存储、书源规则、TXT/EPUB 解析
     -> design_system / reader_engine         主题、共享组件、阅读排版和翻页
        -> feature_*                          书架、发现、书源、阅读、AI、朗读、媒体、设置
           -> apps/reader_app                  Flutter 应用入口及平台集成
~~~

阅读 Re 并未移植原生版的 RSS/订阅、弹幕、本地 Web 服务和 ContentProvider 接口。书源的纯规则与脚本支持有边界，第三方 AI、HTTP 朗读、远程解析及 WebDAV 按需配置。

## 开发与测试

在仓库根目录安装好 Flutter 与对应平台工具链后：

~~~sh
cd client
flutter pub get
dart analyze

# 测试各包；下列命令均从 client/ 执行
(cd packages/core_domain && dart test)
(cd packages/rule_engine && dart test)
(cd packages/design_system && flutter test)
(cd apps/reader_app && flutter test)
~~~

PowerShell 可分别进入相应目录再执行 `dart test` 或 `flutter test`。在 `client/apps/reader_app/` 运行：

~~~sh
flutter devices
flutter run
flutter build apk --debug
~~~

Windows 构建需要 Visual Studio 的 C++ 桌面开发工作负载；iOS 真机分发需要 macOS、Xcode 及签名配置。发布与更新流程见 [阅读 Re 发布指南](RELEASING.md)。

## 品牌资源

原始矢量稿位于 [阅读 Re Logo](packages/feature_settings/assets/reading_re_logo.svg)。在 Windows 从仓库根目录运行 `powershell -STA -File client/tool/brand_assets.ps1` 可重新生成图标与移动端启动图。Android/iOS 使用平台启动页；Windows 启动标志只在实际初始化期间显示。
