# Video Station 客户端接口与联调记录

2026-12-28 · MySynology · 适用于本次开发 NAS 暴露的接口版本

本记录按真实 DSM 会话整理。它补充了仓库里的[视频信息插件指南](Synology_Video_Station_API_enu.md)。接口名称参考[社区客户端方法清单](https://github.com/kwent/syno/wiki/Video-Station-API)，参数与结论以本机实测为准。其他 NAS 必须重新发现能力。用户名、主机、会话、媒体路径、标题和流标识均不入库。

- [客户端](../../lib/core/cinema/video_station.dart)通过 `SynologyApi.videoStation(server, sid)` 创建，生命周期跟随当前 DSM 账号与会话。
- [模拟测试](../../test/video_station_test.dart)覆盖版本、路径、分页、权限错误、异常清理。[真实联调](../../test/core/api/video_station_live_test.dart)另行开启。
- 该层提供读取、原画播放会话的建立和释放。现有 File Station 共享媒体库保持独立。App 页面切换数据源、服务端进度写入和转码不属于本次已验证范围。

## 1. 请求约定

1. 复用登录模块取得的 webui 会话。File Station 的管理员标记只用于共享配置管理，不决定 Video Station 权限。
2. GET `/webapi/query.cgi`，传 `api=SYNO.API.Info`、`method=query`、`version=1`、`query` 为逗号分隔的完整接口名。按需查询下表服务，避免依赖全量枚举。每个客户端共享一次发现请求。检查服务路径与版本区间，只有支持表中版本且路径匹配时才使用。
3. 表中 API 名统一加 `SYNO.VideoStation.` 前缀，路径加 `/webapi/VideoStation/` 前缀。每次传 `api`、`method`、`version` 与当前会话的 `_sid`。除标注 GET 的资源外，使用 POST 表单 `application/x-www-form-urlencoded`。数组参数传 JSON 字符串，交给 Dio 编码一次。
4. 普通响应检查 `success`，成功读取 `data`，失败读取 `error.code`。HTTP 200 也可能是错误。音轨和字幕的返回结构不同。二进制请求禁跟随重定向，需识别 JSON 错误。不要打印完整请求、响应、异常 URL 或持久化播放地址。Web 通过项目代理访问，真机验证在 VM 上运行。
5. 退出登录或切换账号时先结束播放器、关闭流并丢弃客户端。遇到 106、107、119 时，由现有登录层处理失效会话，重新发现并开流。不要把旧会话 URL 传给新账号。

## 2. 片库、列表与详情

| API | 版本和路径 | method 与业务参数 | data 中的结果 |
| --- | --- | --- | --- |
| Info | 1 · info.cgi | getinfo，无额外参数 | privilege、version_string、support_remux、support_transcode 等。能力声明不代表当前视频可转码 |
| Library | 2 · library.cgi | list，offset、limit | libraries，每项含 id、title、type、visible、is_public |
| Movie | 4 · movie.cgi | list、search、getinfo，见下 | movies |
| TVShow | 3 · tvshow.cgi | list、search、getinfo | tvshows，additional.total_seasons |
| HomeVideo | 4 · homevideo.cgi | list、search、getinfo | videos，可含 record_date |
| TVRecording | 3 · tvrecord.cgi | list | recordings，实测空库，未验证条目和播放 |
| TVShowEpisode | 4 · tvshow_episode.cgi | list 传 tvshow_id 和 additional，getinfo 用单集 ID 数组 | episodes，含 tvshow_id、season、episode |
| Video | 3 · video.cgi | getinfo，id 为单个文件 ID，additional 为 `["file"]` | filevideos[0].additional.file[0]，可能没有 id，沿用请求文件 ID |

**库的唯一标识为 (type, id)**。本次可见 7 个库却只有 4 个不同数字 ID。movie、tvshow、home_video、tv_record 的默认库会共用 ID。只展示 visible 为 true 的库。is_public 不能代替当前会话的文件访问检查。

| 操作 | 参数示例（示意数字） | 注意事项 |
| --- | --- | --- |
| 列表 | `library_id=2&offset=0&limit=40&additional=["file"]` | 按库类型选 API，核对每一项的 library_id。列表返回的 offset 通常是本页起点 |
| 搜索 | `title=示例&offset=0&limit=40` | 用 search。list 上的 title 被忽略。搜索结果可能无 library_id，按类型、条目 ID 请求详情再归库。ID 可能是十进制字符串 |
| 详情 | `id=[42]&additional=["file"]` | 即便只查一项也传数字数组。Movie.getinfo 传单个数字实测返回 101。校验响应 ID |
| 选集 | `tvshow_id=42&additional=["file"]` | 用剧 ID。实测即使 limit=1 也返回全部 76 集，没有 offset。按 season、episode 数值排序，选择单集后用其自己的 id 查详情 |

分页客户端默认 40 条，限制 1～200 条。下一页以本次请求 offset 加实际条数计算，与 total 比较。search 实测 offset=0 命中 1 条时服务端返回 offset=1。若响应没有进展却声称仍有数据，应停止并报错。空搜索结果不等于请求失败。

**从条目到文件**。电影、单集或家庭视频详情中，additional.file 是数组。存在多个文件时保留各版本。用所选文件的 id 查询音轨、字幕和开流，不能使用片库 ID 或条目 ID。常见字段含 resolutionx、resolutiony、container_type、video_codec、audio_codec、filesize、duration、position、watched_ratio。实测 duration 可以是字符串，position 是整数。未校准时间单位前，不直接写入以毫秒为单位的本机进度。path 和 sharepath 仅为服务端数据，不拼接为播放地址。

## 3. 海报、音轨和字幕

| API | 版本和路径 | 方法及参数 | 校验与降级 |
| --- | --- | --- | --- |
| Poster | 3 · poster.cgi | GET getimage，id 为条目 ID，type 为 movie、tvshow 或 home_video | 实测 PNG，电影与剧集样本 120×180，家庭视频 180×120。客户端限 8 MiB。单集复用剧海报 |
| AudioTrack | 1 · audiotrack.cgi | POST list，id 为文件 ID | data.trackinfo 数组，含 id、track、streamid、language、codec、channel、is_default。播放器轨道 ID 需独立匹配 |
| Subtitle | 4 · subtitle.cgi | POST list，id 为文件 ID | data 本身为数组，含 id、embedded、format、lang、title、need_preview。空数组表示无可列出的字幕 |
| Subtitle | 4 · subtitle.cgi | GET get，id 为文件 ID，subtitle_id 为上一步的轨道 ID | text/plain，实测内嵌字幕返回可解析的时间轴文本。仅传轨道 ID 返回 101。客户端限 2 MiB，沿用 cinemaCaptions 解析 UTF-8 SRT/VTT |

**海报内容复核**。本次 3 部电影和 6 部电视剧返回的 PNG 逐字节相同，均为 1464 字节，解码后是深色背景中央的播放三角形，与官方客户端截图一致。该样本验证了图片传输，未验证真实封面。不能仅凭文件大小识别其他版本的占位图，也不能由此推断简介与背景图一定缺失。

## 4. 原画串流与拖动

Streaming v3 使用 `vtestreaming.cgi`。每次播放独立建立会话，结束、失败、取消时均释放。下表中 id 的含义随步骤变化。

| 步骤 | 请求 | 结果 |
| --- | --- | --- |
| 1 | POST open，id 为文件 ID，format=raw，accept_format=raw | data.format 应为 raw，data.stream_id 仅保留在内存 |
| 2 | GET stream，id 为上一步 stream_id，format=raw | 不带 Range 时实测 200。带 Range 时检查 206、Content-Range 和实际字节数 |
| 3 | POST close，id 为同一 stream_id，format=raw | success=true。客户端对同一播放会话只关闭一次 |

直接用文件 ID 调 stream 曾得到 HTTP 502。改用 open 返回的流标识后，电影、剧集和家庭视频样本均能完成分段读取。这不能说明先前 File Station.Download 的 502 已修复，两个入口相互独立。

以下示例省略 UI 生命周期。play 必须在播放真正结束后才返回。移动端播放器仅接收回环地址和临时请求头。

```dart
final session = await station.open(fileId);
try {
  final source = await StreamSource.open(session.url);
  try {
    await play(source.uri, source.headers);
  } finally {
    await source.close();
  }
} finally {
  await session.close();
}
```

## 5. 已知异常与未验证项

| 观察 | 处理 |
| --- | --- |
| 电影与单集能获取 position 和 watched_ratio，WatchStatus v1 getinfo 在样本上返回空数据 | 读取文件详情字段。本次不写入、重置或模拟用户观看记录 |
| Backdrop v1 get 返回 HTTP 404，getimage 返回 103 | 未验证可用背景图，使用海报或本地渐变。不要将 404 解释为整个套件不可用 |
| Metadata.list 返回 101，样本未返回完整演员和简介 | 展示真实标题、评分及已有字段，不生成缺失数据 |
| 部分家庭视频已列出，Video.getinfo 返回 424，AudioTrack.list 返回 423，Streaming.open 返回 421 | 仅记录本次组合现象，不能推断精确原因。提示该文件无法打开，保留其他条目。另一条家庭视频已成功。不要自动改播另一部影片 |
| File Station 对部分路径返回条目级 407 | 不能用 File Station 的权限判断 Video Station 原生串流结果。每个服务使用当前用户会话并遵守各自权限 |
| 电视录制列表为空 | 只验证了列表请求。未实测录制详情、搜索或播放 |

## 6. 复现与验收

```sh
flutter test --no-pub test/video_station_test.dart
flutter test --no-pub --dart-define=RUN_VIDEO_STATION=true -r expanded test/core/api/video_station_live_test.dart
```

仅第二条显式开启本地 VM 联调，运行时读取项目根目录受 Git 忽略的 .env。需要 HTTPS，以及可读的电影、剧集和家庭视频样本。不要用开启写操作的其他 NAS 测试代替。联调会登录、读取、开流、关流和注销，不修改片库和媒体。测试只打印阶段、数量及错误码。

本次检查了 7 个可见库、电影 2 条音轨、剧集 76 集、单集 1 条音轨和 2 条字幕，首条字幕通过播放器解析。家庭视频首条文件查询失败后，测试单独验收末条样本。三类可读样本均经过本地回环转发校验文件头、`bytes=0-1023`、`bytes=65536-66559`、每段 1024 字节及关流。验证的是媒体传输，不包含手机首帧解码、长时间播放、实际切轨或跨设备进度同步。

## 2026-12-29 只读复核

本次开发账号可见 7 个库。Library.list 使用 title、type、id 和 visible，不能用 name 或仅以数字 ID 建索引。每类选首个非空库的首条，电视剧取首集。下表只描述样本，未证明其他片库一定缺失资料。

| 查询范围 | 有效字段 | 空值或缺键 |
| --- | --- | --- |
| Movie、TVShow、TVShowEpisode 的 list 与 getinfo | title、original_available，后者实测为四位年份字符串。电影与单集另有 rating | 无独立 year、summary、description、plot、actor、director、backdrop。电影与单集 tagline 为空，单集 additional.tvshow_summary 为空 |
| HomeVideo 的 list 与 getinfo | title、record_date 键，记录日期不当作上映年份 | 未返回 original_available |
| Video.getinfo 的文件数据 | resolutionx、resolutiony、duration、filesize、编码和容器 | 未返回上述影片简介、年份、演职人员及背景资料 |

对电影、电视剧、单集 getinfo 的 additional 另试 ["file","summary","actor","director","extra","genre","backdrop"]，调用成功但没有补齐上述资料。未确认服务端是否识别这些扩展项，正式请求继续使用 ["file"]。背景图获取条件仍未确认。年份仅解析有效四位数或有效日期，缺失时隐藏。

家庭视频首条再次出现 Video.getinfo 424、AudioTrack.list 423、Streaming.open 421。上轮 File Station 407 为独立观察，本轮未重试文件访问。末条可读，电影、单集、末条家庭视频均通过两段 Range 与关流检查。仅测试程序选取对照样本，产品不得自动改播。未能确定文件缺失、权限或索引状态中的具体原因。

联调脚本仅输出阶段、计数、错误码和白名单字段状态（缺键、空值、类型、日期格式），不输出各字段实际内容。

**占位图识别**。2026-12-29 复测的 9 张已知默认 PNG 均为 1464 字节、120 × 180。对每个字节执行 `sum = (sum * 31 + byte) & 0xffffffff`，初值为 0，结果为 3951845181。客户端联合检查长度、尺寸特征和该内容校验值，仅用于过滤已知占位图。家庭视频对照样本不匹配，不能据此断言是有效封面。图片不可用或解码失败时显示文字封面。

### 2026-12-29 搜索、选集与播放器接入

- 搜索页停输 300 毫秒后请求可见库对应的 Movie、TVShow、HomeVideo，按类型每页 12 条。TVRecording 不发送搜索。使用原始大小写、移除首尾空格，按返回游标续取。列表 ID 归一为整数。缺 library_id 时顺序调用同类型 getinfo 再匹配当前可见库，越权条目丢弃。某一类型失败单独重试，切换关键词、清空或刷新授权后丢弃旧结果。
- TVShow 详情查整剧一次，按 season 分组。0 作为特别篇，无季号时单列。播放下一集时校验 tvshow_id 和 library_id，再检查目标文件归属。多个版本交给用户选择，打开失败不会改播其他文件。
- 播放器初始化后按文件 ID 调 Subtitle.list，仅在用户点选时调 Subtitle.get。显示语言、标题和格式中可用的值。字幕请求带本地序号，切换、关闭或播放器销毁后旧响应失效。下载或解析失败保持视频播放。AudioTrack.list 用于确认 NAS 元数据，实际音轨选择调用 video_player 的 getAudioTracks 和 selectAudioTrack，使用播放器返回的 ID。
- 真实 NAS 的搜索、选集、轨道与字幕文本验证见上文。本轮自动化使用模拟响应验证搜索乱序、选季保留、字幕取消和播放器选轨，不代表真实手机已验证全部编码和字幕格式。

本轮只读联调发现 7 个库。电影、电视剧、家庭视频分别核对搜索首条的类型和库归属，电视剧取得 76 集。播放器通过 Cubit 列出两条字幕并解析首条。三类可读样本均完成两段 Range 读取与关流。部分家庭视频仍返回 Video.getinfo 424、AudioTrack.list 423、Streaming.open 421，另取可读样本仅用于测试。未写入观看记录。

### 本机续播索引（+12 之后）

发现媒体库和退出播放后，先排除进度为零、时长无效或已播放至少 99% 的记录，再取当前服务器与账号最近 12 条 Video Station 文件进度，按条目类型和 ID 顺序调用详情接口。复核可见库、条目 ID、文件 ID、大小与时长，单项失败跳过，过期请求丢弃。每部剧只考虑最近匹配的一集，进度为零或达到 99% 时隐藏。首页最多展示三条，家庭视频仅在媒体库的继续观看列表出现。复用本机记录，不调用 WatchStatus 写入。模拟响应覆盖换版本、撤权和第二季定位，未在实体手机联调。

### 2026-12-29 首页同目录海报回退（+12 之后）

电影和剧集首页先读 Poster.getimage。有效图直接展示，已知占位图、空结果或普通取图失败才尝试补图。会话失效或明确拒绝时停止。使用已核对库归属的 additional.file 首项 path，剧集缺文件时取 TVShowEpisode.list 中剧 ID 和库 ID 匹配的首个文件。不向父级递归，不调用外部服务。

- 将 /volume数字/ 前缀映射为共享路径，拒绝越界和隐藏目录。独立使用 File Station List（folder_path、offset、limit 200，按名称升序，超过 600 项跳过），要求同一路径的视频与候选图片均在当前账号可读列表中。
- 依次匹配影片名-poster、影片名，只有一个可见视频，或所有视频均能识别为相同非空片名前缀的剧集时，再尝试 poster、folder、cover。扩展名按 jpg、jpeg、png、webp 排列。下载上限 8 MiB。图片请求共用四个并发槽，刷新权限后丢弃旧响应。失败时保留文字封面，不影响原画播放。
- 模拟目录验证同名优先、多片防误配、ACL 拒绝与越界。真实开发账号只读抽查电影和剧集各一条，均命中默认图且未取得补图。未区分缺图、路径缺失与目录权限不足。真实同目录成功样本待验。

### 2026-12-29 审查修复

- TVShowEpisode.list 使用 offset 和 limit=100。一次返回完整剧集时停止，分批返回时按实际数量推进。总数变化、重复 ID、剧集归属不符或游标无进展时拒绝结果。分批返回由模拟测试覆盖。
- 从后台恢复后按库类型和 ID 重新绑定并加载详情，旧请求失效。隐藏时清空内存续播列表和海报缓存，保留本机进度。成功取得的海报按最近使用顺序缓存，最多 48 张且总计不超过 16 MiB。

## 2026-12-29 P2 能力联调与接口记录

本轮在开发账号（`version_string: 30.1.0-3153`，`is_manager: false`，`support_remux: true`，`support_transcode: true`，`privilege.renderer: false`）执行只读探测与端到端联调，仅输出能力布尔值、计数、字段键名与错误码，不输出私人片名、路径、会话或流标识。

### 已验证的只读契约

| 接口 | 版本与路径 | 方法与参数 | 实测观察与错误处理 |
| --- | --- | --- | --- |
| Info | 1 · `info.cgi` | `getinfo` | 返回 `support_transcode`、`support_remux`、`privilege.renderer` 等布尔标志，用于门控画质与投屏入口 |
| Collection | 3 · `collection.cgi` | `list`（`offset`, `limit`） | 返回 `collections`、`offset`、`total`。实测 2 个内置集合 ID 为 `-1` 与 `-2`（`type: "original"`，`title` 为空或默认值），客户端允许负数整型 ID |
| Collection | 3 · `collection.cgi` | `video_list`（`id`, `offset`, `limit`, `additional=["file"]`） | 使用 `id`（传 `collection_id` 返回失败），实测返回 `videos`、`offset`、`total`（样本为空集合 `total=0`）。`getinfo` 返回 101，`movie_list`/`tvshow_list` 返回 103。客户端打开条目时重新核对 `videoLibraries` 可见性与库归属，越权条目丢弃 |
| WatchStatus | 1 · `watchstatus.cgi` | `getinfo`（`id`, `type`） | 电影样本返回 `success=true`、`data=null`（缺 `id` 或传 `mapper_id`/`video_id` 返回 101，`list` 返回 103）。仅做只读查询，未写入任何进度 |
| SYNO.VideoStation2.Controller.Device | 1 · `entry.cgi` | `list`（`offset=0`, `limit=50`） | 不传 `limit` 返回 `120`；传分页参数后实测 `success=true`、`data.device=[]`。客户端同时校验 `privilege.renderer == true` 与接口发现结果才暴露投屏入口 |
| Streaming（HLS 转码） | 3 · `vtestreaming.cgi` | `open`（`id`, `format=hls`, `accept_format=hls`, `quality=high\|medium\|low`） | 对 4K HEVC/DTS 电影实测返回 `421`（嵌套错误 `439`）；对 1080p H.264/AAC 电影实测返回 `format="hls"`、`stream_id` 和 `video` 参数。播放器在转码开流失败时自动回退一次 `raw` 并提示 |
| Streaming（HLS 播放与释放） | 3 · `vtestreaming.cgi` | `GET stream`（`id`, `format=hls`）→ `POST close`（`id`, `format=hls`） | 播放列表返回 `application/x-mpegURL`（`#EXTM3U`，分片 URL 含 `_sid`）。本机 `StreamSource`（`hls: true`）校验 `#EXTM3U`、拒绝任何含 `URI=` 的指令及非同源/非同 `id` 分片，改写为 `/fragment/<fragment_id>.ts` 隔离 `_sid`。真实联调校验改写后播放列表不含 `_sid`，首分片 HTTP 200 且首字节为 `0x47`（MPEG-TS 同步字节），随后正常关闭流 |

**时长与只读进度字段**。电影样本 `additional.file[0].duration` 实测格式为 `H:MM:SS`（长度 7 字符），`position` 为整数秒、`watched_ratio` 为数值。客户端新增实验性只读开关（默认关闭），本机已播放至少 99% 时从头播放，忽略较旧的远端位置。本机未完成时，仅在显式开启后将合法且未完成（`< 99%`、`< duration`）的远端位置与本机位置取较大值。

**未验证项**。
- `WatchStatus` 写入/重置接口、`Collection` 增删改与条目变更接口未执行真实写测试。
- `SYNO.VideoStation2.Controller.Playback` 远端推流控制及真实 DLNA 渲染设备投屏需 `privilege.renderer == true` 的账号与局域网设备验证。
- `SYNO.VideoStation2.Streaming` v2 `close` 缺失参数规范（未传 `format` 返回 120），当前保持使用 v3 `vtestreaming.cgi`。
- Android 实体机画中画小窗、手动视频抽帧解码与 TMDB/Bangumi 公网实测仍待验收。

### 2026-12-29 · +18 客户端回归

首页和详情页统一采用上述完播优先规则。切集时只有当前播放器可解除画中画回调。切换匹配来源或修改搜索条件会清空候选，搜索期间禁止应用旧结果。模拟测试覆盖这些场景。本轮未新增 NAS 写入，也未实测实体 Android 小窗、远端进度或公网元数据服务。
