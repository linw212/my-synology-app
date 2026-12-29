import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/cinema/artwork.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';

void main() {
  test('相同长度和尺寸不能代替内容校验', () {
    final bytes = Uint8List(1464)
      ..[19] = 120
      ..[23] = 180;
    expect(isStationPlaceholder(bytes), false);
  });
  test('同图合并、并发上限四张，撤权丢弃排队与在途内容', () async {
    final artwork = StationArtwork();
    final gate = Completer<Uint8List>();
    var calls = 0;
    Future<Uint8List> fetch() {
      calls++;
      return gate.future;
    }

    final jobs = [
      for (var i = 0; i < 8; i++) artwork.get(VideoKind.movie, i, fetch)
    ];
    expect(identical(jobs.first, artwork.get(VideoKind.movie, 0, fetch)), true);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 4);
    artwork.clear();
    gate.complete(Uint8List(8));
    expect(await Future.wait(jobs), everyElement(isNull));
    expect(calls, 4);
    expect(await artwork.get(VideoKind.movie, 0, fetch), isNotNull);
    expect(calls, 5);
  });

  test('已完成封面可复用，清理后重新读取', () async {
    final art = StationArtwork();
    var reads = 0;
    Future<Uint8List> read() async => Uint8List(++reads);
    await art.get(VideoKind.movie, 1, read);
    await art.get(VideoKind.movie, 1, read);
    expect(reads, 1);
    art.clear();
    await art.get(VideoKind.movie, 1, read);
    expect(reads, 2);
  });
  test('封面达到容量时淘汰最久未访问的内容', () async {
    final art = StationArtwork();
    var reads = 0;
    Future<Uint8List> read() async => Uint8List(++reads);
    for (var id = 0; id < 48; id++) {
      await art.get(VideoKind.movie, id, read);
    }
    await art.get(VideoKind.movie, 0, read);
    await art.get(VideoKind.movie, 48, read);
    await art.get(VideoKind.movie, 0, read);
    expect(reads, 49);
    await art.get(VideoKind.movie, 1, read);
    expect(reads, 50);
  });
}
