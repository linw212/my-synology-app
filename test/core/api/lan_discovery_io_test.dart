@TestOn('vm')
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/lan_discovery_io.dart';

class _Socket extends Fake implements RawDatagramSocket {
  final events = StreamController<RawSocketEvent>();
  final packets = Queue<Datagram>();
  @override
  bool broadcastEnabled = false;
  @override
  void joinMulticast(InternetAddress group, [NetworkInterface? interface]) {}
  @override
  int send(List<int> buffer, InternetAddress address, int port) =>
      buffer.length;
  @override
  Datagram? receive() => packets.isEmpty ? null : packets.removeFirst();
  @override
  void close() {
    unawaited(events.close());
  }

  @override
  StreamSubscription<RawSocketEvent> listen(
          void Function(RawSocketEvent)? onData,
          {Function? onError,
          void Function()? onDone,
          bool? cancelOnError}) =>
      events.stream.listen(onData);
  void reply(String url) {
    packets.add(Datagram(
        utf8.encode('HTTP/1.1 200 OK\r\nLOCATION: $url\r\n\r\n'),
        InternetAddress('10.1.2.3'),
        1900));
    events.add(RawSocketEvent.read);
  }
}

class _Client extends Fake implements HttpClient {
  @override
  Duration? connectionTimeout;
  @override
  set findProxy(String Function(Uri)? f) {}
  bool closed = false;
  final requests = <_Request>[];
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final request = _Request(url);
    requests.add(request);
    return request;
  }

  @override
  void close({bool force = false}) {
    closed = force;
  }
}

class _Request extends Fake implements HttpClientRequest {
  @override
  final Uri uri;
  _Request(this.uri);
  @override
  bool followRedirects = true;
  final result = Completer<HttpClientResponse>();
  @override
  Future<HttpClientResponse> close() => result.future;
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final int padding;
  _Response(this.statusCode, [this.padding = 0]);
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream.value(utf8.encode(
                  '<device><manufacturer>Synology</manufacturer></device>${' ' * padding}')
              as List<int>)
          .listen(onData,
              onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('me.linwan.synology/lan');
  const base = 'http://10.1.2.3';
  final calls = <String>[];
  final sockets = <_Socket>[];
  final clients = <_Client>[];
  final updates = <Object>[];
  setUp(() {
    calls.clear();
    sockets.clear();
    clients.clear();
    updates.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  StreamSubscription<Object> scan() => scanLanDevices(
        bindSocket: () async {
          final s = _Socket();
          sockets.add(s);
          return s;
        },
        createClient: () {
          final c = _Client();
          clients.add(c);
          return c;
        },
        listInterfaces: () async => [],
      ).listen(updates.add);
  testWidgets('SSDP 同源 HTTP、无重定向、过滤超限响应并抑制重复更新', (tester) async {
    final sub = scan();
    await tester.pump();
    final socket = sockets[1];
    for (final url in [
      'http://10.1.2.4/x',
      'http://8.8.8.8/x',
      'http://user@10.1.2.3/x',
      '$base:0/x',
      '$base:65536/x',
      '$base/a',
      '$base/a',
      '$base/b',
      '$base/c',
      '$base/d'
    ]) {
      socket.reply(url);
    }
    await tester.pump();
    final requests = clients.expand((c) => c.requests);
    expect(requests.map((r) => r.uri.path), ['/a', '/b', '/c', '/d']);
    expect(requests.first.followRedirects, isFalse);
    requests.first.result.complete(_Response(302));
    requests.elementAt(1).result.complete(_Response(200, 65536));
    await tester.pump();
    expect(updates, isEmpty);
    expect(requests, hasLength(4));
    for (final r in requests.skip(2)) {
      r.result.complete(_Response(200));
    }
    await tester.pump();
    expect(updates, hasLength(1));
    final done = sub.cancel();
    await tester.pump();
    await done;
  });
  testWidgets('单轮最多 32 个描述地址、并发不超过 4', (tester) async {
    final sub = scan();
    await tester.pump();
    for (var i = 0; i < 50; i++) {
      sockets[1].reply('$base/$i');
    }
    final requests = clients.expand((c) => c.requests);
    for (var i = 0; i < 32; i += 4) {
      await tester.pump();
      expect(requests, hasLength(i + 4));
      for (final r in requests.skip(i)) {
        r.result.complete(_Response(200));
      }
    }
    await tester.pump();
    expect(requests, hasLength(32));
    final done = sub.cancel();
    await tester.pump();
    await done;
  });
  testWidgets('重叠重扫、取消与超时释放资源并忽略迟到结果', (tester) async {
    final sub = scan();
    await tester.pump();
    sockets[1].reply('$base/a');
    await tester.pump();
    scan();
    await tester.pump();
    final done = sub.cancel();
    await tester.pump();
    await done;
    expect(calls, ['acquireMulticastLock']);
    sockets[4].reply('$base/b');
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    for (final client in clients) {
      expect(client.closed, isTrue);
      client.requests.single.result.complete(_Response(200));
    }
    await tester.pump();
    expect(updates, isEmpty);
    expect(sockets.where((s) => s.events.isClosed), hasLength(6));
    expect(calls, ['acquireMulticastLock', 'releaseMulticastLock']);
  });
}
