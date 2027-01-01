# Docker 操作与套件图标

1. 用模拟 DSM 覆盖容器身份变化、托管归属、重复提交、权限错误、重启时间和跨模块互斥。控制按操作独立开关，默认关闭。
2. 复用现有玻璃详情抽屉，状态旁放日志和操作，把镜像入口放在概览。沿用主题色和系统字号，确认框标出名称与中断影响。
3. 套件图标共用同源读取、缓存和分类占位。Web 代理阻止浏览器跟随重定向。
4. 复核代码与接口文档，执行静态分析、VM、Chrome 和代理回归。隔离容器实测与真实权限另列。

## 实现与审查

- [容器控制](../../API文档/Container_Manager_Docker.md)用同一会话的互斥锁覆盖 Container Manager 套件操作和容器控制。独立容器二次确认后才预检，单次提交，状态回读。归属信息不全或含外部 Compose 标记时保持只读。写入超时保留待确认状态，明确拒绝单独处理。
- [日志与镜像](../../API文档/Docker_日志与镜像.md)按需发现能力，单页 50 条，关闭时取消。日志仅呈现已识别的诊断和有限元数据，其他原文在 DSM 查看。
- [套件图标](../../API文档/Package_Center_套件中心.md)支持内嵌和同源静态图片。列表、详情和推荐使用会话缓存。DSM 单独拒绝 icon 时先保留旧扩展字段重读，避免丢失控制限制。Web 代理移除 3xx 的 Location，避免浏览器跟随跳转。
- Chrome 测试在虚拟帧结束时仍可能等待浏览器异步回调。页面测试现等待真实事件循环再核对列表、详情和推荐图标，保留单次请求、深浅主题和回退断言。
- 后续代码审核修复：
  - `PackageIconCache` 增加同步字节缓存 `peek`（消除复用时的首帧回退闪烁）、`Content-Length` 预检上限（256 KiB）和临时失败追踪 `clearFailures`（仅在手动刷新 `list(discover: true)` 或 `readCatalog()` 时重试失败项，保留已成功缓存；LRU 淘汰同步清理三份索引）。
  - `packageIconFor` 优先使用同步缓存字节，已安装 `iconPath` 被同源策略拒绝时继续回退到目录中的有效同源 `iconPath`。
  - 容器操作二次确认与结果提示改用 `GlassAlert`，停止/重启确认按钮使用错误色语义样式；日志按钮在服务缺失/停止或容器重名时禁用，非 `ready` 状态显示“请先刷新容器状态”；补齐操作区纵向间距。
  - Docker 概览页的镜像列表入口在服务缺失/停止或无可用清单时禁用；`_DockerReadSheet.initState` 首帧初始化不再同步调用 `setState`。

## 自动化验证（2026-12-31）

- `dart format --output=none --set-exit-if-changed`（25 个涉及文件）：**0 changed**。
- `flutter analyze --no-pub`：**No issues found!**。
- `node --test test/proxy_test.js`：**1 passed, 0 failed**。
- `flutter test --no-pub -r expanded`（VM 全量）：**406 passed, 4 skipped, 0 failed**（4 项按显式真实 NAS 开关跳过）。
- `flutter test --no-pub -r expanded --platform chrome`（21 个回归套件，含套件中心、Docker、日志镜像、控制、图标、影视、图库、布局与玻璃组件）：**198 passed, 0 failed**（与 VM 全量存在用例重叠）。
- `git diff --check`：**exit 0**。

## 验收边界

未连接真实 NAS，未操作生产容器。真实 DSM 图标格式、日志与镜像权限和分页、实体手机显示及切网恢复待验证。独立详情端口和挂载信息未接入。容器启停与重启需在隔离环境分别核验，默认构建不开放（构建开关为 `DSM_CONTAINER_START`、`DSM_CONTAINER_STOP`、`DSM_CONTAINER_RESTART`）。未新增创建、删除或部署功能。
