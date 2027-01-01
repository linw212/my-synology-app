import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/packages/package_cubit.dart';
import 'package:my_synology_app/core/packages/package_repository.dart';

void main() {
  test('社区请求独立，失败、重试和过期不替换官方目录', () async {
    final calls = <RequestOptions>[];
    int? error;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        calls.add(r);
        final community = r.data?['blloadothers'] == 'true';
        h.resolve(Response(
            requestOptions: r,
            data: community && error != null
                ? {
                    'success': false,
                    'error': {'code': error}
                  }
                : {
                    'success': true,
                    'data': r.method == 'GET'
                        ? {
                            'SYNO.Core.Package.Server': {
                              'path': 'entry.cgi',
                              'maxVersion': 2
                            }
                          }
                        : {
                            'packages': [
                              {'id': 'Demo', 'source': 'syno', 'version': '1'},
                              if (community)
                                {
                                  'id': 'Demo',
                                  'source': 'others',
                                  'version': '99',
                                  'thumbnail': [
                                    'https://outside.invalid/image.png'
                                  ]
                                },
                            ]
                          }
                  }));
      }));
    var expired = 0;
    final parent = PackageCubit(
        PackageRepository(dio, 'https://nas.invalid', 'sid'), () => expired++);
    addTearDown(parent.close);
    await parent.loadCatalog();
    final official = parent.state;
    final browser = parent.communityBrowser();
    expect(calls, hasLength(2));
    expect(calls.last.data['blloadothers'], 'false');
    await browser.load();
    final entry = browser.state.entries.single;
    expect(entry.version, '99');
    expect(await browser.repository.loadCatalogThumb(entry), isNull);
    expect(calls, hasLength(4));
    expect(calls.last.data, containsPair('blloadothers', 'true'));
    expect(calls.last.data['method'], 'list');
    expect(calls.last.data['version'], '2');
    expect(
        calls.every((r) => r.uri.host == 'nas.invalid' && !r.followRedirects),
        isTrue);
    error = 105;
    await browser.load();
    expect(browser.state.error, isNotNull);
    expect(expired, 0);
    error = null;
    await browser.load();
    expect(browser.state.error, isNull);
    error = 119;
    await browser.load();
    expect(expired, 1);
    expect(parent.state, same(official));
    expect(parent.state.catalog!.find('Demo')!.version, '1');
  });
  test('关闭页面或会话取消社区请求，无重复加载和迟到回调', () async {
    for (final closeParent in [false, true]) {
      final started = Completer<RequestOptions>();
      final dio = Dio()
        ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
          started.complete(r);
        }));
      final parent = PackageCubit(
          PackageRepository(dio, 'https://nas.invalid', ''),
          () => fail('expired'));
      final browser = parent.communityBrowser();
      final loading = browser.load();
      final r = await started.future;
      await browser.load();
      if (closeParent) {
        await parent.close();
      } else {
        await browser.close();
      }
      expect(r.cancelToken!.isCancelled, isTrue);
      await loading;
      if (!closeParent) await parent.close();
    }
  });

  test('过滤官方来源，目录缩略图仅经由同源 NAS 代理请求', () async {
    final calls = <RequestOptions>[];
    final png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0];
    var onlyOfficial = true;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
        calls.add(r);
        if (r.method == 'GET') {
          h.resolve(Response(requestOptions: r, data: {
            'success': true,
            'data': {
              'SYNO.Core.Package.Server': {
                'path': 'entry.cgi',
                'maxVersion': 2
              },
              'SYNO.Core.Package.Thumb.Server': {
                'path': 'entry.cgi',
                'maxVersion': 1,
                'requestFormat': 'JSON'
              }
            }
          }));
          return;
        }
        if (r.data?['api'] == 'SYNO.Core.Package.Thumb.Server') {
          h.resolve(Response(
            requestOptions: r,
            statusCode: 200,
            data: ResponseBody.fromBytes(png, 200, headers: {
              Headers.contentTypeHeader: ['image/png']
            }),
          ));
          return;
        }
        h.resolve(Response(requestOptions: r, data: {
          'success': true,
          'data': {
            'packages': [
              {'id': 'Official', 'source': 'syno', 'version': '1.0'},
              if (!onlyOfficial)
                {
                  'id': 'CommunityApp',
                  'source': 'others',
                  'version': '2.0',
                  'thumbnail': ['https://outside.invalid/image.png']
                }
            ]
          }
        }));
      }));
    final parent = PackageCubit(
        PackageRepository(dio, 'https://nas.invalid', 'sid'),
        () => fail('expired'));
    addTearDown(parent.close);
    final browser = parent.communityBrowser();
    await browser.load();
    expect(browser.state.error, isNull);
    expect(browser.state.entries, isEmpty);

    onlyOfficial = false;
    await browser.load();
    final entry = browser.state.entries.single;
    expect(entry.id, 'CommunityApp');
    final bytes = await browser.repository.loadCatalogThumb(entry);
    expect(bytes, isNotNull);
    final thumbReq = calls
        .singleWhere((r) => r.data?['api'] == 'SYNO.Core.Package.Thumb.Server');
    expect(thumbReq.method, 'POST');
    expect(thumbReq.uri.host, 'nas.invalid');
    expect(thumbReq.path, endsWith('/webapi/entry.cgi'));
    expect(thumbReq.followRedirects, isFalse);
    expect(thumbReq.data['link'], '"https://outside.invalid/image.png"');
    expect(calls.any((r) => r.uri.host == 'outside.invalid'), isFalse);
  });
}
