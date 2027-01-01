import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_catalog.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';

const png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const path = '/webman/3rdparty/AudioStation/images/icon_72.png';

Dio transport(List<RequestOptions> requests, {Uint8List? body}) => Dio()
  ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    requests.add(options);
    handler.resolve(Response(
        requestOptions: options,
        statusCode: 200,
        data: ResponseBody.fromBytes(body ?? base64Decode(png), 200)));
  }));

void main() {
  test('已安装和目录识别 DSM 多尺寸及纯 base64 图标，忽略无效内容', () {
    final item = NasPackage.parse({
      'id': 'Demo',
      'additional': {'icon_256': png}
    })!;
    expect(item.withUpdateVersion('2').icon, base64Decode(png));
    final entry = CatalogEntry.parse({
      'id': 'Demo',
      'icon': {'72': 'data:image/png;base64,$png'}
    }, {})!;
    expect(entry.icon, base64Decode(png));
    for (final data in [
      'data:image/png;base64,AA==',
      'x' * 350001,
      'data:image/svg+xml;base64,$png'
    ]) {
      expect(packageIcon(data), isNull);
    }
  });

  test('仅允许 DSM 同源静态图片，并限制响应体和类型', () async {
    final requests = <RequestOptions>[];
    final repo =
        PackageRepository(transport(requests), 'https://nas.invalid/dsm', '');
    addTearDown(repo.close);
    for (final address in [
      'https://bad.invalid$path',
      '//bad.invalid$path',
      'https://nas.invalid:5001$path',
      'https://other@nas.invalid$path',
      '$path?_sid=x',
      '/webapi/entry.cgi',
      '/webman/../other.png',
      '/webman/%2e%2e/other.png'
    ]) {
      expect(await repo.loadIcon(address), isNull, reason: address);
    }
    expect(requests, isEmpty);
    const remote = 'https://nas.invalid/dsm$path';
    final results =
        await Future.wait([repo.loadIcon(remote)!, repo.loadIcon(path)!]);
    expect(results.first, base64Decode(png));
    expect(results.last, same(results.first));
    expect(requests, hasLength(1));
    for (final body in [
      Uint8List(262145)..setAll(0, base64Decode(png)),
      Uint8List.fromList(utf8.encode('<html>login</html>'))
    ]) {
      final invalid = PackageRepository(
          transport(requests, body: body), 'https://nas.invalid/dsm', '');
      addTearDown(invalid.close);
      expect(await invalid.loadIcon(path), isNull);
    }
  });

  test('list 不再请求 icon，遇 120 时降级为基础字段且不中断列表', () async {
    final calls = <List>[];
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        if (r.method == 'POST') {
          calls.add(jsonDecode(r.data['additional']) as List);
        }
        final body = r.method == 'GET'
            ? {
                'success': true,
                'data': {
                  'SYNO.Core.Package': {'path': 'entry.cgi', 'maxVersion': 2}
                }
              }
            : calls.length == 1
                ? {
                    'success': false,
                    'error': {'code': 120}
                  }
                : {
                    'success': true,
                    'data': {
                      'packages': [
                        {
                          'id': 'Demo',
                          'startable': true,
                          'status': 'running',
                        }
                      ]
                    }
                  };
        h.resolve(Response(requestOptions: r, data: body, statusCode: 200));
      }));
    final repo = PackageRepository(dio, 'https://nas.invalid', 'secret-sid');
    addTearDown(repo.close);
    final items = await repo.list();
    expect(items.items.single.id, 'Demo');
    expect(calls, hasLength(2));
    expect(calls.first, isNot(contains('icon')));
    expect(calls.first, contains('installed_info'));
    expect(calls.last, isNot(contains('installed_info')));
    expect(calls.last, contains('status'));
  });

  test('通过同源 POST 调用 Thumb 与 Thumb.Server，限制 6 并发并缓存', () async {
    final requests = <RequestOptions>[];
    var inFlight = 0;
    var maxInFlight = 0;
    final gates = <Completer<void>>[];
    final sixInFlight = Completer<void>();
    var hold = true;

    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) async {
        if (r.uri.path.endsWith('/query.cgi')) {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {
              'SYNO.Core.Package': {
                'path': 'entry.cgi',
                'maxVersion': 2,
                'requestFormat': 'JSON'
              },
              'SYNO.Core.Package.Server': {
                'path': 'entry.cgi',
                'maxVersion': 2,
                'requestFormat': 'JSON'
              },
              'SYNO.Core.Package.Thumb': {
                'path': 'entry.cgi',
                'maxVersion': 1,
                'requestFormat': 'JSON'
              },
              'SYNO.Core.Package.Thumb.Server': {
                'path': 'entry.cgi',
                'maxVersion': 1,
                'requestFormat': 'JSON'
              },
            }
          }));
          return;
        }
        requests.add(r);
        final api = r.data is Map ? r.data['api'] : null;
        if (api == 'SYNO.Core.Package') {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {'packages': []}
          }));
          return;
        }
        if (api == 'SYNO.Core.Package.Server') {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {'packages': [], 'categories': []}
          }));
          return;
        }
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        if (inFlight == 6 && !sixInFlight.isCompleted) {
          sixInFlight.complete();
        }
        if (hold) {
          final gate = Completer<void>();
          gates.add(gate);
          await gate.future;
        }
        inFlight--;
        h.resolve(Response(
            requestOptions: r,
            statusCode: 200,
            data: ResponseBody.fromBytes(base64Decode(png), 200)));
      }));

    final repo =
        PackageRepository(dio, 'https://nas.invalid/dsm', 'secret-sid');
    addTearDown(repo.close);
    await repo.list(discover: true);
    await repo.readCatalog();

    final installed = NasPackage.parse({'id': 'DemoPkg', 'version': '1.0-1'})!;
    final entry = CatalogEntry.parse({
      'id': 'RemotePkg',
      'dname': 'Remote',
      'version': '2.0-1',
      'thumbnail_retina': [
        'https://packages.example.invalid/RemotePkg/thumb_256.png'
      ],
    }, {})!;

    final futures = <Future<Uint8List?>>[
      repo.loadInstalledThumb(installed)!,
      repo.loadCatalogThumb(entry)!,
      for (var i = 0; i < 8; i++)
        repo.loadInstalledThumb(
            NasPackage.parse({'id': 'Pkg$i', 'version': '1.0'})!)!,
    ];
    await sixInFlight.future.timeout(const Duration(seconds: 5));
    // Give the event loop a chance to confirm queued requests stay capped at 6.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(maxInFlight, 6);
    hold = false;
    for (final gate in gates) {
      gate.complete();
    }
    final results = await Future.wait(futures);
    expect(results.every((b) => b != null), isTrue);

    final thumbReq =
        requests.firstWhere((r) => r.data['api'] == 'SYNO.Core.Package.Thumb');
    expect(thumbReq.method, 'POST');
    expect(thumbReq.uri.toString(), 'https://nas.invalid/dsm/webapi/entry.cgi');
    expect(thumbReq.uri.toString(), isNot(contains('secret-sid')));
    expect(thumbReq.followRedirects, isFalse);
    expect(thumbReq.data['method'], 'get');
    expect(thumbReq.data['name'], '"DemoPkg"');
    expect(thumbReq.data['ver'], '"1.0-1"');
    expect(thumbReq.data['size'], '128');
    expect(thumbReq.data['_sid'], 'secret-sid');

    final srvReq = requests
        .firstWhere((r) => r.data['api'] == 'SYNO.Core.Package.Thumb.Server');
    expect(srvReq.method, 'POST');
    expect(srvReq.uri.toString(), 'https://nas.invalid/dsm/webapi/entry.cgi');
    expect(srvReq.uri.toString(), isNot(contains('secret-sid')));
    expect(srvReq.followRedirects, isFalse);
    expect(srvReq.data['name'], '"RemotePkg"');
    expect(srvReq.data['ver'], '"2.0-1"');
    expect(srvReq.data['link'],
        '"https://packages.example.invalid/RemotePkg/thumb_256.png"');
    expect(srvReq.data['size'], '128');
    expect(srvReq.data['bls'], 'true');
    expect(srvReq.data['_sid'], 'secret-sid');

    // Repeat loads hit cache without extra requests.
    final countBefore = requests.length;
    expect(repo.cachedInstalledThumb(installed), base64Decode(png));
    expect(await repo.loadInstalledThumb(installed), base64Decode(png));
    expect(repo.cachedCatalogThumb(entry), base64Decode(png));
    expect(await repo.loadCatalogThumb(entry), base64Decode(png));
    expect(requests.length, countBefore);
  });

  test('临时失败的图标在刷新前不重发，手动刷新后重试并保留已成功缓存', () async {
    const demoPath = '/webman/3rdparty/Demo/images/icon_72.png';
    const largePath = '/webman/3rdparty/Large/images/icon_72.png';
    final requests = <String>[];
    var failDemo = true;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        if (r.uri.path.endsWith('/query.cgi')) {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {
              'SYNO.Core.Package': {'path': 'entry.cgi', 'maxVersion': 2}
            }
          }));
          return;
        }
        if (r.method == 'POST') {
          h.resolve(Response(requestOptions: r, statusCode: 200, data: {
            'success': true,
            'data': {'packages': []}
          }));
          return;
        }
        requests.add(r.uri.path);
        if (r.uri.path.endsWith(largePath)) {
          h.resolve(Response(
              requestOptions: r,
              statusCode: 200,
              data: ResponseBody.fromBytes(base64Decode(png), 200, headers: {
                Headers.contentLengthHeader: ['300000']
              })));
          return;
        }
        if (r.uri.path.endsWith(demoPath) && failDemo) {
          h.resolve(Response(requestOptions: r, statusCode: 500));
          return;
        }
        h.resolve(Response(
            requestOptions: r,
            statusCode: 200,
            data: ResponseBody.fromBytes(base64Decode(png), 200)));
      }));
    final repo = PackageRepository(dio, 'https://nas.invalid/dsm', '');
    addTearDown(repo.close);

    expect(await repo.loadIcon(path), base64Decode(png));
    expect(repo.cachedIcon(path), base64Decode(png));
    expect(await repo.loadIcon(largePath), isNull);
    expect(await repo.loadIcon(demoPath), isNull);
    expect(repo.cachedIcon(demoPath), isNull);
    // Repeated load before manual refresh must not reissue the request.
    expect(await repo.loadIcon(demoPath), isNull);
    expect(requests.where((p) => p.endsWith(demoPath)), hasLength(1));

    failDemo = false;
    await repo.list(discover: true);
    expect(await repo.loadIcon(demoPath), base64Decode(png));
    expect(repo.cachedIcon(demoPath), base64Decode(png));
    expect(requests.where((p) => p.endsWith(demoPath)), hasLength(2));
    // Previously cached success must survive clearFailures().
    expect(await repo.loadIcon(path), base64Decode(png));
    expect(requests.where((p) => p.endsWith(path)), hasLength(1));
  });
}
