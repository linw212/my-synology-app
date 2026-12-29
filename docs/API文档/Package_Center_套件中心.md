# 套件中心 · DSM 接口与接入依据

2026-12-30 · 客户端实现与模拟验证 · [Docker 接口](Container_Manager_Docker.md) · [设计](../superpowers/specs/2026-12-30-package-center-docker-design.md) · [开发计划](../superpowers/plans/2026-12-30-package-center-docker.md)

## 结论与证据

「全部套件」通过 [readCatalog()](../../lib/core/packages/package_repository.dart) 读取[结构化目录](../../lib/core/packages/package_catalog.dart)，保留分类、来源标识、发布日期、依赖和更新说明。catalog() 仍提供兼容的 ID 到版本映射。安装状态和启停资格以当前账号的已安装清单为准。

| 依据 | 能确定什么 | 仍不能断言什么 |
| --- | --- | --- |
| 官方 [DSM Web API 指南](https://global.download.synology.com/download/Document/Software/DeveloperGuide/Os/DSM/All/enu/DSM_Login_Web_API_Guide_enu.pdf)，第 2、3 章 | API 发现、参数编码、会话和通用错误 | 某型号必然提供下面所有业务方法 |
| 官方 [套件安装](https://kb.synology.com/en-uk/DSM/tutorial/How_to_install_applications_with_Package_Center) 与 [设置](https://kb.synology.com/en-global/DSM/help/DSM/PkgManApp/configure) | DSM 有安装向导、更新设置和第三方来源 | 目录默认含社区源，或所有安装都能一键完成 |
| 项目 [仓库](../../lib/core/packages/package_repository.dart)、[状态管理](../../lib/core/packages/package_cubit.dart)、[测试](../../test/core/package_test.dart) | 客户端现有请求、解析与模拟回归 | 真实设备字段和账号权限 |
| 社区 [N4S4 目录与列表](https://github.com/N4S4/synology-api/blob/master/synology_api/core_package.py#L102-L196)、[DSM 接口记录](https://github.com/akari-sora/synology-nas-cli/blob/main/docs/DSM-API-NOTES.md#packages) | 私有调用的候选参数、响应结构和失败场景 | 稳定公开合同或本机实测 |

本次未登录用户 NAS。下文标「现有」指代码和模拟测试，标「候选」需在目标 DSM 验证。「建议」为客户端设计。产品功能说明与 WebAPI 可用性分开验收。

## 1. 两个模块共用的请求规则

1. 沿用已登录的 SynologyApi、createApiDio、NAS 路由和证书策略。保留反代前缀。Web 经现有 WebProxyInterceptor 和 proxy.js，原生使用现有传输层。发现不带会话。业务请求用同源 POST 表单，禁止跳转，不把会话放入 URL、日志或外部浏览器。
2. 现有发现入口是 GET `/webapi/query.cgi`，参数 `api=SYNO.API.Info&version=1&method=query`，query 值为逗号分隔的精确 API 名称。官方指南举例用 `/webapi/entry.cgi`，仅在已确认旧入口不适用时考虑一次无凭据的兼容发现。发现失败不跟随任意地址。
3. 对每个 data[api] 核对 path、minVersion、maxVersion、requestFormat。业务仅接受 `entry.cgi` 和经过测试的版本交集。发现返回声明，不保证 method 存在、已授权或服务正在运行。现有代码缺 minVersion 时取 1，新增写操作要求明确兼容证据。
4. POST `/webapi/entry.cgi`，Content-Type 为 application/x-www-form-urlencoded，公共字段 api、method、version 和运行时填入的 _sid。requestFormat 为 JSON 时按方法将业务值逐项 JSON 编码，再由 Dio 做表单转义。例如字符串值在表单解码后仍带双引号，布尔值为 true 或 false，数组只编码一次。禁止把原始配置、会话或账号写入样本。
5. HTTP 成功后先检查 success，再按方法检查 data。列表需要合法结构，控制接受不代表完成。切换 NAS、账号或会话后取消请求、丢弃旧回调、清空内存快照和能力。模块不能关闭共享 Dio。

### 错误处理

| 条件 | 行为 |
| --- | --- |
| 101 / 114 | 参数有误或缺失。仅下述已安装扩展读取在 101 时可降级一次。其他方法记录脱敏错误类别 |
| 102 / 103 / 104 | API / 方法 / 版本不可用。只关闭该能力，保留其他分区 |
| 105 / 项目已有的 1006 权限映射 | 受限，只读或提示无权。HTTP 401 与服务私有码分别处理，不据此静默重登 |
| DSM 106 / 107 / 119 | 交由现有 AuthRefreshSession 合并处理。重建后只刷新读请求 |
| 109–111、117、118，网络中断，返回 HTML 或响应畸形 | 不推导为空、无权限或已完成。展示时间和重试。117 在部分私有接口也与参数有关 |
| 写入后超时、取消或断开 | 标为结果未知，锁定该操作，先回读。禁止变更重放，包括会话刷新、切网和路由回退 |

依据见[官方通用错误表](https://global.download.synology.com/download/Document/Software/DeveloperGuide/Os/DSM/All/enu/DSM_Login_Web_API_Guide_enu.pdf#page=9)、[项目异常分类](../../lib/core/utils/session_error_helper.dart)和[重试白名单](../../lib/core/api/json_transformer.dart)。当前白名单不含这两个业务域。

## 2. 现有方法

| API · method | 版本策略 | 业务参数 | 解析与边界 |
| --- | --- | --- | --- |
| SYNO.Core.Package · list | v1–2 取兼容高值 | ignore_hidden=true，additional 为下列 JSON 数组 | data.packages[] 为当前账号可见清单。空数组有效，重复 ID、非空但全部无效则失败 |
| SYNO.Core.Package.Server · list | 客户端支持 v1–2，社区有 v2 记录 | blforcereload=false，blloadothers=false | data.packages[] 为目录。缺接口返回不可用，不影响独立读取已安装。两个标志不构成完整性证明 |
| SYNO.Core.Package.Control · start / stop | v1 | id 为预检后的原始套件标识，按声明编码 | 外层 success、内层 success=false 或 has_fail=true 都要检查，最终回读 list |

已安装请求的 additional 完整值如下。101 降级时去掉最后三项。

```json
["status","startable","description","maintainer","distributor","installed_info","dependent_packages","available_operation"]
```

以下为合成的列表与目录最小解析样本，各自独立。展示的版本和 ID 不代表 NAS 真实记录。

```json
{"success":true,"data":{"packages":[{"id":"Demo","name":"示例套件","version":"2.1-9","additional":{"status":{"status":"running"},"startable":true,"ctl_stop":"yes","maintainer":"Example"}}]}}
```

```json
{"success":true,"data":{"packages":[{"id":"Demo","version":"2.1-10","deppkgs":null,"conflictpkgs":null}],"categories":[],"beta_packages":[],"banners":[]}}
```

### 解析与合并规则

| 客户端含义 | 字段与处理 |
| --- | --- |
| 身份和显示 | 已安装 id 必须符合现有标识正则，名称回落到 id。优先读 additional，再读顶层。发布者取 maintainer 或 distributor，不能用其显示名证明来源 |
| 状态 | status 或 status.status 的 running/run、stopped/stop 分别映射运行、停止。starting/stopping/installing/upgrading 为变更中，其他为未知 |
| 可操作性 | startable 明确为真，所有存在的 ctl_stop 均允许，运行中还要检查 stoppable。能力缺失、过渡、旧快照、权限异常均不允许写 |
| 位置与依赖 | installed_info 可补充 install_path、install_volume、volume、install_dep_packages 或 dependent_packages。目录的 deppkgs / conflictpkgs 是安装约束，不能混为已安装关系 |
| 图标与描述 | 沿用内嵌 PNG/JPEG/WebP 和长度限制，解码异常用本地分类图。建议增加像素上限。描述、说明转纯文本，不执行链接、脚本或远程图片 |
| 尚需采样 | 真实来源 ID、分类关联键、发布时间及单位、更新说明语言、图标格式、分页完整性。categories、banners、beta_packages 是可选的独立集合，不能从 timestamp 或 updated_at 猜发布日期 |

**目录模型**读取 categories 和 category_id 或 category，日期仅接受有效的 YYYY-MM-DD。source_id 用于隔离同 ID 的不同渠道，当前没有可靠的官方与社区来源映射，统一按未知来源展示。来源明确后才能启用分组及针对未安装套件的安装指引。无分类归入「其他」。默认不混入测试版。已安装清单独有项仍可见，未获清单时目录项的安装状态未知。按 ID 聚合前先排除冲突和非同渠道记录。

**更新判定。** 现有 hasUpdate 合并了 has_update、available_operation 中的 upgrade 和数值版本比较。页面用 UpdateEvidence 分出「DSM 提示可更新」「发现较新版本」「未发现更新」「暂无法核对」。仅第一类进入红色角标。已安装列表含无效行、明确不完整、存在后续分页或 total 与条目数不一致时隐藏角标。数字段逐段比较，缺段补零，主版本相同时要求双方都有构建号才比较构建号。2.1-10 新于 2.1-9，2.0-900 旧于 2.1-1，beta、来源冲突、缺失版本不自行排序。目录缺失或检查失败撤销过期推断，不可显示“全部最新”。[社区客户端说明](https://github.com/N4S4/synology-api/blob/master/synology_api/core_package.py#L122-L126)提示更新标记可能依赖目录刷新，因此显式检查时先拉目录再读清单，不承诺固定缓存时长。

**控制链路。** 确认 → 重新发现并读清单 → 核对 ID、名称、来源标识、版本和可执行动作 → 只提交一次 → 立即回读，之后每秒一次，最多共四次。重启延续 stop 确认后再次预检再 start，失败明确提示可能保持停止。Container Manager 的套件级动作额外提示所有容器可能受影响，已提交停止后若再次预检失败，也会使 Docker 快照失效。Docker 目前只读，跨模块写操作互斥留待 P3。保留按 NAS 与用户名隔离的常用项及最近 40 条本机记录。

## 3. 新增写操作的研究边界

以下是社区候选，均未接入。先显示「在 DSM 中安装 / 更新」的操作指引。客户端不修改软件源、许可或存储设置。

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
