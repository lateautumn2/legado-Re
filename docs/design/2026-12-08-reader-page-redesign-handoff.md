# legado-RC 阅读页改版 · 设计交付规范（Design Handoff）

- **文档版本**：v1.1（2026-12-08 更新：R4 目录弹窗升级为全宽三等分扁平 Tab 栏 + 无框次级工具条 + 通栏细线章节行，彻底去卡片化）
- **日期**：2026-12-08
- **设计语言**：`Floating Card + Minimalist Lines`（延续 `design_system/lib/src/tokens/app_tokens.dart` 温润纸感与浮岛轻盈秩序）
- **关联 PRD**：`docs/prd/2026-12-08-reader-page-redesign.md`
- **适配范围**：Android / iOS（主力端 375–430px）、平板（600–899px）、桌面宽屏双栏（≥ 900px）
- **支持主题**：`ThemePreset.paperLight`（纸感浅色） / `ThemePreset.warmPaper`（护眼暖纸） / `ThemePreset.inkDark`（暗夜深色）

---

## 1. 设计资产索引

| 资产 | 路径 | 用途说明 |
| :--- | :--- | :--- |
| **高保真可交互原型画板** | `docs/design/reader-redesign-prototype.html` | 浏览器直接打开，支持 3 套主题、移动端/宽屏双栏、6 大场景、6 种边界态（含听书共存、仿真翻页跟手演示、锁屏态、本地书态、空态、超长截断） |
| **CSS Design Tokens** | `docs/design/reader-redesign-tokens.css` | 完整三主题 CSS 变量（表面/墨色/4色划线/仿真纸背/间距圆角/动效/Z轴层级） |
| **JSON Design Tokens** | `docs/design/reader-redesign-tokens.json` | 结构化 Token 契约，含 WCAG AA 对比度实测值与安全间距数值 |
| **研发交付规范（本文）** | `docs/design/2026-12-08-reader-page-redesign-handoff.md` | Flutter 组件映射、像素标注、仿真翻页与防叠影渲染契约、状态与无障碍清单 |

---

## 2. 视觉方向与扩展 Design Tokens（Flutter 直接复用）

### 2.1 基础原则
- 严格继承现有 `AppTokens`（`canvasBg` / `cardSurface` / `cardSurfaceSubtle` / `hairlineBorder` / `inkPrimary` / `inkSecondary` / `inkMuted` / `accent` / `accentSoft` / `hairlineWidth: 0.75`），不引入任何破坏全局风格的额外高饱和渐变或厚重边框。
- **对比度约束**：所有可操作按钮文字与表单标题均使用 `inkPrimary` 或 `inkSecondary`（对比度 ≥ 7.2:1）；`inkMuted` 仅用于元信息、时间戳、占位弱标签与禁用态。

### 2.2 新增 Token：4 色低饱和纸感划线色板（`ReaderHighlightPalette`）

建议在 `design_system` 中新增 `ReaderHighlightSwatch(fill, underline, swatch)`，按当前 `ThemePreset` 查表映射（所有填充色叠加正文均实测 **≥ 10.0:1**，远超 WCAG AA 4.5:1）：

| `colorIndex` | 名称 | `paperLight` (fill / underline) | `warmPaper` (fill / underline) | `inkDark` (fill / underline) |
| :--- | :--- | :--- | :--- | :--- |
| `0`（默认） | 琥珀黄 | `Color(0x3DD9A538)` / `Color(0xFFC68A1E)` | `Color(0x3DD1982A)` / `Color(0xFFB87D18)` | `Color(0x38E5B44E)` / `Color(0xFFE0AE46)` |
| `1` | 青黛绿 | `Color(0x333F8F7D)` / `Color(0xFF2F7D6D)` | `Color(0x33378673)` / `Color(0xFF2C7463)` | `Color(0x385FA8A0)` / `Color(0xFF65B4AA)` |
| `2` | 陶土红 | `Color(0x33C4664D)` / `Color(0xFFB8563B)` | `Color(0x36BE5E44)` / `Color(0xFFAD4F35)` | `Color(0x3BD98A6C)` / `Color(0xFFD98A6C)` |
| `3` | 靛蓝紫 | `Color(0x336272B8)` / `Color(0xFF4E5FA8)` | `Color(0x335B6AAE)` / `Color(0xFF48589E)` | `Color(0x3D8396E0)` / `Color(0xFF879AE2)` |

### 2.3 新增 Token：仿真翻页纸张质感（`ReaderPageCurlTokens`）

> [!IMPORTANT]
> **防叠影铁律**：所有翻页模式（仿真 / 覆盖 / 滑动）下，底层与顶层页面容器**必须**绘制 100% 不透明 `tokens.canvasBg` 底色并包裹 `ClipRect`，严禁半透明 `FadeTransition` 叠加导致前后章文字透底重叠。

| Token 角色 | `paperLight` | `warmPaper` | `inkDark` | 用途 |
| :--- | :--- | :--- | :--- | :--- |
| `pageBgOpaque` | `Color(0xFFF5F4F0)` | `Color(0xFFEFE8DC)` | `Color(0xFF0B0C0F)` | 正反页不透明纸底 |
| `backBase` | `Color(0xFFECEAE3)` | `Color(0xFFE5DBC9)` | `Color(0xFF15171D)` | 卷起纸张背面主色 |
| `backFold` | `Color(0xFFDFDDD4)` | `Color(0xFFD6C9B3)` | `Color(0xFF1E222B)` | 卷页折边暗部过渡色 |
| `creaseHighlight` | `Color(0xB8FFFFFF)` | `Color(0xA6FFFAF0)` | `Color(0x24EEF0F4)` | 折脊高光带 |
| `shadowCast` | `Color(0x3317171A)` | `Color(0x3D241E17)` | `Color(0x9E000000)` | 投射在底层下一页的渐变阴影 |

---

## 3. 七大核心模块界面与交互规范（R1–R7）

### 3.1 R1 顶部浮岛栏（Head Overlay）
- **容器**：沿用 `FloatingCard(borderRadius: 16, padding: EdgeInsets.fromLTRB(6, 7, 8, 7))`，外边距 `EdgeInsets.fromLTRB(14, 10, 14, 0)`；宽屏（≥ 900px）居中 `maxWidth: 720`。
- **左侧信息区**：
  - 返回 `IconButton`（`Icons.arrow_back_rounded`, `size: 20`, 热区 `40×40`）。
  - 双行信息：`book.title`（`14sp`, `w600`, `inkPrimary`, `maxLines: 1`, `ellipsis`）+ `${originName} · ${chapterTitle}`（`11sp`, `inkMuted`, `maxLines: 1`, `ellipsis`）。
- **右侧功能区（严格 3 个纯 Icon，无任何文字/文字胶囊）**：
  - 从左至右依次：`换源`（`Icons.swap_horiz_rounded`）→ `刷新`（`Icons.refresh_rounded`）→ `更多`（`Icons.more_horiz_rounded`）。
  - 每个按钮尺寸 `38×38`（最小触摸热区 `40×40`），图标 `size: 20`，间距 `2px`，必须配置 `tooltip` 与 `Semantics(label: ...)`。
  - **状态规范**：
    - `book.isLocal == true`：「换源」图标色设为 `tokens.inkMuted.withValues(alpha: 0.40)`，点击触发轻量提示 `本地书籍不支持换源`。
    - 刷新中：「刷新」Icon 替换为 `SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 1.8, color: tokens.accent))`，同时禁用重复点击，**绝不清空当前已展示正文**。

### 3.2 R2「更多」完整功能弹窗
- **弹窗容器**：复用 `showFloatingSheet(title: '书籍与更多功能')`（`borderRadius: 22`, `maxWidth: 560`）。
- **顶部书籍信息卡片**：
  - 容器：`FloatingCard(elevated: false, backgroundColor: tokens.cardSurfaceSubtle, borderRadius: 14, padding: EdgeInsets.all(12))`。
  - 左：`MinimalBookCover(width: 50, height: 68, compact: true, borderRadius: 9)`。
  - 中：书名（`14.5sp`, `w600`, `maxLines: 2`, `ellipsis`）+ 作者（`12sp`, `inkSecondary`, 空值兜底 `'未知作者'`）+ 来源（`11sp`, `inkMuted`）。
  - 右：`MinimalPill(label: '详情', selected: true)`，点击关闭弹窗并跳转 `/book-info`（返回后同步最新书源与章节）。
- **下方 4 列 × 2 行功能网格（`GridView.count` / 两行 `Row` 均分，`crossAxisSpacing: 8, mainAxisSpacing: 12`）**：
  - 单项结构：上方图标容器 `44×44`（`borderRadius: 13`, `cardSurfaceSubtle`, `hairlineBorder`）+ 间距 `6px` + 标签（`11.5sp`, `w500`, `inkSecondary`）。
  - 8 项固定顺序与图标映射：
    1. **书源登录**：`Icons.login_rounded`（本地书弱化 `opacity: 0.45` + 虚线/弱边框，点击提示）
    2. **正文地址**：`Icons.link_rounded`（点击弹轻量弹窗展示章节 URL + 目录 URL + 「复制地址」/「浏览器打开」，本地书隐藏浏览器打开按钮）
    3. **添加书签 / 已添书签**：`Icons.bookmark_border_rounded` / `Icons.bookmark_rounded`（已添加时容器变为 `accentSoft` 底色 + `accent` 边框与实心图标）
    4. **搜索正文**：`Icons.search_rounded`
    5. **替换净化**：`Icons.cleaning_services_outlined`（从 `/replace-rules` 返回阅读页后立即重刷净化本章）
    6. **换源**：`Icons.swap_horiz_rounded`（本地书弱化并提示）
    7. **刷新**：`Icons.refresh_rounded`
    8. **批量下载（占位）**：`Icons.download_rounded`，容器 `opacity: 0.48` 并配右上角微型标签 `敬请期待`（`8.5sp`, `cardSurface`, `hairlineBorder`）；点击弹出 SnackBar/Toast：`批量下载功能将在后续版本上线`。

### 3.3 R3 底部主浮岛 & 右侧贴边快捷条（含 `FloatingTtsBar` 共存安全间距）
- **底部主浮岛**：`FloatingCard(borderRadius: 22, padding: EdgeInsets.fromLTRB(12, 8, 12, 9))`，`maxWidth: 460`，`bottom: 14`（加 `SafeArea` 底部内边距）。
  - **上排进度区**：`<`（`Icons.chevron_left_rounded`）+ 可拖拽 `Slider`（轨道高 `3px`，滑块直径 `14px` 带 `2px` `cardSurface` 描边）+ `>`（`Icons.chevron_right_rounded`）。
  - **拖拽悬浮预览气泡**：仅在 `onChangeStart` ~ `onChangeEnd` 期间显示于底部浮岛上方 `10px` 居中处（深色胶囊 `bgTooltip`, `radius: 99`, `11.5sp`），按章节模式显示 `第 X 章 · 章节标题`，按分页模式显示 `第 P / M 页 · XX%`。
  - **下排数值标注**：`10.5sp` `tabularFigures()` + 微型模式胶囊（`按章节` / `按分页`）。
  - **下排 4 项功能栏（`Expanded` 四等分，严禁 5 项）**：
    - `目录`（`Icons.format_list_bulleted_rounded`）
    - `排版`（`Icons.text_fields_rounded`）
    - `AI`（`Icons.auto_awesome_outlined`，实时注入最新 `_displayChapterTitle` 与 `_displayChapterContent`）
    - `设置`（`Icons.tune_rounded`）
- **右侧贴边快捷条（Right-Edge Dock）**：
  - **造型**：贴屏幕最右侧边缘（`right: 0`），仅左侧圆角 `BorderRadius.only(topLeft: Radius.circular(18), bottomLeft: Radius.circular(18))`，上/左/下 `0.75px` `hairlineBorder`（右侧无边框），背景 `cardSurface.withValues(alpha: 0.94)` + 轻微阴影。
  - **3 项垂直排布**（每项 `44×46px`，项间 `0.75px` `HairlineDivider`，图标 `19px` + 极简 `9sp` 标注）：
    1. **听书**（`Icons.headphones_outlined` / 激活态 `Icons.headphones_rounded` + `accentSoft` 高亮）
    2. **自动阅读**（`Icons.play_circle_outline_rounded` / 激活态高亮且微标签显示 `${sec}s`）
    3. **夜/日切换**（浅色/暖纸态显示月亮 `Icons.dark_mode_outlined` + `夜间`；暗夜态显示太阳 `Icons.light_mode_outlined` + `白天`）
  - **与 `FloatingTtsBar` 共存安全间距（零重叠公式）**：
    - 当 `_showTtsBar == false`：`rightEdgeDock` 距底 `bottom: 162 + bottomSafeInset`；
    - 当 `_showTtsBar == true`：`FloatingTtsBar` 位于 `bottom: _showOverlay ? 148 : 20`（自身高约 `62px`），此时 `rightEdgeDock` 平滑动画上移至 `bottom: 226 + bottomSafeInset`（`AnimatedPositioned`, `220ms`, `Curves.easeOutCubic`），两者间始终保有 `≥ 16px` 呼吸间隙。

### 3.4 R4 目录三 Tab 弹窗（v1.1 全宽扁平三等分 Tab 栏 · 去卡片化）
- **弹窗顶部结构（移除冗余纯文字标题行，`showFloatingSheet(title: null)`）**：
  - **Row 1 · 一行三等分无卡片 Tab 栏（高 `44px`，底部通栏 `0.75px` `HairlineDivider`）**：
    - 左侧为 `Expanded` 包裹的三等分 `Row`（`目录` / `书签` / `笔记` 各占 1/3 宽，约 `106–110px`，**无任何胶囊背景或描边边框**），右侧贴边预留无框关闭图标 `IconButton(Icons.close_rounded, size: 18, 32×32)`。
    - 每项居中展示：`Tab 名称`（选中态 `14sp`, `w600`, `inkPrimary`；未选中 `14sp`, `w500`, `inkMuted`）+ `4px` 间距 + 轻量化计数（`11sp`, `tabularFigures()`；选中态 `accent` `w600`，未选中 `inkMuted` 80% 透明），超大章数（如 `1361`）亦可从容居中绝不拥挤。
    - **底部滑动指示条**：在三等分区域底部叠加 `AnimatedAlign`（`duration: 220ms`, `Curves.easeOutCubic`），指示器为居中圆头短横条（宽 `26px`、高 `2.5px`、`BorderRadius.circular(99)`、`tokens.accent`），随 Tab 切换丝滑滑动。
  - **Row 2 · 无框次级工具条（高 `36px`，背景 `tokens.cardSurfaceSubtle`，底边 `0.75px` `HairlineDivider`，水平内边距 `18px`）**：
    - 左侧：当前 Tab 摘要（`11.5sp`, `inkMuted`, `tabularFigures()`），例如 `共 1361 章 · 当前第 38 章` / `共 3 条书签` / `共 4 条划线与笔记`。
    - 右侧：纯文字+细图标轻按钮（常态无背景无边框，点击态 `accentSoft` 圆角反馈）：
      - 「目录」Tab：`Icons.my_location_rounded (13px) + 定位` + `0.75×12px` 细竖线 + `Icons.swap_vert_rounded (13px) + 正序/倒序`。
      - 「书签 / 笔记」Tab：`Icons.swap_vert_rounded (13px) + 倒序/正序`。
- **默认排序策略（对应 PRD A-09）**：
  - 目录：默认**正序**（`0 -> N-1`）；书签 & 笔记：默认**倒序**（最新在前），均可一键切换正/倒序。
- **列表项视觉规范**：
  - **目录 Tab（去卡片化通栏细线行）**：取消原独立圆角胶囊卡片，改为通栏行（`padding: EdgeInsets.symmetric(horizontal: 18, vertical: 13)`，行间 `0.75px` `HairlineDivider`）；当前章行铺 `tokens.accentSoft` 轻底色 + 左侧贴边 `3px` 圆头 `tokens.accent` 竖标 + 标题 `tokens.accent` `w600` + 右侧 `当前` 标签（`11sp`, `w600`, `tokens.accent`）。
  - **书签 / 笔记 Tab**：内边距 `12×16px`、`10px` 项距；笔记卡片为 `cardSurfaceSubtle` 容器（`radius: 13`, `padding: 11×12`），左侧 `3.5px` 圆头竖色条（取对应 `ReaderHighlightPalette[colorIndex].underline`），右侧展示引用原文（`12.5sp`, `maxLines: 2`）+ 批注气泡（若有）+ 底部章节/时间与 `编辑`/`删除`。
- **三类空态规范**：居中图标（`28px`, `inkMuted`）+ 10px 间距 + 引导文案（`12.5sp`, `inkMuted`）：
  - 目录：`暂无章节目录`
  - 书签：`暂无书签，可在右上角「更多」中添加书签`
  - 笔记：`暂无划线与笔记，长按正文选择文字即可添加`
- **Flutter 实现建议（`reader_sheets.dart`）**：
  - `showFloatingSheet` 传入 `title: null` 与 `contentPadding: EdgeInsets.zero`（或为 TOC 弹窗使用贴边内边距），移除 `_CompactTabPill` 卡片式 Tab 与原章节 `FloatingCard` 外壳，改用 `Stack` + `Row(Expanded × 3)` + `AnimatedAlign` 指示条与 `ListView.separated(..., separatorBuilder: HairlineDivider)`。

### 3.5 R5 排版弹窗 & 仿真翻页 + 跨章零叠影视觉规范
- **排版弹窗**：保留字号（14–26）、行距（1.3–2.2）、页边距（12–36）步进调节条与 3 套 `PaperThemeSwatch`；翻页模式扩展为 5 枚 `MinimalPill`：`仿真`、`覆盖`、`滑动`、`滚动`、`无动画`。
- **翻页模式渲染契约（彻底根治跨章重叠）**：
  1. **唯一 Key 与方向**：页面标识强制使用 `(chapterIndex, pageIndex)` 二元组，跨章切页由 `ReaderScreen` 显式传入 `turnDirection`（`+1` 前进 / `-1` 后退），切章异步加载中禁止卸载 `MinimalReaderCanvas` 导致状态丢失。
  2. **覆盖模式（`cover`）**：顶层当前页与底层目标页均为 100% 不透明 `canvasBg` + `ClipRect`；向前翻页时当前页向左滑出露底（或新页自右向左覆盖并携带 `16px` 柔和左边缘投影）；向后翻页时上一页自左向右平推覆盖当前页。
  3. **滑动模式（`slide`）**：新旧两页紧贴同速水平推拉（旧页 `0 -> -direction`，新页 `direction -> 0`），中间无透底缝隙。
  4. **仿真翻页（`simulation`）**：
     - 采用三层绘制栈（`ClipRect` 裁剪）：
       - **Layer 1（底层）**：静态不透明目标页（下一页或上一页，完整渲染 `tokens.canvasBg`）。
       - **Layer 2（顶层当前页）**：沿触摸折线裁剪显示未翻起区域（100% 不透明 `tokens.canvasBg`）。
       - **Layer 3（卷页纸背 + 折脊高光 + 投影）**：`CustomPainter` 绘制折角/卷曲面，填充 `backFold -> backBase -> creaseHighlight -> backBase -> backFold` 线性渐变（**严禁透明**），并在底层页上沿折边外侧投射 `32–44px` 宽渐变阴影（`shadowCast -> transparent`）。
     - **跟手交互与动画**：横向/斜向拖动实时跟手；松手位移 `≥ 屏宽 25%` 或轻扫速度 `> 220 px/s` 完成翻页（剩余动画 `310ms`, `Curves.easeOutCubic`），否则平滑回弹（`220ms`）。
     - **宽屏双栏（`≥ 900px`）**：仿真翻页作用于整个双栏视口右侧向内翻折，中缝 `0.75px` 竖线随单页内容一并裁剪，保证双栏文字不裁切、不叠影。

### 3.6 R6 阅读设置弹窗 & 防误触锁屏态
- **分组表单结构**：使用 `sectionLabel`（`12sp`, `w600`, `inkMuted`）+ 圆角分组容器（`cardSurfaceSubtle`, `radius: 14`, 项间 `HairlineDivider`）组织三大区块：
  1. **显示设置**：`隐藏状态栏`（Switch）、`锁定屏幕`（右侧 `MinimalPill(label: '立即锁定', selected: true)`）、`屏幕常亮`（Switch）、`显示进度`（Switch，隐藏时页脚 `Opacity(0)` 保持分页高度稳定）、`标题对齐方式`（`居左` / `居中` 双胶囊切换，实时更新 `TextPaginator` 与渲染对齐）、`繁简转换`（Switch）、`宽屏双栏`（Switch）。
  2. **翻页设置**：`音量键翻页`（Switch，副标题明确写 `听书播放时自动让渡给系统音量`）、`自动阅读间隔`（`关闭 / 3秒 / 5秒 / 8秒 / 12秒` 胶囊组，与右侧贴边条双向同步）。
  3. **菜单设置**：`菜单滑动条`（`按章节` / `按分页` 双胶囊切换，实时同步底部浮岛滑块粒度）。
- **锁屏防误触态**：
  - 全屏透明 `AbsorbPointer` / `GestureDetector` 拦截所有翻页、长按选词、音量键与中央呼出菜单。
  - 仅右下角（`right: 18, bottom: 34 + bottomSafeInset`）常驻一枚半透明解锁胶囊按钮（高 `44px`, `radius: 99`, `Icons.lock_open_rounded` + `点击解锁`, `backdropFilter` 轻磨砂）。
  - 用户误触屏幕其它区域时，解锁按钮轻弹脉冲缩放（`1.0 -> 1.08 -> 1.0`）并弹出 Toast 提示，提醒解锁位置。

### 3.7 R7 长按划线与 6 项选词操作气泡
- **选区样式**：
  - 选区背景使用 `tokens.accent.withValues(alpha: 0.22)`（暗夜 `0.28`）。
  - 首尾水滴拖拽柄：`2px` 竖线（`tokens.accent`）+ `13×13px` 指向水滴头（起点左上圆角、终点右下圆角），拖拽手柄热区扩至 `36×36px` 且抑制画布翻页冲突。
- **6 项操作气泡栏**：
  - 单行 6 项紧凑悬浮卡片（`cardSurface`, `radius: 16`, `shadowBubble`, 居中指向小三角 `10×10` 旋转 45°），每项最小宽度 `52px`（375px 屏总宽 `324px`，安全不溢出），依次为：`复制`、`朗读`、`字典`、`搜索`、`净化`、`笔记`。
  - **自动避让定位**：默认锚定于选区顶部上方 `14px`；当选区顶部距屏幕顶边 `< 112px` 时自动翻转至选区底部下方 `14px`（三角指针同步翻转朝上）。
- **子操作交互界面**：
  - **笔记浮层**（`showFloatingSheet`）：左侧色条引用预览 + 4 枚 `28×28` 圆形色点（选中态带双环外框）+ 多行批注输入框（可选，2000 字上限）+ 「取消 / 保存笔记」。
  - **快速净化浮层**：自动预填 `规则名称` 与选区 `匹配内容`，`替换为` 默认空，`正则表达式` Switch 默认关闭，主 CTA「保存并立即净化」保存后即刻重刷本章。
  - **字典**：默认调用 `DictRulesScreen` 首选规则或提供「汉典 / 百度汉语 / 海词」三项轻选，通过 `InteractiveWebViewScreen` 展示释义。
  - **已划线单击查看浮层**：正文单击已有高亮时不触发翻页，弹出紧凑悬浮卡（色条引用 + 批注 + 4 色快捷换色点 + `编辑` + `删除`）。

---

## 4. 动效与无障碍规范

| 交互动作 | 时长 | 缓动曲线 | `prefers-reduced-motion` 降级 |
| :--- | :--- | :--- | :--- |
| 浮层（头/底/贴边栏）显隐 | `220ms` | `cubic-bezier(0.16, 1, 0.3, 1)` | `0ms` 即刻显隐 |
| 贴边栏因听书条出现上移避让 | `220ms` | `Curves.easeOutCubic` | `0ms` |
| 底部 Sheet 弹出 | `260ms` | `cubic-bezier(0.16, 1, 0.3, 1)` | `100ms` 淡入 |
| 覆盖 / 滑动翻页 | `240ms` | `Curves.easeOutCubic` | 直接切换 |
| 仿真翻页松手补完 | `310ms` | `Curves.easeOutCubic` | 直接切换 |
| 从笔记 Tab 跳转闪烁定位 | `600ms` | `Curves.easeInOut`（高亮 2 次脉冲） | 静止高亮 `1s` |

- **无障碍检查项**：Head 右区 3 枚纯 Icon、贴边栏 3 枚按钮、解锁浮标、选词气泡 6 项均必须提供 `tooltip` 与 `Semantics(label: ...)`；移动端可点击热区不小于 `40×40`（核心高频按钮 `≥ 44×44`）。

---

## 5. 8 维设计自检报告（已通过浏览器实渲染截图验证）

| 维度 | 审查结论 | 走查中发现并已修复的问题 |
| :--- | :--- | :--- |
| 1. 视觉焦点 | 通过 | 正文阅读区在常态下 100% 占主导，浮层唤出后 Head/底栏/贴边栏形成清晰外框环绕 |
| 2. 留白呼吸感 | 通过 | 三分组设置容器、4×2 网格与 `FloatingTtsBar` 共存间距（≥ 16px）充裕无拥挤 |
| 3. 排印层级 | 通过 | 章节标题 / 衬线正文 / 浮层标题 / 辅助元信息 / 等宽数字 5 级分明 |
| 4. 色彩与对比度 | 通过 | 三套主题下 4 色划线正文对比度实测 `10.0:1 ~ 13.2:1`，暗夜模式无刺眼滚动条 |
| 5. 网格对齐 | 通过 | **已修复**：390px 窄屏下目录三 Tab 原先折行，改为紧凑单行 `目录 128 / 书签 3 / 笔记 4` 后与右侧排序严格同行对齐 |
| 6. 微状态覆盖 | 通过 | 覆盖正常/本地书禁用/刷新旋转/书签激活/批量下载占位/听书共存/锁屏/空态全链路 |
| 7. 极限文案韧性 | 通过 | 34 字超长书名与超长章节名在 Head、画布页眉、「更多」弹窗内均安全截断不撑破 |
| 8. 响应式适配 | 通过 | **已修复**：选词气泡改为动态贴合选区坐标定位（近顶自动下翻）；宽屏双栏（1060px）浮岛居中、双栏中缝清晰无溢出 |

---

## 6. PRD 逐项覆盖追踪表

| PRD 条目 | 设计落实位置 | 覆盖状态 |
| :--- | :--- | :--- |
| R1 Head 右区 3 纯 Icon | 3.1 节 & 原型场景 1 + 本地书/刷新加载边界态 | ✅ 100% 覆盖 |
| R2「更多」完整弹窗（封面+详情+4×2网格+批量下载占位） | 3.2 节 & 原型场景 2 + 正文地址子弹窗 | ✅ 100% 覆盖 |
| R3 底部 4 项+可拖拽滑块 & 右侧贴边 3 项 | 3.3 节 & 原型场景 1 + 听书条共存验证 | ✅ 100% 覆盖 |
| R4 目录三 Tab（目录/书签/笔记）+ 正/倒序 | 3.4 节 & 原型场景 3 + 空态验证 | ✅ 100% 覆盖 |
| R5 仿真翻页 + 跨章重叠 Bug 根治规范 | 2.3 & 3.5 节 & 原型场景 4（可交互卷页演示） | ✅ 100% 覆盖 |
| R6 阅读设置三分组（显示/翻页/菜单）+ 锁屏态 | 3.6 节 & 原型场景 5 + 锁屏交互层 | ✅ 100% 覆盖 |
| R7 长按划线 + 6 项气泡 + 4 色笔记/快速净化/字典 | 2.2 & 3.7 节 & 原型场景 6 + 4 个子弹窗/气泡 | ✅ 100% 覆盖 |
| PRD 第 8 章默认假设 `A-01` ~ `A-09` | 全部按默认方案给出精确视觉与交互落点 | ✅ 100% 对齐 |
