# Legado Flutter Client (refactor/flutter)

Multi-platform Flutter workspace parallel to the legacy Android codebase (`app/` and `modules/` remain untouched as read-only reference).

## Platform Tiers

- **P0 (Primary)**: Android, iOS
- **P1 (Desktop)**: Windows
- **Optional / Excluded**: Linux can run when needed; macOS is excluded from target runners.

## Feature Boundaries

### Removed (Cut from Scope)
- Danmaku overlay / playback logic
- RSS feeds & RssSource / RssArticle / RssStar tables
- Subscriptions (RuleSub / discovery subscriptions)
- Local Web Server (NanoHTTPD / WebService / `modules/web` / ContentProvider)
- Legacy redundant micro-configs (merged into streamlined `AppSettings` and `ReaderSettings`)

### Retained & Modularized
- `feature_bookshelf`: unified shelf with grid/list layout & media type filtering
- `feature_reader`: distraction-free reader with streamlined floating sheet settings
- `feature_discover`: book search & source discovery (no RSS)
- `feature_source`: book source management with local / remote-fallback execution policies
- `feature_ai`: AI reading assistant & MCP tool status panel
- `feature_tts`: system / HTTP TTS engine port & compact floating playback bar
- `feature_manga`: modular manga reader shell
- `feature_video`: pure video player shell (zero Danmaku)
- `feature_settings`: 4-card streamlined settings & WebDAV sync entry

## Package Dependency Graph

```text
core_domain / core_network
    -> core_storage / rule_engine / book_parser
    -> design_system / reader_engine
    -> feature_*
    -> apps/reader_app
```

## Common Commands

Run inside `client/`:

```powershell
flutter pub get
dart analyze
```

Run tests per package:

```powershell
Set-Location E:\code\legado-RC\client\packages\core_domain; dart test
Set-Location E:\code\legado-RC\client\packages\rule_engine; dart test
Set-Location E:\code\legado-RC\client\packages\design_system; flutter test
Set-Location E:\code\legado-RC\client\apps\reader_app; flutter test
```

Build Android debug APK:

```powershell
Set-Location E:\code\legado-RC\client\apps\reader_app; flutter build apk --debug
```

> Note on Windows builds: building the native Windows runner requires Visual Studio with the "Desktop development with C++" workload installed.
