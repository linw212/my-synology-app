# Note Station 接口调研与抓包文档

2026-12-31 · 基于本地 `.env` 授权账号的只读探测 + 无头 Chrome 网页端实操抓包 + 独立 API 补测（已严格脱敏） · [文档导航](../README.md) · [套件中心及公共协议](Package_Center_套件中心.md)

## 1. 调研概述、环境与清理状态

- **实测范围**：
  1. **只读 API 探测**：通过 `SYNO.API.Info` 发现全部 **34** 个 `SYNO.NoteStation.*` 接口，并以 `_sid` 表单 POST 校验只读接口与错误边界。
  2. **无头 Chrome 网页端实操抓包**：使用本地 `.env` 授权账号登录 Note Station 独立门户（TLS 正常校验，未禁用证书检查），实操覆盖记事本/书架/存档与取消存档、富文本正文保存、标签、内嵌图片上传、附件上传与下载预览 URL 捕获、版本历史查看、快捷方式置顶/取消置顶、分享弹窗只读查看、FTS 全文搜索、单篇加密便签创建、待办 CRUD 与分类筛选、智能记事本创建/查询/删除、移动便签、移入回收站/还原/清空回收站，共采集 **28** 个去重后的 `SYNO.NoteStation.*` 接口调用及 `SYNO.Entry.Request` 批量编排。
  3. **独立 API 补测（模拟 App 现有会话）**：使用 `SYNO.API.Auth v6`（`session=webui`、`format=sid`，**不传 `enable_syno_token`、不带 `X-SYNO-TOKEN`、不带 Cookie**）补测验证 **22/22** 项文本/结构写操作、独立 `FormData` 图片/附件上传（及附件删除）、`/ns/dv/` 与 `SYNO.NoteStation.Note@3.download` 二进制下载矩阵，并核对套件前端源码 `notestation.js` 中的上传/下载/加密静态引用。
- **清理与退出验证**：两轮测试完成后均已删除全部临时数据（`Probe*`、`probe-tag-1`、`ProbeGap*`、`ProbeMedia*` 与临时未命名便签）、清空回收站、移除临时浏览器配置目录（无残留进程），并经独立 API 会话复核确认：
  - `Notebook@2.list`（正常）仅剩 1 条 `preset: true` 的默认记事本（0 篇便签）；
  - `Notebook@2.list`（`archive: true`）、`Note@3.list`（正常 / `recycle: true` / `archive: true`）、`Todo@1/2.list`、`Smart@1.list`、`Shortcut@1.list`、`Tag@1.list` 全部为 `total: 0`；
  - 已调用 `SYNO.API.Auth · logout` 注销全部会话。
- **实测套件与账号**：`NoteStation` `2.6.11-3958`（`running`）；账号为普通非管理员（`is_admin: false`、`allow_share: true`、`search_precisely: true`）。
- **脱敏说明**：本文档不包含真实域名、用户名、密码、`_sid`、`SynoToken`、`tid`、`Cookie`、`hash`、`uid`、真实门户别名、真实 `owner` 数字 ID、真实 `object_id`/`link_id`/`ver`、真实公开链接 URL、真实加密密文或测试密码。所有示例 JSON 均为**合成脱敏样本**，可直接用于离线 TDD。

## 2. 公共协议、认证与批处理约定

- **入口与编码**：全部 `SYNO.NoteStation.*` 接口实测 `path` 均为 `entry.cgi`，`requestFormat: JSON`；网页端独立门户请求路径为 `/<portal-alias>/webapi/entry.cgi`，普通 API 请求也可走 `/webapi/entry.cgi`。
- **认证与 CSRF 头（已补测验证）**：
  - 网页端 POST 请求携带 Cookie 会话与 `X-SYNO-TOKEN` 请求头；
  - 应用侧使用 `SYNO.API.Auth v6`（`session=webui`、`format=sid`，**无需 `enable_syno_token=yes`、无需 `X-SYNO-TOKEN` 或 Cookie**）已实测通过：
    1. 全部只读探测与清理复核接口；
    2. **22/22** 项文本/结构/待办/标签/快捷方式/智能记事本/回收站写操作（及附件 JSON 删除）；
    3. `FormData` 图片/附件上传（**关键坑点**：`_sid` 必须放在 URL query 中，不能放在 `FormData` 正文）；
    4. `POST /webapi/entry.cgi` `SYNO.NoteStation.Note@3.download`（`_sid` 放表单正文，不进 URL）及 `GET /ns/dv/<link_id>/...` 二进制下载。
  - **注**：使用未注册的自定义 `session` 名称登录会返回 `error.code: 402`。
- **JSON 参数编码**：`requestFormat: JSON` 要求除 `api`/`method`/`version` 外的字符串参数按 JSON 字符串传值（如 `"\"mtime\""`、`"\"desc\""`、`object_id: "\"<object_id>\""`），数组/对象传 JSON 字符串（如 `object_id: "[\"<id1>\"]"`、`commit_msg: "{\"device\":\"desktop\"}"`）。`FTS · search` 的 `keyword` 在短语搜索时为双重 JSON 引号（`"\"\\\"TOKEN\\\"\""`）。
- **表单上传与 `text/plain` 响应（关键坑点）**：内嵌图片与附件上传均走 `POST /webapi/entry.cgi?api=SYNO.NoteStation.Note&method=set&version=3&_sid=<sid>`（`multipart/form-data`）；**若把 `_sid` 放在 `FormData` 正文中会返回 `{"error":{"code":105,"errors":{"synodrive":0}}}`**。响应 HTTP MIME 类型为 **`text/plain; charset="UTF-8"`** 而非 `application/json`，客户端必须按文本解析 JSON。
- **客户端 `SYNO.Entry.Request` 批处理编排**（已抓包）：
  - 启动初始化（`mode="sequential"`、`stop_when_error=false`）：`Setting@1.init` → `Info@2.get` → `Setting@2.get`；
  - 启动/全量同步（`mode="sequential"`、`stop_when_error=false`）：`Notebook@2.list` → `Note@3.list(filter:{fast_result:true}, field:{commit_msg:true})` → `Tag@1.list` → `Shortcut@1.list` → `Todo@1.list` → `Smart@1.list`；
  - 快捷方式/标签刷新（`mode="sequential"`）：`Tag@1.list` → `Shortcut@1.list`；
  - 心跳（`mode="parallel"`）：`Note@3.idle`（也可独立调用）。

## 3. 产品核心功能盘点

依据群晖官方文档及本地用户指南（`Syno_UsersGuide_NAServer_7_4_chs.md`）：

- **三层组织**：书架（Stack，实为记事本的 `stack` 属性） → 记事本（Notebook，支持预设默认记事本、归档/取消归档、共享） → 便签（Note，富文本 HTML、内嵌图片/附件、版本历史、回收站）。
- **分类与检索**：标签（Tag）、智能记事本（Smart）、快捷方式/收藏夹（Shortcut）、全文搜索（FTS）。
- **待办（Todo）**：独立待办与便签内嵌待办，支持「所有任务 / 星标 / 过期 / 今日 / 未来 7 天 / 完成」筛选及到期日排序。
- **安全与协作**：单篇 AES 加密（`Note.Encrypt` + 客户端/服务端存储 OpenSSL Salted Base64 密文）、用户/群组共享与公开链接（`Shard.Link`、`Share.Priv`）、导出（`.docx`/`.zip`/邮件/打印）与导入导出包。

## 4. 34 个已发现接口与实测验证矩阵

全部接口 `path: entry.cgi`，`requestFormat: JSON`。状态说明：**抓包已验**（浏览器实操捕获请求与响应）、**只读已验**（独立 API 探测通过）、**待验证**（未在本轮实操触发）。

| 业务域 | API（省略 `SYNO.NoteStation.`） | 发现版本 | 已验证方法与版本 | 状态与要点 |
| --- | --- | --- | --- | --- |
| 基础与配置 | `Info` | v1–v3 | `get`（v1/v2/v3） | 抓包+只读已验；v2/v3 含 `allow_share`/`is_admin`/`version`，v3 另含 `search_precisely` |
| 基础与配置 | `Setting` | v1–v2 | `init`（v1）、`get`（v2） | 抓包+只读已验；`init` 会自动初始化默认记事本（`preset: true`） |
| 基础与配置 | `Setting.DSM` | v1 | `get`（v1） | 只读已验；返回 `app_portal.{alias,enable_redirect,https_port}` |
| 基础与配置 | `Setting.Global` | v1 | `get`（v1） | 只读已验（受限）；普通账号返回 `error.code: 105` |
| 基础与配置 | `Setting.Volume` | v1 | — | 待验证（`get`/`list` 返回 `103`） |
| 记事本与组织 | `Notebook` | v1–v2 | `list`/`create`/`set`/`delete`（v2） | 抓包已验；`stack` 经 `set` 写入，非独立创建接口 |
| 记事本与组织 | `Notebook.Polling` | v1 | `archive`、`archive_status`、`archive_stop`（v1） | 抓包已验；归档为异步轮询任务 |
| 记事本与组织 | `Notebook.Preset` | v1 | — | 待验证（`list`/`get` 返回 `103`） |
| 记事本与组织 | `Stack` | v1 | `delete`（v1，触发 `114`） | 抓包已验；`list` 返回 `103`，无独立列表接口 |
| 记事本与组织 | `Smart` | v1 | `list`/`create`/`delete`（v1） | 抓包已验；规则查询与 `Note@3.list/get` 的 `perm_from`+`smart_id` 配合 |
| 记事本与组织 | `Shortcut` | v1 | `list`/`set`/`delete`（v1） | 抓包已验；收藏夹置顶/取消置顶 |
| 记事本与组织 | `Tag` | v1–v2 | `list`（v1/v2） | 抓包+只读已验；标签随 `Note@3.set(tag)` 自动建立/回收 |
| 便签与检索 | `Note` | v1–v4 | `list`/`get`/`create`/`set`/`delete`/`restore`/`idle`（v3）；`download`（v3）；`list`（v1/v2/v4） | 抓包+独立 API 已验；图片/附件上传走 `Note@3.set`，二进制下载推荐 `Note@3.download` |
| 便签与检索 | `Note.Version` | v1–v2 | `list`（v2） | 抓包已验；查看指定版本正文直接复用 `Note@3.get(object_id, ver)` |
| 便签与检索 | `Note.Encrypt` | v1 | `create`（v1） | 抓包已验；传入密码与 `duration`，返回短期 `token`。`notestation.js` 源码另见 `check`（v1，源码参考、未实测，用于每 30 秒轮询校验 token） |
| 便签与检索 | `Note.Ghost` | v2–v3 | — | 待验证（`list`/`get` 返回 `103`） |
| 便签与检索 | `Note.Polling` | v1–v3 | — | 待验证（`list`/`get` 返回 `103`；`notestation.js` 源码参考见 `Note.Polling@3.set`，未实测） |
| 便签与检索 | `Note.AppLink` | v1–v2 | — | 待验证 |
| 便签与检索 | `Note.AppTask` | v2 | — | 待验证（`list`/`get` 返回 `103`） |
| 便签与检索 | `FTS` | v1 | `search`（v1） | 抓包已验；非空命中返回 `matches[]` 与 `offset` |
| 待办 | `Todo` | v1–v2 | `list`（v1/v2）、`create`/`set`（v2）、`delete`（v1） | 抓包已验；注意 `delete` 网页端使用 **v1** |
| 权限与分享 | `Share.Priv` | v1–v2 | `list`（v2） | 只读已验；返回可共享用户/群组列表 |
| 权限与分享 | `Shard.Link` | v1 | `get`（v1） | 抓包已验；注意 DSM 真实拼写为 **`Shard.Link`**（非 `Share.Link`） |
| 权限与分享 | `Permission` / `Permission.User` / `Permission.Group` / `Permission.Public` | v1 | — | 待验证（分享弹窗未改权限前仅调用 `Shard.Link@1.get`） |
| 分片与导入导出 | `Shard` | v1 | — | 待验证 |
| 分片与导入导出 | `Export.Note` / `Export.Notebook` / `Export.Word` | v1 | — | 待验证（`notestation.js` 源码参考见 `Export.Note@1.download`、`Export.Word@1.download`，参数 `task_id`+`remove: true`，未实测） |
| 分片与导入导出 | `Import.Enex` / `Import.Evernote` / `Import.Notebook` | v1 | — | 待验证 |

## 5. 分域接口细节（浏览器抓包核实）

### 5.1 初始化、信息与偏好（`Setting` / `Info`）

- `Setting@1.init`：无额外参数，首次进入时自动创建默认记事本（`preset: true`、`title: ""`，前端展示为「我的记事本」）。
- `Info@2.get`：返回 `allow_share`、`hash`、`is_admin`、`uid`、`username`、`version.{major,minor,build,hotfix}`；`Info@3.get` 另含 `search_precisely`。
- `Setting@2.get`：返回 16 项偏好键（`copy_delete_orig`、`font_size`、`inline_thumb`、`pointer_color`、`search_attachment`、`slide_theme`、`spell_check`、`todo_due_date_day`、`todo_export_info`、`todo_priority`、`todo_purge`、`todo_reminder_offset`、`todo_reminder_predefined`、`todo_reminder_unit`、`todo_reminder_value`、`todo_show_badge`）。

### 5.2 记事本、书架与异步归档（`Notebook` / `Stack` / `Notebook.Polling`）

| API · method | 请求参数 | 响应结构 |
| --- | --- | --- |
| `Notebook@2.list` | 无（只读探测亦兼容 `offset`/`limit`/`archive`/`type`） | `{notebooks: [...], offset, total}`；**`total == 0` 时省略 `notebooks`**。单条字段：`acl`、`archive`、`category: "notebook"`、`ctime`、`individual_shared`、`items`（便签 ID 字符串数组）、`link_id`、`mtime`、`object_id`、`owner`、`perm`、`preset`、`stack`、`title`、`ver` |
| `Notebook@2.create` | `title`、`commit_msg`（`{"device":"desktop"}`） | `{ctime, object_id, version}` |
| `Notebook@2.set` | 重命名：`object_id`、`title`、`commit_msg`；加入书架：`object_id`、`stack`、`commit_msg` | `{data: [{ctime, mtime, object_id, version}]}` |
| `Notebook@2.delete` | `object_id`、`recursive`（普通记事本传 `false`，归档记事本抓包传 `true`） | 成功（无 `data`） |
| `Stack@1.delete` | `stack_id`（格式 `"<StackName>#<owner_id>"`） | 实测对拆开操作返回 `error: {code: 114, errors: {synodrive: 0}}`（前端弹出「无法执行此操作，请稍后再试」），待后续确认触发条件 |
| `Notebook.Polling@1.archive` | `object_id`、`enable`（`true` 归档；网页端「取消存档」位于「压缩记事本」分组下） | `{task_id}` |
| `Notebook.Polling@1.archive_status` | `task_id` | `{finish: boolean, object_id: ["<id>"]}`（轮询直至 `finish: true`） |
| `Notebook.Polling@1.archive_stop` | `task_id` | 成功（无 `data`） |

### 5.3 便签 CRUD、上传与 `/ns/dv/` 媒体/附件下载（`Note`）

| API · method | 请求参数 | 响应结构 |
| --- | --- | --- |
| `Note@3.list` | `filter`、`field`（通常 `{"link_id":true,"commit_msg":true}`，智能记事本为 `{}`）、`offset`、`limit`、`sort_by`（`"mtime"`/`"title"`）、`sort_direction`（`"desc"`）；智能记事本另传 `perm_from: "\"smart\""` 与 `smart_id` | `{notes: [...], offset, total}`；**`total == 0` 时省略 `notes`**。单条含 `acl`、`archive`、`brief`、`category: "note"`、`commit_msg`（`{device}`）、`ctime`、`encrypt`、`link_id`（按 `field`）、`mtime`、`object_id`、`owner`、`parent_id`、`perm`、`recycle`、`thumb`、`title`、`ver` |
| `Note@3.get` | 普通：`object_id`；历史版本：`object_id`+`ver`；智能记事本：`object_id`+`perm_from`+`smart_id` | 单条对象，另含 `attachment`（对象映射，见下）、`content`（HTML 或密文）、`individual_joined`、`individual_shared`、`latitude`、`longitude`、`location`、`old_parent_id`、`source_url`、`tag`（字符串数组） |
| `Note@3.create` | `commit_msg`、`title`、`parent_id`、`encrypt`（`"false"`/`"true"`）；加密创建时另带 `content` | 新建便签元信息（随后网页端紧跟 `Note.Encrypt@1.create`） |
| `Note@3.set`（表单） | 均带 `commit_msg`、`object_id`、`ver`、`check_conflict`（`true`）；按变更分别携带：`title`、`content`+`brief`、`tag`（JSON 字符串数组）、`parent_id`（移动记事本） | `{data: ...}` |
| `Note@3.set`（上传） | URL query 含 `api=SYNO.NoteStation.Note&method=set&version=3&_sid=<sid>`（**`_sid` 禁放 `FormData` 正文**），Body 为 `multipart/form-data`（具体字段契约见下文） | MIME 为 `text/plain; charset="UTF-8"`，内容为 JSON `{data: ..., success: true}` |
| `Note@3.download` | `object_id`、`format: "\"raw\""`、`file_id: "\"<file_key>\""`、可选 `ver`、`filename`、`thumb: "true"`、`perm_from`、`smart_id` | 二进制流（`Content-Type: image/png` / `text/plain` 等，带 `Content-Disposition`） |
| `Note@3.delete` | `object_id`（JSON ID 数组）、`recycle`（**`true` = 移入回收站，`false` = 永久删除**） | `{}`（`success: true`） |
| `Note@3.restore` | `object_id`（JSON ID 数组） | `{}`（`success: true`） |
| `Note@3.idle` | 无额外参数（可单独调用或经 `SYNO.Entry.Request` `mode=parallel` 批量调用） | 心跳成功 |

**独立 `multipart/form-data` 上传契约（已补测 + `notestation.js` 核实）**：

- 请求地址：`POST /webapi/entry.cgi?api=SYNO.NoteStation.Note&method=set&version=3&_sid=<sid>`（无需 `X-SYNO-TOKEN` 或 Cookie；`_sid` 放入 `FormData` 正文会导致 `105`）。
- 二进制文件分部：每个待上传本地文件使用唯一字段名（如 `file_img`、`file_txt`），携带文件字节与原始文件名。
- `attachment` 表单字段（JSON 字符串数组）：
  - 新增内嵌图片：`[{"action":"create","format":"raw","name":"file_img","rotate":true,"ref":"<base64(ts+filename)>"}]`
  - 新增普通附件：`[{"action":"create","format":"raw","name":"file_txt","rotate":true}]`
  - （源码参考、未实测）从 URL / NAS 路径添加：`{"action":"create","format":"url|ds","name":"<orig_name>","source":"<source>","rotate":true}`
  - 删除附件（**已实测 `_sid`-only 普通表单 POST 可通过**）：`[{"action":"delete","file_id":"<file_key>"}]`
- 同步携带 JSON 编码元数据字段：`object_id`、`ver`、`commit_msg`（`{"device":"desktop"}`）、`check_conflict`（`"true"`）。
- 实测结果：上传 70B `probe.png` + 34B `probe.txt` 返回 HTTP `200`（`Content-Type: text/plain; charset="UTF-8"`，`success: true`），回读 `Note@3.get` 确认 2 项均落入 `attachment`（`size` 为 `70`/`34`，`type` 为 `image`/`binary`，图片含 `ref`）。

**已抓包 `Note@3.list` 的 `filter` 组合**：

- 全部便签：`{"recycle":false,"owner":<owner_id>,"archive":false}`
- 指定记事本：`{"parent_id":"<nb_id>","recycle":false,"owner":<owner_id>,"archive":false}`
- 归档记事本内便签：`{"parent_id":"<nb_id>","recycle":false,"owner":<owner_id>,"archive":true}`
- 回收站：`{"recycle":true,"owner":<owner_id>,"archive":false}`
- 智能记事本：`{"recycle":false,"owner":<owner_id>}`（另配 `perm_from: "\"smart\""`、`smart_id`）
- 启动首屏速览：`{"fast_result":true}`

**`attachment` 对象、二进制下载矩阵与 `/ns/dv/<link_id>` 路径纠偏（已补测验证）**：

> **重要纠偏**：`/ns/dv/` URL 的第一段路径参数必须是 **`<link_id>`**，而非 `<object_id>`；传入 `<object_id>` 在全部 4 种认证模式下均返回 HTTP `403`。

- `Note@3.get` 的 `attachment` 为以 `<file_key>` 为键的映射对象，存在两种结构：
  - **普通附件（`type: "binary"`）**：`{md5, name, size, type}`
  - **图片附件（`type: "image"`）**：`{ext, height, md5, name, ref, rotate, size, source, type, width}`（`Note.thumb` 另含 `thumb_source`）
- **内嵌图片 `<img>` 属性**：`class="syno-notestation-image-object"`、`ref="<base64(ts+filename)>"`、`adjust="true"`、`border="0"`、`src="/<portal-alias>/ns/dv/<link_id>/<ver>/<file_key>/<filename>?SynoToken=<token>&tid=<tid>&thumb=true"`（加密便签在源码中附加 `?token="<encrypt_token>"`）。
- **二进制下载兼容矩阵**（实测对象：34B `probe.txt` 逐字节比对 + 70B `probe.png` PNG 魔数校验 + `thumb=true`）：

| 路径与方法 | 认证方式 | `probe.txt` | `probe.png` / `thumb=true` | 推荐度与说明 |
| --- | --- | --- | --- | --- |
| **POST `/webapi/entry.cgi`（`SYNO.NoteStation.Note@3.download`）** | 表单正文 `_sid`（无 Cookie / 无 `SynoToken`） | **200 / 34B 一致**（`text/plain`） | **200 / 70B PNG**（`image/png`） | **强烈推荐**：`_sid` 不进 URL，原生端与 Web 端（经 `proxy.js` 原样流式转发）完全一致 |
| GET `/webapi/entry.cgi`（`SYNO.NoteStation.Note@3.download`） | `?_sid=`（及 `X-SYNO-TOKEN` 或 `Cookie: id=<sid>`） | **200 / 34B 一致** | **200 / 70B PNG**（带或不带 `ver`、`thumb=true` 均成功） | 可选；`notestation.js` 源码中列表封面图亦复用此方法（`file_id:"thumb"`、`md5`、`filename:"thumb.png"`，未实测） |
| GET `/<portal-alias>/ns/dv/<link_id>/<ver>/<file_key>/<filename>` | `?_sid=` / `?_sid=&SynoToken=` / `Cookie` / `Cookie+?SynoToken=` | **200 / 34B 一致**（全部 4 种） | **200 / 70B PNG**（全部 4 种，含 `thumb=true`） | 备选；不需要 `tid` |
| GET `/ns/dv/<link_id>/<ver>/<file_key>/<filename>`（无门户别名） | 全部 4 种同上 | **200 / 34B 一致**（全部 4 种） | **200 / 70B PNG**（全部 4 种，含 `thumb=true`） | 备选；不需要 `<portal-alias>` 或 `tid` |
| GET `/<portal-alias>/ns/dv/<object_id>/<ver>/<file_key>/<filename>` | 全部 4 种同上 | **403 拒绝** | **403 拒绝** | 错误路径参数（误用 `object_id` 而非 `link_id`） |

**`_sid`-only 写操作补测汇总（22/22 通过，无 `X-SYNO-TOKEN`、无 Cookie）**：

| 模块 | 已验证操作 | 结果 |
| --- | --- | --- |
| `Notebook@2` | `create`、`set`（重命名 / 设置 `stack` / 清空 `stack`）、`delete` | 全部 HTTP `200` / `success: true` |
| `Note@3` | `create`、`set`（`title` / `content+brief` / `tag` / `parent_id` 往返移动 / `attachment` JSON 删除）、`delete`（`recycle=true` 与 `false`）、`restore`、`set`（`FormData` 上传，`_sid` 在 query） | 全部 HTTP `200` / `success: true` |
| `Shortcut@1` | `set`、`delete` | 全部 HTTP `200` / `success: true` |
| `Smart@1` | `create`、`delete` | 全部 HTTP `200` / `success: true` |
| `Todo` | `Todo@2.create`、`Todo@2.set`（`star` / `done`）、`Todo@1.delete` | 全部 HTTP `200` / `success: true` |

### 5.4 版本历史（`Note.Version`）

- `Note.Version@2.list`：`object_id`、`limit`（实测 `"100"`）、`filter`（`{"listable":true}`）。
- 响应：`{count, offset, total, versions: [{author, commit_msg: {device, listable}, id, last_version: ["<prev_ver>"], mtime, version}]}`。
- 网页端点击历史版本行时**未调用独立的 `Version.get`**，而是直接调用 `Note@3.get(object_id, ver)` 拉取对应历史快照。

### 5.5 快捷方式、智能记事本、标签与全文搜索

| API · method | 请求参数 | 响应结构 |
| --- | --- | --- |
| `Shortcut@1.list` | 无 | `{offset, total, shortcuts: [{acl, category: "note", id, items: null, owner, title}]}`（空时省略 `shortcuts`） |
| `Shortcut@1.set` | `object_id`（JSON ID 数组） | 成功（无 `data`） |
| `Shortcut@1.delete` | `object_id`（JSON ID 数组） | 成功（无 `data`） |
| `Tag@1.list` | 无（只读探测亦兼容 `offset`/`limit`） | `{offset, total, tags: [{category: "tag", items: ["<note_id>"], tag_id, title}]}`（空时省略 `tags`） |
| `Smart@1.list` | 无 | `{offset, total, smarts: [{acl, category: "smart", ctime, link_id, mtime, object_id, owner, perm: "owner", title}]}`（空时省略 `smarts`） |
| `Smart@1.create` | `title`、`query`（如 `{"keyword":"..."}`）、`commit_msg` | `{link_id, object_id}` |
| `Smart@1.delete` | `object_id`（JSON ID 数组） | 成功 |
| `FTS@1.search` | `offset`、`limit`、`sort_by`（`"mtime"`）、`sort_direction`（`"desc"`）、`keyword`（短语搜索时为双重 JSON 引号字符串） | `{matches: [...], offset}`（无命中保留空数组 `[]`）。单条命中含 `archive`、`brief`、`ctime`、`encrypt`、`mtime`、`object_id`、`owner`、`parent_id`、`perm`、`tag`、`thumb`、`title`、`ver` |

### 5.6 加密便签（`Note.Encrypt`）

- 网页端创建加密便签顺序：`Note@3.create(encrypt="true", content=..., ...)` → `Note.Encrypt@1.create(object_id, password, duration="120")`。
- `Note.Encrypt@1.create` 返回 `{token: "<session_encrypt_token>"}`（文档不记录真实值）。
- `Note@3.get` 读取加密便签时返回 `encrypt: true`、`brief: ""`、`content` 为 OpenSSL CryptoJS Salted Base64 密文（以 `U2FsdGVkX1` 开头，不含明文）。
- 客户端安全要求：绝不落盘明文正文、解锁密码或加密 `token`；仅在内存按需解密，退出/切账号/后台超时立即清理。

### 5.7 待办（`Todo`）

- `Todo@2.list`：
  - 请求：`field`（`{"items":true}`）、可选 `filter`、`offset`、`limit`、`sort_by`（`"due_date"`）、`sort_direction`（`"asc"`）。
  - 已抓包 `filter`：便签内嵌待办 `{"note_id":["<note_id>"]}`；未完成 `{"done":false}`；星标 `{"done":false,"star":true}`；过期/今日/未来 7 天均使用 `{"done":false,"due_date_end":<unix_ts_sec>}`。
  - 响应：`{count, offset, total, todos: [{comment, done, due_date, items, note_id, note_parent_id, note_title, object_id, parent_id, priority, reminder_offset, star, title}]}`（空时省略 `todos`）。
- `Todo@2.create`：`title`；返回新建待办对象（`comment`、`done`、`due_date`、`note_id`、`object_id`、`parent_id`、`priority`、`reminder_offset`、`star`、`title`）。
- `Todo@2.set`：`object_id`（JSON ID 数组）+ `star`（布尔）或 `done`（布尔）；返回 `{data: [{object_id}]}`。
- `Todo@1.delete`（**网页端实测为 v1**）：`object_id`（JSON ID 数组）；返回 `{}`。

### 5.8 分享只读查看（`Shard.Link`）

- 打开便签「分享」弹窗（未修改、取消关闭）时触发：`Note@3.get(object_id)` + **`SYNO.NoteStation.Shard.Link@1.get`**（参数 `object_id`、`mode: "\"public\""`）。
- 实测返回 `{mode: "external", url: "<redacted-share-url>"}`；**注意接口拼写为 `Shard.Link` 而非 `Share.Link`**，且在弹窗未启用公开共享时 `url` 也非空，客户端切勿仅凭 `url.isNotEmpty` 判定公开共享已开启。

## 6. 实测错误码汇总

| 触发场景 | `error.code` | 附加字段 | 说明 |
| --- | --- | --- | --- |
| `Stack` / `Notebook.Preset` / `Note.Ghost` / `Note.Polling` / `Note.AppTask` / `Permission` / `Permission.Public` / `Setting.Volume` 调用 `list`/`get` | `103` | — | 方法名不存在，非 `list`/`get` |
| `Setting.Global · get`（普通账号） | `105` | — | 无管理员权限 |
| `Note@3.set`（`FormData` 上传时 `_sid` 放在正文） | `105` | `errors: {synodrive: 0}` | `_sid` 必须放在 URL query 中 |
| `/ns/dv/<object_id>/...`（误传 `object_id`） | HTTP `403` | — | 路径第一段必须使用 `link_id` |
| `Note@3.download`（不存在 `object_id`） | HTTP `404` | — | 返回 HTML 404 页，非 JSON 错误体 |
| `Stack@1.delete`（拆开书架） | `114` | `errors: {synodrive: 0}` | 网页端弹出「无法执行此操作，请稍后再试」 |
| `Note.Version@2.list`（无效 `object_id`） | `117` | `errors: {synodrive: -1}` | 参数/对象无效 |
| `Note@4.get`（不存在 `object_id`） | `1033` | `errors: {synodrive: 1008}` | 底层 `synodrive` 对象不存在 |
| `SYNO.API.Auth · login`（自定义未注册 `session` 名） | `402` | — | 须使用 `session=webui` 等已注册会话名 |

## 7. 合成脱敏样本（供离线 Flutter TDD）

```json
{
  "note_get_sample": {
    "success": true,
    "data": {
      "acl": {},
      "archive": false,
      "attachment": {
        "att_key_txt": { "md5": "00000000000000000000000000000000", "name": "sample.txt", "size": 34, "type": "binary" },
        "att_key_img": { "ext": "png", "height": 1, "md5": "11111111111111111111111111111111", "name": "sample.png", "ref": "SAMPLE_REF_BASE64", "rotate": 0, "size": 70, "source": "", "type": "image", "width": 1 }
      },
      "brief": "Sample note preview text",
      "category": "note",
      "commit_msg": { "device": "desktop" },
      "content": "<p>Sample text <img class=\"syno-notestation-image-object\" src=\"/<portal-alias>/ns/dv/SAMPLE_LINK_ID/SAMPLE_VER/att_key_img/sample.png?SynoToken=SAMPLE_TOKEN&amp;tid=SAMPLE_TID&amp;thumb=true\" ref=\"SAMPLE_REF_BASE64\" adjust=\"true\" border=\"0\" /></p>",
      "ctime": 1798730000,
      "encrypt": false,
      "individual_joined": false,
      "individual_shared": false,
      "latitude": 0,
      "link_id": "SAMPLE_LINK_ID",
      "location": "",
      "longitude": 0,
      "mtime": 1798730100,
      "object_id": "SAMPLE_NOTE_ID",
      "old_parent_id": "",
      "owner": "SAMPLE_OWNER",
      "parent_id": "SAMPLE_NB_ID",
      "perm": "owner",
      "recycle": false,
      "source_url": "",
      "tag": ["sample-tag"],
      "thumb": {},
      "title": "Sample Note",
      "ver": "SAMPLE_VER_SHA1"
    }
  },
  "todo_list_sample": {
    "success": true,
    "data": {
      "count": 1,
      "offset": 0,
      "total": 1,
      "todos": [
        {
          "comment": "",
          "done": false,
          "due_date": 0,
          "items": [],
          "note_id": "",
          "note_parent_id": "",
          "note_title": "",
          "object_id": "SAMPLE_TODO_ID",
          "parent_id": "",
          "priority": 0,
          "reminder_offset": 0,
          "star": true,
          "title": "Sample Task"
        }
      ]
    }
  },
  "fts_search_sample": {
    "success": true,
    "data": {
      "offset": 0,
      "matches": [
        {
          "archive": false,
          "brief": "Sample note preview text",
          "ctime": 1798730000,
          "encrypt": false,
          "mtime": 1798730100,
          "object_id": "SAMPLE_NOTE_ID",
          "owner": "SAMPLE_OWNER",
          "parent_id": "SAMPLE_NB_ID",
          "perm": "owner",
          "tag": ["sample-tag"],
          "thumb": {},
          "title": "Sample Note",
          "ver": "SAMPLE_VER_SHA1"
        }
      ]
    }
  },
  "version_list_sample": {
    "success": true,
    "data": {
      "count": 1,
      "offset": 0,
      "total": 1,
      "versions": [
        {
          "author": "sample-user",
          "commit_msg": { "device": "desktop", "listable": true },
          "id": 1,
          "last_version": ["SAMPLE_PREV_VER_SHA1"],
          "mtime": 1798730100,
          "version": "SAMPLE_VER_SHA1"
        }
      ]
    }
  }
}
```

## 8. 仍待验证边界与开发就绪结论

### 仍待验证边界

1. **跨账号共享与权限写接口**：`Permission.*`、`Shard`、公开链接开关/撤权、`Export.*`（源码见 `Export.Note@1.download` / `Export.Word@1.download`）、`Import.*` 与 `Note.Encrypt` 解密/改密流程（源码另见 `check` v1）均未在本轮实测。
2. **标签独立过滤请求**：点击左侧标签树节点未触发新的 `Note@3.list`（前端可能本地索引筛选或基于启动全量 `Tag@1.list` 的 `items[]` ID 列表匹配），实现时应以 `Tag@1.list` 返回的 `items[]` 作为权威映射。
3. **加密格式跨端兼容性**：确认 CryptoJS AES 密钥派生参数（salt / passphrase / 迭代方式）及与 Synology 官方移动端的一致性后，再决定是否在 Flutter 端支持解密查看。
4. **`Stack@1.delete` 的 `114` 错误** 与 **归档/取消归档 `enable=false`**：需在多记事本书架及大体积归档场景复核。
5. **`Note@3.download` 列表封面图参数**：`file_id: "thumb"` + `md5` + `filename: "thumb.png"` 仅在 `notestation.js` 源码中确认，未在实测样本上校验。
6. **多账号撤权与多平台验收**：真实多账号撤权行为、Android/iOS/Web 安全 HTML 渲染、深浅主题与窄屏布局均待实现与验收（注：`proxy.js` 已通过 `proxyRes.pipe(res)` 原样流式转发二进制响应，但仍需在 Flutter Web 端实际联调确认）。

### 开发就绪结论与 MySynology P1 接入建议

- **开发就绪结论**：**P1 完整只读版（含内嵌图片与附件下载）和 P2 写能力（文本/结构/待办/图片与附件上传）现已全部满足开发条件**，无需修改现有 `SYNO.API.Auth`（`session=webui`、`format=sid`）登录协议；媒体拉取推荐统一走 `POST /webapi/entry.cgi` `SYNO.NoteStation.Note@3.download`（`_sid` 放表单正文，不进 URL）。
- **传输与会话**：在 [synology_api.dart](../../lib/core/api/synology_api.dart) 增加 `noteStation(server, sid)` 工厂，复用 `managementCapability`（强制 `entry.cgi`、禁重定向、请求取消、`106`/`107`/`119` 会话过期处理），并以 `Note@3.download` 实现同源鉴权二进制拉取（禁用外链直连，兼容 `text/plain` JSON 上传响应）。
- **核心与状态**：新增 `lib/core/notes/`（Models / Repository / Cubit），严格处理空数组缺省、`total > 0` 异常校验、加密便签密文隔离与撤权/切账号清空。
- **P1 只读核心版建议范围**（确认后再启动开发）：
  1. 记事本 / 书架（按 `Notebook.stack` 分组）/ 全部便签 / 标签（按 `Tag.items`）/ 智能记事本 / 回收站 / 收藏夹只读浏览；
  2. `FTS@1.search` 全文搜索；
  3. 安全 HTML 正文阅读（净化防 XSS、禁任意外链）、`Note@3.download` 内嵌图片同源加载与附件列表/下载预览；
  4. 版本历史只读列表与快照查看（复用 `Note@3.get(object_id, ver)`）；
  5. 加密便签锁态提示（P1 不做解密、不缓存密码）；
  6. 待办列表只读浏览（全部 / 星标 / 今日 / 近 7 天 / 过期 / 完成）；
  7. 写操作（新建/编辑/移动/删除/归档/待办勾选/上传）按 P2/P3 分批推进，默认编译开关关闭。
