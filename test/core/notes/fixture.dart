import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:my_synology_app/core/api/synology_api.dart';

class StationFixture {
  final requests = <RequestOptions>[];
  final note = {
    'object_id': 'n',
    'parent_id': 'book',
    'title': 'Alpha',
    'content': '<p>Original</p>',
    'ver': 'v',
    'perm': 'owner'
  };
  Object? Function(String, Map)? reply;
  late final api = SynologyApi(Dio()
    ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) {
      requests.add(r);
      final fields = r.data is FormData
          ? r.queryParameters
          : (r.data ?? r.queryParameters) as Map;
      final key = '${fields['api']}.${fields['method']}'
          .replaceFirst('SYNO.NoteStation.', '');
      final result = reply?.call(key, fields) ??
          switch (key) {
            'SYNO.API.Info.query' => {
                for (final name in fields['query'].split(','))
                  name: {
                    'path': 'entry.cgi',
                    'maxVersion': 4,
                    'requestFormat': 'JSON'
                  }
              },
            'Info.get' => {'uid': 42},
            'Notebook.list' => {
                'notebooks': [
                  {'object_id': 'book', 'title': 'Home', 'preset': true}
                ]
              },
            'Note.list' => jsonDecode(fields['filter'])['recycle'] == true
                ? {'total': 0}
                : {
                    'total': 1,
                    'notes': [note]
                  },
            'Note.get' || 'Note.create' => note,
            'Tag.list' => {
                'tags': [
                  {
                    'title': 'Work',
                    'items': ['n']
                  }
                ]
              },
            'Note.download' => [1, 2, 3],
            _ => {'total': 0}
          };
      final body = result is int
          ? {
              'success': false,
              'error': {'code': result}
            }
          : {'success': true, 'data': result};
      h.resolve(Response(
          requestOptions: r,
          statusCode: 200,
          data: key == 'Note.download' && result is List
              ? result
              : jsonEncode(body)));
    })));
}
