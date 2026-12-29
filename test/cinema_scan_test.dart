import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/scan.dart';
import 'package:my_synology_app/core/cinema/scan_cache.dart';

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
  test('补图要求同目录视频可读，拒绝越界、撤权与多片共用封面', () async {
    final nas = _Nas();
    final scan = _Scan(nas);
    Future<String?> find([String path = '/volume1/video/A.mp4']) =>
        scan.sidecarPoster(path, () => false);
    expect(await find('/volume1/video/../A.mp4'), isNull);
    expect(nas.pages, 0);
    nas.folders['/video'] = [
      _entry('A.mp4'),
      _entry('poster.jpg'),
      _entry('A-poster.PNG')
    ];
    expect(await find(), '/video/A-poster.PNG');
    nas.folders['/video'] = [
      _entry('A.mp4'),
      _entry('poster.jpg'),
      _entry('B.mp4')
    ];
    expect(await find(), isNull);
    nas.folders['/video'] = [_entry('A.mp4', read: false), _entry('A.jpg')];
    expect(await find(), isNull);
    nas.folders['/video'] = [_entry('A.mp4'), _entry('A.jpg', read: false)];
    expect(await find(), isNull);
    nas.folders['/video'] = [_entry('A.mp4'), _entry('poster.jpg')];
    expect(await find('/video/A.mp4'), '/video/poster.jpg');
  });

  late _Nas nas;
  late _Scan scanner;
  setUp(() async {
    nas = _Nas();
    scanner = _Scan(nas);
    await scanner.clear('one', 'src');
  });

  test('移除来源后旧扫描收尾不能写回已清理的元数据', () async {
    nas.folders['/video'] = [_entry('A.mp4'), _entry('A.nfo')];
    await for (final _ in scanner.scan('/video',
        library: 'one',
        source: 'src',
        type: 'movie',
        recursive: false,
        ignoreSamples: true,
        cancelled: () => false,
        onDirectory: () {})) {
      await scanner.clear('one', 'src');
      break;
    }
    final restart = _Scan(nas);
    await _scan(restart);
    expect(restart.reads, 1);
  });

  test('中断重建后优先未完成目录，重新核权并清除断点', () async {
    nas.folders['/video'] = [
      for (final d in ['A', 'B', 'C']) _entry(d, dir: true)
    ];
    for (final d in ['A', 'B', 'C']) {
      nas.folders['/video/$d'] = [_entry('$d.mp4', root: '/video/$d')];
    }
    final first = await _scan(scanner, cancel: () => nas.pages >= 4);
    expect(first.map((e) => e.title), ['A']);
    final other = _Scan(nas, 'other');
    await other.clear('one', 'src');
    expect((await _scan(other)).map((e) => e.title), ['A', 'B', 'C']);
    nas.folders['/video']![2] = _entry('C', dir: true, read: false);
    final restart = _Scan(nas);
    expect((await _scan(restart)).map((e) => e.title), ['B', 'A']);
    expect((await _scan(restart)).map((e) => e.title), ['A', 'B']);
  });
  test('中断目录内的识别结果可复用，撤权文件不恢复', () async {
    nas.folders['/video'] = [
      for (final d in ['A', 'B', 'C']) ...[_entry('$d.mp4'), _entry('$d.nfo')]
    ];
    expect(
        await _scan(scanner, cancel: () => scanner.reads >= 2), hasLength(1));
    nas.folders['/video']![4] = _entry('C.mp4', read: false);
    final restart = _Scan(nas);
    expect((await _scan(restart)).map((e) => e.path),
        ['/video/A.mp4', '/video/B.mp4']);
    expect(restart.reads, 1);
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

  test('旧版 NFO 缓存只重新解析一次，补齐评分和演职员', () async {
    nas.folders['/video'] = [_entry('film.mp4'), _entry('film.nfo')];
    scanner.nfo =
        '<movie><title>影片</title><rating>7.5</rating><director>甲</director></movie>';
    final cache = ScanCache(jsonEncode(['nas', 'a', 'one', 'src']));
    await cache.save([
      {
        'scope': cache.scope,
        'directory': '/video',
        'path': '/video/film.mp4',
        'signature': jsonEncode([32, 1, '/video/film.nfo', 32, 1]),
        'metadata': jsonEncode({'title': '影片'}),
        'generation': 1,
      }
    ]);
    expect((await _scan(scanner)).single.rating, '7.5');
    expect((await _scan(scanner)).single.credits.single.name, '甲');
    expect(scanner.reads, 1);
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
  test('只有同一剧集可共用目录海报', () async {
    for (final other in ['B.mp4', 'B.S01E02.mp4', 'A.S01E02.mp4']) {
      nas.folders['/video'] = [
        _entry('A.S01E01.mp4'),
        _entry(other),
        _entry('poster.jpg')
      ];
      final expected = other.startsWith('A') ? '/video/poster.jpg' : null;
      expect((await _scan(scanner)).first.poster, expected);
      expect(await scanner.sidecarPoster('/video/A.S01E01.mp4', () => false),
          expected);
    }
  });
}
