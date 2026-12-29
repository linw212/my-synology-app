# 套件中心与 Docker 开发计划

> 2026-12-30 · P0.1、P1 和 P2 已完成本地模拟验证。P0.2、实体设备验收、P3 和 P4 仍待进行。
>
> [设计与六个视图](../specs/2026-12-30-package-center-docker-design.md) · [套件接口](../../API文档/Package_Center_套件中心.md) · [Docker 接口](../../API文档/Container_Manager_Docker.md)

**目标**　分别交付可以独立验收的套件中心改版和 Docker 只读管理，再分批开放通过实测的控制能力。

**架构**　Flutter、flutter_bloc、Dio。保持现有 PackageCubit → PackageRepository 链路。DockerCubit → DockerRepository 作为同一认证会话下的独立模块。共享同源 API 发现与会话错误处理，不共享原始业务响应。原生沿用证书和路由，Web 使用 proxy.js。

## 验收顺序与工作量

以下为单人有效开发日估算，不含等待设备、授权或私有接口变动。各阶段能独立回退，不预占版本号。

| 交付 | 依赖 | 估算 | 通过条件 |
| --- | --- | --- | --- |
| P0 接口核对与样本 | 现有模拟回归，真实样本需授权 | 1–2 日 | 具备按方法和角色区分的支持表。无设备时允许模拟开发，相关能力保留实验标记 |
| P1 套件中心 | P0 的套件部分 | 3–4 日 | 旧能力不丢，双标签和来源降级可用。可以先交付，不依赖 Docker |
| P2 Docker 只读 | P0 的容器部分，接入时合并 P1 入口 | 4–6 日 | 发现、概览、容器、项目、设置可用，空态、权限与切网清楚 |
| P3 详情和单容器控制 | P2 对应能力实测及隔离容器 | 3–5 日 | 日志单独验收。每次确认最多提交一次控制，回读有证据 |
| P4 安装更新与 Compose 变更 | 独立验证向导、任务、流式认证和隔离项目 | 先做 1–2 日可行性验证 | 按功能决定是否进入原生开发。未通过继续引导 DSM，不计入首版 |

**最早交付**　P0–P1 为 4–6 日。P0–P2 合计 8–12 日。P1 与 P2 的模型与模拟测试可分别推进，共用入口和翻译由一个变更统一合并。交付前另留设备验收窗口。

## 通用约束

- 保留首页键 packages、home.layout.v1 和 packages.v1 存储兼容性。默认主导航仍是五项。新 Docker 只加可选快捷项及设置入口。
- 共用 GlassLayout、GlassBar、GlassDock、GlassAlert 和玻璃抽屉。浅深主题、中英文、320 / 360 / 800 宽、文字 1.0 / 1.5 倍，高对比度和减少动画均需覆盖。触控区至少 48，内容区不逐行模糊。
- 先写失败用例，再做最小实现并复跑。命令均在项目根路径执行。每项按所列文件独立评审，保留已有工作区改动，不整仓暂存。只提交脱敏样本。
- 所有真实 NAS 读取需在已授权范围内进行。真实写操作另行确认测试对象和影响。任何模拟结果不得计作实机通过。拒绝、超时和未知一律不自动重放变更。

## P0 · 证据与兼容性

### 0.1 固化基线与探测范围

- [x] 保留当前回归基线。2026-12-30 在 c158e1d 加未提交工作区执行以下命令，**34 项通过**。包含 19 项套件逻辑、6 项套件页面、3 项首页布局、4 项玻璃组件和 2 项应用流程。无 Docker、真实 NAS 或手机验收结论。

```sh
flutter test --no-pub -r expanded test/core/package_test.dart test/package_center_test.dart test/home_layout_test.dart test/glass_test.dart test/app_flow_test.dart
```

- [x] 新建 `test/core/management_capabilities_test.dart` 和 `test/fixtures/management/`。按两份接口文档中的 JSON 分离清单、目录和 Docker 三个响应。补充 path 为外部地址、最小版本过高、权限拒绝、缺字段和重复 ID 的样本。先运行下方首条命令，预期新类型缺失或接口断言失败。
- [x] 新建 `lib/core/api/management_capabilities.dart`，将 `lib/core/packages/package_repository.dart` 中的版本交集和路径检查提取为纯函数。输入声明与客户端允许的版本集合，输出可空的版本和参数编码方式。仅迁移无行为差异的部分。已安装的 101 降级和控制逻辑留在原仓库。
- [x] 验证发现无会话、业务参数只进表单、未知路径零请求、接口缺失互不影响。复跑第二条命令，预期全部通过。

```sh
flutter test --no-pub test/core/management_capabilities_test.dart
flutter test --no-pub test/core/management_capabilities_test.dart test/core/package_test.dart
```

### 0.2 使用授权的设备核实只读接口

- [ ] 以同一账号在 DSM 核对已安装清单与稳定目录，再对照容器、项目和运行资源。首轮不读取容器配置、日志、YAML、环境变量，不操作服务。记录 API 路径、版本区间、参数格式、列表总数与字段类型。
- [ ] 将结果按下表回填到两份接口文档。每一行代表一个方法在一组环境下的证据，必须记录失败。用合成 ID、名称和时间替换实值。缺少设备时维持当前状态。

| 环境 | 角色 | 方法 | 检查重点 | 当前证据 |
| --- | --- | --- | --- | --- |
| DSM 7.x | 管理 / 受限 | Package.list、Server.list | 目录来源、稳定版与测试版、更新时间和权限 | 客户端模拟 |
| DSM 7.2+ 与支持机型 | 管理 / 受限 | Container.list、Resource.get | 服务启停、分页、CPU 与内存单位 | 公开社区样本 |
| 有 DSM 项目及外部项目 | 受授权账号 | Project.list | ID 映射、成员可见性和状态 | 公开社区样本 |
| 旧 Docker 或未装套件 | 普通 | Info.query | 缺能力分区、可用容器兼容 | 尚无本机证据 |

## P1 · 套件中心

### 1.1 保留完整目录与更新依据

- [x] 新建 `test/core/package_catalog_test.dart`。先测 2.1-9 → 2.1-10 仅提示新版、DSM upgrade 明确时角标 +1、不同来源同 ID 不合并、测试版不计入、缺日期不出现最新发布。目录失效时保留清单并清除过期结论。
- [x] 新建 `lib/core/packages/package_catalog.dart`，定义 CatalogSnapshot、CatalogEntry、UpdateEvidence。修改 `lib/core/packages/package_repository.dart` 新增读取完整目录的 readCatalog()，原 catalog() 暂作兼容投影，避免已有页面和测试替身失效。更新 `lib/core/packages/package_cubit.dart`，以目录和清单两个独立状态保存数据、错误和更新时间。
- [x] 显式检查时先读目录再重读清单。首次进入「已安装」目录请求为 0。若目录读取超时，不能阻断清单刷新。补测切账号后迟到的目录响应无效。

```dart
// 拟定纯函数与断言，放入目录模型和单元测试
enum UpdateEvidence { confirmed, newer, current, unknown }
UpdateEvidence assessUpdate({required bool dsmUpgrade, required bool? newer}) =>
    dsmUpgrade ? UpdateEvidence.confirmed : switch (newer) {
      true => UpdateEvidence.newer,
      false => UpdateEvidence.current,
      null => UpdateEvidence.unknown,
    };
// 测试体内
expect(assessUpdate(dsmUpgrade: false, newer: true), UpdateEvidence.newer);
expect(assessUpdate(dsmUpgrade: false, newer: null), UpdateEvidence.unknown);
```

- [x] 执行 `flutter test --no-pub test/core/package_catalog_test.dart test/core/package_test.dart`。旧启停、常用、历史、版本与重复提交测试必须继续通过。

### 1.2 切换页面与入口

- [x] 修改 `test/package_center_test.dart` 的替身覆盖新目录方法。先写「打开已安装 → 全部套件 → 分类 → 搜索 → 清除 → 切回已安装」用例，断言目录请求次数、滚动位置、未知来源、无横幅、更新说明展开和角标。保留原有六项测试语义，避免依赖 ChoiceChip 这一具体控件。
- [x] 修改 `lib/features/packages/pages/packages_page.dart`，保留 openPackages 和现有详情操作。新增同目录 `catalog_tab.dart`、`installed_tab.dart`、`package_detail.dart`。先接入已安装，再接目录和原生打开映射。使用 GlassDock.items 配两项，在 `lib/shared/widgets/glass_dock.dart` 增加可选角标，不改变默认主导航。
- [x] 统一修改 `lib/features/dashboard/home_layout.dart`、`lib/features/settings/pages/settings_page.dart`、`lib/features/settings/pages/account_drawer.dart`、`lib/features/settings/pages/about_page.dart`、`lib/app/l10n.dart`、`test/app_flow_test.dart`。界面显示「套件中心 / Package Center」，路由键与已保存布局不变。
- [x] 执行 P0 基线加 `test/core/package_catalog_test.dart`。验证菜单、快捷方式、深浅色、超长名称和无权限。P1 交付时尚未接入的 Docker 目标只显示详情。原生安装和更新提交数应为 0。

## P2 · Docker 只读模块

### 2.1 客户端、模型与会话

- [x] 先写 `test/core/docker_repository_test.dart`。使用接口文档合成数据，断言空对象项目成功、空对象容器报错、ID 冲突禁写、未知状态不算停止、受限项目不能导致容器消失。测试原始 Env、Labels、敏感日志永不进入业务模型。
- [x] 创建 `lib/core/docker/docker_models.dart`、`lib/core/docker/docker_repository.dart`。通过 `lib/core/api/synology_api.dart` 增加 docker(server, sid) 工厂。仓库提供 discover()、containers()、projects()、resources()、close()。按需复用 P0 发现解析，不新增全局 Dio。每个请求使用可取消令牌。
- [x] 新建 `lib/core/docker/docker_cubit.dart` 及 `test/core/docker_cubit_test.dart`。为各分区独立管理 loading / ready / stale / denied / unsupported / failed。请求序号和会话代次均匹配才能更新。资源每 5 秒、清单每 30 秒，退避、手动模式和路由不可见均有测试。修改 `lib/main.dart`，按认证会话懒创建并绑定原刷新事件。
- [x] 测试时用可控时钟模拟发起、离页、回前台与退出。无重叠轮询，账号切换后无旧数据，106 / 107 / 119 进入认证刷新，105 只关闭受限分区。

```sh
flutter test --no-pub test/core/docker_repository_test.dart test/core/docker_cubit_test.dart
```

### 2.2 概览、容器与 Compose

- [x] 新建 `test/docker_page_test.dart`。覆盖正常、空清单、无权、缺服务、已停止、网络丢失、项目缺失和部分资源。验证资源缺失不出现 0%、全量未确认不出现精确总数。
- [x] 新建 `lib/features/docker/pages/docker_page.dart`、`containers_page.dart`、`projects_page.dart`、`docker_settings.dart`。实现设计 B1–B3 的筛选、成员跳转、状态诊断、设置与空态。手动刷新、5 / 15 / 30 秒偏好按服务器和用户隔离。日志和变更在此阶段不发请求。
- [x] 修改 `lib/features/dashboard/home_layout.dart` 与 `lib/features/dashboard/pages/dashboard_page.dart`，注册 docker 快捷方式并显式分派。同步设置页、翻译表和套件详情打开映射。跨 Navigator.push 传入正确的 BlocProvider.value，避免创建重复计时器。服务变更后使旧快照失效。
- [x] 在 `test/home_layout_test.dart` 与 `test/app_flow_test.dart` 验证旧布局恢复、手动添加 Docker、从套件打开并返回原位置、退出时清理。执行以下命令并确认 Docker 只读路径只发允许的读取方法。

```sh
flutter test --no-pub test/docker_page_test.dart test/home_layout_test.dart test/app_flow_test.dart test/glass_test.dart
```

## P3 · 按证据放开详情与操作

- [ ] **详情与日志单独验收。** 新增 `lib/features/docker/pages/container_detail.dart` 及 `test/docker_detail_test.dart`。在仓库按需读取摘要、端口和日志。先测慢请求取消、50 行分页去重、敏感内容过滤及权限中途回收。无法保证安全显示时维持 DSM 指引。镜像列表独立为 `lib/features/docker/pages/images_page.dart`，验证标签缺失、无权及镜像列表为空。
- [ ] **操作互斥。** 新增 `lib/core/api/management_operation_guard.dart` 和 `test/core/docker_control_test.dart`。由登录作用域向两端 Cubit 注入同一互斥对象，覆盖预检、提交、回读和释放。先测套件停止期间禁止容器操作，反向亦然。提交后未知仍保留目标待确认状态。
- [ ] **容器控制。** 在 DockerRepository 和 DockerCubit 中实现受控单次提交。使用隔离容器测试 ID 或名称变化、重建、重复点按、超时和重启时间不变。确认状态后才提示成功。实测缺任一项时关闭对应动作。执行 `flutter test --no-pub test/core/docker_control_test.dart test/docker_detail_test.dart test/core/package_test.dart`。

## P4 · 两项独立技术验证

1. [ ] **套件安装与更新。** 先验证一个无依赖且可弃置的套件，再分别模拟依赖冲突、空间不足、许可向导与 finished 后无安装结果。将 taskid → task_id 的请求样本与回读结果写回接口文档。未确认来源和许可则继续 DSM 指引。卸载与批量操作另评估。
2. [ ] **Compose 与新建。** 在隔离项目核对普通响应与文本流、身份校验、终止信号和回读。先验启停，再评估加号入口、文件覆盖确认、卷路径和端口冲突。清理、删除、自启和数据迁移没有独立证据时不开放。不因认证方式差异放宽现有凭据策略。

## 每个交付点的回归与回退

```sh
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter test --no-pub --platform chrome test/core/package_test.dart test/package_center_test.dart test/home_layout_test.dart test/glass_test.dart test/app_flow_test.dart
node --test test/proxy_test.js
git diff --check
```

P2 起为 Chrome 增加 `test/docker_page_test.dart` 与两个只读核心测试。确认零分析问题、零失败，记录跳过原因。Android 设备复核旧配置覆盖升级、深浅主题、切网、后台恢复和退出，按实测区分模拟与真机。记录脱敏证据后再更新 [功能清单](../../设计文档/功能清单与开发进度.md) 与 [文档导航](../../README.md)。

回退按能力进行。目录异常保留已安装页，Docker 数据异常保留诊断和套件跳转，写能力异常优先关闭相应操作并回查已提交目标。保留原偏好键，不自动降级安全设置，不尝试反向写入 NAS。

## 2026-12-30 · P0–P2 模拟验收记录

- 基于 `c158e1d` 及当前未提交工作区完成 P0.1（脱敏样本与 `managementCapability` 纯函数）、P1（套件中心双标签与更新依据）、P2（Docker 只读模块、设置抽屉、服务变更联动失效与入口整合）。
- 同步完成参考飞牛界面的影视详情页、剧集分季/选集卡片及媒体库网格优化，保持液态玻璃栏/抽屉与扁平不透明内容卡分离。
- 自动化验证：`flutter analyze --no-pub` **0 问题**；VM 全量测试 **358 通过、4 项显式真实 NAS 开关用例跳过**；Chrome 专项（14 个套件含套件中心、Docker、流程、布局、玻璃组件及影视）**123 通过**；`node --test test/proxy_test.js` **1 通过**；`git diff --check` 无异常。
- 仍待授权后实机验收：P0.2 真实 DSM/Container Manager 接口字段与权限核对、实体手机安装与深浅主题/切网/后台恢复验收；P3（详情日志与单容器控制）和 P4（安装更新与 Compose 写操作）未启动。
- Android 制品：`build/app/outputs/flutter-apk/MySynology-1.5.0-dev-21.apk`，67,285,807 字节（64 MiB），SHA-256 `bbf234f424335a8d4a72f5cf5328c747345b14c8fb5d5956b40699d551ef8825`。基于 `c158e1d` 及当前未提交工作区，JDK 21 构建（未改 `pubspec.yaml`、未注入 `.env`）；`unzip -tq`、`aapt`（`me.linwan.my_synology_app` / `1.5.0-dev+21` / minSdk 24 / targetSdk 36 / `arm64-v8a`、`armeabi-v7a`、`x86_64`）与 `apksigner` v2 开发签名（证书 SHA-256 `d254f9c5bb84b40cf84515c5a147dd4e295f6374d2111771afa77e26e0a5ca39`，与 +20 一致）均校验通过；`adb devices` 为空，未实机安装。

## 2026-12-30 · +21 交付后代码审核

本次检查覆盖当前工作区的套件中心、Docker 只读模块和影视改版。上方 +21 记录保留原构建时的数据。复核原 APK 的 SHA-256、压缩包完整性、应用标识、版本和 v2 签名均与记录一致。以下变更仅在源码中，未重新打包。

| 优先级 | 复现与修复 | 回归依据 |
| --- | --- | --- |
| 高 | 同名同版本的套件变更来源后仍可能沿用旧确认。预检与回读增加来源比对，操作中的行按 ID 关联。重启已停止但再次预检失权时也通知 Docker 清除快照 | [套件控制](../../../test/core/package_test.dart) |
| 中 | 会话失效后认证层可能因断网未返回新状态。清空数据并停止轮询，明确提示过期且可手动重试 | [Docker 页面](../../../test/docker_page_test.dart) |
| 中 | 分页声明与空结果矛盾时不再提示空库。限制处理行数，不完整套件列表不能证明未安装。Compose 排除重复 ID，旧快照不再给出当前运行比例 | [Docker 仓库](../../../test/core/docker_repository_test.dart)、[状态](../../../test/core/docker_cubit_test.dart)、[样本](../../../test/core/management_capabilities_test.dart) |
| 中 | 已有续播进度时，切季后主按钮仍指向原季。现限定在所选季，切回后仍可续播。异常时长、进度或修改日期按未知处理 | [续播和选季](../../../test/cinema_catalog_test.dart) |
| 中 | 旧 NFO 缓存不会自动补齐新字段。加入解析版本，下一次扫描重读可用 NFO 并复用新结果。修正测试中未实际生效的字体缩放，修复 1.5 倍时海报与选集溢出 | [扫描缓存](../../../test/cinema_scan_test.dart)、[详情布局](../../../test/cinema_redesign_test.dart) |

### 验证结果

- Flutter 静态分析无问题。VM 全量 368 通过，4 项真实 NAS 用例按开关跳过。Chrome 专项 15 个文件共 144 项通过，范围为上一轮 14 个文件加 cinema_scan_test.dart。两组测试存在重叠。Node 代理测试 1 项通过。
- 没有连接真实 NAS。套件 source_id 只用于区分渠道，未验证官方与社区映射。真实账号权限、分页语义、资源单位及手机切网、后台恢复和媒体长时播放仍待验证。
- Docker 仅读取列表和资源，未接入日志、镜像或容器控制。安装、更新和 Compose 部署未开放。后续合入时需要包含未跟踪的新模块与测试样本。
