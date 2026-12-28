# Music Player Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 交付 D 方案的前台播放器、私人资料库和 Android 媒体控制。
**Architecture:** MusicCubit 持有播放、队列和账号级 MusicShelf。页面订阅状态，Android 桥接系统控制。
**Tech Stack:** Flutter、flutter_bloc、SharedPreferences、Android。

## Global Constraints

保持 Web、浅深主题、中英文、账号隔离。仅使用已发现的 Song、Stream、Cover，不写 NAS，不记录会话链接。参见 ../specs/2026-12-26-music-player-design.md。

### 1 播放状态和持久化
- [x] test/core/music_player_test.dart 增加重复曲目移动、删除、定时和账号隔离断言，运行 flutter test --no-pub test/core/music_player_test.dart 确认失败。
- [x] 修改 music_cubit.dart，新增 music_shelf.dart，按队列索引跟踪当前项，首次播放成功记历史，main.dart 注入账号范围。
- [x] 重跑测试，核实移动不重启解码、清空停止。
### 2 播放页
- [x] 先测歌词时间和无封面回退，确认失败。
- [x] 在 features/music/pages/player.dart 拆出迷你条、流光页、歌词、队列和定时，复测小屏和减少动态效果。
### 3 曲库
- [x] 扩充 test/core/music_test.dart，验证分类与收藏入口缺失。
- [x] 更新 music_page.dart，按已载入元数据分组，接入本机歌单、最近和长按操作，复测搜索与空状态。
### 4 Android
- [x] 测试媒体命令路由及停播清理，验证失败后实现 Android 媒体服务与 Dart 桥，未就绪沿用暂停。
- [x] flutter analyze --no-pub、flutter test --no-pub、JDK 21 flutter build apk --release --no-pub。核对权限、退出与跨平台回退，记录真机待验项。
