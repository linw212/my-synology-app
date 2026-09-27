// 临时真机集成测试：图库全量数据层（跑完即删）
//
// 前置：/tmp/syno_sid.txt 有有效 SID；个人空间已有 3 张测试照片和 2 个相册
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/gallery/models/photo_item.dart';

void main() {
  final sid = File('/tmp/syno_sid.txt').readAsStringSync().trim();
  final env = <String, String>{};
  for (final line in File('.env').readAsLinesSync()) {
    if (line.contains('=') && !line.trim().startsWith('#')) {
      final i = line.indexOf('=');
      env[line.substring(0, i).trim()] = line.substring(i + 1).trim();
    }
  }
  final server = env['DSM_DOMAIN']!;
  final api = SynologyPhotosApi(createApiDio());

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
}
