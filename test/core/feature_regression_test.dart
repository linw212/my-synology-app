import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/downloads/bloc/download_bloc.dart';
import 'package:my_synology_app/core/file/bloc/file_bloc.dart';
import 'package:my_synology_app/core/file/repositories/file_repository.dart';
import 'package:my_synology_app/core/gallery/bloc/gallery_bloc.dart';
import 'package:my_synology_app/core/gallery/repositories/gallery_repository.dart';
import 'package:my_synology_app/core/settings/preferences.dart';
import 'package:my_synology_app/core/system/models/metrics_history.dart';
import 'package:my_synology_app/core/system/models/system_info.dart';
import 'package:my_synology_app/core/system/repositories/system_repository.dart';
import 'package:my_synology_app/core/utils/session_error_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uri target(RequestOptions r) => WebProxyHelper.isProxyUri(r.uri)
    ? Uri.parse(r.uri.queryParameters['url']!)
    : r.uri;

void main() {
  late Dio dio;
  late SynologyApi api;
  late SynologyPhotosApi photos;
  late List<RequestOptions> calls;
  late FutureOr<Object> Function(RequestOptions) respond;
  const server = 'https://test.invalid:444/dsm';
  const sid = 'session';
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    respond = (_) => <String, dynamic>{};
    dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (req, handler) async {
        calls.add(req);
        final result = await respond(req);
        handler.resolve(Response(
            requestOptions: req,
            data: <String, dynamic>{'success': true, 'data': result}));
      }));
    api = SynologyApi(dio);
    photos = SynologyPhotosApi(dio);
  });

  test('SID 错误只按完整错误码判断，忽略地址和文件名中的数字', () {
    for (final e in ['获取系统信息失败: 119', '{"code":119}', 119]) {
      expect(SynologyErrorHelper.isSessionExpired(e), isTrue);
    }
    for (final e in [
      'https://nas:119/path',
      '1190',
      'Exception: file-119',
      '失败: 105'
    ]) {
      expect(SynologyErrorHelper.isSessionExpired(e), isFalse);
    }
  });

  test('移动任务使用绝对地址，保留路径中的逗号和引号，拒绝递归移动', () async {
    respond = (_) => {'taskid': '42'};
    const paths = ['/home/a,b', '/home/"photo"'];
    expect(
        await api.copyMove(
            server: server,
            sid: sid,
            paths: paths,
            destFolder: '/target',
            move: true),
        '42');
    final r = calls.single;
    expect(target(r).toString(), '$server/webapi/entry.cgi');
    expect(r.data['api'], 'SYNO.FileStation.CopyMove');
    expect(jsonDecode(r.data['path']), paths);
    expect(jsonDecode(r.data['dest_folder_path']), '/target');
    expect(r.data['remove_src'], 'true');
    await expectLater(
        api.copyMove(
            server: server,
            sid: sid,
            paths: paths,
            destFolder: '/home/a,b/nested',
            move: true),
        throwsFormatException);
    expect(calls, hasLength(1));
  });

  test('共享链接从 links 读取，密码只在表单内，过期日期为日历日期', () async {
    respond = (_) => {
          'links': [
            {'url': 'https://share.invalid/d'}
          ]
        };
    final link = await api.createSharingLink(
        server: server, sid: sid, path: '/a', validDays: 7, password: 'secret');
    expect(link['url'], 'https://share.invalid/d');
    expect(calls.single.uri.toString(), isNot(contains('secret')));
    expect(calls.single.data['password'], 'secret');
    expect(jsonDecode(calls.single.data['path']), '/a');
    expect(jsonDecode(calls.single.data['date_expired']),
        matches(RegExp(r'^\d{4}-\d\d-\d\d$')));
  });

  test('搜索翻页直到 finished，保留关键词并释放任务', () async {
    respond = (r) {
      final q = target(r).queryParameters;
      switch (q['method']) {
        case 'start':
          return {'taskid': 's1'};
        case 'list':
          final a = q['offset'] == '0';
          return {
            'total': 2,
            'finished': !a,
            'files': [
              {'path': a ? '/a' : '/b'}
            ]
          };
        default:
          return <String, dynamic>{};
      }
    };
    final bloc =
        FileBloc(repository: FileRepository(api), server: server, sid: sid);
    addTearDown(bloc.close);
    await bloc.stream.firstWhere((s) => s is FileSharesLoaded);
    bloc.add(FileSearchStart(keyword: 'find'));
    final state =
        await bloc.stream.firstWhere((s) => s is FileSearchLoaded && s.finished)
            as FileSearchLoaded;
    expect(state.keyword, 'find');
    expect(state.files.map((e) => e.path), ['/a', '/b']);
    expect(target(calls.last).queryParameters['method'], 'stop');
  });

  test('下载重试后重新读取传输详情并合计上下行速度', () async {
    respond = (r) => r.data['method'] == 'list'
        ? {
            'tasks': [
              for (final id in [1, 2])
                {
                  'id': 'db_$id',
                  'size': '100',
                  'status': 'downloading',
                  'additional': {
                    'transfer': {
                      'size_downloaded': '25',
                      'speed_download': 10,
                      'speed_upload': '4'
                    },
                    'detail': {
                      'uri': 'https://test.invalid',
                      'create_time': '1700000000'
                    }
                  }
                }
            ]
          }
        : [
            {'error': 0}
          ];
    final bloc = DownloadBloc(api: api, server: server, sid: sid);
    addTearDown(bloc.close);
    bloc.add(DownloadRetryTask(taskId: 'db_1'));
    final state = await bloc.stream.firstWhere((s) => s is DownloadLoaded)
        as DownloadLoaded;
    expect(calls.first.data['method'], 'resume');
    expect(calls.last.data['additional'], 'detail,transfer');
    expect(state.stat.speedDownload, 20);
    expect(state.stat.speedUpload, 8);
    expect(state.tasks.first.progress, 0.25);
    expect(state.tasks.first.createTime?.millisecondsSinceEpoch, 1700000000000);
  });

  test('种子文件使用 multipart，单项错误不能当作成功', () async {
    await api.createDownloadTask(
        server: server,
        sid: sid,
        uri: '',
        fileName: 'test.torrent',
        fileBytes: [1, 2, 3]);
    final body = calls.single.data as FormData;
    expect(body.files.single.value.filename, 'test.torrent');
    expect(Map.fromEntries(body.fields), isNot(contains('uri')));
    expect((await body.readAsBytes()).last, 10);
    await expectLater(
        api.createDownloadTask(
            server: server,
            sid: sid,
            uri: '',
            fileName: 'x.txt',
            fileBytes: [1]),
        throwsFormatException);
    respond = (_) => [
          {'error': 405}
        ];
    await expectLater(
        api.pauseDownloadTask(server: server, sid: sid, taskId: 'db_1'),
        throwsException);
  });

  test('相册增删改、封面和共享空间请求分开编码', () async {
    await photos.createAlbum(server, sid, '旅程 "24"', [1, 2]);
    await photos.changeAlbumItems(server, sid, 7, [2], remove: true);
    await photos.renameAlbum(server, sid, 7, '旅行');
    await photos.setAlbumCover(server, sid, 7, 1);
    await photos.deleteAlbum(server, sid, 7);
    await photos.folders(server, sid, 0, true);
    expect(calls.map((r) => r.data['method']),
        ['create', 'delete_item', 'set_name', 'set_cover', 'delete', 'list']);
    expect(jsonDecode(calls.first.data['name']), '旅程 "24"');
    expect(jsonDecode(calls.first.data['item']), [1, 2]);
    expect(jsonDecode(calls[4].data['id']), [7]);
    expect(calls.last.data['api'], 'SYNO.FotoTeam.Browse.Folder');
    await photos.listAlbumPhotos(server: server, sid: sid, albumId: '7');
    expect(target(calls.last).queryParameters['album_id'], '7');
  });

  test('时间线的迟到响应不会覆盖当前相册视图', () async {
    final pending = Completer<Object>();
    final started = Completer<void>();
    respond = (r) {
      if (!started.isCompleted) {
        started.complete();
        return pending.future;
      }
      return {
        'list': [
          {'id': 7, 'name': 'album'}
        ]
      };
    };
    final bloc = GalleryBloc(
        repository: GalleryRepository(photos), server: server, sid: sid);
    await started.future;
    bloc.add(GalleryLoadAlbums());
    await bloc.stream.firstWhere((s) => s is GalleryAlbumsLoaded);
    pending.complete({'list': []});
    await Future<void>.delayed(Duration.zero);
    expect((bloc.state as GalleryAlbumsLoaded).albums.single.name, 'album');
    await bloc.close();
  });

  test('不同卷容量相等不能合并；同卷多个共享只计一次，未知归属不猜测', () async {
    Map<String, dynamic> share(String? path, int total, int? free) => {
          'additional': {
            if (path != null) 'real_path': path,
            'volume_status': {
              'totalspace': total,
              if (free != null) 'freespace': free
            }
          }
        };
    respond = (r) => {
          'shares': [
            share('/volume1/photo', 10000, 6000),
            share('/volume1/home', 10000, 5990),
            share('/volume2/video', 10000, 6000),
            share(null, 10000, 6000),
            share('/volume3/missing', 12000, null),
            share('/volume4/bad', 100, 101)
          ]
        };
    final rows = await SystemRepository(api)
        .getVolumeStatusViaFileStation(server: server, sid: sid);
    expect(jsonDecode(target(calls.single).queryParameters['additional']!),
        containsAll(['real_path', 'volume_status']));
    expect(rows.map((r) => r.name), ['/volume1', '/volume2']);
    expect(rows.fold<int>(0, (n, r) => n + r.totalSize), 20000);
    expect(rows.fold<int>(0, (n, r) => n + r.usedSize), 8000);
  });
  test('逐核指标只用已上报数据，内存数值与无数据区分', () {
    final usage = SystemUtilization.fromMap({
      'cpu': {
        'total': 33,
        'cores': [
          20,
          null,
          {'load': '46'}
        ]
      },
      'memory': {
        'total_real': 8192,
        'avail_real': 4096,
        'cached': 1024,
        'buffer': '768'
      },
      'disk': [
        {'device': 'sda'}
      ]
    });
    expect(usage.cpu.total, 33);
    expect(usage.cpu.coreLoads, {0: 20.0, 2: 46.0});
    expect(usage.memory.usedReal, 4);
    expect(usage.memory.availableKB, 4096);
    expect(usage.memory.cachedKB, 1024);
    expect(usage.memory.bufferKB, 768);
    expect(usage.disks.single.device, 'sda');
    final absent = SystemUtilization.fromMap({
      'cpu': {'cores': 8}
    });
    expect(absent.cpu.coreLoads, isEmpty);
    expect(absent.memory.availableKB, isNull);
  });
  test('Web 网络接口走代理，不丢失子路径与端口', () async {
    respond = (_) => {
          'interfaces': [
            {'id': 'eth0'}
          ]
        };
    final rows = await api.networkInterfaces(server: server, sid: sid);
    final req = calls.single;
    expect(target(req).path, '/dsm/webapi/entry.cgi');
    expect(target(req).queryParameters['method'], 'get');
    expect(WebProxyHelper.isProxyUri(req.uri), kIsWeb);
    expect(rows.single['id'], 'eth0');
  });
  test('监控兼容字符串数值，多网卡及交换空间，历史按时间截取并跨启动保留', () async {
    final usage = SystemUtilization.fromMap({
      'cpu': {'user_load': '3.5', 'system_load': 10},
      'network': [
        {'rx': '1', 'tx': 2},
        {'rx': 3, 'tx': 4}
      ],
      'memory': {
        'total_real': '102400',
        'real_usage': '25',
        'total_swap': '2048',
        'avail_swap': 512
      }
    });
    expect(usage.cpu.total, 13.5);
    expect(usage.memory.usagePercent, 25);
    expect(usage.memory.usedSwapKB, 1536);
    expect(usage.network.rx, 4);
    expect(usage.network.tx, 6);
    final prefs = await SharedPreferences.getInstance();
    final history = MetricsHistory(prefs, 'test');
    final now = DateTime(2026, 12, 24, 12);
    for (final minutes in [120, 5, 4, 0]) {
      history.record(now.subtract(Duration(minutes: minutes)), usage, 35);
    }
    expect(history.samples(1, now), hasLength(3));
    expect(history.samples(6, now), hasLength(4));
    expect(MetricsHistory(prefs, 'test').samples(6, now), hasLength(3));
    expect(MetricsHistory(prefs, 'other').samples(6, now), isEmpty);
  });

  test('网络超时立即生效，单次请求返回存储卷和硬盘', () async {
    final prefs = AppPreferences(await SharedPreferences.getInstance(),
        onTimeout: api.setTimeout);
    addTearDown(prefs.close);
    await prefs.setTimeout(60);
    expect(dio.options.receiveTimeout, const Duration(minutes: 1));
    respond = (_) => {
          'volumes': [
            {
              'size': {'total': '100', 'used': '30'}
            }
          ],
          'disks': [
            {'id': '1', 'temp': '38', 'bad_sector': '1', 'status': 'warning'}
          ]
        };
    final repo = SystemRepository(api);
    final volumes = await repo.getStorageUsage(server: server, sid: sid);
    expect(volumes.single.usedPercent, 30);
    expect(repo.disks.single.temperature, 38);
    expect(repo.disks.single.isHealthy, isFalse);
    expect(calls, hasLength(1));
  });

  test('上传回调显示真实进度，取消后只恢复目录', () async {
    final pending = Completer<Object>();
    respond = (r) {
      if (r.method == 'POST') {
        r.onSendProgress?.call(30, 100);
        return pending.future;
      }
      return <String, dynamic>{};
    };
    final bloc =
        FileBloc(repository: FileRepository(api), server: server, sid: sid);
    addTearDown(bloc.close);
    await bloc.stream.firstWhere((s) => s is FileSharesLoaded);
    final progress =
        bloc.stream.firstWhere((s) => s is FileUploading && s.progress > 0);
    bloc.add(FileUpload(
        destFolderPath: '/home', fileName: 'sample.txt', fileBytes: [1, 2, 3]));
    expect((await progress as FileUploading).progress, 0.3);
    final next = bloc.stream.firstWhere((s) => s is FileMessage);
    bloc.cancelUpload();
    pending.complete(<String, dynamic>{});
    expect((await next as FileMessage).message, '已取消上传');
    await bloc.stream.firstWhere((s) => s is FileSharesLoaded);
  });

  test('后台任务支持列出并停止指定复制任务', () async {
    respond = (_) => {
          'tasks': [
            {
              'api': 'SYNO.FileStation.CopyMove',
              'progress': 0.25,
              'taskid': 'a'
            }
          ]
        };
    final tasks = await api.getBackgroundTasks(server: server, sid: sid);
    expect(tasks.single['progress'], 0.25);
    expect(target(calls.first).queryParameters['api'],
        'SYNO.FileStation.BackgroundTask');
    await api.stopBackgroundTask(server: server, sid: sid, taskId: 'a');
    final q = target(calls.last).queryParameters;
    expect(q['api'], 'SYNO.FileStation.CopyMove');
    expect(q['method'], 'stop');
    expect(q['taskid'], 'a');
  });

  test('拒绝包含会话参数的共享链接', () async {
    respond = (_) => {
          'links': [
            {'url': 'https://nas.invalid/?_sid=private'}
          ]
        };
    await expectLater(
        api.createSharingLink(server: server, sid: sid, path: '/x'),
        throwsException);
  });
}
