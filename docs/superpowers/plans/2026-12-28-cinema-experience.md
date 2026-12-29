# 影视中心分阶段开发与验收方案

2026-12-28 · 评审稿 · [体验设计](../specs/2026-12-28-cinema-experience-design.md) · [接口依据](../../API文档/Video_Station_客户端接口.md)

已有接口层与真实 NAS 分段验收。独立三栏、共享库横排和自动连播偏好已实现。以下任务聚焦 Video Station 接入与验证，顺序见[任务总计划](2026-12-29-app-roadmap.md)的 V1 至 Q1。

## 1. 数据源和权限

- [ ] 在 test/cinema_catalog_test.dart 先加入同 ID 不同类型、两个账号同名作品、共享配置缺失、慢请求切账号的用例。用 4 个数字 ID 构造 7 个可见库，断言仍有 7 个入口。
- [ ] 新增 lib/core/cinema/catalog.dart，封装 SynologyApi.videoStation 返回的客户端，统一作品、单集、版本和库标识。lib/core/cinema/cubit.dart 保留原来的共享扫描，新增独立的发现、加载、空库、失败状态。每次刷新按来源检查请求代次。管理权限只控制共享配置写入。
- [ ] 验收普通成员没有共享配置仍可进入电影库；关闭 Video Station 模拟服务后原有建库、扫描、收藏与续播用例仍通过。

## 2. 第一部电影从列表到播放

- [ ] 在 test/cinema_player_test.dart 用模拟会话记录 open、stream、close 顺序，覆盖初始化异常、快速退出、重复点击、断网重试、后台撤权。每次成功开流都应有且仅有一次关闭尝试。
- [ ] 新增 lib/core/cinema/playback_session.dart 管理 VideoStream 与 StreamSource。lib/features/cinema/player.dart 将一次性地址改为可重新开流的来源工厂，兼容旧文件来源。先销毁播放器，再关闭回环，最后关闭远端，任一步失败仍执行下一步。
- [ ] lib/features/cinema/page.dart 接入电影列表、详情、版本选择、播放与退出续播。真实 Android 设备验收首帧、声音、跳到中段、退出重进、后台恢复。验证途中不保存含会话的地址，不将 HTTP 206 当作解码成功。

## 3. 首页、封面与搜索

- [ ] test/cinema_artwork_test.dart 校验已知占位图、不同内容但同尺寸的真实图、真实共用海报、无目录权限和错误图片。用本地合成样本测试判定逻辑，真实联调只保留经验证的内容指纹，不提交用户图片。
- [ ] lib/core/cinema/artwork.dart 按设计选择来源，复用 lib/core/cinema/scan_metadata.dart 的本地解析规则。lib/features/cinema/cover.dart 实现排版封面与渐变背景。仅请求可见区域图片，限制并发为 4，同一资源请求合并，按账号清理。
- [ ] lib/features/cinema/page.dart、lib/features/cinema/manage.dart 和 lib/app/l10n.dart 接入动态库、首页、搜索和空状态。按库首批 24 条，滚动接近页尾时加载下一批。无时间排序依据时不标最近。以服务端搜索返回的条目 ID 关联详情，按页限制并发，避免进入首页就拉取所有文件。
- [ ] test/cinema_test.dart 验证搜索乱序、切库、详情返回、连续刷新。检查 360 逻辑像素宽屏幕、平板、深浅色和大字号。复现 3 部电影、6 部电视剧全部缺图，仍能清晰区分各片。

## 4. 选集、字幕、音轨和记录

- [ ] test/cinema_catalog_test.dart 构造一次返回 76 集、不含 offset 的响应。断言选集只请求一次，按剧 ID 隔离同名剧，播放中切集不串进度。
- [ ] lib/features/cinema/episodes.dart 新增分季选集和当前集定位。lib/features/cinema/player.dart 复用 cinemaCaptions，按需下载所选字幕，切换时忽略过期返回。支持关闭字幕，轨道列表以播放器实际可切换项为准。
- [ ] lib/core/cinema/cubit.dart 按来源维护继续观看、收藏、待看和本机历史。首轮沿用现有 10 秒进度采样，在暂停、退出和切集时补存。达到 99% 视为完成。记录当前剧、集与文件版本。
- [ ] 验证 421、423、424 故障提示，不能自动播放另一部。测试字幕损坏仍可播放、缺集提示、自动下一集取消、音乐暂停、登录失效与恢复。

## 5. 发布前检查

每个阶段先运行对应的新测试确认能复现缺陷，再实现并复跑。所有新增文件就绪后执行以下回归。

```sh
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter test --no-pub --platform chrome test/video_station_test.dart test/cinema*test.dart
flutter test --no-pub --dart-define=RUN_VIDEO_STATION=true -r expanded test/core/api/video_station_live_test.dart
```

- [ ] 静态分析无问题，模拟回归和 Chrome 通过。最后一条仅在授权开发环境执行，独立记录资源失败与可读样本。凭据不进入安装包、日志或提交。
- [ ] 真机连续播放至少 20 分钟，核对音画同步、拖动、锁屏返回、10 次切集后无遗留播放会话。记录设备与容器、编码组合，区分网络和解码。若原画兼容性不满足，再用相同文件对比 media_kit 的体积、许可和性能。
- [ ] 更新 docs/设计文档/影视中心首版验收.md，标明实测和待验证项。第一轮不依赖在线资源服务，也不改正式版号。

## 第二轮独立评审

先验证资料匹配预览、手动纠错、本机缓存清除与隐私开关，再决定在线服务接入。NAS 进度同步只用明确指定的测试影片，先校准单位和恢复原值的方法。转码需独立检查设备负载和会话释放，不用后台批量任务试探能力。
