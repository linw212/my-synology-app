# P3 收口与 P4 受控能力记录

2026-12-31 · [总开发计划](2026-12-30-package-center-docker.md) · [上一轮验收](2026-12-31-docker-icons.md)

## 完成范围

1. **Docker 脱敏配置读取（P3）**：新增 `DockerDetailSession`（`SYNO.Docker.Container · get`）与容器详情「配置」抽屉，按需读取端口映射、挂载类型/读写/容器内目标路径、网络模式/网络名与重启策略；严格排除宿主机源路径（`Source`、`host_volume_file`）、`Env`、`Labels`、`Cmd` 与 YAML。支持取消慢请求、非 `entry.cgi` 拒绝、重名禁用及撤权/过期失效处理。
2. **Docker 独立镜像页（P3）**：新增 `openDockerImages`（`images_page.dart`），复用 50 条分页去重与会话取消，支持本地搜索、无标签/空态/无权/过期处理与深色 320px 大字布局。保留 `showDockerImages` 以兼容原有弹层测试。
3. **单容器删除与 Compose 项目启停（P4.2，默认关闭）**：
   - `DockerAction.delete`（开关 `DSM_CONTAINER_DELETE`）：仅开放于已停止的独立非托管非项目容器，弹窗要求输入精确容器名称；回读完整清单确认 ID 消失后才报成功，截断清单保持 `pending`。
   - `DockerProjectAction.start` / `stop`（开关 `DSM_PROJECT_START`、`DSM_PROJECT_STOP`）：复用共享 `ManagementOperationGuard` 互斥锁，仅向 `SYNO.Docker.Project` 单次提交，非 JSON 流响应一律记为 `pending` 并锁定不重发，不使用 clean/delete 替代停止。
4. **套件安装与更新（P4.1，默认关闭）**：新增 `package_installation.dart` 与 `package_install.dart`（开关 `DSM_PACKAGE_INSTALL`、`DSM_PACKAGE_UPGRADE`）。重新发现 `SYNO.Core.Package.Installation`（仅 `entry.cgi` v1/v2），校验 `^/volume\d+$`，映射 `taskid` → `task_id`，结构化识别依赖冲突、空间不足与许可/向导阻塞；`finished` 后强制回读 `SYNO.Core.Package · list`，未确认记为 `pending`。失败提示写入 `notice` 不污染已安装列表错误态；变更 `ContainerManager` / `Docker` 时联动失效 Docker 快照。

## 代码质量与安全复核

- 敏感字段扫描（`followRedirects: true`、`host_volume_file`、`Source`、`Env`、`Cmd`）：仅命中注释，无实际读取或重定向放行。
- `PackageCubit` 新增私有 `_emitState` 封装，消除扩展内直接调用受保护 `emit` 的警告。
- `PackageInstallControl._runInstall` 修复了阻塞/拒绝结果写入 `state.error` 污染已安装列表状态的问题，仅在会话失效时置位 `state.error`。
- 全部新增 `TextEditingController` 和读取会话在 `dispose` 中清理，首帧初始化不调用同步 `setState`。

## 自动化验证（2026-12-31）

- `dart format --output=none --set-exit-if-changed`（21 个涉及文件）：**0 changed**。
- `flutter analyze --no-pub`：**No issues found!**。
- `node --test test/proxy_test.js`：**1 passed, 0 failed**。
- `flutter test --no-pub -r expanded`（VM 全量）：**421 passed, 4 skipped, 0 failed**（4 项按显式真实 NAS 开关跳过）。
- `flutter test --no-pub -r expanded --platform chrome`（24 个回归套件，含新增 `docker_detail_test`、`package_install_test`、`core/package_install_test`）：**213 passed, 0 failed**（与 VM 全量存在用例重叠）。
- `git diff --check`：**exit 0**。

## 后续只读补齐（2026-12-31）

1. **社区套件只读浏览（`CommunityBrowser` + `community_page.dart`）**：从「全部套件」按需请求 `SYNO.Core.Package.Server · list`（`blloadothers=true`），独立于官方目录和更新判断；过滤非 `CatalogSource.community` 条目，图片仍走同源 NAS 代理（`SYNO.Core.Package.Thumb.Server`），不提供安装入口。
2. **Docker 容器进程只读面板（`SYNO.Docker.Container · get_process`）**：按需读取并校验容器名称与 ID 唯一匹配、无冲突；仅保留有效整数 PID 及非负有限数值（CPU/内存展示原始值，不推测单位），丢弃命令行、参数与启动时间。
3. **Docker 网络只读列表页（`SYNO.Docker.Network · list` v1）**：入口置于概览镜像按钮旁，展示经过滤的网络名、驱动、子网、网关及已确认的 `containers` 集合长度（缺失显示 `—`），支持本地搜索、清除筛选、失败重试、手动/下拉刷新、关闭取消与撤权清空。

### 本轮代码审查修复

- `CommunityBrowser` 增加 `_closing` 标记并在 `_detach`/`repository.close()` 前置位，避免关闭过程中的迟到回调触发 `emit`；`community_page.dart` 修复误用 Docker 私有 `context.textFor` 的 4 处编译错误，补齐 `GlassPanel` 卡片、搜索清空、`RefreshIndicator.adaptive`、窄屏/深色适配与宽屏入口保留（`if (index == 0)`）。
- `docker_reads.dart` 限定容器名长度（`{0,127}`）及进程解析上限（`take(2000)`），进程面板数字使用等宽数字（`tabularFigures`）。
- `docker_repository.dart` 对网络字段增加控制字符与长度过滤并限制 `take(500)`；`networks_page.dart` 修复 `initState` 同步 `setState`、补齐搜索控制器释放与清空按钮、兼容 `projectsStatus == expired` 失效判定、失败重试按钮及 `清除筛选` 操作。

### 本轮自动化验证（2026-12-31）

- `dart format --output=none --set-exit-if-changed`（14 个涉及文件）：**0 changed**。
- `flutter analyze --no-pub`：**No issues found!**。
- 敏感字段与重定向扫描（8 个涉及源码文件）：仅命中 `lib/core/docker/docker_reads.dart:118` 注释，无实际读取或重定向放行。
- `node --test test/proxy_test.js`：**1 passed, 0 failed**。
- `flutter test --no-pub -r expanded`（VM 全量）：**464 passed, 4 skipped, 0 failed**（含 `test/core/management_capabilities_test.dart`）。
- `flutter test --no-pub -r expanded --platform chrome`（22 个文件）：21 个浏览器兼容套件 **175 passed, 0 failed**；`test/core/management_capabilities_test.dart` 的 3 项因直接调用 `dart:io` 读取本地 JSON 样本在 Chrome 报错（`Unsupported operation: _Namespace`），已在 VM 全量通过。
- `git diff --check`：**exit 0**。

## Docker 只读扩展能力补齐（2026-12-31）

新增四项 DSM 7.4 已核验结构的按需只读能力（[docker_extras.dart](../../../lib/core/docker/docker_extras.dart)）：

1. **镜像脱敏详情（`SYNO.Docker.Image · get` v1）**：点击镜像行按需打开玻璃抽屉，仅提取声明端口、挂载点、大小与虚拟大小，严格排除 `env`、`cmd`、`entrypoint`；`DockerReadRow` 增加 `id` 字段。
2. **Docker 事件日志页（`SYNO.Docker.Log · list` v1）**：入口位于「Docker 设置」，支持级别筛选与计数、关键词显式搜索、分页、脱敏正文并排除 `user` 字段。
3. **镜像仓库只读浏览与搜索页（`SYNO.Docker.Registry · get / search` v1–v2）**：入口位于镜像页顶部，打开时仅拉取已配置仓库，剥离含凭据 URL 并忽略账号/令牌；显式搜索遇到 `1052` 远端失败时独立提示重试而不清空已配置列表。
4. **GPU 信息抽屉（`SYNO.Docker.Utils · get_gpu_info` v1）**：入口位于「Docker 设置」，保留可空布尔状态与经校验的驱动/CUDA 版本号（缺失显示 `—`）。

### 本轮审查与修复

- 测试捕获 `_imageIdentityPattern` 未拒绝路径穿越 `..` 的缺陷，已在 `DockerImageDetailSession.canRead` 中明确拒绝 `..` 及前导 `/`、`-`。
- `DockerRegistrySession` 新增 `cancelSearch()`，清空搜索时立即取消在途 `search` 请求而不影响已配置仓库列表与会话；同步修正 `test/docker_registry_test.dart` 中取消测试等待异步发包的 `Completer` 时序、输入框与结果同名匹配断言，并补充 `cancelSearch()` 回归用例。
- `events_page.dart` 在重新加载首页时同步复位 `_loadingMore = false`，并在翻页加载遇 `105` 撤权时立即清空已加载的首页记录与分级计数；`test/docker_events_test.dart` 补充翻页撤权回归用例。
- 全部新增页面/抽屉在 `initState` 中均以 `notify: false` 初始化（无同步 `setState`），完整释放控制器与读取会话，仅访问 `entry.cgi` 并禁止重定向，响应撤权/失效清空快照。

### 本轮自动化验证（2026-12-31）

- `dart format --output=none --set-exit-if-changed`（本阶段全部涉及文件）：**0 changed**（复核修复涉及的 5 个文件亦为 **0 changed**）。
- `flutter analyze --no-pub`：**No issues found!**。
- 敏感字段与重定向扫描（7 个源码文件）：仅命中 `lib/core/docker/docker_reads.dart:118` 注释，无实际读取或重定向放行。
- `node --test test/proxy_test.js`：**1 passed, 0 failed**。
- `flutter test --no-pub -r expanded`（VM 全量）：**479 passed, 4 skipped, 0 failed**（跳过项为需显式开关的真实 NAS 测试）。
- `flutter test --no-pub -r expanded --platform chrome`（25 个浏览器兼容套件，含新增 `docker_image_detail_test`、`docker_events_test`、`docker_registry_test`、`docker_gpu_test`）：**190 passed, 0 failed**（不含使用 `dart:io` 的 `test/core/management_capabilities_test.dart`，该文件已在 VM 全量通过）。
- `git diff --check`：**exit 0**。

## 默认关闭的写操作开关与待验收范围

以下编译开关默认全部关闭，默认构建保持只读 / DSM 指引，须在隔离环境逐项核验后再开启：

- 容器控制：`DSM_CONTAINER_START`、`DSM_CONTAINER_STOP`、`DSM_CONTAINER_RESTART`、`DSM_CONTAINER_DELETE`
- Compose 项目：`DSM_PROJECT_START`、`DSM_PROJECT_STOP`
- 套件安装更新：`DSM_PACKAGE_INSTALL`、`DSM_PACKAGE_UPGRADE`

未连接真实 NAS，未操作生产容器或套件。真实 DSM 图标格式、Container Manager `get`/日志/镜像/项目字段与权限、`SYNO.Core.Package.Installation` 错误码与任务状态流、实体手机深浅主题及切网恢复均待实机验收。
