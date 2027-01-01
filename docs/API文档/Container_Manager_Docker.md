# Docker · Synology Container Manager 接口与接入依据

2026-12-31 · DSM 7.4 只读抓包核验与模拟验证 · [套件中心及公共协议](Package_Center_套件中心.md) · [设计](../superpowers/specs/2026-12-30-package-center-docker-design.md) · [开发计划](../superpowers/plans/2026-12-30-package-center-docker.md)

## 1. 先确认设备能力

用户看到的模块名为 **Docker**，后端优先使用 **Container Manager**。群晖[产品页](https://www.synology.com/en-global/dsm/packages/ContainerManager)列出适用机型，[版本说明](https://www.synology.com/en-us/releaseNote/ContainerManager?model=DS3622xs%2B)中 20.10.23 要求 DSM 7.2 及以上，新版可能提高门槛。旧 Docker 套件单独视为兼容分支，不能由 DSM 版本或图标推断支持 Compose。

官方[概览](https://kb.synology.com/en-br/DSM/help/ContainerManager/docker_overview?version=7)、[容器管理](https://kb.synology.com/en-global/DSM/help/ContainerManager/docker_container?version=7)和[项目管理](https://kb.synology.com/en-global/DSM/help/ContainerManager/docker_project)说明产品操作与资源统计。**SYNO.Docker.* 无官方公开稳定 WebAPI 规范**；2026-12-31 已在用户授权的 DSM 7.4 Container Manager 环境完成只读脱敏抓包核验，确认下列只读接口均为 `v1` / `requestFormat: JSON`（`Registry` 支持 `v1–v2`）。[Docker 客户端](../../lib/core/docker/docker_repository.dart) 已接入清单、资源、项目、按需读取的[日志与镜像](Docker_日志与镜像.md)、独立镜像页与脱敏镜像详情（`SYNO.Docker.Image · get`）、脱敏容器配置读取（`SYNO.Docker.Container · get`）、容器进程只读面板（`SYNO.Docker.Container · get_process`）、独立网络只读列表页（`SYNO.Docker.Network · list`）、事件日志页（`SYNO.Docker.Log · list`）、镜像仓库只读浏览与搜索页（`SYNO.Docker.Registry · get / search`）及 GPU 信息抽屉（`SYNO.Docker.Utils · get_gpu_info`）。单容器控制（启停、重启、删除）及 Compose 项目启停仅完成模拟验证，均受独立编译开关控制且默认关闭。

- 进入 Docker 后才并行读取已安装摘要与命名 API 发现。沿用[公共请求规则和错误表](Package_Center_套件中心.md)。只访问当前 DSM 同源入口，不要求新增代理套件、SSH、暴露 Docker 守护进程或挂载 socket。
- 用 SYNO.API.Info 的 query 字段精确请求所需能力。首屏只需 SYNO.Docker.Container、SYNO.Docker.Container.Resource、SYNO.Docker.Project。容器和项目概况复用列表。配置、日志、进程、镜像和网络仅在用户打开对应页面时读取，首屏不预取。只允许已验证路径及版本。下表参数是表单解码后的逻辑值，字符串按 requestFormat 编码，POST 表单及现有会话兼容性也要实测。
- 先按套件 ID ContainerManager / Docker 提供诊断，最终以当前账号各方法的成功读取为准。套件不可见时仍可能能读取容器。若声明缺失且清单受限，提示「无法确认服务状态」。若明确停止，引导去套件中心。明确无权限则提示联系管理员。任何一步均不自动启动服务或修改权限。
- 每个资源单独记录未请求、加载、成功、数据过期、受限、不支持和失败。只有成功解出集合且确认为空才能显示 0。容器列表失败不能抹掉可用项目，资源失败不阻塞列表。

### 客户端实际请求与降级

- 容器从 offset=0 开始，limit=100，type=all。声明 JSON 时 type 使用 JSON 字符串编码。最多读取 20 页、保留前 2000 行，明确有后页时按已返回行数推进。缺分页证据或列表截断时仅统计已返回的容器。首页为空但声明 total 大于零或 has_more=true 时按格式错误处理。
- 清单不完整时不推断服务未安装。项目成员仅关联唯一 ID，部分可见时只统计可见成员。容器清单已过期时隐藏项目运行比例，详情提示数据过期。
- DSM 返回 106、107、119 时清空快照并停止轮询，通知认证层刷新。若登录状态没有更新，保留过期提示和手动重试入口。模拟覆盖见[仓库测试](../../test/core/docker_repository_test.dart)、[状态测试](../../test/core/docker_cubit_test.dart)和[页面测试](../../test/docker_page_test.dart)。

## 2. 只读接口矩阵

| 方法（DSM 7.4 实测 v1，JSON） | 业务参数 | 实测 data 与最小保留集 | 界面处理与状态 |
| --- | --- | --- | --- |
| SYNO.Docker.Container · list | offset=0、limit=-1（客户端 limit=100）、type="all" | `offset`/`limit`/`total`/`containers[]`（含 `id`、`name`、`image`、`status`、`up_status`、`State`、`Labels`、`NetworkSettings`、`is_package` 等） | 首屏与容器列表。按完整 ID 去重。截断时不报全量总数（已验证只读） |
| SYNO.Docker.Container.Resource · get | 无 | `resources[]` 含 `name`、`cpu`（百分比）、`memory`（字节）、`memoryPercent` | 容器行实时值。按唯一名称关联，停止项可能未返回或为零（已验证只读） |
| SYNO.Docker.Project · list | 无 | data 为项目 ID 到对象的映射，字段 `id`、`name`、`status`、`containerIds`、`path`、`share_path`、`services` 等 | Compose 清单。首版详情用成员 ID 关联清单，不取 YAML（已验证只读） |
| SYNO.Docker.Container · get | name（JSON 字符串） | `details` 与 `profile`（含 `HostConfig.PortBindings`、`Mounts`、`NetworkSettings`、`Env`、`Labels`、`Cmd`） | 仅按需提取端口映射、挂载类型/读写/目标路径、网络名与重启策略，丢弃宿主机路径与敏感配置（已验证只读） |
| SYNO.Docker.Container.Log · get | name、from、to、level、keyword（空串）、sort_dir="DESC"、offset、limit（DSM 前端用 1000，客户端用 50） | `offset`/`limit`/`total`/`logs[]`（含字符串 `docid`、纳秒 ISO `created`、`stream`、带尾随 `\n` 的 `text`） | 单击才加载，按 `docid` 去重，客户端清理 ANSI/控制符、脱敏常见凭据、限长 1000 字符展示（已验证只读） |
| SYNO.Docker.Container · stats | 无 | 按容器 ID 返回含 `name`、`cpu_stats`、`precpu_stats`、`memory_stats`、`blkio_stats` 的对象 | DSM 前端通过 `SYNO.Entry.Request` 轮询；客户端暂未混用口径（已验证只读） |
| SYNO.Docker.Container · get_process | name（JSON 字符串） | `total`/`processes[]`（含 `pid`、`command`、`cpu`、`memory`、`memoryPercent`、`start`） | 按需只读面板：仅保留有效 PID 及原始 CPU/内存数值（不推测单位），丢弃命令行、参数与启动时间（已验证只读，模拟验证） |
| SYNO.Docker.Image · list | offset、limit（客户端 50）、show_dsm=false | `offset`/`limit`/`total`/`images[]`（含 `id`、`repository`、`tags`、`size`、`virtual_size`、`created`、`upgradable`） | 镜像只读页。仅统计实际返回范围，标签可能为空（已验证只读） |
| SYNO.Docker.Image · get | identity（镜像 ID，JSON 字符串） | `id`、`cmd`、`entrypoint`、`env`、`ports`、`volumes`、`size`、`virtual_size` | 按需脱敏详情抽屉：仅提取声明端口、挂载点、大小与虚拟大小，严格排除 `env`、`cmd` 与 `entrypoint`（已验证只读，模拟验证） |
| SYNO.Docker.Project · get | id（JSON 字符串） | 含 `content`（YAML）、`containers`（完整检查结果，含 `Env`）等 | 涉及配置与密钥，客户端不请求（已验证只读） |
| SYNO.Docker.Network · list | 无 | `network[]`（含 `id`、`name`、`driver`、`subnet`、`gateway`、`enable_ipv6`、`containers`） | 按需只读列表页：展示网络名、驱动、子网、网关及已确认的 `containers` 集合长度（缺失或结构未知显示 `—`），丢弃成员详情与其他字段（已验证只读，模拟验证） |
| SYNO.Docker.Log · list | action="load"、offset、limit、sort_by="time"、sort_dir="DESC"、loglevel、filter_content、datefrom、dateto | `total`/`info_count`/`warn_count`/`error_count`/`logs[]`（含 `event`、`level`、`log_type`、`time`、`user`） | 按需事件日志页：支持级别筛选/计数、关键词显式搜索与分页，脱敏正文并丢弃 `user`（已验证只读，模拟验证） |
| SYNO.Docker.Registry · get / search | get: limit/offset；search: offset/limit/page_size/q | get 返回 `registries[]` 与 `using`；search 远端查询失败时返回 `error.code: 1052` | 按需只读仓库浏览与搜索页：剥离含凭据 URL 并忽略账号/令牌；`1052` 独立提示重试不清空已配置列表（已验证只读，模拟验证） |
| SYNO.Docker.Utils · get_gpu_info | 无 | `cuda_version`、`driver_version`、`is_gpu_compatible`、`is_gpu_detected`、`is_model_support_gpu` | 按需 GPU 信息抽屉：保留可空布尔状态与经校验的版本号（缺失显示 `—`）（已验证只读，模拟验证） |
| SYNO.Docker.Migrate · status | 无 | `containers`、`errors`、`info`、`task_id` | 仅抓包确认只读结构，客户端暂未接入（已验证只读） |

注：抓包观察到 DSM 前端同时通过 `SYNO.Entry.Request` 批处理调用 `Container.list`、`Container.stats` 与 `Project.get`。所有示例均已脱敏，写操作（容器启停/重启/删除、Compose 启停）仍未实机执行，继续默认关闭。

证据分别见 [DSM 7.4.1 / Container Manager 24.0.2 社区笔记](https://github.com/akari-sora/synology-nas-cli/blob/main/docs/DSM-API-NOTES.md#container-manager-synodocker-containermanager-2402-on-dsm-741)、[资源响应样本](https://github.com/N4S4/synology-api/blob/master/synology_api/docker_api.py#L120-L165)、[容器列表和统计实现](https://github.com/r03eRt/synology-mcp/blob/main/src/tools/docker.ts#L54-L110)、[日志实现](https://github.com/r03eRt/synology-mcp/blob/main/src/tools/docker.ts#L176-L191)与[独立项目样本](https://blog.differentpla.net/blog/2025/07/12/synowebapi-container-manager-projects/)。不能凭命名猜测 SYNO.ContainerManager 或 Compose.list。

### 合成测试样本

三个独立响应按请求顺序放在数组里，供测试拆分。为便于阅读缩短了 ID。真实操作必须使用原始完整标识。

```json
[
  {"success":true,"data":{"containers":[
    {"id":"c01","name":"library","image":"demo/library:1","status":"running","State":{"Status":"running","Health":{"Status":"healthy"}}},
    {"id":"c02","name":"index","image":"demo/index:1","status":"stopped","State":{"Status":"exited","ExitCode":0}}
  ]}},
  {"success":true,"data":{"resources":[{"name":"library","cpu":7.5,"memory":268435456,"memoryPercent":3.125}]}},
  {"success":true,"data":{"p01":{"id":"p01","name":"media","status":"RUNNING","containerIds":["c01","c02"]}}}
]
```

预期 1 运行、1 已停止，library 显示 256 MiB。media 显示「运行中 · 1/2 个成员运行」，不以部分成员运行判定项目故障。data={} 对项目列表有效，对容器列表缺少 containers 则为格式错误。

### 口径与性能

- 容器按互斥优先级分组。明确 dead 或 unhealthy 归「异常」，普通 running 归「运行中」，stopped / exited 归「已停止」，非零退出另外展示退出码。paused、created、restarting、未知归「其他」并保留具体标签。缺少健康检查不代表异常。仅对结构化字段做判断，不解析本地化 up_status。显示名称不能代替完整 ID。
- 项目 RUNNING / STOPPED / BUILD_FAILED / CREATED 映射为运行中、已停止、构建失败、已创建。未知保留。成员在当前清单不可见时不请求额外权限，显示「部分成员不可见」。[社区观察](https://github.com/r03eRt/synology-mcp/blob/main/docs/en/api-synology.md)显示外部创建的 Compose 项目可能不在清单。不用 Labels 合成可写项目。
- 首版只列有匹配的运行容器用量。CPU 按服务返回的百分比展示，不把多个 CPU 相加后强行封顶 100%。内存按字节转换 MiB/GiB。汇总必须说明分母与覆盖范围，未知分母时不用环形百分比。主机 System.Utilization 不冒充容器资源。网络仅在确认容器网络计数器后，用同 ID、同接口连续两次字节差除以实际间隔。首样、计数回退、重建、切网、共享网络重复计量时显示「—」或隐藏汇总。
- 建议列表及项目每 30 秒，资源每 5 秒。只在首屏可见且前台、有运行容器时轮询资源。每路单飞，手动刷新使老响应失效。失败退至 10 / 20 / 60 秒，受限或缺失停止。清单换代时丢弃前一代资源，防同名重建。详情返回立即刷新一次。日志不轮询。首个只读实验验证有限分页及响应体积，limit=-1 不直接作为生产默认值。
- 筛掉任意 Labels、Env、profile.env_variables、命令、YAML 和宿主目录。容器日志按 ANSI/控制符清理、常见凭据字段局部脱敏与 1000 字符截断后展示，不得将原文写入偏好、崩溃上报、剪贴板或调试日志。117 不等于目标不存在，检查字符串编码并重读，不能换参数重试写入。

## 3. 写能力评估

| 功能 | 技术证据与冲突 | 产品决策 |
| --- | --- | --- |
| 单容器启停、重启 | [社区实现](https://github.com/N4S4/synology-api/blob/master/synology_api/docker_api.py#L894-L963)及[实测笔记](https://github.com/r03eRt/synology-mcp/blob/main/docs/en/api-synology.md)使用 Container 的 start / stop / restart 和 name。成功也可能无变化 | 先在隔离容器验证。按 ID 和 name 双重预检，重新读取状态、项目归属和 is_package，受套件托管或归属不明的目标仅只读。重启需新 StartedAt 证据 |
| Compose 操作 | [独立记录](https://blog.differentpla.net/blog/2025/07/12/synowebapi-container-manager-projects/)有 Project.start(id)，[另一个客户端](https://github.com/akari-sora/synology-nas-cli/blob/main/docs/DSM-API-NOTES.md#container-manager-synodocker-containermanager-2402-on-dsm-741)观察到 start_stream / stop_stream / build_stream，文本流与 JSON 错误并存 | 不试错串发。逐版本核对请求方式、认证、输出终止和项目回读。现有表单会话不能满足时转 DSM。Clean / Delete 涉及资源或数据删除，绝不作为停止的替代 |
| 新建项目与容器 | Project.create 有 name、content、share_path 和门户选项的社区记录，可能写入项目文件，创建与构建分离。容器新建的完整版本化负载未确认 | 加号先打开 DSM 操作指引。后续独立评审覆盖路径冲突、权限、端口、挂载、镜像来源、敏感配置及部分失败 |
| Docker 设置 | 套件启停与容器自动重启、开机启动、迁移数据是不同操作。[官方容器说明](https://kb.synology.com/en-global/DSM/help/ContainerManager/docker_container?version=7)包含容器级自动重启 | 套件状态可跳套件中心。没有证据就不放服务自启或迁移开关，不能用套件安装卷冒充 Docker 数据根目录 |

**单次执行原则。** 用户确认后按当前会话、完整 ID、名称、动作、状态再取样。名称接口仍有重建竞态，无法确认时中止。目标及关联套件操作互斥。只提交一次，分别在约 0、1、3、7 秒回读，15 秒总预算超时变为「结果待确认」。只允许手动刷新，不补发。关闭页面只取消本地等待，不能声称 NAS 已撤销任务。

### 2026-12-31 · 控制实现与模拟验证

- [控制逻辑](../../lib/core/docker/docker_control.dart)和[回归用例](../../test/core/docker_control_test.dart)覆盖 SYNO.Docker.Container v1 的 start、stop、restart、delete，以及 SYNO.Docker.Project v1 的 start、stop。构建开关分别为 DSM_CONTAINER_START、DSM_CONTAINER_STOP、DSM_CONTAINER_RESTART、DSM_CONTAINER_DELETE、DSM_PROJECT_START、DSM_PROJECT_STOP，均默认关闭。能力发现只能证明版本兼容，不能证明账号具有写权限。隔离环境需逐项验证后再开放。
- 按需读取的 `SYNO.Docker.Container · get` 仅提取端口映射、挂载类型/读写/容器内目标路径（严格排除 `Source`、`host_volume_file` 等宿主机路径）、网络模式/网络名与重启策略，不保留 Env、Labels、Cmd 或 YAML。独立镜像页复用 50 条分页去重与会话取消。
- 按需读取的容器进程面板（`SYNO.Docker.Container · get_process`）校验容器名称与 ID 唯一匹配且无冲突，仅保留有效整数 PID 及非负有限数值（CPU/内存显示原始值、不推测单位），丢弃命令行与启动信息。独立网络只读列表页（`SYNO.Docker.Network · list` v1）仅保留安全过滤后的网络名、驱动、子网、网关及 `containers` 列表长度（缺失显示 `—`），支持本地搜索、手动刷新、取消与撤权清空。所有新增写操作编译开关继续默认关闭。
- 新增四项按需只读能力（`lib/core/docker/docker_extras.dart`）：镜像详情（`SYNO.Docker.Image · get` v1，仅声明端口、挂载点、大小与虚拟大小，排除 `env`/`cmd`/`entrypoint`）、事件日志页（`SYNO.Docker.Log · list` v1，支持分级计数、关键词显式搜索与分页，脱敏并排除 `user`）、镜像仓库只读浏览与搜索（`SYNO.Docker.Registry · get / search` v1–v2，剥离凭据 URL 与账号字段，单独提示 `1052` 远端失败）及 GPU 信息抽屉（`SYNO.Docker.Utils · get_gpu_info` v1）。全部保持 `entry.cgi` 校验、禁止重定向、关闭取消与撤权清空。
- 删除仅开放于已停止的独立非托管非项目容器，弹窗要求输入精确容器名称，回读完整清单确认 ID 已消失后才报成功。Compose 启停前重新核对项目 ID、名称、状态和成员容器 ID 集合。成员增删或替换时中止本次提交，仅顺序变化时允许继续。项目启停共用同一互斥锁，非 JSON 流式响应一律按 `pending` 锁定不重发，不使用 clean/delete 作为停止替代。
- 仅处理运行中的套件和完整清单，要求 is_package 明确为 false、项目清单可读且目标不属于项目、存在可检查的标签映射且无 com.docker.compose.*。只保留检查结果，不保存标签原文。确认后重新发现接口、读取项目和容器，比对唯一 ID、名称、镜像、状态与启动时间。无归属证据时只读。
- 同一登录会话的 Container Manager 或 Docker 套件操作与单容器控制共用互斥锁。POST 到同源 entry.cgi，表单带会话与 name，声明 JSON 时编码名称。禁止跟随重定向。运行中可停，停止或退出后可启动，重启要求有有效的 State.StartedAt 且回读时间更晚。回读采用 1、2、4 秒间隔，含预检共 15 秒预算，结束后刷新只读清单。
- 写入时收到 101 至 104 视为明确拒绝，不自动换参。权限拒绝后本会话禁用控制。106、107、119 通知认证层。写入后超时、断网或状态不符时锁定目标，刷新确认前不允许重发。关闭页面仅取消本地等待。名称接口仍有预检与提交之间的同名重建风险。
- 2026-12-31 已在 DSM 7.4 完成上述只读接口抓包验证；写操作尚未实机执行。项目与标签完整性、名称编码、实际权限、重启时间精度、网络中断及恢复均待隔离环境验证。

## 4. 验证清单

1. 记录型号系列、DSM 与套件版本、角色、路径类型、API 名与版本范围、返回键和类型。覆盖未安装、已停止、受限和正常。用户明确授权后才做实机检查。
2. 对照 DSM 的运行、停止、未健康、空项目和非 DSM 项目，校验分页、名称关联、单位和时间戳。按资源单独登记支持程度。受限账号不得看到前账号快照。
3. 另行授权后，在无业务数据的临时项目验证可中断操作。验证同名替换、撤权、服务停止、切网、退出、超时及重复点击。生产服务不用于破坏性测试。
