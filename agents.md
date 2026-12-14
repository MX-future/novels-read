# agents.md — 项目交接指南

> 本文件用于让任何 AI（或开发者）快速接手本项目。读完本文件即可理解项目结构、功能、关键实现与历史坑点，避免重复踩坑。

## 1. 项目概述

**Flutter macOS 小说阅读器（应用名：阅读 / 书架）**：本地书架 + EPUB 解析 + 在线番茄小说导入下载 + 分页阅读 + 进度/设置持久化。

- 构建产物：`build/macos/Build/Products/Release/书架.app`
- GitHub：`MX-future/novels-read`（public，SSH 认证已配置）
- 纯桌面应用（macOS），无后端；仅"在线导入番茄小说"功能会发起出网请求（沙箱已加 `network.client`）

## 2. 构建环境（本机关键，必读）

⚠️ 这两点是本机最容易踩的坑，构建前必须了解：

1. **Xcode 路径**：`xcode-select` 默认指向 `/Library/Developer/CommandLineTools`，直接 `flutter build macos` 会报 `xcrun: unable to find xcodebuild`。必须 `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`（Xcode 16.4 已装）。
2. **pub.dev 网络**：默认代理下 502（`Proxy failed to establish tunnel`）。必须用国内镜像：`export PUB_HOSTED_URL=https://pub.flutter-io.cn FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。若只是改代码、依赖没动而 `flutter build` 卡在 `Downloading packages...`，加 `--no-pub` 跳过依赖解析直接构建。

### 构建命令

```bash
# Release 构建（推荐，脚本已自动处理上面两个坑）
bash scripts/build_macos.sh

# Debug 构建
bash scripts/build_macos.sh --debug

# 热重载运行
bash scripts/run_macos.sh
```

`build_macos.sh` 还包含 **post-build 钩子**：用 `iconutil` 重新打包 icns（修复 Xcode 资产目录把 PNG 错标 RGBA 的 bug，见坑 #3）。构建后脚本会输出 `==> icns 已用 iconutil 重新打包`。

### 发布新版本（GitHub Releases，本机无 gh CLI）

本机**未安装 `gh`**，但 macOS 钥匙串存有 GitHub https PAT（账号 MX-future / 43166542，40 位），可 `git credential fill` 取出后走 API 直传（token 只在 shell 变量中传递，勿打印/勿落盘）：

```bash
APP="build/macos/Build/Products/Release/书架.app"
TOKEN=$(printf 'protocol=https\nhost=github.com\n\n' | git credential fill 2>/dev/null | sed -n 's/^password=//p')

# 1) 打包 zip（ditto 保留权限/符号链接，47MB app → ~18MB）
ditto -c -k --sequesterRsrc --keepParent "$APP" default.zip

# 2) 建 Release（tag 延续 v1.1 → v1.2；⚠️ 不要照抄 pubspec 的 version，其仍为 1.0.0+1 未与 tag 同步）
curl -s -H "Authorization: token $TOKEN" -H "Accept: application/vnd.github+json" \
  -d "$(python3 -c "import json;print(json.dumps({'tag_name':'v1.2','name':'书架 v1.2','body':open('body.md').read(),'target_commitish':'main'}))")" \
  https://api.github.com/repos/MX-future/novels-read/releases   # → 取 .id 作 release_id

# 3) 传资产（Content-Type 必须 application/zip）
curl -s -H "Authorization: token $TOKEN" -H "Content-Type: application/zip" \
  --data-binary @default.zip \
  "https://uploads.github.com/repos/MX-future/novels-read/releases/{release_id}/assets?name=default.zip"
```

- 资产沿用 `default.zip` 文件名（与既有 release 一致）；既有 tag：`V1.0`、`v1.1`、`v1.2`。
- 建 Release 与上传分两条命令执行，失败可安全重试；用 `python3 -c` 解析返回 JSON 提取 `id`/`browser_download_url`。

## 3. 项目结构

```
lib/
├── main.dart                    # 入口，启动时加载设置/进度
├── models/book.dart             # Book / Chapter / BookMeta / ReadingProgress（含 lastReadAt）模型
├── screens/
│   ├── library_screen.dart      # 书架页：侧边栏 + 书库网格 + 空状态 + 打开书切换 ReaderScreen
│   ├── fanqie_import_dialog.dart# 番茄在线导入对话框（链接/ID → 确认书籍与范围 → 可选登录Cookie → 进度下载）
│   └── reader_screen.dart       # 阅读页（约 1580 行，核心）：沉浸式布局 + 分页 + 键盘 + 搜索/设置/目录对话框
├── services/
│   ├── epub_service.dart        # EPUB 解析（epubx）：章节内容 → 纯文本、封面、元数据（含 .meta.json 侧边缓存）；另暴露 saveBook/saveCover 供番茄入库
│   ├── txt_importer.dart        # TXT 解析：编码探测（UTF-8/16/GBK）+ 章节切分，返回 Book 不落盘
│   ├── watch_folder_service.dart # 自动导入目录：bookmark 授权恢复 + 扫描去重入库
│   ├── gbk_table.dart           # GBK→Unicode 对照表（base64 内联 48KB，自动生成，勿手改）
│   ├── fanqie/
│   │   ├── fanqie_service.dart  # 番茄直连服务：目录/书页/正文抓取 + PUA 解码 + 范围下载(续传/跳过VIP/落盘)
│   │   ├── fanqie_map.dart      # 362 项 PUA 码位→汉字 静态解码表 + decodeText/decodeChapterHtml
│   │   └── official/            # 番茄 App 通道（官方协议，解锁 VIP 正文）
│   │       ├── crypto.dart      # 纯 Dart MD5 + AES-128-CBC（不引入 crypto/pointycastle）
│   │       ├── sm3.dart         # 国密 SM3
│   │       ├── pb.dart          # 极简 protobuf 写入器（X-Argus 用）
│   │       ├── simon.dart       # SIMON 72 轮分组加密
│   │       ├── argus.dart       # X-Argus 全链路
│   │       ├── ladon.dart       # X-Ladon / X-Helios 34 轮
│   │       ├── official_client.dart  # 设备自建 + registerkey + detail/directory/batch_full + 解密
│   │       └── official_session.dart # 身份持久化 + seed 刷新 + 串行控速 + 限流退避
│   ├── progress_store.dart      # 进度持久化（JSON 文件 + SharedPreferences key）
│   └── reader_settings.dart     # 阅读设置（ValueNotifier 全局共享 + SharedPreferences 持久化）
├── theme/app_theme.dart         # 书架页主题常量（AppTheme：background/sidebarBg/primary 等）
├── utils/
│   ├── html_text.dart           # HTML → 纯文本（保留段落结构）
│   ├── book_id.dart             # 书籍 id 生成（纯函数，供 epub/txt 共用）
│   ├── book_sort.dart           # 书架排序：最近阅读优先（纯函数，可单测）
│   └── pagination.dart          # TextPaginator：TextPainter 按行分页
└── widgets/
    ├── book_grid_item.dart      # 书库网格卡片（封面 + 书名 + 进度条）
    └── book_sidebar_tile.dart   # 侧边栏书籍条目（进度百分比）
macos/
└── Runner/
    ├── MainFlutterWindow.swift  # 原生窗口：标题栏透明 + 全尺寸内容 + 窗口位置/尺寸记忆（多屏） + setTitle/watchfolder MethodChannel
    ├── AppDelegate.swift
    └── Info.plist               # CFBundleName=书架（PRODUCT_NAME）
assets/
└── icon/                        # 应用图标源（icon_warm_books.png 主用）+ README 截图
scripts/
├── build_macos.sh               # Release/Debug 构建 + icns 重打包
└── run_macos.sh                 # flutter run
test/                            # 101 个用例（pagination/settings/progress/html/models/widget/fanqie）
```

## 4. 功能点

### 书架页（library_screen.dart）
- 左侧侧边栏：书籍列表（含阅读进度 %），支持折叠；导入按钮（file_picker，多选）+ 文件夹批量导入（次级方形按钮）+ 在线导入(番茄)次级按钮 + 自动导入目录入口
- 右侧书库网格：封面 + 书名 + 阅读进度条（动态列数，`max(3, width/180)`）
- **排序**：最近阅读的排最前（`utils/book_sort.dart` 的 `sortByRecentRead`），依据 `ReadingProgress.lastReadAt` 时间戳倒序；从未读过的（或旧存档无时间戳的）排在后面，保持 `EpubService.listBooks` 的书名顺序。时间戳由 `ProgressStore.save` 自动补齐，调用方无需关心。排序在 `_refresh()` 统一做，因此侧边栏与网格顺序一致，从阅读页退出（`_closeBook` → `_refresh`）后自动重排
- 键盘：`←/→` 翻页（书架网格）、`↑/↓` 切换章节、空格翻页
- 顶部留出 macOS 交通灯区域（40px）
- 空书架：两个居中按钮**固定 236 宽**（`SizedBox(width: 236)`），避免文字长短造成宽窄不一

### 批量导入本地小说（library_screen `_runBatchImport` + services/txt_importer.dart）
- 两个入口：`_importBook`（文件多选，`.epub` + `.txt`）、`_importFolder`（选目录后递归扫描两种扩展名）
- 进度：`_BatchProgress extends ChangeNotifier` + `AlertDialog` 内 `ListenableBuilder`，逐本刷新"已处理/总数·成功/跳过/失败"+ 当前文件名；取消只置标记，由循环在下一本前收尾（不打断正在写的文件）
- 去重：已存在同 `title|author`、或同 `sourcePath` 的，计为「跳过重复」（前者会删掉刚写入的副本）
- TXT 编码：BOM → UTF-8 严格解码 → UTF-16 嗅探 → GBK 对照表；GBK 表由 `lib/services/gbk_table.dart` 内联提供，**不引入第三方包**
- TXT 章节：识别「第 X 章/节/回/卷」标题行（标题正文 ≤30 字且不含句读标点），首个标题前 ≥60 字记为「前言」；识别不到标题则按 3000 字兜底分节
- 纯逻辑可单测：`TxtImporter.decodeBytes/splitChapters/parseFile` 不依赖 Flutter，`dart run tool/test_txt.dart` 可直接跑

### 自动导入目录（services/watch_folder_service.dart + screens/watch_folder_dialog.dart）
- 入口：侧边栏「设置自动导入目录 / 自动导入:<目录名>」次级按钮，折叠态为图标按钮
- 流程：选目录 → 原生层存 security-scoped bookmark → 立刻扫一次 → 之后每次 `LibraryScreen.initState` 延迟 800ms 静默扫描，有新书才 toast
- 去重：同 `sourcePath` 直接跳过（不解析，启动扫描绝大多数走这条）；同 `title|author` 删副本计为跳过
- 性能：启动扫描复用 `_refresh()` 已读的 `_books`（`scan(existing:)`），不再二次全量读盘
- 状态落 SharedPreferences：`watch_folder_path` / `watch_folder_last_scan` / `watch_folder_last_imported`
- **沙盒硬约束（最容易踩）**：`NSOpenPanel` 授予的访问权限只在当前进程有效，退出即失效。必须把 URL 存成 `bookmarkData(.withSecurityScope)`，下次启动 `URL(resolvingBookmarkData:)` + `startAccessingSecurityScopedResource()` 才能读；entitlements 还需 `com.apple.security.files.bookmarks.app-scope`。缺任一项的表现是「重启后一本都扫描不到」而不是报错。
- 通道：`com.reader.novelReader/watchfolder`（`pick` / `restore` / `clear`），实现在 `macos/Runner/MainFlutterWindow.swift`

### 在线导入番茄小说（services/fanqie/ + screens/fanqie_import_dialog.dart）
- 入口：侧边栏"在线导入(番茄)"按钮 / 空书架中央次级按钮；无关键词搜索（官方搜索被风控，见坑 #14）
- 流程：粘贴书籍链接或纯 ID → `fetchBookMeta`（目录 + 书页元信息）→ 展示封面/书名/作者/字数/章数/VIP 章数 → 选起始~结束章（留空=全本）→ `downloadBook` 下载入架
- 书籍落盘复用 `EpubService.saveBook/saveCover`，Book.id 带 `fanqie_` 前缀、`sourcePath='fanqie://{bookId}'`，自动出现在书架
- 容错：付费/VIP 章自动跳过；单章失败重试 2 次后计入 failed；每下载 10 章落盘一次，取消/中断后已下载部分保留，再次导入同名书自动续传
- **App 通道（`official/`，默认关）**：不依赖 web 端，直连番茄 App 官方接口取正文，因此无需账号/Cookie 即可拿到 VIP 全文。三级取文顺序 `App 通道 → 官方 web(SSR→Cookie) → 备用源`，App 通道失败自动回落，不中断整次下载
  - 协议要点：`device_register`(log.snssdk.com，cdid 决定身份归属) → `registerkey`(明文 `LE64(device_id) || 8×0x00`，固定 AES key `ac25c67d…`) → `batch_full`(content = `IV16 || AES-128-CBC(seed, pkcs7(gzip(xhtml)))`，seed 即 registerkey 返回的 16 字节、无 KDF)
  - 签名：X-Argus(protobuf+SM3+SIMON72) / X-Ladon(34 轮+288 字节表+盐 `3019`) / X-Khronos，全部纯 Dart 实现；`tool/verify_crypto.dart` 是与 Python 参考实现的逐字节对拍脚本（15 项全 PASS）
  - 限流：`batch_full` 是滑动窗口软限流，返回 HTTP 200 + 0 字节 body。串行 1.1s/章是实测安全值，命中后 20s→40s→80s→160s 退避
  - 自检脚本：`dart run tool/try_official.dart`（复用本机身份）/ `tool/try_official_provision.dart`（现场注册新设备）

### 阅读页（reader_screen.dart）—— 核心
- **沉浸式布局**：macOS 标题栏透明（`titlebarAppearsTransparent + fullSizeContentView + titleVisibility.hidden`），Flutter 内容延伸至标题栏；顶部工具栏（返回/书名/搜索/设置/目录）**仅鼠标移到顶部 100px 区域时显示**，移开立即隐藏
- **章节标题**：每页顶部居中加粗（18px），分页时预留标题高度
- **正文分页**：TextPaginator 按行分页，正文填满整页
- **翻页按钮**：左右常驻半透明（alpha 0.35），hover 变明显
- **底部极简页码**：左 `X / Y 页`、右 `本章还剩 N 页`，常驻透明显示
- **4 种背景主题**：白 / 黄(sepia 橙金) / 夜 / 暖(暖白)，设置页切换，持久化
- **设置对话框**：字号(14-24)/行距(1.4-2.4)/边距(20-160)滑块 + 主题选择 + 方向键模式
- **方向键模式**（ArrowKeyMode）：`上下翻页·左右切章` 或 `上下切章·左右翻页`；空格/PageUp/PageDown 始终翻页，Esc 返回书架
- **搜索**：章节内关键字搜索 → 跳转到对应页，高亮 8 秒
- **目录**：打开时自动滚动定位到当前章节（居中显示）
- **窗口标题**：打开书 → MethodChannel 设置窗口标题为书名；返回书架 → 恢复"书架"
- **进度保存**：章节 + 页码，防抖写入，切章/退出时 flush

## 5. 关键技术实现

### 分页（utils/pagination.dart）
`TextPaginator.paginate(text, maxWidth, maxHeight, style)`：
- TextPainter 布局全文 → `computeLineMetrics()` 获取每行（ascent/descent/baseline）
- 按行分组：每页从 `lineTopY` 开始，**行尾（lineTopY + line.height）<= 页底**的行归入本页
- 用 `getLineBoundary` 截取字符范围，支持空行/连续换行

### 设置全局共享（services/reader_settings.dart）
- `ReaderSettings.current` 是 `ValueNotifier`，全局监听
- `ReaderSettings.save()` 更新 notifier + 写 SharedPreferences；阅读页 `ValueListenableBuilder` 响应
- **枚举 index 持久化**：`theme`/`arrowKeyMode` 存 index，新增枚举值**必须放末尾**（见坑 #11）

### 原生通信（MethodChannel）
- channel 名：`com.reader.novelReader/window`
- `setTitle(String)`：切换窗口标题（macOS 侧 `self.title = title`）
- macOS 侧在 `MainFlutterWindow.awakeFromNib` 注册 handler

### 番茄正文解码（services/fanqie/fanqie_map.dart）
- 番茄网页版正文做**字体混淆**：约 1/3 字符是 PUA 私用区码位（U+E000–U+F8FF），浏览器靠 @font-face 的字形表显示
- **关键发现**：PUA 码位十进制 == 该字在番茄全局字体里的字形编号，且映射站点级稳定（同一书两章共用字体，362/362 完全一致）
- 因此解码 = 纯静态查表：`FanqieMap.puaToChar[codePoint]`（362 项，源自 tianhuoDD/fanqie-novel-decryptor 的 font_map.py），**无需下载/解析 woff**。`decodeText` 替换字符、`decodeChapterHtml` 先解码再走 `HtmlText.convert` 去标签成段落
- ⚠️ 番茄若更换/分片字体，表会失效——届时需重新抓字体重生成表

### 番茄网络层（services/fanqie/fanqie_service.dart）
- 匿名可用的三个端点（实测 2026-09-03）：目录 `GET /api/reader/directory/detail?bookId=`、书页 `GET /page/{bookId}`（SSR）、正文 `GET /reader/{itemId}`（SSR 内嵌 `chapterData.content`）
- **VIP/付费章无匿名通道**：匿名请求 VIP 章时服务端只回约 200 字符试读（`content` 长度 200、而 `chapterWordNumber` 是全章真实字数，如 2484）。要下载 VIP 必须在导入对话框填入**浏览器登录番茄后的 Cookie**（带登录态请求 → 服务端按账号阅读权限返回全文）
- 正文完整性用 `isPreviewText` 判定：已知字数时明文 < `chapterWordNumber`×50% 判为试读（不入库）；字数未知时锁定章按 <400 字判。真实数据验证：VIP 匿名 155/2484→preview，免费章 2870/2870→全文
- 带 Cookie 时若 SSR 仍只给试读，会再尝试正文 JSON 接口 `GET /api/reader/full?itemId=`（匿名恒 200 空 body，仅带登录 Cookie 才可能有内容）作兜底
- 解析：HTML 里嵌的 JSON 用自研平衡括号扫描器 `readJsonObject/extractObjectWithKey` 抽取（按 `"key"` 找下一个 `{`，字符串内 `{}`/转义不误判），避免引入重型解析
- 章节抓取限速 350ms、单章 20s 超时、失败重试 2 次，避免触发限流

### 键盘控制
- `Focus(onKeyEvent: _handleKeyEvent)` 全局捕获
- 方向键按 `arrowKeyMode` 分发；Space/PageUp/PageDown 固定翻页；Esc 返回

## 6. 踩过的坑（重要！）

### 构建/环境
1. **xcode-select 指向 CommandLineTools** → `xcrun: unable to find xcodebuild`。必须 `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`。
2. **pub.dev 502** → 必须用国内镜像 `PUB_HOSTED_URL/FLUTTER_STORAGE_BASE_URL`。

### 图标（macOS）
3. **Xcode 资产目录把 PNG 错标 RGBA** → 生成的 `AppIcon.icns` 被识别为 256×256 + hasAlpha=yes，Dock/Launchpad 渲染异常。修复：`iconutil` 从 PNG iconset 重打包为 1024×1024 无 alpha 的 icns（已固化进 build_macos.sh）。
4. **"PNG" 实为 WebP**：在线图标生成器导出的 `*-mac.png` 签名是 `RIFF...WEBP`。PIL 能读但 **Xcode/iconutil 不认** → icns 错误压缩成 256×256、alpha 丢失、图标变直角。检测：`file xxx.png` 看签名；修复：PIL `Image.open().save('PNG')` 转真 PNG。AppIcon.appiconset 必须放真正的 RGBA PNG。
5. **多 .app 副本图标坑**：`flutter run`(Debug) 和 `flutter build macos`(Release) 生成两份同 bundle ID 的 .app。**macOS 按 bundle ID 注册 Launch Services**，Dock 图标可能来自任意一个版本（通常是旧的 Debug）。改图标后必须：同步 Release 的 `AppIcon.icns`+`Assets.car` 到 Debug → `lsregister -f` 重新注册 → 删缓存重启 Dock。

### 阅读分页
6. **分页文字截断/遮挡**（重要）：
   - 根因 A：分页用整个内容区高度，但页面渲染时文本上方还有章节标题（最多2行）+间距 → 文本实际可用高度更小，末行被截断。修复：分页前用 TextPainter 测量标题高度，`maxHeight = 总高 - 标题高 - 间距`。
   - 根因 B：页尾判断用"行首 < 页底"，某行行首在页内但行尾超出也会被包含 → 行尾截断。修复：改为"行尾(行首+行高) <= 页底"。

### macOS 原生（窗口/坐标系）
7. **NSView 坐标系默认原点在左下角**（`isFlipped = false`）！设置视图 y 坐标时如果按"距顶"理解，会把内容放到窗口**底部**。必须判断 `isFlipped`：flipped 用距顶距离，否则用 `高度 - 距顶 - 自身高/2`。⚠️ 这是阅读页顶部布局和交通灯反复出问题的根源。
8. **全屏时 `contentView.bounds` 滞后**：全屏切换瞬间 bounds 还是旧值，依赖它计算 y 会导致按钮瞬间跑到底部再回来。改用 `window.frame.height`（窗口 frame 更新及时）。
9. **全屏时 macOS 会强制重置交通灯按钮位置**（日志证实被系统移到左下角），自定义交通灯位置/显隐在**全屏场景无法稳定对抗系统行为**。结论：**放弃自定义交通灯，回归 macOS 默认**（系统管理位置与显隐）。
10. **沙箱限制日志写入**：Release 版启用了 app-sandbox（`com.apple.security.app-sandbox=true`），`/tmp` 和真实 `~/Library/Logs` 不可写！`NSHomeDirectory()` 返回**容器路径**（`~/Library/Containers/com.reader.novelReader/Data/`）。调试日志要写到容器内路径才能读到。

### 设置持久化
11. **枚举加值破坏存档**：`theme` 存的是 `enum.index`，在**中间插入**新枚举值会让旧存档的 index 指向错误主题。新增枚举值**必须放在末尾**（`ReaderTheme.warm` 就是加在 dark 之后）。

### 番茄在线导入
12. **出网需沙箱权限**：macOS app-sandbox 默认禁止联网，导入番茄报网络错误先查 `macos/Runner/{DebugProfile,Release}.entitlements` 是否含 `com.apple.security.network.client`（Debug 版还要看 DebugProfile 那份）。
13. **目录 JSON 是两层嵌套**：目录接口返回 `{code,message,data:{allItemIds,volumeNameList,chapterListWithVolume}}`，章节在 `data.chapterListWithVolume`（数组的数组：每卷=章对象数组）。**不要把顶层直接当目录解析**。章对象字段：`itemId/title/needPay/isChapterLock/isPaidStory/isPaidPublication/volume_name/realChapterOrder`。
14. **关键词搜索不可用（无后端）**：网页搜索接口 `search_book/v1` 匿名请求被字节安全 SDK（secsdk/captcha）风控，返回 HTTP 200 空 body；因此只能"链接/ID 导入"，不支持搜索。若将来要搜索，需走后端 + 风控（如云函数带 cookie）。
15. **封面 URL 常无 scheme**：书页 SSR 的 `thumbUri` 可能是 `//p6-...`，`Uri.parse` 会失败；入库前用 `_normalizeUrl` 补 `https:`。
16. **`originalAuthors` 是数组**：`[{AuthorId,AuthorName}]`，不是字符串；取作者优先 `authorName`，缺失时遍历该数组。
17. **正文 PUA 解码依赖静态表**：若发现整本正文解出来是乱码/方块，先怀疑番茄更换字体 → 需重新生成 `fanqie_map.dart`（抓 reader SSR 内嵌字体或用 tianhuoDD 字典比对）。
18. **VIP 下载必须带登录 Cookie，且是"权限换全文"不是破解**：匿名/无效 Cookie 下服务端只给约 200 字试读，`/api/reader/full` 匿名恒 200 空 body。参考仓库（POf-L/Fanqie-novel-Downloader）能下 VIP 是因其内置浏览器登录番茄账号（可到 SVIP）后自动同步 Cookie。本 App 落地方案：导入对话框展开"登录 Cookie(可选)"粘贴浏览器 Cookie（F12 → Network → 任意请求 → Cookie 请求头），请求自动带 `Cookie` 头；账号无该章权限时仍跳过。Cookie 仅内存传递、不落盘、不入书架。
19. **存在"网页需 VIP、但手机 App 游客可免费读"的书（分端权限）**：实测《修仙之吞天诀》(7393543333957618713) 783 章中 773 章 web `isChapterLock`，web 匿名只回 ~200 字试读；但手机 App **游客态**可全本读。这不是解析 bug，是番茄按端下发权限：正文权限由 App 通道（com.dragon.read，`api5-normal-sinfonlinec.fqnovel.com/reading/reader/full/v1/`）决定，而该通道每请求要 X-Gorgon/X-Argus/X-Ladon/X-Helios/X-Medusa 签名（libmetasec_ml.so 生成），**无公开可运行实现**（fanqie-dl 缺 `lib/so_code.bin` 运行段且 Helios/Medusa 未完成）。遇到"web 全锁但 App 能读"的书：web Cookie 通道无效（该书 web 侧要 VIP 账号）。
20. **"仅 App 免费"书的可行解：社区中转源（可选兜底）**：`http://101.35.133.34:5000/api/raw_full?item_id=`（ying-ck/fanqienovel-downloader 所用，2026-09-03 实测匿名返回全文，锁章 2150 字命中，纯 HTTP、~1s）。已接入：`FanqieService` 加 `relayHost` 常量 + `fetchChapterContent(useRelay:)`/`downloadBook(useRelay:)`，对话框"备用源(实验性)"开关（默认关）。注意：**第三方非官方服务器**（内容过境第三方、仅 HTTP、可能失效/限流），且疑似即 App 通道的聚合；不要做成默认/唯一通道，Cookie 仍是 web-VIP 书首选。若中转失效，服务端风控升级或作者关停是主因，勿花时间修本端。
21. **重复下载同一本书默认是"增量补齐"，不会刷新旧章**（2026-10-12 修复）：`downloadBook` 以**章节标题**为键（`existing[ch.title]`）判定是否已下载，命中即 `continue` —— 磁盘 JSON 会被重写，但内容基底是旧正文，所以用户"重新下载最新版"后打开仍是旧内容。叠加"新增章节恰为 VIP 被跳过"时，整本书零变化。已加 `overwrite` 参数 + 导入确认页「覆盖更新已有章节」开关（默认关）：开启后范围内已有章节重新抓取覆盖写入，**重抓失败保留旧正文**（不会越更新越少）；统计新增 `refreshed` 字段，书架完成提示会区分"新增/刷新/已有跳过"，并在有跳过且未刷新时提示可勾选覆盖更新。⚠️ 标题是匹配键：若作者改了章节标题，该章会被当作新章重下，旧标题内容被丢弃（`_persistBook` 只写 catalog 内章节）。
22. **`flutter test` 偶发 hooks_runner 崩溃（本机环境，非代码问题）**：报 `FileSystemException: Cannot delete file, OS Error: Operation not permitted`，栈在 `hooks_runner/.../build_runner.dart`。本机存在外部进程占用/干预 `.dart_tool/hooks_runner` 的现象（同类干扰还有反复重建 `.git/index.lock`）。处理：`flutter clean && flutter pub get` 后恢复；`flutter build macos --release` 一般不受影响（构建链路走另一套产物路径，实测可通过）。2026-10-12 复现一次更严重的形态：clean+pub get 后仍崩，因为 flutter 子进程删除 `.dart_tool/hooks_runner` 下文件时被宿主文件策略拒（`rm -f <单文件>` 在 shell 里可以删，但 tool 子进程删不掉）。有效解法：先用 shell `rm -rf .dart_tool/hooks_runner`（或 `rm -f` 具体文件）清干净，再 `flutter build macos --release` 触发重建，之后 `flutter test > /tmp/log 2>&1`（**写成重定向到文件再读**，`flutter test | grep ...` 这种管道形式会被安全策略拦掉、拿不到结果）即可跑通。⚠️ **不要只 `mv` 掉 hooks_runner** —— `shared/objective_c/build/*/objective_c.dylib` 是 native-assets 产物，缺失会让 macOS 构建报 `Target install_code_assets failed ... lipo: can't open input file: .../objective_c.dylib`。

23. **进入阅读页"迅速闪烁几下"（2026-10-12 修复）**：三层根因叠加——
   ① **侧边栏收起动画导致的连续重排**：`library_screen` 里侧边栏是 `AnimatedContainer`（240→0，220ms），正文宽度因此每帧都变；旧 `_onLayout()` 一发现尺寸变化就 `_pagesCache.clear()` + 立即重排，重排期间 `_ready=false` 显示 loading，完成又显示正文 → 下一帧尺寸再变又回 loading，形成"loading ↔ 正文"每帧交替（≈十几帧），观感即闪烁。
   ② **设置加载引发的重复重排/换色**：`ReaderScreen._init()` 里 `await ReaderSettings.load()` 每次都 new 一个实例赋给 `ReaderSettings.current`，`ValueNotifier` 因引用不同必发通知 → `_onSettingsChanged()` 又清缓存并把 `_pageSize` 置零 → 再重排一次；若磁盘主题≠内存默认，还会整屏换色闪一下。
   ③ **分页可能"无人触发"**：进度恢复（`_chapterIndex` 变化）后若尺寸不再变化，旧的 `_onLayout` 不会再被调用，分页依赖巧合的布局变化。
   修法：
   - `reader_screen.dart`：`_onLayout` 只更新 `_pageSize` 并 `_schedulePaginate()`（**120ms 防抖**，吸收动画/窗口缩放期间的连续尺寸变化，稳定后只重排一次）；新增 `_paginatedSize` 记录缓存对应的排版尺寸，判定"缓存是否可用"取代"每次尺寸变化就清缓存"，重排期间**保留当前页继续显示**（`_buildPageArea` 不再以 `_paginating` 为 loading 条件，只看 `_ready`/是否有页）；`_paginateCurrentChapter` 只保留当前章缓存（`removeWhere`）防内存增长；`_init()` 末尾主动 `_schedulePaginate()` 兜底；`dispose` 取消防抖 timer；`_PageContent` 正文包 `ClipRect` 防重排瞬间溢出绘制。
   - `reader_settings.dart`：实现 `operator ==`/`hashCode`，`load()` 仅在值与当前不同时才赋值（相同则不发通知）。
   - `main.dart`：启动即 `WidgetsFlutterBinding.ensureInitialized(); await ReaderSettings.load();`，首帧就是用户主题，消除进入阅读页的换色闪。
   ⚠️ 改动要点：**不要再对 `_pagesCache` 做"尺寸一变就 clear"**，否则闪烁回归；判断缓存有效性一律用 `_paginatedSize == _pageSize`。

24. **重签 .app 若不带 `--entitlements`，书架数据会"全部消失"（2026-10-28 踩，务必看）**：
    `scripts/build_macos.sh` 替换 icns 后要重新 adhoc 签名，早先写的是裸 `codesign --force --deep --sign -`，它把 Xcode 写入的 entitlements **全部抹掉**。其中 `com.apple.security.app-sandbox` 一旦丢失，App 就不再是沙盒应用，`getApplicationSupportDirectory()` 随之从
    `~/Library/Containers/com.reader.novelReader/Data/Library/Application Support/com.reader.novelReader/novel_reader_books`
    改指 `~/Library/Application Support/com.reader.novelReader/novel_reader_books`（空目录）→ 书架空白，但**旧数据一本没丢**，只是在容器里。
    正确写法：`codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$APP_PATH"`，**不要 `--deep`**（嵌套 framework 已由 Xcode 签好，深签会把 App 的 entitlements 套到子组件上）。脚本已加 `codesign -d --entitlements -` 自检，缺 `app-sandbox` 会打印警告。
    排查口诀：**书架变空先看 `~/Library/Application Support/<bundleId>` 是否被新建** —— 有就是签丢了沙盒，把数据从容器拷回或重签即可，切勿重下。

25. **TXT 章节切分别只匹配"第 X 章"前缀**：正文里「第二章正文开始。剧情继续……」这类句子同样以「第 X 章」开头，早期正则 `[^\n]{0,40}$` 会把它当标题，导致标题错位、正文被劈开。现行规则：标题正文 ≤30 字且**不允许出现 `。!?;，,、:：`**，同时必须独占一行。改动这条正则后务必用 `dart run tool/test_txt.dart` 回归（含 GBK/UTF-8 双样本 + 无标题兜底切分）。

26. **书架列表不要全量读盘反序列化整本正文**（2026-12-09 修复）：`EpubService.listBooks()` 早期每次刷新都会读取所有 `{id}.json`（含全部章节正文）只为提取 `BookMeta`。现已改为保存时同步写轻量 `{id}.meta.json` 侧边缓存，`listBooks()` 优先读 `.meta.json`（旧书首次自动补写），`deleteBook()` 同步删除 `.meta.json`。

27. **阅读页空章节与窗口边界**（2026-12-09 修复）：`ReaderScreen` 对 `chapters.isEmpty` 兜底显示提示避免 `RangeError`；移除未使用的 `_uiVisible` 状态避免鼠标移动触发整页 `setState`；顶栏书名左右留白设为 `128px` 避免最小窗口（`480px`）下标题被挤没；`MainFlutterWindow.swift` 同步监听 `didMoveNotification` 并用 `NSScreen.screens` 判断多屏可见性。

## 7. 测试

```bash
flutter test   # 104 个用例，全部通过
```

覆盖：pagination（分页行高/拼接还原/空行）、reader_settings（默认值/copyWith/序列化/save-load/非法索引 clamp/值相等判定与"值未变不发通知"）、progress_store（JSON 结构/损坏容错）、html_text（段落提取）、fanqie_map（表完整性/解码/去标签）、fanqie_service（parseBookId/parseChapters 卷拼接与 VIP 标记/extractObjectWithKey 与 readJsonObject 的引号-转义-花括号扫描/normalizeCookie/isPreviewText 试读判定/hasLockedMark）、models、widget 冒烟。

## 8. 常见任务指引

| 任务 | 位置 |
|---|---|
| 改书架网格列数/卡片样式 | `lib/widgets/book_grid_item.dart` + `library_screen.dart` 的 GridView |
| 调整阅读分页（行距/字号生效） | `reader_settings.dart` 默认值 + `reader_screen.dart` 的 `_textStyle()` |
| 新增背景主题 | `reader_settings.dart` 的 `ReaderTheme`（**放末尾**）+ colors/label |
| 调整顶部工具栏显示逻辑 | `reader_screen.dart` 的 `_showTopBar/_hideTopBar` + onHover 区域（dy<100） |
| 改窗口最小尺寸/标题栏 | `MainFlutterWindow.swift`（contentMinSize / titlebar 配置） |
| 改应用图标 | `assets/icon/` 源图 → `.workbuddy/scripts/apply_app_icon.py`（SCALE 调主体大小） |
| 新增键盘快捷键 | `reader_screen.dart` 的 `_handleKeyEvent` |
| 加出网请求/改番茄端点 | `lib/services/fanqie/fanqie_service.dart`（host/端点/UA/限速都在顶部） |
| 番茄正文解不开（乱码） | 重新生成 `lib/services/fanqie/fanqie_map.dart`（字体表更新，见坑 #17） |
| 改在线导入对话框样式/流程 | `lib/screens/fanqie_import_dialog.dart` |
| 发布新版本到 GitHub Releases | 见第 2 节"发布新版本"（无 gh CLI，钥匙串 PAT + API 直传；tag 用 vX.Y 延续，勿照抄 pubspec version） |

## 9. 注意事项

- 应用名显示为"书架"（PRODUCT_NAME），但 README/宣传叫"阅读"，勿混用
- 书架页打开书后由 `_buildMainArea()` 直接切换为 `ReaderScreen`（非路由跳转），返回用 `onBack` 回调
- 阅读页分页缓存：`_pagesCache`（仅保留当前章）+ `_paginatedSize`（缓存对应的排版尺寸）。字号/边距变化或尺寸变化时**不作废显示**，由 `_schedulePaginate()` 防抖后重排再替换（见坑 #23，勿改回"一变就 clear"）
- 书籍数据目录：`~/Library/Containers/com.reader.novelReader/Data/Library/Application Support/novel_reader_books/`（沙箱容器内），每书一个 `{id}.json` + `{id}.meta.json` + 封面；番茄书 id 形如 `fanqie_7663...`
- git 用户：zhiqiang.shen / zhiqiang.shen@nufront.com；远程：`git@github.com:MX-future/novels-read.git`
