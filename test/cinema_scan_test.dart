import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/scan.dart';

class _Nas extends Fake implements SynologyApi {
  final folders = <String, List<Map<String, dynamic>>>{};
  int pages = 0;
  bool repeat = false;
  @override
  Future<Map<String, dynamic>> listFiles(
      {required String server,
      required String sid,
      required String folderPath,
      int offset = 0,
      int limit = 50,
      String? sortBy,
      String? sortDirection}) async {
    pages++;
    final rows = folders[folderPath];
    if (rows == null) throw Exception('失败: 105');
    return {
      'total': rows.length,
      'files': rows.skip(repeat ? 0 : offset).take(2).toList()
    };
  }
}

class _Scan extends CinemaScanner {
  _Scan(_Nas nas, [String account = 'a'])
      : super(nas, 'nas', 'session', account);
  int reads = 0;
  String nfo =
      '<movie><title>影片</title><plot>摘要</plot><year>2002</year></movie>';
  @override
  Future<Uint8List> read(String path, int limit) async {
    reads++;
    return utf8.encode(nfo);
  }
}

Map<String, dynamic> _entry(String name,
        {String root = '/video', bool dir = false, bool read = true}) =>
    {
      'path': '$root/$name',
      'name': name,
      'isdir': dir,
      'additional': {
        'time': {'mtime': 1},
        'size': 32,
        'perm': {
          'acl': {'read': read}
        }
      }
    };

Future<List<CinemaItem>> _scan(_Scan scanner,
        {bool Function()? cancel, void Function()? failed}) =>
    scanner
        .scan('/video',
            library: 'one',
            source: 'src',
            type: 'series',
            recursive: true,
            ignoreSamples: true,
            cancelled: cancel ?? () => false,
            onDirectory: () {},
            onFailure: failed)
        .toList();

void main() {
  late _Nas nas;
  late _Scan scanner;
  setUp(() async {
    nas = _Nas();
    scanner = _Scan(nas);
    await scanner.clear('one', 'src');
  });

  test('分页后跨页匹配本地海报和字幕，过滤越界、样片及无权限条目', () async {
    nas.folders['/video'] = [
      _entry('测试.S02E03.mkv'),
      _entry('../escape.mp4'),
      _entry('sample.mp4'),
      _entry('secret.mp4', read: false),
      _entry('测试.S02E03.zh-CN.srt'),
      _entry('poster.jpg'),
      _entry('child', dir: true),
      _entry('denied', dir: true)
    ];
    nas.folders['/video/child'] = [_entry('节目 第十二集.mp4', root: '/video/child')];
    int failures = 0;
    final results = await _scan(scanner, failed: () => failures++);
    expect(results.length, 2);
    expect(results.first.title, '测试');
    expect(results.first.season, 2);
    expect(results.first.episode, 3);
    expect(results.first.subtitle, '/video/测试.S02E03.zh-CN.srt');
    expect(results.first.poster, '/video/poster.jpg');
    expect(results.last.episode, 12);
    expect(failures, 1);
  });

  test('重新列举权限，NFO 缓存按账号隔离，撤权后不返回', () async {
    nas.folders['/video'] = [_entry('film.mp4'), _entry('film.nfo')];
    final item = (await _scan(scanner)).single;
    expect(item.title, '影片');
    expect(item.year, 2002);
    expect(item.description, '摘要');
    await _scan(scanner);
    expect(scanner.reads, 1);
    final other = _Scan(nas, 'b');
    await other.clear('one', 'src');
    await _scan(other);
    expect(other.reads, 1);
    nas.folders['/video'] = [_entry('film.mp4', read: false)];
    expect(await _scan(scanner), isEmpty);
    expect(nas.pages, 4);
  });

  test('拒绝 DTD 并回退到文件名', () async {
    nas.folders['/video'] = [_entry('film.mp4'), _entry('movie.nfo')];
    scanner.nfo = '<!DOCTYPE movie><movie><title>unsafe</title></movie>';
    expect((await _scan(scanner)).single.title, 'film');
  });

  test('取消不再请求下一页，重复分页不死循环', () async {
    nas.folders['/video'] = [_entry('a.mp4'), _entry('b.mp4'), _entry('c.mp4')];
    expect(await _scan(scanner, cancel: () => nas.pages > 0), isEmpty);
    expect(nas.pages, 1);
    nas.repeat = true;
    await expectLater(_scan(scanner), throwsFormatException);
    expect(nas.pages, 3);
  });

  test('拒绝外部地址和路径穿越', () async {
    final source = CinemaScanner(nas, 'nas', 'session', 'a');
    for (final path in ['https://x', '/video/../a', '//x', '/video/%2e%2e/a']) {
      await expectLater(source.read(path, 50), throwsFormatException);
    }
  });

  test('流式读取限制总长度并拒绝伪装成文件的 DSM 错误', () async {
    final dio = Dio();
    String body = 'abc';
    dio.interceptors.add(InterceptorsWrapper(onRequest: (req, handler) {
      handler.resolve(Response<ResponseBody>(
          requestOptions: req,
          statusCode: 200,
          data: ResponseBody.fromString(body, 200)));
    }));
    final source = CinemaScanner(SynologyApi(dio), 'nas', 'session', 'a');
    expect(await source.read('/video/a.vtt', 3), utf8.encode('abc'));
    await expectLater(source.read('/video/a.vtt', 2), throwsFormatException);
    body = ' {"success":false,"error":{"code":105}}';
    await expectLater(source.read('/video/a.vtt', 200), throwsFormatException);
  });
}
