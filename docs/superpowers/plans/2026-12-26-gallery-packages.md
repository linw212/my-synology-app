# Gallery and Packages Implementation Plan

> **For agentic workers:** Use superpowers:subagent-driven-development.

**Goal:** 图库不抬手滑选，套件支持常用、状态与更新筛选、详情和可核验的快捷操作。
**Architecture:** GalleryPage 管手势快照和滚动。PackageRepository 解析 DSM，PackageCubit 管核验和账号级记录，PackagesPage 使用玻璃组件。
**Tech Stack:** Flutter、BLoC、SharedPreferences、Dio。

## Global Constraints
保留既有多选与批处理，不请求外部图标，不自动安装或更新。只使用模拟接口测试写操作。

### 图库
- [x] 先在 test 中模拟长按移动、回滑、反选与边缘停留，确认原实现失败。
- [x] 修改 gallery_page.dart 和相应组件，保持手势生命周期，复测跨行跨组、相册、搜索及取消。
### 套件
- [x] 为 package_cubit.dart 和 package_repository.dart 添加失败用例，覆盖重启两阶段、权限变化、可选元数据和本机隔离。
- [x] 实现状态机与历史，更新 packages_page.dart，验证筛选、详情、常用及确认流程。
### 集成
- [x] flutter analyze --no-pub、flutter test --no-pub、Chrome 选测、JDK 21 Android release 构建及签名检查。
