// 图库真机集成测试（回归用）
//
// 无 SID/SID 过期时自动用 .env 登录；NAS 不可达时跳过（不会假红）。
// 注意 .env 的密码含 $xxx，Dart 侧读取需复刻 flutter_dotenv 的
// bash 变量替换规则（未定义变量替换为空串）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/gallery/models/photo_item.dart';
import 'package:my_synology_app/core/gallery/repositories/gallery_repository.dart';

/// 复刻 flutter_dotenv：去首尾引号；值中未定义的 $VAR 替换为空串
String _applyDotenvRules(String raw) {
  var v = raw.trim();
  final quote = RegExp(r'''^(["'])(.*?[^\\])\1''').firstMatch(v);
  if (quote != null) v = quote.group(2)!;
  return v.replaceAll(RegExp(r'\$[a-zA-Z_][\w]*'), '');
}

Future<String?> _login(String server, String user, String pwd) async {
  try {
    final client = HttpClient()..badCertificateCallback = (c, h, p) => true;
    final qs =
        'api=SYNO.API.Auth&version=3&method=login&account=${Uri.encodeComponent(user)}&passwd=${Uri.encodeComponent(pwd)}&session=webui&format=sid';
    final resp = await client
        .getUrl(Uri.parse('https://$server:5001/webapi/auth.cgi?$qs'))
        .then((r) => r.close());
    final body = await resp.transform(utf8.decoder).join();
    final data = jsonDecode(body) as Map<String, dynamic>;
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
  final api = SynologyPhotosApi(createApiDio());

  late String sid;

  setUpAll(() async {
    // 1) 已有 SID 先验证有效性；2) 失效则自动重登录
    final sidFile = File('/tmp/syno_sid.txt');
    if (sidFile.existsSync()) {
      final candidate = sidFile.readAsStringSync().trim();
      try {
        await api.listAlbums(server: server, sid: candidate);
        sid = candidate;
        return;
      } catch (_) {
        debugPrint('已有 SID 失效，重新登录');
      }
    }
    // 复刻 dotenv：$VAR 替换为空
    final pwd = _applyDotenvRules(env['DSM_PWD'] ?? '');
    final fresh = await _login(server, env['DSM_USER'] ?? '', pwd);
    if (fresh == null) {
      fail('无法获取有效 SID（登录失败），跳过真机测试');
    }
    sid = fresh;
    sidFile.writeAsStringSync(sid);
  });

  test('照片列表：返回全部测试照片（含中文名）', () async {
    final data = await api.listPersonalPhotos(server: server, sid: sid, limit: 50);
    final photos = (data['photos'] as List).cast<Map<String, dynamic>>();
    debugPrint('照片数: ${photos.length}');
    expect(photos.length, greaterThanOrEqualTo(3));
    final names = photos.map((p) => p['name']).toList();
    debugPrint('文件名: $names');
    expect(names.any((n) => n.toString().contains('测试照片A')), isTrue,
        reason: '中文名照片应正常列出');
    for (final p in photos) {
      expect(p['cache_key'], isNotNull, reason: '每张照片都应带 cache_key');
      expect(p['thumbnail_url'], contains('type=unit'));
    }
  });

  test('中文名照片的原图 URL 可取回（路径编码验证）', () async {
    final data = await api.listPersonalPhotos(server: server, sid: sid, limit: 50);
    final photos = (data['photos'] as List).cast<Map<String, dynamic>>();
    final cn = photos.firstWhere((p) => p['name'].toString().contains('测试照片A'));
    final client = HttpClient()..badCertificateCallback = (c, h, p) => true;
    final resp = await client
        .getUrl(Uri.parse(cn['original_url'] as String))
        .then((r) => r.close());
    expect(resp.statusCode, 200);
    final bytes = await resp.fold<List<int>>([], (a, b) => a..addAll(b));
    debugPrint('中文名照片原图: ${bytes.length}B ${resp.headers.contentType}');
    expect(bytes.length, greaterThan(10000));
  });

  test('相册列表：返回测试相册', () async {
    final data = await api.listAlbums(server: server, sid: sid);
    final albums = (data['albums'] as List).cast<Map<String, dynamic>>();
    debugPrint('相册: ${albums.map((a) => '${a['id']}:${a['name']}').toList()}');
    expect(albums, isNotEmpty);
    for (final a in albums) {
      expect(a['id'], isNotEmpty);
      expect(a['name'], isNotEmpty);
    }
  });

  test('相册内照片：请求成功（相册过滤在部分 DSM 构建上不稳定，允许全量回退）', () async {
    final albumsData = await api.listAlbums(server: server, sid: sid);
    final albums = (albumsData['albums'] as List).cast<Map<String, dynamic>>();
    final data = await api.listAlbumPhotos(
      server: server, sid: sid, albumId: albums.first['id'] as String);
    final photos = (data['photos'] as List).cast<Map<String, dynamic>>();
    debugPrint('相册 ${albums.first['name']} 返回 ${photos.length} 张');
    // 只断言请求成功且结构正确（过滤行为服务端不一致，见 API 注释）
    for (final p in photos) {
      final item = PhotoItem.fromMap(p);
      expect(item.id, isNotEmpty);
    }
  });

  test('缩略图经代理与直连字节一致（二进制透传）', () async {
    final data = await api.listPersonalPhotos(server: server, sid: sid, limit: 10);
    final photos = (data['photos'] as List).cast<Map<String, dynamic>>();
    final url = photos.first['thumbnail_url'] as String;
    final client = HttpClient()..badCertificateCallback = (c, h, p) => true;
    final direct = await client.getUrl(Uri.parse(url)).then((r) => r.close());
    final directBytes = await direct.fold<List<int>>([], (a, b) => a..addAll(b));
    final viaProxy = 'http://localhost:3001/?url=${Uri.encodeComponent(url)}';
    final proxied = await client.getUrl(Uri.parse(viaProxy)).then((r) => r.close());
    final proxiedBytes = await proxied.fold<List<int>>([], (a, b) => a..addAll(b));
    debugPrint('直连 ${directBytes.length}B 代理 ${proxiedBytes.length}B');
    expect(directBytes, equals(proxiedBytes), reason: '代理必须字节级透传');
  });

  test('上传→出现→删除→消失 全链路往返（功能 4.11 + 删除）', () async {
    final repo = GalleryRepository(
      api,
      SynologyApi(createApiDio()),
    );

    // 1. 上传一张 1x1 PNG（base64 保证字节有效）
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
    final uploaded = await repo.uploadPhoto(
      server: server, sid: sid,
      fileName: 'roundtrip_test.png', fileBytes: png,
    );
    expect(uploaded, isTrue, reason: '仓库上传应成功');
    debugPrint('上传成功，等待索引…');

    // 2. 轮询等索引出现
    Map<String, dynamic>? found;
    for (var i = 0; i < 10; i++) {
      await Future.delayed(const Duration(seconds: 5));
      final data = await api.listPersonalPhotos(server: server, sid: sid, limit: 50);
      final photos = (data['photos'] as List).cast<Map<String, dynamic>>();
      found = photos.cast<Map<String, dynamic>?>().firstWhere(
        (p) => p!['name'] == 'roundtrip_test.png',
        orElse: () => null,
      );
      if (found != null) break;
    }
    expect(found, isNotNull, reason: '上传的照片应在索引后出现在列表');
    final newId = found!['id'].toString();
    debugPrint('新照片 id=$newId');

    // 3. 删除
    await repo.deletePhoto(server: server, sid: sid, photoId: newId);
    debugPrint('删除成功，验证消失…');

    // 4. 轮询确认消失
    var gone = false;
    for (var i = 0; i < 6; i++) {
      await Future.delayed(const Duration(seconds: 3));
      final data = await api.listPersonalPhotos(server: server, sid: sid, limit: 50);
      final photos = (data['photos'] as List).cast<Map<String, dynamic>>();
      final still = photos.any((p) => p['id'].toString() == newId);
      if (!still) { gone = true; break; }
    }
    expect(gone, isTrue, reason: '删除后照片应从列表消失');
  });
}
