# 群晖开发快速参考

## 🔐 认证

### 获取API信息
```bash
curl "http://<NAS_IP>:5000/webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query"
```

### 登录
```bash
curl "http://<NAS_IP>:5000/webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=login&account=<用户>&passwd=<密码>&format=sid"
```

## 📁 文件操作

### 列出共享文件夹
```bash
curl "http://<NAS_IP>:5000/webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=list_share&_sid=<SID>"
```

### 上传文件
```bash
curl -X POST "http://<NAS_IP>:5000/webapi/entry.cgi?api=SYNO.FileStation.Upload&version=2&method=upload&_sid=<SID>" \
  -F "path=<目标路径>" -F "overwrite=true" -F "file=@<文件>"
```

### 下载文件
```bash
curl -o <本地文件> "http://<NAS_IP>:5000/webapi/entry.cgi?api=SYNO.FileStation.Download&version=2&method=download&path=<文件路径>&mode=download&_sid=<SID>"
```

## 📥 下载管理

### 创建下载任务
```bash
curl -X POST "http://<NAS_IP>:5000/webapi/entry.cgi?api=SYNO.DownloadStation.Task&version=3&method=create&_sid=<SID>" \
  -F "uri=<链接>" -F "destination=<目录>"
```

## 🛠️ 包管理

```bash
synopkg install <包.spk>    # 安装
synopkg uninstall <包名>    # 卸载
synopkg start <包名>        # 启动
synopkg stop <包名>         # 停止
```

## ⚠️ 常见错误

| 错误码 | 含义 | 解决方案 |
|--------|------|----------|
| 100 | 未知错误 | 检查API路径 |
| 101 | 参数缺失 | 检查必需参数 |
| 102 | 参数无效 | 检查参数值 |
| 103 | 权限不足 | 检查用户权限 |
| 104 | 登录失败 | 检查用户名密码 |
| 105 | 会话过期 | 重新登录 |

## 📖 JavaScript 示例

```javascript
// 登录
const login = async (user, pass) => {
    const res = await fetch(`/webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=login&account=${user}&passwd=${pass}&format=sid`);
    const data = await res.json();
    return data.data.sid;
};

// 调用API
const callAPI = async (api, method, params = {}) => {
    const res = await fetch(`/webapi/entry.cgi?api=${api}&version=1&method=${method}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams(params)
    });
    return await res.json();
};
```

---

[返回目录](README.md)
