@TestOn('vm')
library;

import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/artwork.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/json_transformer.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';
import 'package:my_synology_app/core/gallery/stream_source.dart';
import 'package:my_synology_app/features/cinema/player.dart';

Future<void> _range(CinemaCubit catalog, int file) async {
  final session = await catalog.openVideo(file);
  try {
    final local = await StreamSource.open(session.url);
    final client = Dio();
    try {
      for (final start in [0, 65536]) {
        final end = start + 1023;
        final response = await client.getUri<ResponseBody>(local.uri,
            options: Options(
                responseType: ResponseType.stream,
                followRedirects: false,
                receiveTimeout: const Duration(seconds: 20),
                headers: {...local.headers, 'Range': 'bytes=$start-$end'}));
        expect(response.statusCode, 206);
        expect(
            response.headers
                .value('content-range')
                ?.startsWith('bytes $start-$end/'),
            true);
        final bytes = <int>[];
        await for (final chunk in response.data!.stream) {
          bytes.addAll(chunk);
          if (bytes.length > 1024) fail('unexpected range length');
        }
        expect(bytes.length, 1024);
        if (start == 0) {
          // The fixtures on the development NAS use Matroska or ISO BMFF.
          expect(
              bytes.take(4).join(',') == '26,69,223,163' ||
                  String.fromCharCodes(bytes.skip(4).take(4)) == 'ftyp',
              true);
        }
      }
    } finally {
      client.close(force: true);
      await local.close();
    }
  } finally {
    await session.close();
  }
}

// Only emit field names and presence, never personal media values.
void _fields(String stage, VideoRow row) {
  final extra = row['additional'];
  final values = {...row, if (extra is VideoRow) ...extra};
  const keys = [
    'name',
    'title',
    'year',
    'date',
    'original_available',
    'release_date',
    'summary',
    'tvshow_summary',
    'description',
    'plot',
    'tagline',
    'actor',
    'actors',
    'director',
    'directors',
    'backdrop',
    'rating',
    'resolutionx',
    'duration',
    'filesize',
    'mtime'
  ];
  String status(String k) {
    final v = values[k];
    if (!values.containsKey(k)) return '-';
    if (v == null ||
        v is String && v.trim().isEmpty ||
        v is Iterable && v.isEmpty ||
        v is Map && v.isEmpty) {
      return 'empty';
    }
    if (k == 'original_available') {
      if (RegExp(r'^0+([-/.]0+)*$').hasMatch('$v')) return 'zero';
      if (RegExp(r'^[1-9]\d{3}$').hasMatch('$v')) return 'year';
      final date = DateTime.tryParse('$v');
      if (date != null && date.year >= 1000) return 'date';
      return 'other-${v.runtimeType}-length${v.toString().length}';
    }
    if (k == 'year' && (int.tryParse('$v') ?? 0) < 1000) return 'invalid';
    return 'present';
  }

  debugPrint(
      'VS fields $stage ${keys.map((k) => "$k=${status(k)}").join(" ")}');
}

void main() {
  const enabled = bool.fromEnvironment('RUN_VIDEO_STATION');
  test('Video Station 只读联调', () async {
    final vars = <String, String>{};
    for (final line in await File('.env').readAsLines()) {
      final i = line.indexOf('=');
      if (i <= 0 || !line.startsWith('DSM_')) continue;
      var v = line.substring(i + 1).trim();
      if (v.length >= 2 && ['"', "'"].contains(v[0]) && v.endsWith(v[0])) {
        v = v.substring(1, v.length - 1);
      }
      vars[line.substring(0, i)] = v;
    }
    final server = SynologyApi.normalizeServer(vars['DSM_DOMAIN']!);
    if (Uri.parse(server).scheme != 'https') fail('HTTPS required');
    final dio = createApiDio()..options.followRedirects = false;
    final api = SynologyApi(dio);
    String step = 'login';
    try {
      final auth = await api.login(
          server: server,
          username: vars['DSM_USER']!,
          password: vars['DSM_PWD']!,
          session: 'webui');
      final sid = auth['sid'] as String;
      try {
        SharedPreferences.setMockInitialValues({});
        final catalog = CinemaCubit(api, server, sid, 'fixture',
            await SharedPreferences.getInstance(), () => fail('expired'));
        addTearDown(catalog.close);
        final vs = catalog.station;
        step = 'catalog discovery';
        await catalog.discoverVideo();
        expect(catalog.videoLibraries.isNotEmpty, true);
        step = 'info';
        final infoData = await vs.info();
        expect(infoData.isNotEmpty, true);
        final privilege = infoData['privilege'];
        debugPrint(
            'VS info support_transcode=${infoData["support_transcode"] == true} renderer=${privilege is Map && privilege["renderer"] == true}');
        step = 'P2 read-only APIs';
        if (await vs.supports('Collection')) {
          final cols = await vs.collections();
          debugPrint('VS collections count=${cols.length}');
          if (cols.isNotEmpty && cols.first['id'] is int) {
            final page = await vs.collectionVideos(cols.first['id'] as int,
                offset: 0, limit: 5);
            debugPrint(
                'VS collectionVideos total=${page.total} count=${page.rows.length}');
          }
        }
        if (await vs.supports('ControllerDevice')) {
          final devices = await vs.castDevices();
          debugPrint('VS castDevices count=${devices.length}');
        }
        step = 'libraries';
        final libraries = await vs.libraries();
        debugPrint('VS visible libraries ${libraries.length}');
        if (libraries.isNotEmpty) _fields('library', libraries.first);
        final tested = <VideoKind>{};
        for (final kind in [
          VideoKind.movie,
          VideoKind.show,
          VideoKind.home,
          VideoKind.recording
        ]) {
          step = '${kind.name} list';
          final libs = libraries.where((e) => e['type'] == kind.type);
          if (libs.isEmpty) {
            debugPrint('VS $step no library');
            continue;
          }
          late int lib;
          late VideoPage page;
          for (final source in libs) {
            lib = source['id'];
            page = await vs.list(kind, library: lib, limit: 1);
            if (page.rows.isNotEmpty) break;
          }
          debugPrint('VS $step OK page ${page.rows.length}');
          if (page.more) {
            await vs.list(kind, library: lib, offset: page.next, limit: 1);
          }
          if (page.rows.isEmpty || kind == VideoKind.recording) continue;
          final row = page.rows.first;
          step = '${kind.name} search';
          final result = await vs.search(kind, row['title'], limit: 12);
          expect(result.rows.isNotEmpty, true);
          final hit = result.rows.first;
          final resolved = hit['library_id'] == null
              ? await vs.detail(kind, hit['id'])
              : hit;
          expect(
              catalog.videoLibraries.any((l) =>
                  l.kind == kind &&
                  l.id.toString() == resolved['library_id'].toString()),
              true);
          step = '${kind.name} detail';
          var item = await vs.detail(kind, row['id']);
          _fields('${kind.name} list', row);
          _fields(step, item);
          step = '${kind.name} poster';
          final poster = await vs.poster(kind, row['id']);
          expect(poster.isNotEmpty, true);
          debugPrint(
              'VS ${kind.name} default poster ${isStationPlaceholder(poster)}');
          if (kind == VideoKind.movie || kind == VideoKind.show) {
            final library = catalog.videoLibraries
                .firstWhere((l) => l.kind == kind && l.id == lib);
            final cover = await catalog.stationCover(library, row);
            if (cover != null) expect(isStationPlaceholder(cover), false);
            debugPrint('VS ${kind.name} usable cover ${cover != null}');
          }
          debugPrint('VS $step, search and detail OK');
          if (kind == VideoKind.show) {
            step = 'episodes';
            final episodes = await vs.episodes(row['id']);
            debugPrint('VS episodes ${episodes.length}');
            step = 'episode detail';
            item = await vs.detail(VideoKind.episode, episodes.first['id']);
            _fields('episode list', episodes.first);
            _fields(step, item);
          }
          step = '${kind.name} file';
          var file = VideoStation.files(item).first;
          late VideoRow video;
          try {
            video = await vs.fileInfo(file['id']);
          } on VideoStationError catch (e) {
            if (e.code != 424 || kind != VideoKind.home || page.total < 2) {
              rethrow;
            }
            debugPrint(
                'VS first home sample unavailable (424), checking last sample');
            try {
              await vs.tracks(file['id']);
            } on VideoStationError catch (e) {
              if (e.code != 423) rethrow;
              debugPrint('VS unavailable home tracks 423');
            }
            try {
              final stream = await vs.open(file['id']);
              await stream.close();
            } on VideoStationError catch (e) {
              if (e.code != 421) rethrow;
              debugPrint('VS unavailable home open 421');
            }
            final last = await vs.list(kind,
                library: lib, offset: page.total - 1, limit: 1);
            file = VideoStation.files(last.rows.single).first;
            video = await vs.fileInfo(file['id']);
          }
          _fields(step, video);
          final fid = file['id'] as int;
          expect(video['path'] == file['path'], true);
          debugPrint(
              'VS $step position=${file["position"] != null} ratio=${file["watched_ratio"] != null}');
          step = '${kind.name} audio';
          final audio = await vs.tracks(fid);
          step = '${kind.name} subtitles';
          final tracks = await catalog.subtitleOptions(fid);
          debugPrint(
              'VS ${kind.name} audio ${audio.length}, subtitles ${tracks.length}');
          if (tracks.isNotEmpty) {
            step = '${kind.name} captions';
            final data = await catalog.subtitleData(fid, tracks.keys.first);
            expect(cinemaCaptions(data) != null, true);
            debugPrint('VS $step OK');
          }
          step = '${kind.name} stream';
          final library =
              catalog.videoLibraries.singleWhere((l) => l.key == (kind, lib));
          if (kind != VideoKind.home) {
            step = '${kind.name} revalidate';
            expect(
                await catalog.videoAllowed(
                    library,
                    kind == VideoKind.show ? VideoKind.episode : kind,
                    item['id'],
                    fid),
                true);
          }
          step = '${kind.name} stream';
          await _range(catalog, fid);
          if (kind == VideoKind.movie && await vs.supports('WatchStatus')) {
            step = 'movie watchStatus';
            final status = await vs.watchStatus(VideoKind.movie, item['id']);
            debugPrint('VS watchStatus null=${status == null}');
          }
          if (kind == VideoKind.movie && catalog.videoTranscodeSupported) {
            // Find an H.264/AAC movie sample if available for HLS transcode verification.
            final moviesPage =
                await vs.list(VideoKind.movie, library: lib, limit: 10);
            int? hlsFileId;
            for (final m in moviesPage.rows) {
              for (final f in VideoStation.files(m)) {
                final v = f['video_codec']?.toString() ?? '';
                final a = f['audio_codec']?.toString() ?? '';
                if (v == 'h264' && a.startsWith('aac') && f['id'] is int) {
                  hlsFileId = f['id'] as int;
                  break;
                }
              }
              if (hlsFileId != null) break;
            }
            if (hlsFileId != null) {
              step = 'movie hls stream';
              final session = await catalog.openVideo(hlsFileId,
                  quality: VideoQuality.medium);
              try {
                expect(session.hls, true);
                final local = await StreamSource.open(session.url, hls: true);
                final client = Dio();
                try {
                  final m3u8 = await client.getUri<String>(
                    local.uri,
                    options: Options(
                      headers: local.headers,
                      responseType: ResponseType.plain,
                      receiveTimeout: const Duration(seconds: 20),
                    ),
                  );
                  expect(m3u8.statusCode, 200);
                  final text = m3u8.data ?? '';
                  expect(text.startsWith('#EXTM3U'), true);
                  expect(text.contains('_sid'), false);
                  final segLine = text
                      .split('\n')
                      .map((l) => l.trim())
                      .firstWhere((l) => l.startsWith('/fragment/'));
                  final seg = await client.getUri<ResponseBody>(
                    local.uri.replace(path: segLine),
                    options: Options(
                      headers: local.headers,
                      responseType: ResponseType.stream,
                      receiveTimeout: const Duration(seconds: 25),
                    ),
                  );
                  expect(seg.statusCode, 200);
                  final firstChunk = await seg.data!.stream.first;
                  expect(firstChunk.isNotEmpty, true);
                  expect(firstChunk.first, 0x47);
                  debugPrint('VS movie HLS playlist and MPEG-TS segment OK');
                } finally {
                  client.close(force: true);
                  await local.close();
                }
              } finally {
                await session.close();
              }
            }
          }
          tested.add(kind);
          debugPrint('VS $step range and close OK');
        }
        step = 'mandatory fixtures';
        expect(
            tested
                .containsAll([VideoKind.movie, VideoKind.show, VideoKind.home]),
            true);
      } finally {
        await api.logout(server: server, sid: sid);
      }
    } on VideoStationError catch (e) {
      fail('VS $step: $e');
    } catch (e) {
      fail('VS $step: ${e.runtimeType}');
    } finally {
      dio.close(force: true);
    }
  }, skip: !enabled, timeout: const Timeout(Duration(minutes: 4)));
}
