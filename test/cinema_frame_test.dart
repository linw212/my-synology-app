import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/cinema/frame.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';

class _Stream implements VideoStream {
  @override
  String url = 'https://nas.invalid/private?_sid=mock-session';
  @override
  bool get hls => false;
  int closes = 0;
  @override
  Future<void> close() async {
    closes++;
  }
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('me.linwan.synology/cinemaFrames');
  final frame = Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]);
  late _Stream stream;
  final calls = <MethodCall>[];
  int opens = 0;

  Future<Uint8List> extract({Future<bool> Function()? allowed}) =>
      CinemaFrames.extract(
        allowed: allowed ?? () async => true,
        open: () async {
          opens++;
          return stream;
        },
      );

  setUp(() {
    stream = _Stream();
    calls.clear();
    opens = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return frame;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('不支持的平台不会为抽帧打开视频', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(CinemaFrames.supported, isFalse);
    await expectLater(extract(), throwsUnsupportedError);
    expect(opens, 0);
    expect(calls, isEmpty);
  });
  if (kIsWeb) return;

  test('只向原生发送回环端口和一次性请求头，返回候选后释放远端', () async {
    expect(CinemaFrames.supported, isTrue);
    expect(await extract(), frame);
    final call = calls.single;
    expect(call.method, 'extract');
    expect(call.arguments,
        {'port': inInclusiveRange(1, 65535), 'key': isNotEmpty});
    expect(call.arguments.toString(), isNot(contains('mock-session')));
    expect(stream.closes, 1);
  });

  test('无权限不开流，开流后撤权不交给解码器', () async {
    await expectLater(extract(allowed: () async => false), throwsStateError);
    expect(opens, 0);
    await expectLater(
        extract(allowed: () async => opens == 0), throwsStateError);
    expect(calls, isEmpty);
    expect(stream.closes, 1);
  });

  test('解码期间撤权丢弃结果', () async {
    await expectLater(
        extract(allowed: () async => calls.isEmpty), throwsStateError);
    expect(calls, hasLength(1));
    expect(stream.closes, 1);
  });

  test('回环创建失败、解码异常都关流且不泄露错误详情', () async {
    stream.url = 'file:///private';
    await expectLater(extract(), throwsStateError);
    expect(stream.closes, 1);
    expect(calls, isEmpty);
    stream = _Stream();
    messenger.setMockMethodCallHandler(
        channel,
        (_) async =>
            throw PlatformException(code: 'failed', message: stream.url));
    await expectLater(
        extract(),
        throwsA(isA<StateError>().having(
            (e) => e.toString(), 'message', isNot(contains('mock-session')))));
    expect(stream.closes, 1);
  });

  test('拒绝无内容及超过本机海报上限的结果', () async {
    for (final bytes in [null, Uint8List(0), Uint8List(512001)]) {
      stream = _Stream();
      messenger.setMockMethodCallHandler(channel, (_) async => bytes);
      await expectLater(extract(), throwsStateError);
      expect(stream.closes, 1);
    }
  });

  testWidgets('开流超时后仍释放迟到的会话', (tester) async {
    final pending = Completer<VideoStream>();
    final failed = expectLater(
        CinemaFrames.extract(
            allowed: () async => true, open: () => pending.future),
        throwsStateError);
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));
    await failed;
    pending.complete(stream);
    await tester.pump();
    expect(stream.closes, 1);
    expect(calls, isEmpty);
  });
}
