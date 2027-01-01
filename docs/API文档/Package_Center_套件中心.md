# 套件中心 · DSM 接口与接入依据

2026-12-31 · DSM 7.4 只读抓包核验与模拟验证 · [Docker 接口](Container_Manager_Docker.md) · [设计](../superpowers/specs/2026-12-30-package-center-docker-design.md) · [开发计划](../superpowers/plans/2026-12-30-package-center-docker.md)

## 结论与证据

「全部套件」通过 [readCatalog()](../../lib/core/packages/package_repository.dart) 读取[结构化目录](../../lib/core/packages/package_catalog.dart)，保留分类、来源标识、发布日期、依赖和更新说明。catalog() 仍提供兼容的 ID 到版本映射。安装状态和启停资格以当前账号的已安装清单为准。

| 依据 | 能确定什么 | 仍不能断言什么 |
| --- | --- | --- |
| 官方 [DSM Web API 指南](https://global.download.synology.com/download/Document/Software/DeveloperGuide/Os/DSM/All/enu/DSM_Login_Web_API_Guide_enu.pdf)，第 2、3 章 | API 发现、参数编码、会话和通用错误 | 某型号必然提供下面所有业务方法 |
| 官方 [套件安装](https://kb.synology.com/en-uk/DSM/tutorial/How_to_install_applications_with_Package_Center) 与 [设置](https://kb.synology.com/en-global/DSM/help/DSM/PkgManApp/configure) | DSM 有安装向导、更新设置和第三方来源 | 目录默认含社区源，或所有安装都能一键完成 |
| 项目 [仓库](../../lib/core/packages/package_repository.dart)、[状态管理](../../lib/core/packages/package_cubit.dart)、[测试](../../test/core/package_test.dart) | 客户端现有请求、解析与模拟回归 | 真实设备字段和账号权限 |
| 社区 [N4S4 目录与列表](https://github.com/N4S4/synology-api/blob/master/synology_api/core_package.py#L102-L196)、[DSM 接口记录](https://github.com/akari-sora/synology-nas-cli/blob/main/docs/DSM-API-NOTES.md#packages) | 私有调用的候选参数、响应结构和失败场景 | 稳定公开合同或本机实测 |

2026-12-31 已在用户授权的 DSM 7.4 环境通过独立 Chrome 会话完成只读脱敏抓包核验（忽略认证接口，脱敏域名、序列号、`myds_id`、`auth_key` 与会话令牌）。下文标「DSM 7.4 实测」为抓包验证的只读协议与字段；标「现有」指客户端模拟回归；写操作尚未在真机执行。产品功能说明与 WebAPI 可用性分开验收。

## 1. 两个模块共用的请求规则

1. 沿用已登录的 SynologyApi、createApiDio、NAS 路由和证书策略。保留反代前缀。Web 经现有 WebProxyInterceptor 和 proxy.js，原生使用现有传输层。发现不带会话。业务请求用同源 POST 表单，禁止跳转，不把会话放入 URL、日志或外部浏览器。
2. 现有发现入口是 GET `/webapi/query.cgi`，参数 `api=SYNO.API.Info&version=1&method=query`，query 值为逗号分隔的精确 API 名称。官方指南举例用 `/webapi/entry.cgi`，仅在已确认旧入口不适用时考虑一次无凭据的兼容发现。发现失败不跟随任意地址。
3. 对每个 data[api] 核对 path、minVersion、maxVersion、requestFormat。业务仅接受 `entry.cgi` 和经过测试的版本交集。发现返回声明，不保证 method 存在、已授权或服务正在运行。现有代码缺 minVersion 时取 1，新增写操作要求明确兼容证据。
4. POST `/webapi/entry.cgi`，Content-Type 为 application/x-www-form-urlencoded，公共字段 api、method、version 和运行时填入的 _sid。requestFormat 为 JSON 时按方法将业务值逐项 JSON 编码，再由 Dio 做表单转义。例如字符串值在表单解码后仍带双引号，布尔值为 true 或 false，数组只编码一次。禁止把原始配置、会话或账号写入样本。
5. HTTP 成功后先检查 success，再按方法检查 data。列表需要合法结构，控制接受不代表完成。切换 NAS、账号或会话后取消请求、丢弃旧回调、清空内存快照和能力。模块不能关闭共享 Dio。

### 错误处理

| 条件 | 行为 |
| --- | --- |
| 101 / 114 / 120 | 参数有误、缺失或未通过条件校验（DSM 7.4 对 `SYNO.Core.Package.list` 传 `additional=["icon"]` 返回 `code: 120`, `additional: condition`）。仅下述已安装扩展读取在 101 或 120 时可降级为基础字段。其他方法记录脱敏错误类别 |
| 102 / 103 / 104 | API / 方法 / 版本不可用。只关闭该能力，保留其他分区 |
| 105 / 项目已有的 1006 权限映射 | 受限，只读或提示无权。HTTP 401 与服务私有码分别处理，不据此静默重登 |
| DSM 106 / 107 / 119 | 交由现有 AuthRefreshSession 合并处理。重建后只刷新读请求 |
| 109–111、117、118，网络中断，返回 HTML 或响应畸形 | 不推导为空、无权限或已完成。展示时间和重试。117 在部分私有接口也与参数有关 |
| 写入后超时、取消或断开 | 标为结果未知，锁定该操作，先回读。禁止变更重放，包括会话刷新、切网和路由回退 |

依据见[官方通用错误表](https://global.download.synology.com/download/Document/Software/DeveloperGuide/Os/DSM/All/enu/DSM_Login_Web_API_Guide_enu.pdf#page=9)、[项目异常分类](../../lib/core/utils/session_error_helper.dart)和[重试白名单](../../lib/core/api/json_transformer.dart)。当前白名单不含这两个业务域。

## 2. 现有方法

| API · method | 版本策略 | 业务参数 | 解析与边界 |
| --- | --- | --- | --- |
| SYNO.Core.Package · list | v1–2 取兼容高值（DSM 7.4 实测 v2 JSON） | ignore_hidden=true（DSM 前端亦传 false），additional 为下列 JSON 数组 | data.packages[]（含 total）为当前账号可见清单。空数组有效，重复 ID、非空但全部无效则失败。`icon` 不在合法字段集合内 |
| SYNO.Core.Package.Server · list | v1–2 取兼容高值（DSM 7.4 实测 v2 JSON） | blforcereload=false，blloadothers=false（官方）/ true（社群） | blloadothers=false 返回 banners、beta_packages、categories（含 id/dname/descr）、packages（source="syno"）；true 返回社区 packages（source="others"）与 beta_packages |
| SYNO.Core.Package.Thumb · get | v1（DSM 7.4 实测 GET/POST 均返回 200 image/png） | name（JSON 字符串，可选 ver JSON 字符串）、size=128，POST 表单传 _sid | 已安装套件图标二进制流（PNG）。客户端仅用同源 POST，禁止将 _sid 放入 URL |
| SYNO.Core.Package.Thumb.Server · get | v1（DSM 7.4 实测 GET/POST 均返回 200 image/png） | name、ver、link（目录 thumbnail_retina/thumbnail 地址，JSON 字符串）、size=128、bls=true，POST 表单传 _sid | 由 NAS 代理拉取目录套件图标并返回 PNG。客户端绝不直连外网下载 |
| SYNO.Core.Package.Info · get | v1（DSM 7.4 实测） | 无 | 返回 config、prerelease、term 摘要（含版本与渠道开关；文档不记录设备标识、序列号、`myds_id` 或 `auth_key`） |
| SYNO.Core.Package.Control · start / stop | v1（未真机执行） | id 为预检后的原始套件标识，按声明编码 | 外层 success、内层 success=false 或 has_fail=true 都要检查，最终回读 list |

已安装请求的 additional 完整值如下。**不要请求 `'icon'`**：DSM 7.4 实测返回 `code: 120`（`errors: {name: "additional", reason: "condition"}`）。遇 101 或 120 时去掉 installed_info、dependent_packages 和 available_operation，回到基础字段。其他错误不降级。

```json
["status","startable","description","maintainer","distributor","installed_info","dependent_packages","available_operation"]
```

以下为依据 DSM 7.4 实测结构构造的**合成脱敏样本**，展示真实字段类型与层级，不含任何真实设备信息。

```json
{"success":true,"data":{"total":1,"packages":[{"id":"DemoPkg","name":"示例套件","version":"2.1-9","additional":{"status":"running","startable":true,"maintainer":"Example","installed_info":{"is_brick":false,"is_broken":false,"path":"/volume1/@appstore/DemoPkg"},"dependent_packages":{"CorePkg":{">=":"1.0-1"}},"available_operation":{"upgrade":{"version":"2.1-10","changelog":"<p>修复若干问题</p>"}}}}]}}
```

```json
{"success":true,"data":{"categories":[{"id":"utilities","dname":"实用工具","descr":"扩展功能","isCompilation":false}],"packages":[{"id":"DemoPkg","dname":"示例套件","version":"2.1-10","source":"syno","category":["utilities"],"desc":"示例描述","changelog":"<ol><li>修复问题</li></ol>","deppkgs":{"CorePkg":{">=":"1.0-1"}},"conflictpkgs":null,"thumbnail":["https://packages.example.invalid/DemoPkg/thumb_72.png","https://packages.example.invalid/DemoPkg/thumb_256.png"],"thumbnail_retina":["https://packages.example.invalid/DemoPkg/thumb_256.png","https://packages.example.invalid/DemoPkg/thumb_256.png"]}],"beta_packages":[],"banners":[]}}
```

### DSM 7.4 只读实测结果表（2026-12-31）

| 接口 | 版本与格式 | 关键实测结果 | 状态 |
| --- | --- | --- | --- |
| SYNO.Core.Package · list | v2 / JSON | `ignore_hidden=true` 返回 103 项，`false` 返回 106 项；传 `icon` 报 `code: 120`；`installed_info.path`、`dependent_packages`（Map/null）、`available_operation.upgrade`（Map 对象）均已确认 | 已验证（只读） |
| SYNO.Core.Package.Server · list | v2 / JSON | `blloadothers=false` 返回 104 项官方套件（`source: "syno"`）、8 个分类（`dname`）、5 条横幅；`blloadothers=true` 返回 241 项社区套件（`source: "others"`） | 已验证（只读） |
| SYNO.Core.Package.Thumb · get | v1 / JSON | `GET`（URL 参数）与 `POST`（表单参数，无/有 `ver`）均返回 `200 image/png` | 已验证（只读） |
| SYNO.Core.Package.Thumb.Server · get | v1 / JSON | `GET` 与 `POST`（传 `name`、`ver`、`link`、`size=128`、`bls=true`）均返回 `200 image/png`（官方与社区链接均通过 NAS 代理返回） | 已验证（只读） |
| SYNO.Core.Package.Info · get | v1 / JSON | 返回 `config` / `prerelease` / `term` 三段结构（未采纳其设备标识字段） | 已验证（只读） |
| SYNO.Core.Package.Control / Installation | v1 / v1–2 | 本轮抓包未触发写操作 | 未验证（实机写） |

### 解析与合并规则

| 客户端含义 | 字段与处理 |
| --- | --- |
| 身份和显示 | 已安装 id 必须符合现有标识正则，名称回落到 id。目录显示名优先 `dname`，其次 `name`，再回落 id；描述优先 `desc`，其次 `description`。优先读 additional，再读顶层。发布者取 maintainer 或 distributor，不能用其显示名证明来源 |
| 状态 | status 或 status.status 的 running/run、stopped/stop 分别映射运行、停止。starting/stopping/installing/upgrading 为变更中，其他为未知 |
| 可操作性 | startable 明确为真，所有存在的 ctl_stop 均允许，运行中还要检查 stoppable。能力缺失、过渡、旧快照、权限异常均不允许写 |
| 位置与依赖 | installed_info 可补充 install_path、install_volume、volume、path（DSM 7.4 实测为 `/volumeN/@appstore/<id>`）、install_dep_packages 或 dependent_packages（兼容 Map、List 与带版本约束的字符串）。目录的 deppkgs 同样兼容 Map、List 与冒号分隔字符串，剥离 `[<>=!]` 版本约束后保留包 ID |
| 图标与描述 | 已安装优先用内嵌字节/静态同源图，随后通过同源 `POST SYNO.Core.Package.Thumb · get` 拉取 PNG；目录通过同源 `POST SYNO.Core.Package.Thumb.Server · get` 传入 `thumbnail_retina` / `thumbnail` 链接（优先 `256` 分辨率，客户端不直连外网）。异常回退 8 类 DSM 分类占位图。描述和 changelog 转纯文本并处理 HTML 换行/实体，不执行链接、脚本或远程图片 |
| 更新说明 | 已安装项优先 `release_notes`，为空时依次回退 `changelog` 与 `available_operation.upgrade.changelog`；目录项优先 `release_notes`，其次 `changelog` |
| 尚需采样 | 真实来源 ID 细节、发布时间及单位、分页完整性（目录响应无 `complete` 布尔位）、受限账号权限差异 |

**套件图标。** 优先使用响应中内嵌的 PNG、JPEG 或 WebP（兼容 data URI 与纯 Base64），及同源 `/webman/`、`/webdefault/` 静态图片（保留反向代理前缀，禁止跨域、用户信息、查询串、目录穿越、重定向及动态接口）。未命中时按能力声明通过共享 Dio 向同源 `POST /webapi/entry.cgi` 调用 `SYNO.Core.Package.Thumb · get`（已安装）或 `SYNO.Core.Package.Thumb.Server · get`（目录，将 `thumbnail_retina` / `thumbnail` 中的合法 HTTP(S) URL 作为 `link` 参数交由 NAS 代理拉取），表单传 `_sid` 且不放入 URL，按 `requestFormat` 对 `name`、`ver`、`link` 做 JSON 字符串编码，固定 `size=128`（目录另传 `bls=true`）。每张图限制 256 KiB，校验 PNG/JPEG/WebP 文件头并指定 160 × 160 解码尺寸。按会话 LRU 缓存至多 256 项，最多 6 个并发请求并合并重复请求，关闭仓库时清空缓存并释放等待队列。无匹配图标或读取失败时展示 8 类 DSM 分类占位图，不影响套件状态和控制。参见[图标解析与请求测试](../../test/core/package_icon_test.dart)与[页面测试](../../test/package_icon_test.dart)。

**目录模型**读取 categories 中的 `dname`（回落 `name`）和条目的 `category` 数组（兼容单字符串 `category_id` / `category`），支持一个套件归属多个分类。日期仅接受有效的 YYYY-MM-DD。`source` 显式为 `'syno'` 时映射 `CatalogSource.official`，`'others'` 时映射 `CatalogSource.community`，缺失或未知保持 `CatalogSource.unknown`（不从 `maintainer` 猜测来源）。`source_id` 用于隔离同 ID 的不同渠道。无分类归入「其他」。默认不混入测试版。已安装清单独有项仍可见，未获清单时目录项的安装状态未知。按 ID 聚合前先排除冲突和非同渠道记录。

**更新判定。** 现有 hasUpdate 合并了 has_update、available_operation 中的 upgrade（兼容布尔、`Map` 升级详情对象与列表）和数值版本比较。页面用 UpdateEvidence 分出「DSM 提示可更新」「发现较新版本」「未发现更新」「暂无法核对」。仅第一类进入红色角标。已安装列表含无效行、明确不完整、存在后续分页或 total 与条目数不一致时隐藏角标。数字段逐段比较，缺段补零，主版本相同时要求双方都有构建号才比较构建号。2.1-10 新于 2.1-9，2.0-900 旧于 2.1-1，beta、来源冲突、缺失版本不自行排序。目录缺失或检查失败撤销过期推断，不可显示“全部最新”。[社区客户端说明](https://github.com/N4S4/synology-api/blob/master/synology_api/core_package.py#L122-L126)提示更新标记可能依赖目录刷新，因此显式检查时先拉目录再读清单，不承诺固定缓存时长。

**控制链路。** 确认 → 重新发现并读清单 → 核对 ID、名称、来源标识、版本和可执行动作 → 只提交一次 → 立即回读，之后每秒一次，最多共四次。重启延续 stop 确认后再次预检再 start，失败明确提示可能保持停止。Container Manager 的套件级动作额外提示所有容器可能受影响，已提交停止后若再次预检失败，也会使 Docker 快照失效。同一登录会话的 Container Manager / Docker 套件操作与容器控制共用互斥锁，容器控制默认关闭。保留按 NAS 与用户名隔离的常用项及最近 40 条本机记录。

### 社区目录

从「全部套件」进入社区浏览时，按需调用 `SYNO.Core.Package.Server` 的 `list` 方法。官方目录使用 `blloadothers=false`，社区请求使用 `blloadothers=true`。两次读取使用独立结果，社区读取失败只在社区入口提供重试。浏览不会添加、删除或修改 DSM 配置的软件源。

社区详情只读。同 ID 的官方套件和社区套件可能由不同发布者维护，社区浏览结果不用于替换已安装记录、推断更新或触发安装。图片仍走 NAS 同源请求。DSM 7.4 的字段来自只读联调，客户端行为通过合成响应验证，其他版本及受限账号仍待实机复核。

### 读取失败时的处理

- 已安装清单遇 101 或 120 并降级到基础字段后，列表仍可浏览。由于缺少 `installed_info.ctl_stop`，本次快照禁止启停与重启。重新取得扩展清单后，再按当前接口能力和条目状态判断。
- 图片请求返回空结果时继续尝试下一可用来源。按已安装静态图、目录静态图、已安装 Thumb、目录 Thumb.Server 的顺序读取，全部失败时显示本地占位图。

## 3. 新增写操作的研究边界

[安装与更新传输](../../lib/core/packages/package_installation.dart)和[控制状态](../../lib/core/packages/package_install.dart)已按默认关闭的独立编译开关 `DSM_PACKAGE_INSTALL`、`DSM_PACKAGE_UPGRADE` 完成模拟实现（见 [核心测试](../../test/core/package_install_test.dart) 与 [页面测试](../../test/package_install_test.dart)）。默认构建仍显示「在 DSM 中安装 / 更新」操作指引，不修改软件源、许可或存储设置。

- 调用前重新发现 `SYNO.Core.Package.Installation` 并重读完整套件清单；仅接受 `entry.cgi` 与已测版本 `1` / `2`，安装卷严格校验 `^/volume\d+$`，未知来源不开放安装。
- 严格映射启动响应的 `taskid` 至状态查询的 `task_id`；结构化识别依赖冲突、空间不足与许可/向导阻塞并引导 DSM 处理，不透出原始错误文本。
- 可选卷来自已安装套件的路径，未识别到可信卷时禁止提交。升级前重新核对安装路径、来源、当前版本和目标版本。依赖目录选定目标时重新读取完整目录，发现变化就中止。
- 任务 `finished` 且已结束安装后，强制回读 `SYNO.Core.Package · list`。要求清单完整、目标版本精确匹配、状态为运行或停止。升级还须确认版本提高且 DSM 更新标记消失。
- 任务受理后，查询或回读异常时保留 `pending`。在当前 `PackageCubit` 内按套件 ID 禁止再次安装、升级和启停，直到新清单核对成功。锁不跨进程或重新登录保留。释放共享互斥锁后，其他套件可继续操作。变更 `ContainerManager` / `Docker` 时联动失效 Docker 快照。

| 候选 | 资料中的字段 | 放开条件 |
| --- | --- | --- |
| SYNO.Core.Package.Installation · install / upgrade | name、volume_path、blqinst、is_syno、installrunpackage，升级还可能有 beta。社区快捷升级按发现的 minVersion 调用，data.taskid 代表受理 | 独立验证版本、来源、用户明确选择的卷、空间、依赖冲突、许可及安装向导。需额外交互时交回 DSM |
| 同 API · status | 输入 task_id，观察 finished、installing、progress、success | taskid 与 task_id 拼写不同。结束后必须回查目标 ID、版本和状态，失败、未知及部分成功分开呈现 |
| 卸载、手动 SPK、批量更新 | 有数据保留、依赖及向导语义 | 当前不开放，不能把停止当卸载 |

参考 [安装与依赖记录](https://github.com/akari-sora/synology-nas-cli/blob/main/docs/DSM-API-NOTES.md#packages)、[升级请求](https://github.com/N4S4/synology-api/blob/master/synology_api/core_package.py#L776-L832)和[状态请求](https://github.com/N4S4/synology-api/blob/master/synology_api/core_package.py#L442-L486)。有任务结束但套件未出现的社区记录。

## 4. 联调验收

- 先只读记录 DSM 版本、机型系列、账号角色、能力区间与 requestFormat、响应字段类型和数量。不同权限、离线目录、有无更新、多个来源各一份。只保留合成替代样本。
- 与同账号 DSM 对照隐藏项和来源。特别核对 blloadothers=false 下是否包含社区目录，以及是否存在可验证的发布时间。缺少证据就合并分组或隐藏栏目。
- 后续另获授权才在隔离套件上试验写操作。验收每次确认最多一次提交、撤权不执行、断线不补发、最终清单能对账。不得以生产 Container Manager 作为启停样本。
