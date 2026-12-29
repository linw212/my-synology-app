# Video Station 接口接入

在原有共享库之外先实现独立客户端。按当前登录会话发现服务，不写入 NAS 配置。

- [x] 用开发账号验证库、电影、剧集、详情及资源请求，记录响应结构与失败条件，避免记录媒体和账号信息。
- [x] 在 test/video_station_test.dart 验证分页、参数、权限、异常与二进制响应，先运行失败用例。
- [x] 在 lib/core/cinema/video_station.dart 实现客户端，复用 SynologyApi 的 Dio 及代理，按实际接口版本选择能力。
- [x] 使用同一客户端在真实 DSM 检查图片、字幕、播放进度读取和非零偏移串流，区分接口存在、请求成功与实际内容可用。
- [x] flutter analyze --no-pub 和 flutter test --no-pub，记录联调边界。
