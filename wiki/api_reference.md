# 群晖 API 参考手册

## 基础 API

### SYNO.API.Info
获取API信息和版本列表。

**请求**:
```
GET /webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query
```

**响应**:
```json
{
  "data": {
    "SYNO.API.Auth": {
      "maxVersion": 3,
      "minVersion": 1,
      "path": "auth.cgi"
    },
    "SYNO.FileStation.List": {
      "maxVersion": 2,
      "minVersion": 1,
      "path": "entry.cgi"
    }
  },
  "success": true
}
```

### SYNO.API.Auth
认证API，用于登录和获取会话ID。

**登录请求**:
```
POST /webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=login&account=admin&passwd=password&format=sid
```

**响应**:
```json
{
  "data": {
    "sid": "1234567890abcdef"
  },
  "success": true
}
```

**登出请求**:
```
GET /webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=logout
```

## File Station API

### SYNO.FileStation.List
文件列表和操作API。

#### list_share - 列出共享文件夹
```
GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=list_share&_sid=xxx
```

#### list - 列出文件
```
GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=list&folder_path=/volume1/photo&_sid=xxx
```

#### getinfo - 获取文件信息
```
GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=getinfo&path=/volume1/photo/test.jpg&_sid=xxx
```

### SYNO.FileStation.Upload
文件上传API。

**上传请求**:
```
POST /webapi/entry.cgi?api=SYNO.FileStation.Upload&version=2&method=upload
Content-Type: multipart/form-data

Parameters:
- path: 目标文件夹路径
- overwrite: 是否覆盖 (true/false)
- file: 文件内容
```

### SYNO.FileStation.Download
文件下载API。

**下载请求**:
```
GET /webapi/entry.cgi?api=SYNO.FileStation.Download&version=2&method=download&path=/volume1/photo/test.jpg&mode=download&_sid=xxx
```

### SYNO.FileStation.Search
文件搜索API。

**搜索请求**:
```
GET /webapi/entry.cgi?api=SYNO.FileStation.Search&version=2&method=start&folder_path=/volume1&pattern=*.jpg&_sid=xxx
```

### SYNO.FileStation.Thumb
缩略图获取API。

**获取缩略图**:
```
GET /webapi/entry.cgi?api=SYNO.FileStation.Thumb&version=2&method=get&path=/volume1/photo/test.jpg&_sid=xxx
```

## Download Station API

### SYNO.DownloadStation.Task
下载任务管理API。

#### create - 创建下载任务
```
POST /webapi/entry.cgi?api=SYNO.DownloadStation.Task&version=3&method=create
Content-Type: multipart/form-data

Parameters:
- uri: 下载链接
- destination: 下载目录
- filename: 文件名
```

#### list - 列出下载任务
```
GET /webapi/entry.cgi?api=SYNO.DownloadStation.Task&version=3&method=list&_sid=xxx
```

#### delete - 删除下载任务
```
GET /webapi/entry.cgi?api=SYNO.DownloadStation.Task&version=3&method=delete&id=task_id&_sid=xxx
```

## Video Station API

### SYNO.VideoStation.Library
视频库管理API。

#### list - 列出视频库
```
GET /webapi/entry.cgi?api=SYNO.VideoStation.Library&version=1&method=list&_sid=xxx
```

### SYNO.VideoStation.Video
视频信息API。

#### getinfo - 获取视频信息
```
GET /webapi/entry.cgi?api=SYNO.VideoStation.Video&version=1&method=getinfo&id=video_id&_sid=xxx
```

## SSO API

### SYNO.SSO.Token
SSO令牌管理API。

#### create - 创建SSO令牌
```
POST /webapi/entry.cgi?api=SYNO.SSO.Token&version=1&method=create
Content-Type: application/x-www-form-urlencoded

Parameters:
- app_id: 应用ID
- app_secret: 应用密钥
- username: 用户名
```

## 错误代码

### 常见错误代码
- **100**: 未知错误
- **101**: 参数缺失
- **102**: 参数无效
- **103**: 权限不足
- **104**: 登录失败
- **105**: 会话过期
- **106**: 文件不存在
- **107**: 文件已存在
- **108**: 空间不足
- **109**: 操作被拒绝

### File Station 错误代码
- **400**: 文件操作失败
- **401**: 文件上传失败
- **402**: 文件下载失败
- **403**: 文件搜索失败
- **404**: 文件压缩失败
- **405**: 文件解压失败

### Download Station 错误代码
- **500**: 下载任务创建失败
- **501**: 下载任务删除失败
- **502**: 下载任务暂停失败
- **503**: 下载任务恢复失败

## 认证流程示例

### 1. 获取API信息
```javascript
fetch('http://nas:5000/webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query')
  .then(response => response.json())
  .then(data => {
    console.log('API信息:', data);
  });
```

### 2. 登录认证
```javascript
const loginUrl = 'http://nas:5000/webapi/auth.cgi?' +
  'api=SYNO.API.Auth&version=3&method=login&' +
  'account=admin&passwd=password&format=sid';

fetch(loginUrl)
  .then(response => response.json())
  .then(data => {
    if (data.success) {
      const sid = data.data.sid;
      console.log('登录成功，SID:', sid);
    }
  });
```

### 3. 调用API
```javascript
const apiUrl = `http://nas:5000/webapi/entry.cgi?` +
  `api=SYNO.FileStation.List&version=2&method=list_share&` +
  `_sid=${sid}`;

fetch(apiUrl)
  .then(response => response.json())
  .then(data => {
    console.log('共享文件夹:', data);
  });
```

## 开发工具

### 调试API
使用浏览器开发者工具或Postman调试API。

### 日志查看
- DSM系统日志: `/var/log/messages`
- Web服务器日志: `/var/log/nginx/`
- PHP日志: `/var/log/php/`

### 测试环境
建议使用测试NAS或虚拟机进行开发测试。

---

[返回目录](README.md)
