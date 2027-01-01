# 清单查询与影视详情优化计划

以已推送的 `89a0445` 为基线，使用 subagent-driven-development 执行和复核。保留当前分支，不变更 API、偏好键、登录或写操作。

**目标**　在 Flutter BLoC 的不可变清单内复用索引，避免逐行重复遍历。影视详情依照现有 Dart part 边界拆分，保留深浅主题、字号适配和播放行为。

## 1. 套件目录与 Compose

- [x] 在 `test/core/package_catalog_test.dart`、`test/core/docker_cubit_test.dart` 补上读取次数或索引复用、重复 ID、替换和撤权断言，先复现原逻辑。
- [x] 在 `lib/core/packages/package_catalog.dart` 与 `package_repository.dart` 让 find(String id) 使用清单内的索引。目录多源冲突要继续返回 null。缓存最新发布排序，不改变展示顺序。
- [x] 在 `lib/core/docker/docker_models.dart` 与 `lib/features/docker/pages/projects_page.dart` 让项目行和详情共用同一份容器 ID 索引。资源轮询不得反复重建索引，清单更换或撤权不得复用旧成员。
- [x] 运行 `flutter test --no-pub test/core/package_catalog_test.dart test/core/package_test.dart test/package_center_test.dart test/core/docker_cubit_test.dart test/core/docker_repository_test.dart test/docker_page_test.dart` 并复核差异。

## 2. 影视详情

- [x] 在 `test/cinema_redesign_test.dart` 添加混合类型的演员和类型字段，验证页面忽略非文本值，保留有效名称。
- [x] 从 `lib/features/cinema/detail_ui.dart` 分离头图、选集、信息展示与格式化，在同目录 `page.dart` 注册分文件。将 Video Station 的元数据清洗放入 `lib/core/cinema/catalog.dart`。
- [x] 运行 `flutter test --no-pub test/cinema_redesign_test.dart test/cinema_catalog_test.dart`，覆盖切季、续播与大字显示。

## 验收

- [x] 完成差异审查、全项目静态分析、Flutter VM 全量、Chrome 专项、代理测试和空白检查。保持 NAS 实机开关关闭，单列未验证范围。

## 2026-12-30 · 代码审核与验收结果

### 已完成优化
- **套件目录与已安装清单索引**：`CatalogSnapshot` 在 `lib/core/packages/package_catalog.dart` 冻结输入并建立 `_byId` 索引（多源或重复 ID 仍保持 `null` 歧义），缓存只读 `latest` 排序且不改变 `entries` 顺序；`PackageList` 在 `lib/core/packages/package_repository.dart` 冻结输入并复用 `_byId`（`PackageRepository.list` 直接复用解析期 `byId`）。100 项计数测试验证 `find` 仅触发 100 次 `id` 读取。
- **Docker Compose 共享容器索引**：`DockerState` 在 `lib/core/docker/docker_models.dart` 使用不可变 `_Containers` 列表持有惰性 `_byId` 索引，`projects_page.dart` 的项目行与详情共用 `visibleMembers(project)`；资源轮询通过 `copyWith` 保留同一 `_Containers` 实例，撤权/替换清单不会沿用旧成员。100 项计数测试连续 10 轮资源更新仅触发 100 次 `id` 读取。
- **影视详情拆分与元数据清洗**：将原 `lib/features/cinema/detail_ui.dart` 拆分为 `detail_ui.dart`（信息块与格式化，442 行）、`detail_hero.dart`（头图与海报渲染，338 行）和 `episode_shelf.dart`（选集横滑与全部选集抽屉，312 行），在 `page.dart` 注册分文件；Video Station 元数据清洗收口到 `lib/core/cinema/catalog.dart` 的 `stationMetadata`（严格文本过滤、类型去重限 5 条、演职员限 12 条并保留角色）；`episodes.dart` 缓存剧集分组与每集预览文件解析并容忍异常文件字段；`station.dart` 为详情组件补充 `ValueKey((lib, item, children))`。

### 最终代码质量审核修复
- **`lib/core/docker/docker_models.dart`**：`_Containers._index()` 在构建索引时同步排除显式 `conflict`、重复出现及混合冲突的容器 ID（3+ 条同 ID 仍为 `null`），单次读取 `item.id`；`test/core/docker_cubit_test.dart` 补充外部源列表隔离与 `dup`/`dup3`/`mix` 回归断言。
- **`lib/features/cinema/episodes.dart`**：`_StationDetailsState._indexEpisodes()` 改为 `putIfAbsent`，严格保留原 `.where(...).firstOrNull` 的首项匹配语义。
- 已覆盖混合类型元数据和异常剧集文件字段的回归保护。

### 自动化验证结果（真实 NAS 开关关闭）
- `flutter analyze --no-pub`：**0 问题**。
- `dart format --output=none --set-exit-if-changed`（变更涉及的文件）：已格式化通过（最后 3 个修改文件格式化并复验无分析问题）。
- 专项回归（9 个测试文件：套件目录/控制/页面、Docker 状态/仓库/页面、影视重构/目录/Video Station）：**108 通过，0 失败，0 跳过**。
- Flutter VM 全量测试：**374 通过，0 失败，4 跳过**；跳过项均为显式真实 NAS 开关用例（`connection_live_test.dart`、`file_live_test.dart`、`gallery_live_test.dart`、`video_station_live_test.dart`）。
- Chrome 专项（15 个测试文件）：**150 通过，0 失败，0 跳过**。
- `node --test test/proxy_test.js`：**1 通过，0 失败**。
- `git diff --check`：无异常（退出码 0）。

### 仍需实机或授权后验收的范围
- 真实 DSM / NAS / Container Manager / Video Station 接口联调与权限差异核对（本次未启用任何实机测试开关）。
- 真机实际耗时与内存对比（计数断言仅证明消除重复读取，未做手机端性能剖析）。
- 实体手机切网、后台恢复、长时间媒体播放、多账号权限切换，以及深浅主题与大字体人工目视验收。
- 当前优化改动保留在 `refactor/optimize-architecture` 分支未提交状态（基于已推送的 `89a0445`），未重新打包 Android APK。
