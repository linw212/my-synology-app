import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'lan_discovery_web.dart' if (dart.library.io) 'lan_discovery_io.dart'
    as platform;

typedef LanDiscoveryScanner = Stream<List<LanNasDevice>> Function(
    {Duration timeout});

/// 局域网发现的群晖 NAS 设备信息。
class LanNasDevice {
  final String host;
  final String name;
  final String? model;
  final String? version;
  final int httpPort;
  final int httpsPort;
  final String source;

  const LanNasDevice({
    required this.host,
    required this.name,
    this.model,
    this.version,
    this.httpPort = 5000,
    this.httpsPort = 5001,
    required this.source,
  });

  String address({required bool https}) {
    final port = https ? httpsPort : httpPort;
    final formattedHost =
        host.contains(':') && !host.startsWith('[') ? '[$host]' : host;
    return '$formattedHost:$port';
  }

  LanNasDevice mergeWith(LanNasDevice other) {
    String pickName() {
      if (name.isNotEmpty && name != host) return name;
      if (other.name.isNotEmpty && other.name != other.host) return other.name;
      return name.isNotEmpty ? name : other.name;
    }

    String? pickText(String? a, String? b) {
      if (a != null && a.trim().isNotEmpty) return a.trim();
      if (b != null && b.trim().isNotEmpty) return b.trim();
      return null;
    }

    int pickPort(int a, int b, int fallback) {
      if (a != fallback && a >= 1 && a <= 65535) return a;
      if (b != fallback && b >= 1 && b <= 65535) return b;
      return a >= 1 && a <= 65535 ? a : fallback;
    }

    final sources = <String>{
      ...source.split('/').where((s) => s.isNotEmpty),
      ...other.source.split('/').where((s) => s.isNotEmpty),
    }.toList()
      ..sort();

    return LanNasDevice(
      host: host,
      name: pickName(),
      model: pickText(model, other.model),
      version: pickText(version, other.version),
      httpPort: pickPort(httpPort, other.httpPort, 5000),
      httpsPort: pickPort(httpsPort, other.httpsPort, 5001),
      source: sources.join('/'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LanNasDevice &&
      other.host == host &&
      other.name == name &&
      other.model == model &&
      other.version == version &&
      other.httpPort == httpPort &&
      other.httpsPort == httpsPort &&
      other.source == source;

  @override
  int get hashCode =>
      Object.hash(host, name, model, version, httpPort, httpsPort, source);
}

class SynologyLanDiscovery {
  SynologyLanDiscovery._();

  static bool get isSupported => platform.lanDiscoverySupported;

  static Stream<List<LanNasDevice>> scan({
    Duration timeout = const Duration(seconds: 4),
  }) =>
      platform.scanLanDevices(timeout: timeout);
}

/// 合并并按 host 去重排序发现到的设备列表。
List<LanNasDevice> mergeLanDevices(Iterable<LanNasDevice> items) {
  final map = <String, LanNasDevice>{};
  for (final item in items) {
    final key = item.host.trim().toLowerCase();
    if (key.isEmpty) continue;
    final existing = map[key];
    map[key] = existing == null ? item : existing.mergeWith(item);
  }
  final list = map.values.toList()
    ..sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.host.compareTo(b.host);
    });
  return list;
}

/// 严格校验 RFC1918 / link-local IPv4，防止 SSDP LOCATION 触发公网 SSRF 请求。
bool isPrivateLanHost(String host) {
  final normalized = host.trim();
  final parts = normalized.split('.');
  if (parts.length != 4) return false;
  final octets = <int>[];
  for (final part in parts) {
    if (!RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(part)) return false;
    final value = int.tryParse(part);
    if (value == null || value < 0 || value > 255) return false;
    octets.add(value);
  }
  final a = octets[0];
  final b = octets[1];
  if (a == 10) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a == 169 && b == 254) return true;
  return false;
}

// ===== mDNS (RFC 6762) 编解码 =====

Uint8List buildMdnsPtrQuery(String service) {
  final builder = BytesBuilder(copy: false)
    ..add(const [
      0x00, 0x00, // Transaction ID
      0x00, 0x00, // Flags
      0x00, 0x01, // QDCOUNT = 1
      0x00, 0x00, // ANCOUNT = 0
      0x00, 0x00, // NSCOUNT = 0
      0x00, 0x00, // ARCOUNT = 0
    ]);
  for (final label in service.split('.')) {
    if (label.isEmpty) continue;
    final bytes = utf8.encode(label);
    if (bytes.length > 63) continue;
    builder
      ..addByte(bytes.length)
      ..add(bytes);
  }
  builder.add(const [
    0x00, // Root label
    0x00, 0x0C, // QTYPE = PTR (12)
    0x80, 0x01, // QCLASS = IN (1) | QU unicast-response bit
  ]);
  return builder.toBytes();
}

int _readU16(Uint8List data, int offset) =>
    (data[offset] << 8) | data[offset + 1];

({String name, int next})? _readDnsName(Uint8List data, int start) {
  var offset = start;
  var jumped = false;
  var nextAfterFirstJump = 0;
  var jumps = 0;
  final labels = <String>[];

  while (offset < data.length) {
    final len = data[offset];
    if (len == 0) {
      offset += 1;
      return (
        name: labels.join('.'),
        next: jumped ? nextAfterFirstJump : offset
      );
    }
    if ((len & 0xC0) == 0xC0) {
      if (offset + 1 >= data.length) return null;
      final pointer = ((len & 0x3F) << 8) | data[offset + 1];
      if (pointer >= data.length || ++jumps > 16) return null;
      if (!jumped) {
        nextAfterFirstJump = offset + 2;
        jumped = true;
      }
      offset = pointer;
      continue;
    }
    if ((len & 0xC0) != 0) return null;
    offset += 1;
    if (offset + len > data.length) return null;
    labels.add(
        utf8.decode(data.sublist(offset, offset + len), allowMalformed: true));
    offset += len;
  }
  return null;
}

class _SrvRecord {
  final String target;
  final int port;
  const _SrvRecord(this.target, this.port);
}

List<LanNasDevice> parseMdnsResponse(Uint8List packet, {String? senderIp}) {
  if (packet.length < 12 ||
      (packet[2] & 0x80) == 0 ||
      (senderIp != null && !isPrivateLanHost(senderIp))) {
    return const [];
  }
  final qdCount = _readU16(packet, 4);
  final anCount = _readU16(packet, 6);
  final nsCount = _readU16(packet, 8);
  final arCount = _readU16(packet, 10);

  var offset = 12;
  for (var i = 0; i < qdCount; i++) {
    final qName = _readDnsName(packet, offset);
    if (qName == null || qName.next + 4 > packet.length) return const [];
    offset = qName.next + 4;
  }

  final ptrInstances = <String>{};
  final srvByInstance = <String, _SrvRecord>{};
  final txtByInstance = <String, Map<String, String>>{};
  final ipByHost = <String, String>{};

  final totalRecords = anCount + nsCount + arCount;
  for (var i = 0; i < totalRecords; i++) {
    if (offset >= packet.length) break;
    final recName = _readDnsName(packet, offset);
    if (recName == null || recName.next + 10 > packet.length) break;
    final name = recName.name;
    final lowerName = name.toLowerCase();
    final type = _readU16(packet, recName.next);
    final dataLen = _readU16(packet, recName.next + 8);
    final dataStart = recName.next + 10;
    final dataEnd = dataStart + dataLen;
    if (dataEnd > packet.length) break;

    switch (type) {
      case 12: // PTR
        final target = _readDnsName(packet, dataStart);
        if (target != null && target.name.isNotEmpty) {
          ptrInstances.add(target.name);
        }
        break;
      case 33: // SRV
        if (dataLen >= 7) {
          final port = _readU16(packet, dataStart + 4);
          final target = _readDnsName(packet, dataStart + 6);
          if (target != null &&
              target.name.isNotEmpty &&
              port >= 1 &&
              port <= 65535) {
            srvByInstance[lowerName] = _SrvRecord(target.name, port);
          }
        }
        break;
      case 16: // TXT
        final map =
            txtByInstance.putIfAbsent(lowerName, () => <String, String>{});
        var pos = dataStart;
        while (pos < dataEnd) {
          final entryLen = packet[pos++];
          if (pos + entryLen > dataEnd) break;
          final raw = utf8.decode(packet.sublist(pos, pos + entryLen),
              allowMalformed: true);
          pos += entryLen;
          final eq = raw.indexOf('=');
          if (eq > 0) {
            final value = raw.substring(eq + 1).trim();
            if (value.isNotEmpty) {
              map[raw.substring(0, eq).toLowerCase()] = value;
            }
          }
        }
        break;
      case 1: // A (IPv4)
        if (dataLen == 4) {
          final ip = '${packet[dataStart]}.${packet[dataStart + 1]}.'
              '${packet[dataStart + 2]}.${packet[dataStart + 3]}';
          ipByHost[lowerName] = ip;
        }
        break;
    }
    offset = dataEnd;
  }

  final candidates = <String>{
    ...ptrInstances,
    ...txtByInstance.keys,
    ...srvByInstance.keys,
  };
  final devices = <LanNasDevice>[];
  for (final instance in candidates) {
    final key = instance.toLowerCase();
    final txt = txtByInstance[key];
    final srv = srvByInstance[key];
    final vendor = txt?['vendor']?.toLowerCase() ?? '';
    final isSynology = vendor.contains('synology') ||
        key.contains('synology') ||
        (txt != null &&
            (txt.containsKey('secure_admin_port') ||
                txt.containsKey('admin_port')) &&
            txt.containsKey('model'));
    if (!isSynology) continue;

    final targetHost = srv?.target.toLowerCase();
    final ip = (targetHost != null ? ipByHost[targetHost] : null) ?? senderIp;
    if (ip == null || !isPrivateLanHost(ip)) continue;

    int? port(String field) {
      final value = int.tryParse(txt?[field] ?? '', radix: 10);
      return value != null && value > 0 && value <= 65535 ? value : null;
    }

    final httpPort = port('admin_port') ??
        (key.contains('._http._tcp') ? (srv?.port ?? 5000) : 5000);
    final httpsPort = port('secure_admin_port') ??
        (key.contains('._https._tcp') ? (srv?.port ?? 5001) : 5001);

    final model = txt?['model'];
    final major = txt?['version_major'];
    final minor = txt?['version_minor'];
    final version = (major != null && major.isNotEmpty)
        ? (minor != null && minor.isNotEmpty
            ? 'DSM $major.$minor'
            : 'DSM $major')
        : null;

    var displayName = instance.split('._').first.trim();
    if (displayName.isEmpty) {
      displayName = srv?.target
              .replaceFirst(RegExp(r'\.local\.?$', caseSensitive: false), '') ??
          ip;
    }
    if (displayName.isEmpty) displayName = model ?? ip;

    devices.add(LanNasDevice(
      host: ip,
      name: displayName,
      model: model?.isNotEmpty == true ? model : null,
      version: version,
      httpPort: httpPort,
      httpsPort: httpsPort,
      source: 'mDNS',
    ));
  }
  return mergeLanDevices(devices);
}

// ===== SSDP / UPnP 编解码 =====

String buildSsdpSearch(String target) => 'M-SEARCH * HTTP/1.1\r\n'
    'HOST: 239.255.255.250:1900\r\n'
    'MAN: "ssdp:discover"\r\n'
    'MX: 2\r\n'
    'ST: $target\r\n\r\n';

Map<String, String> parseSsdpHeaders(String raw) {
  final headers = <String, String>{};
  final lines = const LineSplitter().convert(raw);
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final colon = line.indexOf(':');
    if (colon <= 0) continue;
    final key = line.substring(0, colon).trim().toLowerCase();
    final value = line.substring(colon + 1).trim();
    headers[key] = value;
  }
  return headers;
}

LanNasDevice? parseUpnpDeviceXml(
  String xmlText,
  Uri location, {
  String? serverHeader,
}) {
  try {
    final doc = XmlDocument.parse(xmlText);
    final deviceNode = doc.findAllElements('device').firstOrNull;
    if (deviceNode == null) return null;

    String? tag(String name) =>
        deviceNode.findElements(name).firstOrNull?.innerText.trim();

    final manufacturer = tag('manufacturer') ?? '';
    final modelName = tag('modelName');
    final friendlyName = tag('friendlyName');
    final presentationUrl = tag('presentationURL');

    final looksSynology = manufacturer.toLowerCase().contains('synology') ||
        (serverHeader?.toLowerCase().contains('synology') ?? false) ||
        (friendlyName?.toLowerCase().contains('synology') ?? false) ||
        (friendlyName?.toLowerCase().contains('diskstation') ?? false);
    if (!looksSynology) return null;

    final presUri =
        presentationUrl == null ? null : Uri.tryParse(presentationUrl);
    final host = (presUri != null && presUri.host.isNotEmpty)
        ? presUri.host
        : location.host;
    if (host != location.host ||
        !isPrivateLanHost(host) ||
        location.port < 1 ||
        location.port > 65535) {
      return null;
    }
    if (presUri != null &&
        presUri.hasPort &&
        (presUri.port < 1 || presUri.port > 65535)) {
      return null;
    }

    var httpPort = 5000;
    var httpsPort = 5001;
    if (presUri != null && presUri.hasPort) {
      if (presUri.scheme == 'https') {
        httpsPort = presUri.port;
      } else if (presUri.scheme == 'http') {
        httpPort = presUri.port;
      }
    }

    final displayName = (friendlyName != null && friendlyName.isNotEmpty)
        ? friendlyName
        : (modelName != null && modelName.isNotEmpty ? modelName : host);

    return LanNasDevice(
      host: host,
      name: displayName,
      model: modelName?.isNotEmpty == true ? modelName : null,
      httpPort: httpPort,
      httpsPort: httpsPort,
      source: 'SSDP',
    );
  } on XmlException {
    return null;
  }
}

// ===== Synology Finder UDP 9999 编解码 =====

const List<int> _synoFindMagic = [
  0x12, 0x34, 0x56, 0x78, // 0x12345678
  0x53, 0x59, 0x4E, 0x4F, // "SYNO"
];

Uint8List buildSynologyFindQuery() {
  return Uint8List.fromList([
    ..._synoFindMagic,
    0x01,
    0x04,
    0x01,
    0x00,
    0x00,
    0x00,
    0x11,
    0x00,
    0x19,
    0x00,
    0x78,
    0x00,
    0x77,
    0x00,
    0x4A,
    0x00,
  ]);
}

bool _isReadableAscii(String s) {
  if (s.isEmpty) return false;
  for (final code in s.codeUnits) {
    if (code < 0x20 || code > 0x7E) return false;
  }
  return true;
}

LanNasDevice? parseSynologyFindResponse(Uint8List packet, String senderIp) {
  if (packet.length < _synoFindMagic.length + 2 ||
      !isPrivateLanHost(senderIp)) {
    return null;
  }
  for (var i = 0; i < _synoFindMagic.length; i++) {
    if (packet[i] != _synoFindMagic[i]) return null;
  }

  String? hostName;
  String? model;
  String? version;

  var offset = _synoFindMagic.length;
  while (offset + 2 <= packet.length) {
    final tag = packet[offset];
    final len = packet[offset + 1];
    offset += 2;
    if (offset + len > packet.length) return null;
    final slice = packet.sublist(offset, offset + len);
    offset += len;

    switch (tag) {
      case 0x11: // 主机名
        final text = utf8
            .decode(slice, allowMalformed: true)
            .replaceAll('\u0000', '')
            .trim();
        if (_isReadableAscii(text)) hostName = text;
        break;
      case 0x78: // 型号
        final text = utf8
            .decode(slice, allowMalformed: true)
            .replaceAll('\u0000', '')
            .trim();
        if (_isReadableAscii(text)) model = text;
        break;
      case 0x77: // 版本号
        final text = utf8
            .decode(slice, allowMalformed: true)
            .replaceAll('\u0000', '')
            .trim();
        if (_isReadableAscii(text)) {
          version = text.toUpperCase().startsWith('DSM') ? text : 'DSM $text';
        }
        break;
      // 0x4A 的字节序尚无真实样本验证，不使用猜测的管理端口。
    }
  }

  if (offset != packet.length || (hostName == null && model == null)) {
    return null;
  }
  return LanNasDevice(
    host: senderIp,
    name: hostName ?? model!,
    model: model,
    version: version,
    source: 'UDP',
  );
}
