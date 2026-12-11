# 项目长期记忆

## 项目概述
- **项目类型**：Synology NAS 相关文档和开发项目
- **主要文件**：11 个 Synology 官方 PDF 文档
- **文档语言**：英文为主，1 个中文用户指南
- **文档内容**：DSM 开发指南、API 文档、用户手册

## 文档结构
### 核心文档
1. **DSM 开发者指南**：DSM 6.0 和 7.0 版本
2. **API 文档**：File Station、Download Station、Video Station、SSO、Login
3. **用户指南**：DSM 7.4 中文用户手册
4. **辅助指南**：DLM、AS、文件托管模块

### 技术栈
- **开发平台**：Synology DSM
- **API 类型**：Web API、REST API
- **认证方式**：Session ID、SSO
- **支持功能**：文件管理、下载管理、视频管理、用户认证

## 已完成工作
### 2026-06-18
- 完成所有 PDF 文档到 Markdown 格式的转换
- 生成综合分析报告
- 建立文档分类体系

### 2026-06-19
- **认证系统完整实现**
  - 登录/登出功能
  - OTP 双重验证
  - 信任设备机制 (Device ID)
  - 登录历史管理
  - 切换账号功能
- **创建认证系统设计文档**
  - 包含流程图、时序图
  - API 接口详细说明
  - 已知问题与解决方案
  - 测试用例

### 2026-06-20
- **修复 400 错误**（点击历史账号登录失败）
  - 根因：`device_name` 误传成 `deviceId`（都是 did 字符串）
  - 修复：写死 `device_name='MySynologyApp'`
  - 加 `enable_device_token=yes` 参数
- **密码加密存储兼容性问题**
  - 旧版本 SharedPreferences 里的密码是 base64 编码（无前缀）
  - 新版解密逻辑会误判为明文
  - 修复：加 `ENC:` 前缀标识新版加密；旧数据启发式判断（仅 base64 字符 + 可解码成可打印字符）尝试 base64Url decode

## 技术备忘
### 认证系统关键经验

#### 1. 群晖 API 字段名差异
- **DSM 6**: 返回 `did` (Device ID)
- **DSM 7**: 返回 `device_id`
- **解决方案**: 兼容两种字段名
```dart
final deviceId = (data['device_id'] ?? data['did']) as String?;
```

#### 2. 信任设备登录机制
- **正确方式**: 使用同一个 `login` 接口 + `device_id` 参数
- **错误方式**: 使用单独的 `login_by_device` method
- **参数**: `account`, `passwd`, `device_id`, `device_name`, `session`, `format`
- **响应**: 成功返回 `sid`，失败返回 `403` (Device ID 失效)

#### 3. BLoC 状态机陷阱
- **问题**: `buildWhen` 条件错误导致蒙层卡住
- **错误**: `buildWhen: (prev, next) => next is AuthLoading`
- **正确**: `buildWhen: (prev, next) => prev is AuthLoading || next is AuthLoading`
- **原因**: 离开 `AuthLoading` 状态时需要触发重建

#### 4. Navigator 路由栈问题
- **现象**: 点击历史账号后页面没反应，但 API 调用成功
- **根因**: `LoginHistoryPage` 是通过 `Navigator.push` 推入的路由
- **解决方案**: 在页面内部监听 Bloc 状态变化，成功后 `Navigator.pop()` 自己

#### 5. CORS 代理 (Web 平台)
- **端口**: `3001`
- **启动**: `node proxy.js`
- **用法**: 所有 API 请求通过 `http://localhost:3001/?url=<encoded_url>` 转发

#### 5.1 Session 名称与 API 权限
- **问题**: `session=FileStation` 只能访问 FileStation API，系统 API 返回 119（无效会话）
- **解决**: 使用 `session=webui`（DSM 网页端 session，权限最全）
- **原理**: 群晖的 session 名称决定 API 访问范围，`webui` 是默认网页端 session

#### 6. OTP 验证参数
- **必需参数**: `account`, `passwd`, `otp_code`, `session`, `format`
- **信任设备**: `enable_device_token=yes`, `device_name=<name>`
- **返回字段**: `sid`, `device_id` (可选)

#### 7. 登录历史持久化
- **存储**: SharedPreferences
- **键名**: `login_history`
- **格式**: JSON 字符串数组
- **限制**: 最多 10 条记录

#### 8. Synology login 错误码
- **400**: No such account or incorrect password（密码错误或 base64 编码未解码）
- **403**: 2-factor authentication code required（需要 OTP）
- **404**: Failed to authenticate 2-factor authentication code（OTP 错误）
- **406**: Enforce to authenticate with 2-factor authentication code（强制 OTP）

#### 9. loginByDevice 关键参数
- **device_id**: 群晖返回的 did（标识设备）
- **device_name**: 人类可读设备名（如 "MySynologyApp"），**不要传成 deviceId**
- **enable_device_token=yes**: 告诉群晖使用 device_id 登录
- **路径**: `/webapi/auth.cgi?api=SYNO.API.Auth&version=6&method=login`（同一个 login method）

#### 10. 密码加密兼容模式
- **新版数据**: 以 `ENC:` 开头 + base64Url 编码
- **旧版数据**: 可能是 base64 编码（无前缀），启发式判断
- **判断逻辑**:
  ```dart
  if (data.startsWith('ENC:')) → 解码
  else if (looksLikeBase64(data)) → 尝试解码（解码成功 + 是可打印字符 → 当密文处理）
  else → 当明文处理
  ```

### 转换工具
- 主要工具：pdftotext（系统自带）
- 备选方案：markitdown（需网络安装）
- 转换参数：-layout 保持原始布局

### Web 浏览器自动化验证环境（webapp-testing / agent-browser）

主人要求：每个功能开发完都要用浏览器真实访问验证。环境搭建有三个必踩的坑：

#### 坑1：`flutter run -d web-server` 配普通浏览器 → 白屏
- 现象：200、资源全加载、无报错，但 body 只有 `<script>`，无 `flutter-view`
- 根因：dwds 需要 Dart Debug Chrome 扩展，agent-browser 自带 Chrome 没有 → 应用挂起
- 解法：**静态构建 + 静态服务器**，绕开 dwds
  ```bash
  flutter build web --debug --dart-define=WEB_SEMANTICS=true
  cd build/web && python3 -m http.server 8081
  ```

#### 坑2：CanvasKit 渲染 → DOM 无语义节点，snapshot 恒为空
- 解法：`main()` 中 runApp 前 `SemanticsBinding.instance.ensureSemantics()`
  （需 `import 'package:flutter/semantics.dart'`，material.dart 不导出）
- 用 dart-define `WEB_SEMANTICS` 控制，默认关闭，不污染生产
- 启用后生成 `<flt-semantics>`，snapshot 能读出文本与 ref，可 click / fill

#### 坑3：headful 与 CLI 控制互斥
- `open --headed` 的窗口与 CLI session 分离，CLI tab 停在 about:blank
- → **无法「主人手动登录 + CLI 接管验证」**；需登录时只能 headless 预填凭据

#### 坑4：nohup & 起的服务会被杀，页面必挂
- 现象：起完服务 curl 通、浏览器能开，过一会儿或换个 Bash 调用就 connection refused，8081/3001 已无监听进程
- 根因：Bash 工具每次调用结束会回收进程组，`nohup xxx &` 起的守护进程照样一起没
- 解法：用 Bash 工具的 **`run_in_background: true`** 起服务（系统托管），不要用 `nohup &`
  ```bash
  cd build/web && python3 -m http.server 8081   # run_in_background=true
  cd 项目根 && node proxy.js                     # run_in_background=true
  ```
- 验证务必绕代理：shell 被注入 `HTTP_PROXY=127.0.0.1:56378`，直连 localhost 会被拦成 **502 假象**
  → `curl --noproxy '*' http://127.0.0.1:8081/` 才是真实状态码（macOS 系统代理本身是关的，浏览器不受影响）

#### 常用命令
- CORS 代理：`node proxy.js`（3001）；静态站点：python http.server（8081）
- `agent-browser open <url>` → `snapshot` → `fill <ref> <text>` / `click <ref>`
- debug 包首屏 25~40s，ref 取不到说明没加载完，多等再 snapshot

#### 安全红线（已修复，勿回退）
- 群晖 WebAPI 是 **GET 传参，URL 含明文密码**，禁止 `print` 完整 URL
- 统一用 `lib/core/utils/safe_log.dart` 的 `SafeLog.debug()`
- 掩码字段：passwd/password/otp_code/device_id/device_token/api_token/token/did/sid/secret
- 支持 URL 参数、JSON、Dart 插值三种形态；release 包完全静默

### 文档特点
- 大部分文档结构清晰，包含目录
- API 文档详细，包含请求/响应格式
- 版本信息明确，注意区分 DSM 6.0/7.0

## 使用建议
### 开发参考
1. 从 Login API 开始了解基本工作流
2. 根据需求选择对应的 API 文档
3. 注意版本兼容性

### 学习路径
1. 用户指南 → 功能了解
2. API 文档 → 技术实现
3. 开发者指南 → 深入开发

### 认证系统调试指南
1. 检查 CORS 代理是否运行 (端口 3001)
2. 查看浏览器控制台日志 `[CORS Proxy]`
3. 验证 Device ID 是否正确保存
4. 检查 BLoC 状态变化日志

## 注意事项
- 版权声明：所有文档包含 Synology 版权
- 版本差异：DSM 6.0 和 7.0 有差异
- 语言差异：英文文档为主，中文指南为辅
- 更新时间：注意文档的时效性
- **重要**: Web 平台必须启动 CORS 代理