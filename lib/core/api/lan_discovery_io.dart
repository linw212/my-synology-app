import 'dart:async';
import 'dart:convert';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'lan_discovery.dart';

const _lanChannel = MethodChannel('me.linwan.synology/lan');

bool get lanDiscoverySupported => true;

Future<void> _acquireMulticastLock() async {
  try {
    await _lanChannel.invokeMethod<void>('acquireMulticastLock');
  } on MissingPluginException {
    // 非 Android 平台无需多播锁
  } on PlatformException {
    // 获取失败不阻断局域网扫描
  }
}

Future<void> _releaseMulticastLock() async {
  try {
    await _lanChannel.invokeMethod<void>('releaseMulticastLock');
  } on MissingPluginException {
    // 忽略
  } on PlatformException {
    // 忽略
  }
}

// Android 的锁不计数。重叠的扫描共享一次申请，最后一个订阅负责释放。
int _activeScans = 0;
Future<void> _lockReady = Future.value();

Stream<List<LanNasDevice>> scanLanDevices({
  Future<RawDatagramSocket> Function()? bindSocket,
  HttpClient Function()? createClient,
  Future<List<NetworkInterface>> Function()? listInterfaces,
  Duration timeout = const Duration(seconds: 4),
}) {
  late StreamController<List<LanNasDevice>> controller;
  final sockets = <RawDatagramSocket>[];
  final discovered = <String, LanNasDevice>{};
  final fetchedLocations = <Uri>{};
  final queue = Queue<(Uri, String?)>();
  final clients = <HttpClient, Timer>{};
  Timer? timer;
  var closed = false;

  void emitDevices(Iterable<LanNasDevice> devices) {
    if (closed) return;
    var changed = false;
    for (final device in devices) {
      final old = discovered[device.host];
      final next = old?.mergeWith(device) ?? device;
      if (next == old) continue;
      discovered[device.host] = next;
      changed = true;
    }
    if (changed) controller.add(mergeLanDevices(discovered.values));
  }

  Future<void> cleanup() async {
    if (closed) return;
    closed = true;
    timer?.cancel();
    for (final socket in sockets) {
      socket.close();
    }
    sockets.clear();
    queue.clear();
    for (final entry in clients.entries) {
      entry.value.cancel();
      entry.key.close(force: true);
    }
    clients.clear();
    await _lockReady;
    if (--_activeScans == 0) await _releaseMulticastLock();
    unawaited(controller.close());
  }

  Future<LanNasDevice?> readDescription(
      HttpClient client, Uri uri, String? server) async {
    final request = await client.getUrl(uri);
    if (!clients.containsKey(client)) return null;
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != 200 || closed) return null;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (closed || builder.length + chunk.length > 65536) return null;
      builder.add(chunk);
    }
    return parseUpnpDeviceXml(
        utf8.decode(builder.takeBytes(), allowMalformed: true), uri,
        serverHeader: server);
  }

  Future<void> drainQueue() async {
    const limit = Duration(seconds: 2);
    while (!closed && queue.isNotEmpty && clients.length < 4) {
      final (uri, server) = queue.removeFirst();
      final client = (createClient?.call() ?? HttpClient())
        ..connectionTimeout = limit
        ..findProxy = (_) => 'DIRECT';
      final expired = Completer<LanNasDevice?>();
      clients[client] = Timer(limit, () => expired.complete(null));
      try {
        final device = await Future.any(
            [readDescription(client, uri, server), expired.future]);
        if (device != null) emitDevices([device]);
      } catch (_) {
        // 单个描述请求失败不影响其他设备。
      } finally {
        final deadline = clients.remove(client);
        if (deadline != null) {
          deadline.cancel();
          client.close(force: true);
        }
      }
    }
  }

  void enqueueDescription(String raw, String sender, String? server) {
    if (closed || fetchedLocations.length >= 32 || !isPrivateLanHost(sender)) {
      return;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.host != sender ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535 ||
        !fetchedLocations.add(uri)) {
      return;
    }
    queue.add((uri, server));
    unawaited(drainQueue());
  }

  Future<void> startMdns() async {
    try {
      final socket = await (bindSocket?.call() ??
          RawDatagramSocket.bind(
            InternetAddress.anyIPv4,
            0,
            reuseAddress: true,
          ));
      if (closed) {
        socket.close();
        return;
      }
      sockets.add(socket);
      final group = InternetAddress('224.0.0.251');
      try {
        socket.joinMulticast(group);
      } catch (_) {
        // 部分设备不允许加入组播，仍尝试接收单播回包
      }
      socket.listen((event) {
        if (event != RawSocketEvent.read || closed) return;
        Datagram? dg;
        while ((dg = socket.receive()) != null) {
          final items =
              parseMdnsResponse(dg!.data, senderIp: dg.address.address);
          emitDevices(items);
        }
      }, onError: (Object _) {});
      for (final service in const ['_http._tcp.local', '_https._tcp.local']) {
        socket.send(buildMdnsPtrQuery(service), group, 5353);
      }
    } catch (_) {
      // 忽略无网络或端口绑定受限
    }
  }

  Future<void> startSsdp() async {
    try {
      final socket = await (bindSocket?.call() ??
          RawDatagramSocket.bind(
            InternetAddress.anyIPv4,
            0,
            reuseAddress: true,
          ));
      if (closed) {
        socket.close();
        return;
      }
      sockets.add(socket);
      socket.listen((event) {
        if (event != RawSocketEvent.read || closed) return;
        Datagram? dg;
        while ((dg = socket.receive()) != null) {
          final raw = utf8.decode(dg!.data, allowMalformed: true);
          final headers = parseSsdpHeaders(raw);
          final location = headers['location'];
          if (location != null) {
            enqueueDescription(location, dg.address.address, headers['server']);
          }
        }
      }, onError: (Object _) {});
      final group = InternetAddress('239.255.255.250');
      for (final target in const [
        'urn:schemas-upnp-org:device:Basic:1',
        'upnp:rootdevice',
      ]) {
        socket.send(utf8.encode(buildSsdpSearch(target)), group, 1900);
      }
    } catch (_) {
      // 忽略无网络或发送失败
    }
  }

  Future<void> startSynologyUdp() async {
    try {
      final socket = await (bindSocket?.call() ??
          RawDatagramSocket.bind(
            InternetAddress.anyIPv4,
            0,
            reuseAddress: true,
          ));
      if (closed) {
        socket.close();
        return;
      }
      sockets.add(socket);
      socket.broadcastEnabled = true;
      socket.listen((event) {
        if (event != RawSocketEvent.read || closed) return;
        Datagram? dg;
        while ((dg = socket.receive()) != null) {
          final device =
              parseSynologyFindResponse(dg!.data, dg.address.address);
          if (device != null) emitDevices([device]);
        }
      }, onError: (Object _) {});
      final targets = <String>{'255.255.255.255'};
      try {
        final interfaces = await (listInterfaces?.call() ??
            NetworkInterface.list(
              type: InternetAddressType.IPv4,
              includeLoopback: false,
            ));
        for (final iface in interfaces) {
          for (final addr in iface.addresses) {
            final parts = addr.address.split('.');
            if (parts.length == 4) {
              targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
            }
          }
        }
      } catch (_) {
        // 回退仅发送 255.255.255.255
      }
      if (closed) return;
      final query = buildSynologyFindQuery();
      for (final ip in targets) {
        try {
          socket.send(query, InternetAddress(ip), 9999);
        } catch (_) {
          // 忽略单个网卡广播失败
        }
      }
    } catch (_) {
      // 忽略无网络或绑定失败
    }
  }

  controller = StreamController<List<LanNasDevice>>(
    onListen: () {
      unawaited(() async {
        if (_activeScans++ == 0) _lockReady = _acquireMulticastLock();
        await _lockReady;
        if (closed) return;
        await Future.wait([
          startMdns(),
          startSsdp(),
          startSynologyUdp(),
        ]);
      }());
      timer = Timer(timeout, () => unawaited(cleanup()));
    },
    onCancel: cleanup,
  );

  return controller.stream;
}
