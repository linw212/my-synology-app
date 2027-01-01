# Note Station P2 Implementation Plan

**目标** 按 [v4](../specs/2027-01-01-note-station-design.md) 交付默认可写、默认阅读的便签模块。使用 Flutter、Cubit、Dio 与既有登录作用域。协议参见 [接口实测](../../API文档/Note_Station_接口调研.md)。

## 约束

不影响五项主导航、运维开关和已有未提交工作。Web 经过代理，禁止记录鉴权参数。使用模拟数据验证写入。各阶段先跑失败用例，再实现并复测。

- [x] 在 `test/core/notes/` 用模拟传输验证空列表、版本、上传下载、权限与取消。实现 `lib/core/notes/` 及 `lib/core/api/synology_api.dart` 工厂。运行 `flutter test --no-pub test/core/notes`。
- [x] 在 `test/features/notes/` 覆盖空白新建、编辑冲突、侧栏筛选、批量失败和窄屏。实现 `lib/features/notes/notes_page.dart` 及阅读编辑、待办与偏好，复用 Glass 组件。运行 `flutter test --no-pub test/features/notes`。
- [x] 从 `lib/main.dart` 登录作用域接入首页、抽屉、设置和套件中心。验证账号切换销毁、旧构造兼容、登录恢复。运行 `flutter test --no-pub test/app_flow_test.dart`。
- [x] 审查数据保护、代理与接口边界，执行 `flutter analyze`、`flutter test --no-pub`、`flutter test --no-pub --platform chrome test/core/notes test/features/notes`，区分模拟、真机和未验项。

## 2027-01-01 验证结果

静态分析无问题。全量 VM 528 通过、4 跳过。Chrome 便签、入口和 app_flow 合计 51 通过。Node 本地代理测试 1 通过，覆盖 multipart 原样往返、重定向和日志脱敏。审查新增 10 项完整性回归，覆盖标签合并、历史版本、图片重试、冲突副本、批量未知结果与下载校验等。

Flutter 使用模拟传输。仍需真实 NAS 验证共享来源、权限变化、历史版本、并发冲突、封面、批量部分成功，以及手机文件选择与保存、Web 全链路。复杂排版编辑可能简化，另存副本不复制旧附件，大附件整文件加载需关注内存。
