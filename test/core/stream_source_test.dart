@TestOn('vm')
library;

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/gallery/stream_source.dart';

void main() {
  test('本机音视频流隔离凭据、透传 Range 和字节，不重定向或回传 NAS 错误正文', () async {
    final nas = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => nas.close(force: true));
    final base = 'http://127.0.0.1:${nas.port}';
    var calls = 0;
    nas.listen((request) async {
      calls++;
      expect(request.headers.value('X-Playback-Key'), isNull);
      expect(request.uri.queryParameters['_sid'], 'mock-id');
      final out = request.response;
      if (request.uri.path == '/error') {
        out.headers.contentType = ContentType.json;
        out.write('{"success":false,"sid":"mock-id"}');
      } else if (request.uri.path == '/redirect') {
        out.statusCode = 302;
        out.headers.set('Location', '$base/elsewhere');
      } else {
        expect(request.headers.value('Range'), 'bytes=2-4');
        out.statusCode = 206;
        out.headers.set('Content-Type',
            request.uri.path == '/song' ? 'audio/mpeg' : 'video/mp4');
        out.headers.set('Content-Range', 'bytes 2-4/10');
        out.headers.set('Accept-Ranges', 'bytes');
        out.headers.set('Set-Cookie', 'id=mock-id');
        out.contentLength = 3;
        out.add([2, 3, 4]);
      }
      await out.close();
    });
    final player = Dio(BaseOptions(
        validateStatus: (_) => true, responseType: ResponseType.bytes));
    addTearDown(() => player.close(force: true));
    final stream = await StreamSource.open('$base/movie?_sid=mock-id');
    addTearDown(stream.close);
    expect(stream.uri.host, '127.0.0.1');
    expect(stream.uri.hasQuery, isFalse);
    expect(stream.headers.toString(), isNot(contains('mock-id')));
    expect((await player.getUri(stream.uri)).statusCode, 404);
    expect(calls, 0);
    final result = await player.getUri(stream.uri,
        options: Options(headers: {...stream.headers, 'Range': 'bytes=2-4'}));
    expect(result.statusCode, 206);
    expect(result.data, [2, 3, 4]);
    expect(result.headers.value('content-range'), 'bytes 2-4/10');
    expect(result.headers.value('set-cookie'), isNull);
    final audio = await StreamSource.open('$base/song?_sid=mock-id');
    addTearDown(audio.close);
    final partial = await player.getUri(audio.uri,
        options: Options(headers: {...audio.headers, 'Range': 'bytes=2-4'}));
    expect(partial.statusCode, 206);
    expect(partial.headers.value('content-type'), 'audio/mpeg');
    expect(partial.headers.value('content-range'), 'bytes 2-4/10');
    expect(partial.data, [2, 3, 4]);
    for (final path in ['error', 'redirect']) {
      final bad = await StreamSource.open('$base/$path?_sid=mock-id');
      addTearDown(bad.close);
      final failed =
          await player.getUri(bad.uri, options: Options(headers: bad.headers));
      expect(failed.statusCode, 502);
      expect(failed.data, isEmpty);
      expect(bad.error, isNot(contains('mock-id')));
    }
    expect(calls, 4);
    final endpoint = stream.uri;
    await stream.close();
    await expectLater(player.getUri(endpoint), throwsA(isA<DioException>()));
  });

  test('HLS 代理改写分片路径、隔离凭据并拒绝恶意分片地址', () async {
    final nas = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => nas.close(force: true));
    final base = 'http://127.0.0.1:${nas.port}';
    nas.listen((request) async {
      expect(request.headers.value('X-Playback-Key'), isNull);
      expect(request.uri.queryParameters['_sid'], 'mock-id');
      final out = request.response;
      final frag = request.uri.queryParameters['fragment_id'];
      if (frag != null) {
        expect(frag, '00000');
        out.statusCode = 200;
        out.headers.set('Content-Type', 'video/mp2t');
        out.add([0x47, 0x40, 0x11, 0x10]);
      } else if (request.uri.queryParameters['id'] == 'bad-origin') {
        out.headers.set('Content-Type', 'application/x-mpegURL');
        out.write(
            '#EXTM3U\n#EXTINF:5.0,\nhttps://evil.invalid/steal?fragment_id=00000\n');
      } else if (request.uri.queryParameters['id'] == 'bad-key') {
        out.headers.set('Content-Type', 'application/x-mpegURL');
        out.write(
            '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="https://evil.invalid/k"\n');
      } else {
        out.headers.set('Content-Type', 'application/x-mpegURL');
        out.write(
          '#EXTM3U\n#EXT-X-TARGETDURATION:5\n#EXTINF:5.0,\n'
          '$base/webapi/VideoStation/vtestreaming.cgi?format=hls&id=ok-stream&api=SYNO.VideoStation.Streaming&version=1&method=stream&_sid=mock-id&fragment_id=00000\n',
        );
      }
      await out.close();
    });

    final player = Dio(BaseOptions(
      validateStatus: (_) => true,
      responseType: ResponseType.bytes,
    ));
    addTearDown(() => player.close(force: true));

    final hls = await StreamSource.open(
      '$base/webapi/VideoStation/vtestreaming.cgi?api=SYNO.VideoStation.Streaming&version=3&method=stream&id=ok-stream&format=hls&_sid=mock-id',
      hls: true,
    );
    addTearDown(hls.close);
    expect(hls.uri.path, '/media.m3u8');
    expect((await player.getUri(hls.uri)).statusCode, 404);

    final playlistResp = await player.getUri(
      hls.uri,
      options: Options(headers: hls.headers),
    );
    expect(playlistResp.statusCode, 200);
    final playlist = String.fromCharCodes(playlistResp.data as List<int>);
    expect(playlist, contains('#EXTM3U'));
    expect(playlist, contains('/fragment/00000.ts'));
    expect(playlist, isNot(contains('mock-id')));
    expect(playlist, isNot(contains('_sid')));

    final segResp = await player.getUri(
      hls.uri.replace(path: '/fragment/00000.ts'),
      options: Options(headers: hls.headers),
    );
    expect(segResp.statusCode, 200);
    expect(segResp.headers.value('content-type'), 'video/mp2t');
    expect(segResp.data, [0x47, 0x40, 0x11, 0x10]);

    for (final badId in ['bad-origin', 'bad-key']) {
      final bad = await StreamSource.open(
        '$base/webapi/VideoStation/vtestreaming.cgi?id=$badId&format=hls&_sid=mock-id',
        hls: true,
      );
      addTearDown(bad.close);
      final resp = await player.getUri(
        bad.uri,
        options: Options(headers: bad.headers),
      );
      expect(resp.statusCode, 502);
    }
  });
}
