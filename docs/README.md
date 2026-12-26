# My Synology NAS 文档导航

| 我想了解 | 建议阅读 |
| --- | --- |
| 启动项目、测试连接、构建 APK | [项目说明](../README.md) |
| 每版修改了什么 | [变更记录](../CHANGELOG.md) |
| 哪些功能已接入、哪些还需要真机验证 | [功能清单与开发进度](设计文档/功能清单与开发进度.md) |
| 继续测试或反馈问题 | [回归与验收计划](开发文档/开发计划/开发计划-下一步.md) |
| 修改界面和交互 | [设计文档总览](设计文档/设计文档总览.md) |
| 查找模块方案和技术背景 | [设计文档索引](设计文档/设计文档索引.md) |

## Audio Station 音乐播放器

[调研](设计文档/模块设计/AudioStation/01-调研.md) · [设计](设计文档/模块设计/AudioStation/02-设计.md) · [实施方案](设计文档/模块设计/AudioStation/03-实施方案.md) · [研发与验证](设计文档/模块设计/AudioStation/04-研发与验证.md)

## 技术资料

- 认证相关资料包括 [DSM 登录](开发文档/开发指南/DSM_Login_Web_API_Guide_enu.md)和 [SSO](开发文档/开发指南/Synology_SSO_API_Guide.md)。
- 接口参考包括 [File Station](API文档/Synology_File_Station_API_Guide.md)、[Download Station](API文档/Synology_Download_Station_Web_API.md) 和 [Video Station](API文档/Synology_Video_Station_API_enu.md)。仓库保留这些手册供查阅，实际接入范围见功能清单。
- 其他资料见[开发指南](开发文档/开发指南/)、[用户指南](用户指南/)、[辅助功能指南](辅助功能指南/)和[规范文档](规范文档/)。

## 如何区分设计和实现

[初始开发计划](开发文档/开发计划/开发计划.md)、[开发记录](开发文档/开发记录/)和早期模块设计保留了历史方案。当前平台和依赖以 [pubspec.yaml](../pubspec.yaml)、[Android 工程](../android/)及 [Web 工程](../web/) 为准。

功能状态变化时更新逐项清单及汇总。交付新版本时同步记录应用版本、测试环境、未验证范围和制品摘要。截图使用模拟数据，避免公开账号、内网地址、请求参数和会话标识。
