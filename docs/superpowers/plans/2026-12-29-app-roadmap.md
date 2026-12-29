# My Synology NAS 影音接入与全应用改版 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 先让普通成员在手机上打开已有片库并续播，再统一 NAS 首页、个人中心、文件、图库和影音体验。

**Architecture:** 采用 B 方案，保留管理员配置的 File Station 多目录共享库，Video Station 独立发现、授权和加载。页面经 Cubit 和仓库访问 API，个人资料按服务器与账号隔离。

**Tech Stack:** Flutter、flutter_bloc、Dio、SQLite、video_player、SharedPreferences。

## Global Constraints

- 2026-12-29 制定。按验收结果推进，未设固定截止日。Android 优先，Web 请求经 proxy.js 的 3001 端口。正式版本保持 1.3.0+8。
- 首轮 NAS 只读，个人进度保存在本机。凭据、会话、播放地址、私人媒体路径及图片不进入日志、文档、提交或安装包。
- 遵循[体验设计](../specs/2026-12-28-cinema-experience-design.md)。浅色 #F4F4F8 配白卡，深色 #1D1D20 配 #29292D。普通卡片不加高光、描边、阴影或背景采样。玻璃集中于底栏和悬浮控件，沉浸播放页保留流光。
- 每项先写失败用例，单独复现后实现并复跑。按任务独立审查差异；提交时使用中文约定。任务完成时记录实际日期、测试结果和残余限制。

---

## 起点与依据

- [接口实测](../../API文档/Video_Station_客户端接口.md)已覆盖库发现、列表、搜索、详情、选集、轨道和分段开流。HTTP 206 仅证明分段读取。9 张相同占位图不能证明简介缺失。
- 已有共享库扫描和本机播放、音乐「音乐首页／音乐库／设置」、影视「影视／媒体库／设置」、返回 NAS 隐藏音乐条和中性主题。保留这些入口，接入新来源时不重复开发。
- 上轮日志显示静态分析无问题，Flutter 180 通过、4 跳过，Chrome 专项 37 通过，两组有重叠。旧包 1.5.0-dev+11 未覆盖新界面。
- [影视专项](2026-12-28-cinema-experience.md)列出 V2–V5 的文件和测试分工。[首版验收](../../设计文档/影视中心首版验收.md)记录设备证据，[功能清单](../../设计文档/功能清单与开发进度.md)维护实现状态。

## P0 · 第一包，真实片库播放

### V1 补齐影片字段和家庭视频错误记录

依赖为已有接口。

- [x] 在 test/core/api/video_station_live_test.dart 对照电影、剧集的 list、detail 与 fileInfo，按字段记录年份、完整简介、演员、导演、背景图的有值、空值、缺键和请求失败。对照可读与失败家庭视频，分开记录 421、423、424 及 File Station 407。
- [x] 更新接口文档的参数、版本、错误和样本范围。无法证实的原因保留为未知，缺字段不阻塞播放。

### V2 接入双来源与权限

2026-12-29 已接入。真实账号验证库发现，跨账号、撤权与迟到请求使用模拟测试。

- [ ] 按影视专项第 1 节接入两个独立加载状态。先测共享配置 408、Video Station 缺失、切账号后旧请求迟到、两路都空。
- [x] 4 个数字 ID 的样本仍有 7 个入口。一路失败只重试该路。成员能浏览已授权库，未确认管理员不能发布。家庭视频首页只显示库入口。

### V3 打通一部电影与本机续播

依赖为V2。

- [x] 按专项第 2 节接入列表、详情、版本选择和原画播放。用文件 ID 开流，按会话取流。退出依次释放播放器、回环和远端，前一步失败仍继续。
- [ ] 同一版本拖动、退出、重进可续播。快速退出、重复点击、断网重试均无重复关闭。每次成功开流恰好一次关闭尝试。进度按服务器、账号、来源和文件版本隔离。

### V4 完善首页、缺图、搜索与详情

2026-12-29 已接入各首个电影库和电视剧库的预览、按需取图、已知占位图过滤与文字封面。进入其他库后加载列表。已接入远端分页搜索、分季选集、简介和片源信息。Video Station 已按本机进度恢复最近未看完的剧集，选中对应季并在顶部提供快捷入口。首页已接入同目录补图，真实补图成功样本及缺失元数据仍待验证。

- [x] 按专项第 3 节复用现有横排和三栏。每库首批 24 条，图片并发上限 4，停输 300 毫秒后搜索。无库 ID 的命中先核实授权。详情先展示片名与播放，再展示有依据的资料。
- [ ] 9 个缺图样本以片名和季集区分。用内容指纹识别占位图，同尺寸真图保留。无目录权限不读取同目录资料。清空搜索后旧请求不能回填，详情返回保留关键词和位置。

### V5 分季选集、字幕与音轨

2026-12-29 已接入按剧分季、取消连播、手动下一集、远端字幕和设备音轨。真实手机实听及长时间播放归入 Q1。

- [x] 按专项第 4 节实现按剧 ID 分季，切集忽略过期字幕。复用本机自动连播开关，每 10 秒及暂停、切集、退出保存进度，99% 视为完成。
- [ ] 一次返回 76 集时不重复请求。关闭连播仍可手动切集。坏字幕不阻断视频。实听确认切轨，播放器不支持时隐藏切换。打开失败留在原片。

### Q1 验收影音与权限，交付首个测试包

依赖为V5。

- [ ] 运行下方回归。用已授权账号验证只读浏览、手机首帧、声音、拖动、锁屏恢复、连续播放 20 分钟及切集 10 次。再测音乐播放、暂停、返回 NAS 和停止。
- [x] 记录设备、编码、会话释放及失败场景。无实机或第二账号时单列未验项。构建开发签名 APK，安装复测，记录版本、大小与校验值。

## P1 · 第二包，全应用体验

### U1 首页、左侧设置面板与五项主导航

2026-12-29 按用户确认提前实施。使用模拟数据通过静态分析、Flutter 180 项（另跳过 4 项）与 Chrome 专项 41 项。手机实测归入 Q2。

- [x] 在 lib/features/settings/pages/account_drawer.dart 实现左侧设置面板。首页保留设备、常用应用和资源摘要。通过 lib/main.dart 分离底栏位置与原有页面路由。
- [x] 验证头像、边缘滑动、遮罩关闭、账号切换入口、取消退出、影音返回与下载管理。
- [ ] 普通成员不出现越权入口。长设备名、无监控权限和断网均可返回。退出清除账号数据，切换主题不丢当前栏目。

### U2 整理文件管理与图库

依赖为U1 确定通用间距。

- [x] 修改 lib/features/files/pages/files_page.dart 与 lib/features/gallery/pages/gallery_page.dart。文件搜索置顶，常用位置横排，排序与视图靠近列表。图库分时间线和合集，多选时操作栏替换导航。
- [x] 文件返回保留目录与滚动位置。图库长按跨行、反向取消、边缘滚动及取消选择均正常，最后一行无遮挡。

### U3 复核音乐、影视和套件细节

依赖为U2。

- [x] 检查 lib/features/music/pages/music_space.dart、lib/features/cinema/page.dart 及套件的加载、空白、无权限、离线与重试。按实际权限展示更新信息和控制项。
- [x] 音乐封面轻点展开、长按切换、× 清队列并取消定时，保留歌单收藏和历史。影视详情隐藏底栏。套件控制只做模拟回归，真实写操作独立验收。

### Q2 全应用复验与交付

依赖为U3、Q1。

- [ ] 复跑下方回归，按主题矩阵留存脱敏截图。更新功能清单和验收文档，重新构建并安装含界面改版的测试包。
- [ ] 逐项列明通过、失败、跳过和未验。报告两个包的差异，旧包不能代替新包验收。

2026-12-29 第二包 +13 已完成本地构建及模拟器安装，详见[验收记录](../../设计文档/影视中心首版验收.md)。实机条件仍未满足，保留 Q1 与 Q2 的未验项。

## 验证方法

在项目根目录执行。第一条仅在本地授权开发环境运行，读取项目已有调试配置。仅选只读联调用例。V2 起新增测试按专项文件名执行。

```sh
flutter test --no-pub --dart-define=RUN_VIDEO_STATION=true -r expanded test/core/api/video_station_live_test.dart
flutter test --no-pub -r expanded test/video_station_test.dart test/cinema*test.dart
flutter test --no-pub -r expanded test/features/dashboard/dashboard_permission_test.dart test/gallery_drag_test.dart test/package_center_test.dart test/polish_test.dart
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter test --no-pub --platform chrome -r expanded test/video_station_test.dart test/cinema*test.dart test/core/music_test.dart test/core/lyrics_test.dart test/app_flow_test.dart test/glass_test.dart
git diff --check
```

逐条核对退出码与末行，分析无问题、无测试失败、无溢出、差异无空白错误。跳过项单列。若 NAS 不可达，用模拟响应推进 V2，V1 的真实字段核对保持未验。

| 场景 | 通过条件 |
|---|---|
| 320×600、360 宽、平板，浅色和深色 | 默认与放大字体下标题、操作和底栏不重叠，键盘不遮输入框，滚动区域没有玻璃采样 |
| 高对比度、减少动态效果 | 文字和选中状态可辨，关闭动态效果后操作正常 |
| 影音往返 | 播放和暂停两种状态返回 NAS 都没有迷你条，回音乐可恢复控制，停止后系统播放终止且仍可切栏 |
| 多账号与权限 | 模拟管理员、成员和撤权，旧账号响应、缓存与进度不串用。真实发布和撤权需另有授权测试环境 |

## P2 · 单独验证后再排期

- 共享库扫描中断恢复与识别纠错。先用模拟目录中断重启，验证无漏项、无重复和撤权后不可见。
- 资料补全。先做本机封面、匹配预览、纠错与缓存清理，联网刮削和抽帧默认关闭。
- 跨设备进度。先确认时间单位、冲突规则和恢复原值办法，再对获准的专用测试片验证写入与恢复。
- 转码、画质、投屏、画中画与远端片单分别评估。设备声明不等于可用，逐项验证负载、权限和资源释放。
- 首页快捷应用与主导航自定义。验证排序、恢复默认和权限变化后仍有可用入口。

## P2 第一批 · 2026-12-29

- [x] 首页快捷操作旁的编辑入口支持增删、排序和恢复默认。五个主入口只排序，保存后按服务器和账号恢复。
- [x] Video Station 与共享库支持本机片名、年份、简介预览和纠错，可单独恢复原文或清除海报。海报缩略到最长边 320 像素，按账号保存。未向 NAS 发布资料。
- [x] 共享库目录级扫描恢复。SQLite 版本 2 新增 scan_done，重新列举可见目录时优先未完成的目录，已完成目录仍复核。取消时保留已解析的部分批次。强制终止可能重读最后一批，不保存分页游标。Web 或数据库不可用时只在内存恢复。
- [x] 静态分析通过，Flutter 229 通过、4 跳过，Chrome 专项 68 通过。模拟首页编辑与恢复默认覆盖 320、360、800 宽的深浅主题和普通、放大字号，共 12 组。
- [ ] 真机选图、进程终止后的 SQLite 恢复及真实多账号撤权。当前仅验证模拟权限、扫描重建及 SQLite 建表升级语句。
- [ ] 联网刮削、抽帧、跨设备同步、转码、投屏、画中画和远端片单仍待独立验证。

## P2 第二批 · 2026-12-29

- [x] Android 原生画中画接入（`supportsPictureInPicture`、`me.linwan.synology/cinemaPip`），小窗仅显示画面、屏蔽标题与控制栏、禁用自动连播，展开后重新核权且不自动续播，关窗/锁屏释放会话一次。
- [x] Android 手动视频截帧封面接入（`CinemaFrames.attach`、`me.linwan.synology/cinemaFrames`），仅向原生传递本机回环端口与一次性请求头，先预览、保存后仅写入当前账号本机资料。
- [x] 主动触发的 TMDB / Bangumi 在线匹配（`OnlineMetadataClient` 独立于 NAS Dio，不传路径或 `_sid`），默认排除 `other`、`home_video`、`recording`、`episode`。TMDB 密钥存入 `flutter_secure_storage`，下载海报校验 HTTPS 白名单域名与图片头并缩略至 320px。
- [x] Video Station P2 只读能力接入：`Collection` v3 内置负 ID 与自定义片单浏览（打开时复核可见库归属、过滤越权条目）、`Streaming` v3 HLS 转码与画质切换（`StreamSource` 改写 M3U8 隔离 `_sid`，失败自动回退原画）、实验性只读 NAS 进度合并（默认关闭，仅校准合法 `H:MM:SS` 时长与秒级位置）、按 `privilege.renderer` 与接口发现门控的投屏设备列表。
- [x] 影视设置页新增实验性只读进度开关与实时能力状态面板。
- [x] 静态分析无问题；Flutter 全量 **259 通过、4 跳过**；Chrome 专项 **113 通过**；`git diff --check` 无空白错误；真实 NAS 只读联调 **1 通过**（含 HLS 播放列表去 `_sid` 与 MPEG-TS `0x47` 首分片校验）。
- [ ] Android 实体手机画中画小窗、手动视频抽帧解码、长时实播与音轨实听、多账号撤权、`renderer=true` 真实投屏控制、远端进度与片单写入仍待独立实机/专用账号验收。

## 认证页面改版与局域网设备发现 · 2026-12-29

- [x] 参考飞牛留白布局与克制液态玻璃语言重构 4 个认证页面及公共组件（`lib/features/auth/widgets/auth_chrome.dart`、`login_page.dart`、`login_history_page.dart`、`otp_page.dart`、`main.dart` `_LoadingScreen`），移除旧版 `vivid: true` 浓重丝带与整页毛玻璃外框，使用冷雾渐变画布、实时主题/语言响应的 `BackdropFilter` 液态玻璃底部抽屉与悬浮按钮。
- [x] 登录页保留服务器地址右侧时钟图标作为唯一历史登录入口；`连接选项` 抽屉收纳端口、QuickConnect/直连、内网/Tailscale 证书域名；右上角齿轮提供外观与语言切换；底部仅保留 `发现局域网内设备` 与 `测试连接`。
- [x] 历史登录页改为独立扁平卡片 + 单字母圆形头像 + `•••` 菜单；双重验证页改为 6 格柔和填充槽位（单 `TextField` 驱动）+ 圆形勾选 `信任此设备`；连接页升级为双盘位烟熏液态玻璃 NAS 插画 + 弧形波浪圆点（支持减少动态效果与 `退出登录`）。
- [x] 零新增依赖实现局域网 Synology NAS 自动发现（`lib/core/api/lan_discovery.dart`、`lan_discovery_io.dart`、`lan_discovery_web.dart`）：并发 mDNS（`_http._tcp`/`_https._tcp`，含压缩指针环防御）、SSDP/UPnP（含 RFC1918/link-local SSRF 校验）、Synology Finder UDP `9999`（魔数与 TLV 对齐），Android 配置 `ACCESS_WIFI_STATE` / `CHANGE_WIFI_MULTICAST_STATE` 与 `WifiManager.MulticastLock` 通道，Web 端展示友好提示。
- [x] 自动化验证与构建：静态分析 **0 问题**；Flutter 全量 **277 通过、4 跳过**；Chrome 专项 **42 通过**；已构建并校验 Android 测试包 `build/app/outputs/flutter-apk/MySynology-1.5.0-dev-17.apk`（v2 开发签名，SHA-256 `9122ecfa5297764a064f97adf221b84c995ddc3ee3bf37a4525fb046bd8436c3`）。
- [ ] Android 实体手机 Wi-Fi 环境下实际局域网扫描（mDNS / SSDP / UDP 9999 真实回包）、毛玻璃抽屉视觉手感及深浅色实机观感仍待实机验收。

## 2026-12-29 · 1.5.0-dev+18 稳定性测试包

- [执行记录](2026-12-29-stability-18.md)涵盖退出期间的认证竞态、用户名框历史入口、六格验证码、发现协议过滤、续播、画中画与在线匹配。
- 基于 c158e1d 和本地未提交工作区，使用 JDK 21 与构建版本覆盖，不注入 .env。静态分析无问题，VM 303 通过、4 项 NAS 相关测试跳过，Chrome 51 通过。差异检查通过。
- `build/app/outputs/flutter-apk/MySynology-1.5.0-dev-18.apk` 共 66,203,879 字节，SHA-256 为 `a2bb302458034b4db32e9a4438c83373917414923fb7b22b8d30fabf7c78ea11`。压缩包完整，me.linwan.my_synology_app 版本号 18，签名验证通过，开发证书与 +17 相同。
- 尚未实机安装。真实 OTP 和系统填充、局域网设备发现与 UDP 自定义端口、切网、实播、权限和公网匹配仍待复核。

## 2026-12-30 · 1.5.0-dev+20 内网 HTTPS 证书确认与内外网自动切换

- [执行记录](2026-12-30-nas-trust.md)涵盖内网 IP HTTPS 叶证书 SHA-256 指纹核对（取消 / 本次信任 / 始终信任、换证重新拦截、可撤销）、连接选项显式配对内网 IP 实现同端口优先内网并在建连失败时回退外网域名（全程校验域名证书），以及将内网 IPv4 输入框键盘调整为 `TextInputType.url`。
- 基于 `c158e1d` 和本地未提交工作区构建（`pubspec.yaml` 正式版本仍为 `1.3.0+8`，未注入 `.env`），使用 JDK 21 与 `--build-name=1.5.0-dev --build-number=20 --dart-define=APP_VERSION=1.5.0-dev+20`。
- 自动化验证：`flutter analyze --no-pub` 0 问题；VM 全量测试 308 通过、4 项真实 NAS 开关用例跳过（`build/trust20-vm.log`）；Chrome 专项 56 通过（`build/trust20-web.log`）；`git diff --check` 无异常。
- `build/app/outputs/flutter-apk/MySynology-1.5.0-dev-20.apk` 共 66,351,335 字节（63 MiB），SHA-256 为 `6634ed37293777ce841a19d5e9ea5daa14668deb1de8a56a460553ab81df3284`。压缩包完整性校验通过，`me.linwan.my_synology_app` `versionName='1.5.0-dev'`、`versionCode='20'`、`sdkVersion='24'`、`targetSdkVersion='36'`，包含 `arm64-v8a` / `armeabi-v7a` / `x86_64`。v2 开发签名校验通过（证书 SHA-256 `d254f9c5bb84b40cf84515c5a147dd4e295f6374d2111771afa77e26e0a5ca39`），与 +18 / +19 一致，支持覆盖安装。
- 尚未连接实体 Android 设备（`adb devices` 为空）。真机内网 IP 首次证书弹窗核对、本次/始终信任持久化与撤销、内外网切换、证书续期重新拦截及媒体长连接仍待实机验收。

## 2026-12-30 · 1.5.0-dev+21 套件中心、Docker 只读与影视飞牛风改版

- [执行记录](2026-12-30-package-center-docker.md)涵盖 P0.1 脱敏样本与 `managementCapability` 纯函数、P1 套件中心双标签与更新依据分离、P2 Docker 只读模块（概览、容器、Compose、设置抽屉与服务变更联动失效），以及参考飞牛界面的影视详情页、分季/横向选集卡片与媒体库网格改版（保持液态玻璃栏/抽屉与扁平不透明内容卡分层）。
- 基于 `c158e1d` 和本地未提交工作区构建（`pubspec.yaml` 正式版本仍为 `1.3.0+8`，未注入 `.env`），使用 JDK 21 与 `--build-name=1.5.0-dev --build-number=21 --dart-define=APP_VERSION=1.5.0-dev+21`。
- 自动化验证：`flutter analyze --no-pub` 0 问题；VM 全量测试 358 通过、4 项真实 NAS 开关用例跳过；Chrome 专项 123 通过；`node --test test/proxy_test.js` 1 通过；`git diff --check` 无异常。
- `build/app/outputs/flutter-apk/MySynology-1.5.0-dev-21.apk` 共 67,285,807 字节（64 MiB），SHA-256 为 `bbf234f424335a8d4a72f5cf5328c747345b14c8fb5d5956b40699d551ef8825`。压缩包完整性校验通过，`me.linwan.my_synology_app` `versionName='1.5.0-dev'`、`versionCode='21'`、`sdkVersion='24'`、`targetSdkVersion='36'`，包含 `arm64-v8a` / `armeabi-v7a` / `x86_64`。v2 开发签名校验通过（证书 SHA-256 `d254f9c5bb84b40cf84515c5a147dd4e295f6374d2111771afa77e26e0a5ca39`），与 +20 一致，支持覆盖安装。
- 尚未连接实体 Android 设备（`adb devices` 为空）。P0.2 真实 DSM / Container Manager 只读接口字段与权限核对、真机安装与深浅主题/切网/后台恢复/影视播放与证书切换仍待实机验收。
