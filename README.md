# My Synology NAS

Flutter 群晖管理客户端，包含首页、文件管理、图库、下载管理和个人设置。支持 Web 和 Android。页面通过 BLoC 调用仓库和群晖 WebAPI，入口为 [lib/main.dart](lib/main.dart)。

当前 Android 版本为 **1.2.0+7**。参阅[版本变更](CHANGELOG.md)、[文档导航](docs/README.md)及[验收计划](docs/开发文档/开发计划/开发计划-下一步.md)。

## 界面和操作

- 1.1.3 在“我的 → 主题”可设置跟随系统、浅色、深色。各页共用玻璃卡片间距、字体和工具栏；照片/视频观看区域保持深色以衬托原片，外围标题及操作栏随主题切换。
- 苹果系统风格的玻璃界面。1.1.2 在滚动容器内使用半透明渐变、边缘和高光，避免移动时反复采样背景。固定面板在支持的设备上使用 `shaders/glass.frag` 实现折射。底部导航为列表预留空间。
- 图库长按多选时，底部导航换成下载、收藏、添加相册和删除。删除前会显示数量并要求确认。查看照片时可双击放大。角标显示实际解码尺寸，原图加载失败时可从预览重试，超大照片按约 2400 万像素限制显示内存。
- 首页优先显示系统温度。只有硬盘温度时标明“硬盘最高温度”，点按进入存储页查看各盘温度。
- 可点击或横向拖动底部导航。再次点击当前页签可将关联的主列表滚回顶部。文件中轻点普通文件打开操作菜单，长按进入多选。Android 返回键按当前状态退出多选、搜索、子目录或相册，最后回到首页。
- 高对比度模式使用不透明面板，减少动态效果时关闭玻璃触摸高光和导航滑行动画。

## 音乐播放

在首页的「快捷操作」点「音乐」。使用已登录的 DSM 账号读取 Audio Station。需要 NAS 已启用该套件，当前账号可以访问有音乐索引的曲库。

- 首次读取 60 首。可在列表末尾加载更多。搜索仅筛选已载入的歌名、艺术家或专辑。「播放全部」按当前筛选结果建立队列。
- 点歌进入播放页，支持拖动进度、上一首、下一首、顺序、列表循环、单曲循环和随机播放。右上角可查看队列。收起后在主页面底部继续控制，点叉停止。
- 首版为前台播放，切到后台会暂停。未接入锁屏控制、转码、歌词、离线下载或 NAS 歌单写入。原始音频能否播放取决于套件返回的流和设备解码能力。

Android 已用本机模拟服务验证播放流程。真实 NAS 套件兼容性及 Web 浏览器音频播放仍需复核。[查看四阶段文档与验证结果](docs/设计文档/模块设计/AudioStation/04-研发与验证.md)。

## 本地启动

运行 `flutter pub get` 后，在两个终端分别启动本机代理和应用。

```sh
node proxy.js
```

```sh
flutter run -d chrome
```

默认不需要 `.env`。要在本机调试时预填登录表单，可复制 `.env.example` 为 `.env`，填写专用测试账号，再运行 `flutter run -d chrome --dart-define-from-file=.env`。这些值会进入调试构建，请勿分享此构建。发布时运行 `flutter build web --release`，不要传入凭据。

代理默认监听 `127.0.0.1:3001`，仅用于本机开发。可用 `ALLOWED_HOSTS=nas.example.com PROXY_STRICT_TLS=true node proxy.js` 限制目标主机并启用证书校验。代理默认允许自签名证书。日志位于 `/tmp/synology_proxy.log`，仅记录方法、源站和状态。

## 登录和会话

- 先填写服务器地址，点“测试连接”查询 DSM 认证接口。无需填写用户名和密码。成功后再登录。连接成功仅代表该端口提供认证接口。
- 支持域名、IP、显式端口和反向代理路径。未指定端口时，HTTPS 使用 5001，HTTP 使用 5000。可通过端口菜单切换到 443 或 80。自定义端口可写为 `nas.example.com:8443` 或 `[fd00::1]:8443`。应用不会自动降级到 HTTP。
- 单独输入 QuickConnect ID 或 `https://quickconnect.to/ID` 时，应用向群晖查询 HTTPS 中继并验证 DSM 入口。中继依赖 QuickConnect 服务和访问权限。单段局域网主机名需选择“直接连接主机名”。
- Android 使用内网 IP、Tailscale 地址或 MagicDNS 时，若证书签给另一个域名，可展开“内网 / Tailscale 证书域名”，填写证书包含的完整域名，如 `nas.example.com`。此时仍连接上方指定的地址，使用域名进行 TLS 校验和 HTTP 请求。证书须有效且受信任。此选项仅适用于原生客户端。图库视频通过应用内网络层请求原文件，沿用该路由和证书校验。播放器只访问临时的 `127.0.0.1` 地址，使用单次播放专用的请求头。视频能否播放和跳转取决于设备解码能力及服务器对分段请求的支持。
- HTTPS 证书错误、域名解析失败、路由不可用、连接超时、端口拒绝与 HTTP 状态分别显示。明文 HTTP 不保护账号和会话。
- 遇到双重验证时输入验证器中的 6 位验证码。“信任此设备”默认关闭，仅在记住密码时可选。
- 勾选“记住密码”后，登录历史和会话由 `flutter_secure_storage` 保存。Web 端请在 localhost 或 HTTPS 安全上下文中使用。旧版偏好设置中的凭据会在安全存储写入成功后移除。
- 取消勾选后，登录成功会移除该 NAS 上同一账号的旧登录记录。当前会话只在内存中保留，刷新网页或重启应用需要重新登录。
- 从 1.1.1 起，冷启动恢复登录和 Android 从后台返回时，应用会先用已有会话检查 NAS。直连验证最多等待 10 秒，QuickConnect 冷启动另需解析中继。会话失效或验证失败后会返回登录页，不会自动重发密码。可检查网络后在“历史账号”中重新选择服务器。
- 单个套件的权限受限不会导致退出。使用中如果连接在收到响应头前中断，Android 对指定只读列表和监控查询使用新连接重试一次。仍然失败时可在页面点“重试”。登录和写入请求不会自动重放。
- 退出登录会清除会话。要同时移除已保存的账号，可在“历史账号”中删除对应记录。

## 验证

```sh
flutter analyze
flutter test
flutter test --platform chrome test/widget_test.dart
node --test test/proxy_test.js
```

默认测试不连接 NAS。代理测试使用本机临时端口和模拟服务。HTTPS 路由测试使用 OpenSSL 生成临时证书，验证主机名校验失败时没有发出 HTTP 请求，并覆盖登录、会话恢复与刷新。测试不会改动系统证书库。

如需单独测试实际 DSM 的 HTTPS 入口，可运行以下只读检查。将示例地址和域名替换为目标值。直接使用证书域名时，可省略 `TEST_TLS_NAME`。QuickConnect 请使用包含 ID 的完整 URL。此测试不发送账号密码。

```sh
flutter test --dart-define=TEST_NAS_ADDRESS=192.168.1.10:5001 --dart-define=TEST_TLS_NAME=nas.example.com test/core/api/connection_live_test.dart
```

### 可选真机回归

仅在隔离的测试 NAS 上运行。配置 `.env` 中的完整主机名和测试账号。下方 Flutter VM 测试直连 NAS。文件测试会在 `/home` 下创建临时目录、上传文件、创建共享链接并清理。图库测试需要预置照片和相册，包含名称带“测试照片A”的图片，还会上传和删除临时图片。中途失败时可能留下测试数据。

```sh
flutter test --concurrency=1 --dart-define=RUN_NAS_TESTS=true --dart-define-from-file=.env test/core/api/file_live_test.dart test/core/api/gallery_live_test.dart
```

## Android 自用安装包

本轮验证使用 Flutter 3.41.9、Dart 3.11.5 和 JDK 21。安装 Flutter、Android SDK 与兼容 JDK 后，运行 `flutter pub get` 和 `flutter build apk --release`。通用 APK 位于 `build/app/outputs/flutter-apk/app-release.apk`。当前使用本机构建用签名，仅用于测试安装，不是商店发布签名。不要把 .env 或 NAS 凭据传入发布构建。Android 直连 NAS，无需 Web 调试代理；建议使用有效的 HTTPS 地址。系统通知默认关闭，仅从“通知设置”手动开启；应用关闭后不会在后台监控 NAS。

完整模块状态、平台限制和待真机检查项见[功能清单与开发进度](docs/设计文档/功能清单与开发进度.md)。
