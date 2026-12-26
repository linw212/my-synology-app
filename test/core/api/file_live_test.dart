import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';

import 'live_nas.dart';

void main() {
  if (!runNasTests) {
    test('NAS 真机回归', () {}, skip: '需要显式指定 --dart-define=RUN_NAS_TESTS=true');
    return;
  }

  const server = nasServer;
  final api = SynologyApi(createApiDio());

  late String sid;
  final folderName = 'zzz_apptest_${DateTime.now().microsecondsSinceEpoch}';
  final testFolder = '/home/$folderName';
  var created = false;

  setUpAll(() async {
    sid = await loginToTestNas(session: '');
  });

  tearDownAll(() async {
    if (!created) return;
    try {
      await api.delete(
          server: server, sid: sid, paths: testFolder, recursive: true);
      debugPrint('已清理 $testFolder');
    } catch (e) {
      debugPrint('清理失败（可能已不存在）: $e');
    }
  });

  test('创建测试文件夹', () async {
    await api.createFolder(
        server: server, sid: sid, folderPath: '/home', name: folderName);
    created = true;
  });

  test('上传文件到测试夹', () async {
    await api.upload(
      server: server,
      sid: sid,
      destFolderPath: testFolder,
      fileName: 'apptest.txt',
      fileBytes: utf8.encode('hello from app test'),
    );
  });

  test('重命名文件', () async {
    await api.rename(
      server: server,
      sid: sid,
      path: '$testFolder/apptest.txt',
      newName: 'apptest_renamed.txt',
    );
  });

  test('搜索任务创建与停止（命中依赖 NAS 索引，仅信息输出）', () async {
    final start = await api.startSearch(
        server: server,
        sid: sid,
        folderPath: testFolder,
        pattern: 'apptest_renamed');
    final taskId = start['taskid'] as String;
    expect(taskId, isNotEmpty, reason: '搜索任务应成功创建');

    // 命中与否取决于 NAS 搜索索引的最终一致性（已观察到同一请求
    // 不同时刻返回不同结果），此处仅记录结果供人工参考
    for (var i = 0; i < 6; i++) {
      await Future.delayed(const Duration(milliseconds: 1500));
      try {
        final results = await api.getSearchResults(
            server: server, sid: sid, taskId: taskId, offset: 0, limit: 10);
        final files = results['files'] as List? ?? const [];
        if (files.isNotEmpty) {
          debugPrint('搜索命中 ${files.length} 项: '
              '${files.map((f) => (f as Map)['name']).toList()}');
          break;
        }
      } catch (_) {
        // 负载高时查询可能短暂失败
      }
    }
    await api.stopSearch(server: server, sid: sid, taskId: taskId);
  });

  test('创建共享链接并删除', () async {
    final link = await api.createSharingLink(
        server: server, sid: sid, path: '$testFolder/apptest_renamed.txt');
    debugPrint('共享链接创建: ${link['id'] ?? link['url'] ?? link.keys.toList()}');
    expect(link, isNotEmpty);
    final linkId = link['id']?.toString();
    if (linkId != null) {
      await api.deleteSharingLink(server: server, sid: sid, linkId: linkId);
      debugPrint('共享链接已删除');
    }
  });

  test('删除文件', () async {
    await api.delete(
        server: server, sid: sid, paths: '$testFolder/apptest_renamed.txt');
  });
}
