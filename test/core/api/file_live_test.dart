// 文件模块真机回归测试：用与 App 完全相同的 API 代码对真机做安全操作。
// 全部操作限定在 /home/zzz_apptest 专用目录内，测试结束清理。
//
// NAS 不可达/登录失败时 fail（同图库 live 测试的自登录逻辑）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';

String _applyDotenvRules(String raw) {
  var v = raw.trim();
  final quote = RegExp(r'''^(["'])(.*?[^\\])\1''').firstMatch(v);
  if (quote != null) v = quote.group(2)!;
  return v.replaceAll(RegExp(r'\$[a-zA-Z_][\w]*'), '');
}

Future<String?> _login(String server, String user, String pwd) async {
  try {
    final client = HttpClient()..badCertificateCallback = (c, h, p) => true;
    final qs = 'api=SYNO.API.Auth&version=3&method=login'
        '&account=${Uri.encodeComponent(user)}&passwd=${Uri.encodeComponent(pwd)}'
        '&session=&format=sid';
    final resp = await client
        .getUrl(Uri.parse('https://$server:5001/webapi/auth.cgi?$qs'))
        .then((r) => r.close());
    final data =
        jsonDecode(await resp.transform(utf8.decoder).join()) as Map<String, dynamic>;
    if (data['success'] == true) return data['data']['sid'] as String;
    debugPrint('自动登录失败: ${data['error']}');
    return null;
  } catch (e) {
    debugPrint('登录请求异常: $e');
    return null;
  }
}

void main() {
  final env = <String, String>{};
  for (final line in File('.env').readAsLinesSync()) {
    if (line.contains('=') && !line.trim().startsWith('#')) {
      final i = line.indexOf('=');
      env[line.substring(0, i).trim()] = line.substring(i + 1).trim();
    }
  }
  final server = env['DSM_DOMAIN']!;
  final api = SynologyApi(createApiDio());

  late String sid;
  const testFolder = '/home/zzz_apptest';

  setUpAll(() async {
    // 独立 session 登录，避免与其他测试互踢
    final pwd = _applyDotenvRules(env['DSM_PWD'] ?? '');
    final fresh = await _login(server, env['DSM_USER'] ?? '', pwd);
    if (fresh == null) fail('无法获取有效 SID');
    sid = fresh;
  });

  tearDownAll(() async {
    // 清理测试目录（递归）
    try {
      await api.delete(
          server: server, sid: sid, paths: testFolder, recursive: true);
      debugPrint('已清理 $testFolder');
    } catch (e) {
      debugPrint('清理失败（可能已不存在）: $e');
    }
  });

  test('创建测试文件夹', () async {
    await api.createFolder(server: server, sid: sid, folderPath: '/home', name: 'zzz_apptest');
    final shares = await api.listSharedFolders(server: server, sid: sid);
    final names = ((shares['shares'] as List? ?? const []))
        .map((s) => (s as Map)['name'])
        .toList();
    debugPrint('根目录列表包含测试夹: ${names.contains('zzz_apptest')}');
  });

  test('上传文件到测试夹', () async {
    await api.upload(
      server: server, sid: sid,
      destFolderPath: testFolder,
      fileName: 'apptest.txt',
      fileBytes: utf8.encode('hello from app test'),
    );
  });

  test('重命名文件', () async {
    await api.rename(
      server: server, sid: sid,
      path: '$testFolder/apptest.txt',
      newName: 'apptest_renamed.txt',
    );
  });

  test('搜索任务创建与停止（命中依赖 NAS 索引，仅信息输出）', () async {
    final start = await api.startSearch(
        server: server, sid: sid, folderPath: testFolder, pattern: 'apptest_renamed');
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
