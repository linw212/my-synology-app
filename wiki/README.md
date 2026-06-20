# 群晖 Synology 知识库

本知识库基于群晖官方文档整理，包含开发指南、API文档、用户指南等。

## 📚 文档分类

### ⚡ 快速参考
0. [快速参考表](quick_reference.md) - 常用命令和API速查

## 📖 核心文档
1. [API 参考手册](api_reference.md) - 群晖 API 完整参考
2. [开发指南](development_guide.md) - 包开发、Web界面、Docker开发
3. [用户指南](user_guide.md) - NAS 使用、存储管理、文件共享

### 🔧 开发指南
4. [DSM Developer Guide 7.0](DSM_Developer_Guide_7_enu.md) - DSM 7.0 开发者指南（英文）
5. [DSM Developer Guide 6.0](DSM_Developer_Guide_6_0.md) - DSM 6.0 开发者指南
6. [Synology SSO API Guide](Synology_SSO_API_Guide.md) - SSO 单点登录 API 开发指南
7. [DSM Login Web API Guide](DSM_Login_Web_API_Guide_enu.md) - DSM 登录 Web API 指南
8. [Developer Guide to File Hosting Module](Developer_Guide_to_File_Hosting_Module.md) - 文件托管模块开发指南

### 📁 API 文档
9. [Synology File Station API Guide](Synology_File_Station_API_Guide.md) - File Station API 详细指南
10. [Synology Download Station Web API](Synology_Download_Station_Web_API.md) - Download Station Web API
11. [Synology Video Station API](Synology_Video_Station_API_enu.md) - Video Station API

### 🛠️ 辅助功能指南
12. [DLM Guide](DLM_Guide.md) - 下载管理器指南
13. [AS Guide](AS_Guide.md) - 应用服务指南

### 📖 用户指南
14. [Synology NAS 用户指南 7.4](Syno_UsersGuide_NAServer_7_4_chs.md) - 群晖 NAS 用户指南（中文）

## 🔑 核心概念

### DSM (DiskStation Manager)
群晖NAS的操作系统，提供文件管理、多媒体服务、网络功能等。

### API 认证流程
1. 使用 `SYNO.API.Auth` 进行认证
2. 获取 `sid` (Session ID)
3. 在后续请求中携带 `sid`

### 主要 API 模块
- **File Station**: 文件管理API
- **Download Station**: 下载管理API
- **Video Station**: 视频管理API
- **SSO**: 单点登录API

## 🛠️ 开发资源

### 环境要求
- DSM 7.0+ 或 6.0+
- Node.js (用于前端开发)
- PHP/Python (用于后端开发)

### 常用端口
- 5000: HTTP (DSM Web界面)
- 5001: HTTPS (DSM 安全Web界面)
- 80/443: 默认HTTP/HTTPS

### API 基础URL
```
http://<NAS_IP>:5000/webapi/
https://<NAS_IP>:5001/webapi/
```

## 📖 快速开始

### 1. 认证示例
```javascript
// 获取API列表
GET /webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query

// 登录认证
POST /webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=login&account=admin&passwd=password&format=sid
```

### 2. 文件操作示例
```javascript
// 列出共享文件夹
GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=list_share

// 上传文件
POST /webapi/entry.cgi?api=SYNO.FileStation.Upload&version=2&method=upload
```

## 📊 功能模块

### 文件管理
- File Station API: 文件上传、下载、搜索、压缩
- 支持多种文件格式预览
- 支持文件权限管理

### 下载管理
- Download Station API: BT、HTTP、FTP下载
- 支持RSS订阅
- 支持下载队列管理

### 视频管理
- Video Station API: 视频库管理
- 支持多种视频格式
- 支持字幕和音轨选择

### 用户认证
- SSO API: 单点登录
- 支持OAuth 2.0协议
- 支持JavaScript SDK

## 🔗 相关资源
- [群晖官方开发者网站](https://www.synology.com/developer)
- [DSM 7.0 开发文档](https://www.synology.com/developer/document)
- [群晖社区](https://community.synology.com)
- [群晖知识中心](https://kb.synology.com)

## 📝 更新日志
- 2026-06-20: 初始版本，包含11个官方文档的提取内容
- 2026-06-20: 添加API参考手册、开发指南、用户指南

## 📁 文件结构
```
wiki/
├── README.md                    # 本文件
├── api_reference.md            # API参考手册
├── development_guide.md        # 开发指南
├── user_guide.md               # 用户指南
├── DSM_Developer_Guide_7_enu.md # DSM 7.0 开发者指南
├── DSM_Developer_Guide_6_0.md   # DSM 6.0 开发者指南
├── Synology_SSO_API_Guide.md   # SSO API指南
├── DSM_Login_Web_API_Guide_enu.md # 登录API指南
├── Developer_Guide_to_File_Hosting_Module.md # 文件托管指南
├── Synology_File_Station_API_Guide.md # File Station API
├── Synology_Download_Station_Web_API.md # Download Station API
├── Synology_Video_Station_API_enu.md # Video Station API
├── DLM_Guide.md                # 下载管理器指南
├── AS_Guide.md                 # 应用服务指南
├── Syno_UsersGuide_NAServer_7_4_chs.md # 用户指南(中文)
└── *.txt                       # 原始提取文本
```

---

*本知识库基于群晖官方文档整理，仅供参考。*
