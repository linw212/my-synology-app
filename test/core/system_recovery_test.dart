import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/api/web_proxy_helper.dart';
import 'package:my_synology_app/core/system/bloc/system_bloc.dart';
import 'package:my_synology_app/core/system/repositories/system_repository.dart';

void main() {
  SystemBloc start(FutureOr<Object> Function(String api, String method) reply) {
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) async {
        final uri = WebProxyHelper.isProxyUri(r.uri)
            ? Uri.parse(r.uri.queryParameters['url']!)
            : r.uri;
        final fields = uri.queryParameters;
        final value = await reply(fields['api']!, fields['method']!);
        h.resolve(Response(
            requestOptions: r,
            data: value is int
                ? {
                    'success': false,
                    'error': {'code': value}
                  }
                : {'success': true, 'data': value}));
      }));
    final bloc = SystemBloc(
        repository: SystemRepository(SynologyApi(dio)),
        server: 'nas.invalid',
        sid: 'local');
    addTearDown(bloc.close);
    return bloc;
  }

  Future<SystemLoaded> done(SystemBloc bloc) =>
      bloc.stream.whereTypeLoaded().firstWhere((s) => s.pending.isEmpty);

  test('信息权限、实时指标和网络接口独立加载，存储兜底后允许重新检查权限', () async {
    var limited = true;
    final bloc = start((api, method) {
      if (api == 'SYNO.Core.System') return 105;
      if (api.endsWith('Utilization')) {
        return limited
            ? 105
            : {
                'cpu': {'total': 23}
              };
      }
      if (api.endsWith('Storage')) return limited ? 105 : {'volumes': []};
      if (api.endsWith('Network')) {
        return method == 'get'
            ? 103
            : {
                'interface': [
                  {'id': 'eth0'}
                ]
              };
      }
      return {
        'shares': [
          {
            'additional': {
              'real_path': '/volume1/shared',
              'volume_status': {'totalspace': '200', 'freespace': '50'}
            }
          }
        ]
      };
    });
    final first = await done(bloc);
    expect(first.errors[SystemPart.utilization], contains('权限'));
    expect(first.networkInterfaces!.single['id'], 'eth0');
    expect(first.storage!.single.usedSize, 150);
    expect(first.storageNoPermission, isTrue);
    limited = false;
    bloc.add(SystemRefresh());
    final next = await done(bloc);
    expect(next.errors.keys, [SystemPart.info]);
    expect(next.utilization!.cpu.total, 23);
    expect(next.storageNoPermission, isFalse);
    expect(next.storage, isEmpty);
  });

  test('慢接口不阻塞其余结果，旧请求不会覆盖手动重试', () async {
    var first = true;
    final pending = Completer<Object>();
    final bloc = start((api, method) {
      if (api.endsWith('Storage')) {
        return first ? pending.future : {'volumes': []};
      }
      if (api.endsWith('Network')) return {'interfaces': []};
      if (api.endsWith('Utilization')) {
        return first
            ? <String, dynamic>{}
            : {
                'cpu': {'total': 19}
              };
      }
      return {'model': 'Demo'};
    });
    final partial = await bloc.stream
        .whereTypeLoaded()
        .firstWhere((s) => s.pending.length == 1);
    expect(partial.pending, {SystemPart.storage});
    expect(partial.errors[SystemPart.utilization], contains('暂未返回'));
    expect(partial.networkInterfaces, isEmpty);
    first = false;
    bloc.add(SystemRefresh());
    final latest = await done(bloc);
    pending.complete(119);
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state, same(latest));
    expect(latest.utilization!.cpu.total, 19);
    expect(latest.errors, isEmpty);
  });

  test('File Station 容量兜底时会话失效，不显示成无权限或空卷', () async {
    final bloc = start((api, method) {
      if (api.endsWith('Storage')) return 105;
      if (api == 'SYNO.FileStation.List') return 119;
      return {
        'interfaces': [],
        'cpu': {'total': 19}
      };
    });
    await bloc.stream.firstWhere((s) => s is SystemSessionExpired);
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state, isA<SystemSessionExpired>());
  });
}

extension on Stream<SystemState> {
  Stream<SystemLoaded> whereTypeLoaded() =>
      where((s) => s is SystemLoaded).cast<SystemLoaded>();
}
