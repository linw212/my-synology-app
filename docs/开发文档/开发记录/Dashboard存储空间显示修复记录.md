# Dashboard 存储空间显示修复记录

> **最后更新**: 2026-06-20
> **影响版本**: main（commit 43e072d 之后）
> **修复提交**: (待提交)

## 1. 问题描述

Dashboard "存储空间" 卡片显示的容量与群晖管家实际容量相差巨大：

| 来源 | 显示值 | 实际值（群晖管家） |
|------|--------|-------------------|
| 修复前 | 3.37 GB / 91.7 GB | 8.48 TB / 13.96 TB |
| 修复后 | 9.32 TB / 15.3 TB | 8.48 TB / 13.96 TB |

差异约为 **4000 倍**，远超"单位换算"或"比例错误"能解释。

## 2. 排查过程

### 2.1 第一阶段：API 选型错误

最初用 `SYNO.CMS.Storage.Volume` v1 `list`：

- ✅ 返 200 success=true
- ❌ 返回的 `vol_info[]` 含 `ds_id: 1, hostname: "nas-vm"` —— 是 VMM 集群里另一台虚拟机（91.7 GB），不是用户的 DS220+
- ❌ 数量 1 个 volume，与本机 2 个 volume 不符

**结论**：`SYNO.CMS.Storage.Volume` 是 **CMS（Central Management System，中央管理）** 的 API，即使没装 CMS 包也可能返回 VMM 集群内的设备数据，**不能用于本机存储查询**。

### 2.2 第二阶段：API 名称大小写问题

试图用 `SYNO.Storage.Cgi.Storage`（小写 `Cgi`）：

- DSM 收到该 URL 后返 102 / 105 —— **DSM URL 中 API 名是大小写敏感的**，必须用 `SYNO.Storage.CGI.Storage`（大写 `CGI`）

### 2.3 第三阶段：API 权限问题

`SYNO.Core.Storage.Volume` v1 各种 method（`list` / `load_info` / `getsummary` 等）全部返 103：

- 103 真实含义：服务端"未知错误"或"API 对该用户不可用"
- 即使是 admin 账号也返 103 —— 该 API 在 DS220+ 的 DSM 7.4 上对所有用户都不可用（可能是没装 Storage Manager 套件的高级功能）

### 2.4 第四阶段：正确 API 确认

通过 `SYNO.API.Info` query 列出 1459 个可用 API，定位到 `SYNO.Storage.CGI.Storage` v1 `load_info`：

- ✅ 返 200 success=true
- ✅ `data.volumes[]` 含本机真实 2 个 volume（`volume_1` / `volume_2`）
- ✅ `data.disks[]` 含本机 2 块 8TB Seagate Ironwolf 硬盘
- ✅ 容量值与群晖管家一致

**最终选用**：`SYNO.Storage.CGI.Storage` v1 `method=load_info`

## 3. 关键 API 矩阵（DSM 7.4 实测）

| API | method | 状态码 | 原因 |
|-----|--------|--------|------|
| `SYNO.Storage.CGI.Storage` (大写) | `load_info` | ✅ 200 | **最终采用** |
| `SYNO.Storage.Cgi.Storage` (小写 cgi) | `load_info` | ❌ 102 | API 名大小写敏感 |
| `SYNO.DSM.Storage` v2 | `list` / `get_info` | ❌ 102 | DSM 7.4 API 列表中不存在 |
| `SYNO.Core.Storage.Volume` v1 | `list` / `load_info` / `getsummary` | ❌ 103 | admin 也不可用 |
| `SYNO.CMS.Storage.Volume` v1 | `list` | ⚠️ 200 但数据错 | 返回 VMM 集群内其他机器 |
| `SYNO.Storage.CGI.Volume` v1 | `list` / `load_info` | ❌ 103 | admin 也不可用 |
| `SYNO.Storage.CGI.Pool` v1 | `list` / `load_info` | ❌ 103 | admin 也不可用 |

> **经验**：当 API 返 102/103 时，先用 `SYNO.API.Info query` 列出该 DSM 实际可用的 API 列表，再挑选。

## 4. 数据格式注意事项

`SYNO.Storage.CGI.Storage/load_info` 返回的数据有两个反直觉点：

### 4.1 size 字段是字符串，不是数字

```json
"size": {
  "total": "7676748042240",   // ← string
  "used": "5064063315968",    // ← string
}
```

必须用 `int.parse()` 或 `int.tryParse()` 解析，**不能**直接 `.toInt()`。

### 4.2 单位是 SI 十进制

DSM 显示 "13.96 TB" 是按 1 TB = 10¹² bytes 算的（SI 单位），与文件系统的二进制 KiB/MiB/GiB 不同。

```dart
// 正确
final tb = totalBytes / 1e12;

// 错误（会让容量看起来缩小 7-9%）
final tib = totalBytes / (1024 * 1024 * 1024 * 1024);
```

## 5. 代码改动

| 文件 | 改动 |
|------|------|
| `lib/core/api/synology_api.dart` | `getStorageUsage` 改用 `SYNO.Storage.CGI.Storage/load_info` |
| `lib/core/system/models/system_info.dart` | `StorageVolume.fromMap` 适配新字段（嵌套 `size.total`/`size.used` 字符串） |
| `lib/core/system/bloc/system_bloc.dart` | 单位换算 1024 → 1000（SI 十进制） |
| `lib/features/dashboard/pages/dashboard_page.dart` | 单位换算 + 移除"硬盘状态"卡片（与设计不符） |
| `proxy.js` | 加文件日志（`/tmp/synology_proxy.log`），便于 API 调试 |

## 6. 调试技巧

### 6.1 用 proxy.js 文件日志看真实请求

`proxy.js` 现在把所有请求 URL 和响应 body 写入 `/tmp/synology_proxy.log`：

```bash
# 实时看日志
tail -f /tmp/synology_proxy.log

# 重启 proxy
PID=$(lsof -i :3001 -P 2>/dev/null | grep node | awk '{print $2}' | head -1)
kill $PID && nohup node proxy.js > /tmp/proxy_run.log 2>&1 &
```

### 6.2 用 device_id 跳过 OTP 直连测 API

Synology 启用 2FA 后，命令行无法直接登录。可用浏览器登录后保存的 `did`（device_id）跳过 OTP 调 API：

```bash
DEVICE_ID="<从浏览器登录后获取的 did>"
curl -sk "https://NAS:5001/webapi/auth.cgi?$(querystring.stringify({
  api: 'SYNO.API.Auth', version: '3', method: 'login',
  account: '<user>', passwd: '<passwd>',
  session: 'DebugProbe', format: 'sid',
  device_id: DEVICE_ID, device_name: 'DebugProbe',
}))"
```

`did` 在成功登录后响应里：`{"data":{"did":"ZckSFtgH8OI...","sid":"..."}}`

### 6.3 列出 DSM 实际可用的 API

```bash
curl -sk "https://NAS:5001/webapi/entry.cgi?api=SYNO.API.Info&version=1&method=query&query=SYNO.Storage.CGI.Storage"
```

## 7. 后续行动

- [x] 更新 [功能清单与开发进度.md](功能清单与开发进度.md) §6.6 状态
- [x] 更新 [系统监控详细设计文档.md](系统监控详细设计文档.md) §3.3 存储空间接口
- [x] 移除 dashboard 主页"硬盘状态"卡片（与设计不符，硬盘详情统一在"系统监控"页面提供）
- [ ] 后续"系统监控"页面开发时参考本记录
