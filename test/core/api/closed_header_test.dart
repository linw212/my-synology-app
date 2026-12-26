@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/utils/session_error_helper.dart';

void main() {
  test('真实 TCP 提前断开只重试一次只读查询，不重放登录、GET 删除或 POST 创建', () async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    final server = 'http://127.0.0.1:${http.port}';
    const sid = 'local-marker';
    final dio = createApiDio();
    addTearDown(() => dio.close(force: true));
    final api = SynologyApi(dio);
    final photos = SynologyPhotosApi(dio);
    final counts = <String, int>{};
    http.listen((r) async {
      final form = r.method == 'POST'
          ? Uri.splitQueryString(await utf8.decoder.bind(r).join())
          : r.uri.queryParameters;
      final key = "${form['api']}.${form['method']}";
      final n = counts.update(key, (v) => v + 1, ifAbsent: () => 1);
      if (n == 1 || form['method'] == 'info') {
        final socket = await r.response.detachSocket(writeHeaders: false);
        await socket.close();
        return;
      }
      r.response.headers.contentType = ContentType.json;
      r.response.write(jsonEncode({
        'success': true,
        'data': {'shares': [], 'tasks': [], 'list': []}
      }));
      await r.response.close();
    });
    await api.listSharedFolders(server: server, sid: sid);
    await api.listDownloadTasks(server: server, sid: sid);
    await photos.listPersonalPhotos(server: server, sid: sid);
    await photos.folder(server, sid, 0, shared: true);
    final failed = throwsA(isA<DioException>()
        .having(SynologyErrorHelper.message, '安全提示', contains('中断')));
    await expectLater(api.getSystemInfo(server: server, sid: sid), failed);
    await expectLater(
        api.login(
            server: server,
            username: 'local',
            password: 'test-only',
            session: 'webui'),
        failed);
    await expectLater(
        dio.get('$server/webapi/entry.cgi', queryParameters: {
          'api': 'SYNO.Foto.Browse.Item',
          'method': 'delete',
          '_sid': sid
        }),
        failed);
    await expectLater(
        api.createDownloadTask(
            server: server, sid: sid, uri: 'https://example.invalid'),
        failed);
    expect(counts, {
      'SYNO.FileStation.List.list_share': 2,
      'SYNO.DownloadStation.Task.list': 2,
      'SYNO.Foto.Browse.Item.list': 2,
      'SYNO.FotoTeam.Browse.Folder.get': 2,
      'SYNO.Core.System.info': 2,
      'SYNO.API.Auth.login': 1,
      'SYNO.Foto.Browse.Item.delete': 1,
      'SYNO.DownloadStation.Task.create': 1,
    });
  });
}
