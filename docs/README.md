# My Synology NAS 文档导航

| 我想了解 | 建议阅读 |
| --- | --- |
| 套件中心与 Docker 改版（提案） | [界面设计与效果图](superpowers/specs/2026-12-30-package-center-docker-design.md) · [分阶段开发计划](superpowers/plans/2026-12-30-package-center-docker.md) |
| DSM 套件和容器接口依据 | [套件中心](API文档/Package_Center_套件中心.md) · [Container Manager](API文档/Container_Manager_Docker.md) · [日志与镜像](API文档/Docker_日志与镜像.md) |
| Note Station 便签 | [接口调研](API文档/Note_Station_接口调研.md) · [页面设计 v4](superpowers/specs/2027-01-01-note-station-design.md) · [实施与验收](superpowers/plans/2027-01-01-note-station.md) |
| 内网证书与自动切换 | [+20 工作记录](superpowers/plans/2026-12-30-nas-trust.md) |
| 登录与影视稳定性 | [1.5.0-dev+18 稳定性工作计划](superpowers/plans/2026-12-29-stability-18.md) |
| 影音、界面改版和历次测试包验收 | [影音接入与全应用改版任务计划](superpowers/plans/2026-12-29-app-roadmap.md) |
| 登录、验证码和设备发现 | [认证流程](设计文档/模块设计/认证系统设计文档.md) · [局域网设备发现](API文档/局域网设备发现.md) |
| Video Station 调用参数与原画串流 | [客户端接口与联调记录](API文档/Video_Station_客户端接口.md) |
| 影视库配置、权限与播放验收 | [影视中心首版验收](设计文档/影视中心首版验收.md) |
| 启动项目、测试连接、构建 APK | [项目说明](../README.md) |
| 每版修改了什么 | [变更记录](../CHANGELOG.md) |
| 哪些功能已接入、哪些还需要真机验证 | [功能清单与开发进度](设计文档/功能清单与开发进度.md) |
| 继续测试或反馈问题 | [回归与验收计划](开发文档/开发计划/开发计划-下一步.md) |
| 修改界面和交互 | [设计文档总览](设计文档/设计文档总览.md) |
| 查找模块方案和技术背景 | [设计文档索引](设计文档/设计文档索引.md) |

## 套件中心与 Docker

2026-12-31 · [P3 收口与 P4 受控能力记录](superpowers/plans/2026-12-31-p3-p4-next-stage.md) · [套件图标、日志、镜像与容器控制验收](superpowers/plans/2026-12-31-docker-icons.md)。所有新增写操作默认关闭。

2026-12-30 设计提案 · [套件中心设计图](superpowers/specs/2026-12-30-package-center.svg) · [Docker 设计图](superpowers/specs/2026-12-30-docker.svg)。P1 套件中心改版与 P2 Docker 只读开发版已完成模拟验证，真实 DSM 与实机验收仍待进行；进度见[开发计划](superpowers/plans/2026-12-30-package-center-docker.md)。

### 已有套件管理

[产品设计](设计文档/模块设计/套件管理/01-产品设计.md) · [实施方案](设计文档/模块设计/套件管理/02-实施方案.md) · [研发与验证](设计文档/模块设计/套件管理/03-研发与验证.md)

## Audio Station 音乐播放器

[调研](设计文档/模块设计/AudioStation/01-调研.md) · [设计](设计文档/模块设计/AudioStation/02-设计.md) · [实施方案](设计文档/模块设计/AudioStation/03-实施方案.md) · [研发与验证](设计文档/模块设计/AudioStation/04-研发与验证.md)

## 技术资料

- 认证相关资料包括 [DSM 登录](开发文档/开发指南/DSM_Login_Web_API_Guide_enu.md)和 [SSO](开发文档/开发指南/Synology_SSO_API_Guide.md)。
- 接口参考包括 [File Station](API文档/Synology_File_Station_API_Guide.md)、[Download Station](API文档/Synology_Download_Station_Web_API.md) 和 [Video Station 视频信息插件指南](API文档/Synology_Video_Station_API_enu.md)。仓库保留这些手册供查阅，实际接入范围见功能清单。
- 其他资料见[开发指南](开发文档/开发指南/)、[用户指南](用户指南/)、[辅助功能指南](辅助功能指南/)和[规范文档](规范文档/)。

## 如何区分设计和实现

[初始开发计划](开发文档/开发计划/开发计划.md)、[开发记录](开发文档/开发记录/)和早期模块设计保留了历史方案。当前平台和依赖以 [pubspec.yaml](../pubspec.yaml)、[Android 工程](../android/)及 [Web 工程](../web/) 为准。

功能状态变化时更新逐项清单及汇总。交付新版本时同步记录应用版本、测试环境、未验证范围和制品摘要。截图使用模拟数据，避免公开账号、内网地址、请求参数和会话标识。
