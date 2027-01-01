# Docker 日志与镜像只读接口

2026-12-31 · DSM 7.4 只读抓包核验 · [接口来源与背景](Container_Manager_Docker.md) · [客户端](../../lib/core/docker/docker_reads.dart) · [模拟测试](../../test/docker_reads_test.dart)

用户从容器详情打开日志，从概览打开镜像。首屏不预取，面板不轮询。每次翻页或刷新先向同源 `/webapi/query.cgi` 单独查询对应的 SYNO.API.Info 能力。仅接受支持 v1 的 `entry.cgi`，禁止重定向。通过当前 DSM 会话 POST 表单，声明 JSON 时按 JSON 字符串编码名称、排序和空筛选值。

| API | 方法 | 参数 | DSM 7.4 实测响应结构 |
| --- | --- | --- | --- |
| SYNO.Docker.Container.Log | get | name、sort_dir="DESC"、from/to/level/keyword 为空串、offset、limit=50（DSM 前端常用 1000） | `offset`、`limit`、`total`、`logs[]`，每项含字符串 `docid`、纳秒 ISO 时间戳 `created`、`stream`（`stdout`/`stderr`）、带尾随 `\n` 的原始日志 `text`（可能为空行 `\n` 或数百字符堆栈） |
| SYNO.Docker.Image | list | show_dsm=false、offset、limit=50（DSM 前端常用 -1） | `offset`、`limit`、`total`、`images[]`，每项含 `id`、`repository`、`tags`、`size`、`virtual_size`、`created`、`digest`、`remote_digest`、`description`、`upgradable`。客户端按 `id` 去重，展示 `repository`、最多 20 个 `tags` 和有效字节数 `size` |

从 offset=0 开始，按去重前的行数推进，每次最多处理 50 行。根据 has_more、total 或无分页信息时的满页判断是否允许继续。连续重复页停止翻页。面板只显示当前页，跨页仅保留去重标识，累计最多浏览 2000 行。刷新回到首页。关闭面板或仓库取消时中止等待。

日志要求当前清单读取成功，名称唯一、ID 匹配且无冲突。名称接口仍有同名重建竞态。

**日志展示与脱敏策略（2026-12-31 更新）**：实测确认容器日志为常规多格式应用输出，此前仅放行 23 条裸诊断短语会导致绝大多数真实日志被显示为「内容已隐藏」。客户端现改为展示清理后的日志正文：
- 移除 ANSI 转义序列与除 `\n`、`\t` 外的控制字符；
- 对常见凭据字段做局部脱敏（URL 查询参数与键值形式的 `password` / `passwd` / `pwd` / `secret` / `api_key` / `apikey` / `access_token` / `refresh_token` / `auth_token` / `token` / `synotoken` / `_sid`，以及 `Authorization: Bearer|Basic ...`，统一替换为 `***`）；
- 对 JSON 中的 Authorization、包含空格或转义引号的敏感值和 Cookie 头按整值遮盖。自定义字段或跨记录拆分的敏感内容仍可能无法识别，分享前请复核。
- 去除首尾空白与尾随换行，纯空行显示「（空行）」。
- 单条正文超过 1000 字符截断并追加 `…`，界面使用等宽字体展示并区分 `stderr` 颜色。
- 日志原文不进入偏好、剪贴板或调试输出。清单过期、目标消失或会话失效时丢弃页面内容。单项权限失败不影响其余列表，106、107、119 通知认证层。

**实机验证边界**：2026-12-31 已在 DSM 7.4 管理员会话核验上述两项只读接口的请求格式与返回结构；受限账号权限差异、跨页翻页边界及超大响应体仍在实机待验范围内。
