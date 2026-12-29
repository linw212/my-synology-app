import 'package:my_synology_app/core/utils/session_error_helper.dart';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/config.dart';

const base = '/MySynology/Cinema';
const dir = '$base/libraries/lib/source';
CinemaSource source({String path = '/video', String? revision}) => CinemaSource(
    library: 'lib',
    id: 'source',
    name: '电影',
    type: 'movie',
    path: path,
    revision: revision);

class _Station extends Interceptor {
  final dirs = {'/MySynology', '/video'};
  final files = <String, String>{};
  Object? manager = true;
  bool writable = true;
  bool corrupt = false, expired = false;
  String? denied;
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final outer = options.uri.queryParameters;
    final q = outer.containsKey('url')
        ? Uri.parse(outer['url']!).queryParameters
        : outer;
    void respond(dynamic data) =>
        handler.resolve(Response(requestOptions: options, data: data));
    void success([Object? data]) => respond({'success': true, 'data': data});
    void error(int code) => respond({
          'success': false,
          'error': {'code': code}
        });
    switch (q['method']) {
      case 'get':
        success(<String, dynamic>{'is_manager': manager});
      case 'write':
        writable ? success() : error(407);
      case 'list':
        if (expired) return error(119);
        final path = q['folder_path']!;
        if (path == denied) return error(407);
        if (!dirs.contains(path)) return error(408);
        final items = [
          for (final f in [...dirs, ...files.keys])
            if (f.startsWith('$path/') &&
                !f.substring(path.length + 1).contains('/'))
              {
                'path': f,
                'name': f.split('/').last,
                'isdir': dirs.contains(f),
                'additional': {'size': utf8.encode(files[f] ?? '').length}
              }
        ];
        success(<String, dynamic>{
          'files': items.skip(int.parse(q['offset']!)).take(1).toList(),
          'total': items.length
        });
      case 'create':
        if (!dirs.contains(q['folder_path'])) return error(408);
        dirs.add('${q['folder_path']}/${q['name']}');
        success();
      case 'upload':
        final body = utf8.decode(options.data as List<int>);
        final folder =
            body.split('name="path"\r\n\r\n').last.split('\r\n').first;
        final name = body.split('filename="').last.split('"').first;
        files['$folder/$name'] =
            body.split('\r\n\r\n').last.split('\r\n').first;
        success();
      case 'download':
        final path = jsonDecode(q['path']!).single as String;
        respond(ResponseBody.fromBytes(
            utf8.encode(corrupt ? '{}' : files[path]!), 200));
      case 'rename':
        files['${q['path']!.substring(0, q['path']!.lastIndexOf('/'))}/${q['name']}'] =
            files.remove(q['path'])!;
        success();
      default:
        fail('Unexpected File Station operation');
    }
  }
}

void main() {
  late _Station station;
  late CinemaConfig config;
  setUp(() {
    station = _Station();
    config = CinemaConfig(SynologyApi(Dio()..interceptors.add(station)), 'nas',
        'private-session', base);
  });
  test('配置会话失效可识别', () async {
    station.expired = true;
    await expectLater(config.load(),
        throwsA(predicate<Object>(SynologyErrorHelper.isSessionExpired)));
  });
  test('只认管理员布尔值并复核目录写权限', () async {
    expect(await config.canManage(), isTrue);
    for (final role in [null, 'true', false]) {
      station.manager = role;
      expect(await config.canManage(), isFalse);
      await expectLater(config.save(source()), throwsStateError);
    }
    station.manager = true;
    station.writable = false;
    expect(await config.canManage(), isFalse);
    await expectLater(config.save(source()), throwsStateError);
    expect(station.dirs, hasLength(2));
  });
  test('首次读取无副作用，发布后按来源权限发现，删除仅写标记', () async {
    expect(await config.load(), isEmpty);
    expect(station.dirs, hasLength(2));
    await config.save(source());
    expect(station.files.values.single, isNot(contains('private-session')));
    station.manager = false;
    final current = (await config.load()).single;
    expect(current.name, '电影');
    station.denied = '/video';
    expect(await config.load(), isEmpty);
    station.denied = null;
    station.manager = true;
    await config.save(current, remove: true);
    expect(await config.load(), isEmpty);
    expect(station.files, hasLength(2));
    await expectLater(config.save(source()), throwsStateError);
  });
  test('回读不一致不发布，忽略临时文件和残缺版本', () async {
    station.corrupt = true;
    await expectLater(config.save(source()), throwsStateError);
    station.corrupt = false;
    station.files['$dir/config.bad.json'] = '{';
    expect(await config.load(), isEmpty);
  });
  test('拒绝越界路径', () async {
    for (final path in [
      '/video/../etc',
      '/video/%2e%2e',
      'https://example.org',
      base,
      '/video//foo'
    ]) {
      await expectLater(config.save(source(path: path)), throwsFormatException);
    }
    expect(station.files, isEmpty);
  });
  test('拒绝过期写入，分叉显示共同父版本，允许显式解决', () async {
    await config.save(source());
    final first = (await config.load()).single;
    await config.save(first);
    await expectLater(config.save(first), throwsStateError);
    final key = station.files.keys.last;
    final rev = key.split('.').reversed.elementAt(1);
    final other = CinemaSource.newId();
    station.files[key.replaceAll(rev, other)] =
        station.files[key]!.replaceAll(rev, other);
    final conflict = (await config.load()).single;
    expect(conflict.conflict, isTrue);
    await config.save(conflict);
    expect((await config.load()).single.conflict, isFalse);
  });
  test('缺失来源仅管理员可移除，拒绝访问时隐藏', () async {
    await config.save(source());
    station.dirs.remove('/video');
    station.manager = false;
    expect(await config.load(), isEmpty);
    station.manager = true;
    final missing = (await config.load()).single;
    station.denied = '/video';
    expect(await config.load(), isEmpty);
    await expectLater(config.save(missing, remove: true), throwsA(anything));
    station.denied = null;
    await config.save(missing, remove: true);
    expect(await config.load(), isEmpty);
  });
}
