import 'dart:async';
import 'package:dio/dio.dart';
import 'package:my_synology_app/core/docker/docker_repository.dart';

const containerApi = 'SYNO.Docker.Container',
    projectApi = 'SYNO.Docker.Project',
    resourceApi = '$containerApi.Resource',
    packageApi = 'SYNO.Core.Package';

class DockerFixture {
  int? dockerInfoError;
  final pages = <int, Object>{};
  final calls = <RequestOptions>[];
  final errors = <String, int>{};
  final data = <String, Object>{
    packageApi: {
      'packages': [
        {
          'id': 'ContainerManager',
          'status': 'running',
          'install_volume': '/volume1'
        }
      ]
    },
    containerApi: {
      'containers': [
        {
          'id': 'c01',
          'name': 'library',
          'status': 'running',
          'Env': ['sensitive'],
          'Labels': {'secret': 'sensitive'},
          'logs': ['sensitive']
        },
        {
          'id': 'c02',
          'name': 'index',
          'State': {'Status': 'exited', 'ExitCode': 1}
        }
      ]
    },
    projectApi: {
      'p01': {
        'name': 'media',
        'status': 'RUNNING',
        'containerIds': ['c01', 'c02']
      }
    },
    resourceApi: {
      'resources': [
        {'name': 'library', 'cpu': 7.5, 'memory': 268435456}
      ]
    }
  };
  final caps = {
    for (final key in [containerApi, projectApi, resourceApi, packageApi])
      key: {'path': 'entry.cgi', 'maxVersion': 1, 'requestFormat': 'JSON'}
  };
  int count(String api) => calls.where((r) => r.data?['api'] == api).length;
  Completer<void>? delay;
  DockerRepository repository() {
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) async {
        calls.add(r);
        final api = r.data?['api'];
        final error = api == null &&
                r.queryParameters['query'].toString().contains(containerApi)
            ? dockerInfoError
            : errors[api];
        final payload = api == null
            ? caps
            : api == containerApi
                ? (pages[int.parse(r.data['offset'])] ?? data[api])
                : data[api];
        if (api == resourceApi && delay != null) await delay!.future;
        h.resolve(Response(
            requestOptions: r,
            data: error != null
                ? {
                    'success': false,
                    'error': {'code': error}
                  }
                : {'success': true, 'data': payload}));
      }));
    return DockerRepository(dio, 'https://nas.invalid', 'test');
  }
}
