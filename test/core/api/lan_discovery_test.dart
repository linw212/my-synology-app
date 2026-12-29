import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/lan_discovery.dart';

Uint8List _dnsName(String name) {
  final out = BytesBuilder(copy: false);
  for (final label in name.split('.')) {
    final bytes = utf8.encode(label);
    out
      ..addByte(bytes.length)
      ..add(bytes);
  }
  out.addByte(0);
  return out.toBytes();
}

Uint8List _u16(int v) => Uint8List.fromList([(v >> 8) & 0xFF, v & 0xFF]);
Uint8List _u32(int v) => Uint8List.fromList([
      (v >> 24) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 8) & 0xFF,
      v & 0xFF,
    ]);

Uint8List _dnsRecord({
  required Uint8List name,
  required int type,
  required Uint8List rdata,
}) {
  final b = BytesBuilder(copy: false)
    ..add(name)
    ..add(_u16(type))
    ..add(_u16(1)) // IN
    ..add(_u32(120))
    ..add(_u16(rdata.length))
    ..add(rdata);
  return b.toBytes();
}

void main() {
  group('mDNS 编解码', () {
    test('构建标准 PTR 查询包（开启 QU 单播位）', () {
      final packet = buildMdnsPtrQuery('_http._tcp.local');
      expect(packet.sublist(0, 6), equals([0, 0, 0, 0, 0, 1]));
      expect(
        packet.sublist(packet.length - 4),
        equals([0x00, 0x0C, 0x80, 0x01]),
      );
      expect(utf8.decode(packet, allowMalformed: true), contains('_http'));
      expect(utf8.decode(packet, allowMalformed: true), contains('local'));
    });

    test('解析含压缩指针的 Synology mDNS 响应并过滤非群晖设备', () {
      const instance = 'HomeNAS._http._tcp.local';
      const otherInstance = 'Printer._http._tcp.local';
      const host = 'HomeNAS.local';

      final txtBuilder = BytesBuilder(copy: false);
      for (final entry in [
        'vendor=Synology',
        'model=DS920+',
        'version_major=7',
        'version_minor=2',
        'admin_port=5080',
        'secure_admin_port=5443',
      ]) {
        final raw = utf8.encode(entry);
        txtBuilder
          ..addByte(raw.length)
          ..add(raw);
      }

      final srvRdata = BytesBuilder(copy: false)
        ..add(_u16(0))
        ..add(_u16(0))
        ..add(_u16(5080))
        ..add(_dnsName(host));

      final otherTxt = utf8.encode('vendor=Epson');

      final packet = BytesBuilder(copy: false)
        // Header: 0 questions, 5 answers
        ..add(const [0, 0, 0x84, 0, 0, 0, 0, 5, 0, 0, 0, 0])
        // PTR -> HomeNAS._http._tcp.local
        ..add(_dnsRecord(
          name: _dnsName('_http._tcp.local'),
          type: 12,
          rdata: _dnsName(instance),
        ))
        // PTR -> Printer (pointer back to offset 12 is unnecessary here)
        ..add(_dnsRecord(
          name: _dnsName('_http._tcp.local'),
          type: 12,
          rdata: _dnsName(otherInstance),
        ))
        // TXT for HomeNAS
        ..add(_dnsRecord(
          name: _dnsName(instance),
          type: 16,
          rdata: txtBuilder.toBytes(),
        ))
        // TXT for Printer
        ..add(_dnsRecord(
          name: _dnsName(otherInstance),
          type: 16,
          rdata: Uint8List.fromList([otherTxt.length, ...otherTxt]),
        ))
        // SRV + A for HomeNAS
        ..add(_dnsRecord(
          name: _dnsName(instance),
          type: 33,
          rdata: srvRdata.toBytes(),
        ));

      // 修改 ANCOUNT 为 6，附加 A 记录
      final bytes = BytesBuilder(copy: false)
        ..add(packet.toBytes())
        ..add(_dnsRecord(
          name: _dnsName(host),
          type: 1,
          rdata: Uint8List.fromList([192, 168, 1, 20]),
        ));
      final raw = bytes.toBytes();
      raw[7] = 6;

      final devices = parseMdnsResponse(raw, senderIp: '192.168.1.99');
      expect(devices, hasLength(1));
      final d = devices.single;
      expect(d.host, '192.168.1.20');
      expect(d.name, 'HomeNAS');
      expect(d.model, 'DS920+');
      expect(d.version, 'DSM 7.2');
      expect(d.httpPort, 5080);
      expect(d.httpsPort, 5443);
      expect(d.source, 'mDNS');
      expect(parseMdnsResponse(raw, senderIp: '8.8.8.8'), isEmpty);
      raw.setAll(raw.length - 4, [8, 8, 8, 8]);
      expect(parseMdnsResponse(raw, senderIp: '192.168.1.99'), isEmpty);
      raw.setAll(raw.length - 4, [169, 254, 2, 3]);
      final invalid = Uint8List.fromList(latin1.encode(latin1
          .decode(raw)
          .replaceFirst('admin_port=5080', 'admin_port=0000')
          .replaceFirst('secure_admin_port=5443', 'secure_admin_port=-123')));
      final local = parseMdnsResponse(invalid).single;
      expect(local.host, '169.254.2.3');
      expect(local.httpPort, 5080);
      expect(local.httpsPort, 5001);
      expect(mergeLanDevices([local, local]), [local]);
    });

    test('防御 mDNS 循环压缩指针和截断包', () {
      final loopPacket = Uint8List.fromList([
        0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 0,
        0xC0, 0x0C, // 指向自身，形成死循环
        0, 12, 0, 1, 0, 0, 0, 10, 0, 0,
      ]);
      expect(parseMdnsResponse(loopPacket), isEmpty);
      expect(parseMdnsResponse(Uint8List.fromList([1, 2, 3])), isEmpty);
    });
  });

  group('SSDP 与私有局域网校验', () {
    test('仅放行 RFC1918 和 link-local IPv4 地址', () {
      expect(isPrivateLanHost('192.168.1.12'), isTrue);
      expect(isPrivateLanHost('10.0.0.8'), isTrue);
      expect(isPrivateLanHost('172.16.5.2'), isTrue);
      expect(isPrivateLanHost('172.31.255.254'), isTrue);
      expect(isPrivateLanHost('169.254.1.9'), isTrue);

      expect(isPrivateLanHost('8.8.8.8'), isFalse);
      expect(isPrivateLanHost('172.32.0.1'), isFalse);
      expect(isPrivateLanHost('127.0.0.1'), isFalse);
      expect(isPrivateLanHost('nas.example.com'), isFalse);
    });

    test('解析 SSDP 响应头与 UPnP Synology 描述 XML', () {
      const rawSsdp = 'HTTP/1.1 200 OK\r\n'
          'LOCATION: http://192.168.1.15:5000/ssdp/desc-DSM-eth0.xml\r\n'
          'SERVER: Linux/4.4 UPnP/1.0 Synology/DS920+\r\n\r\n';
      final headers = parseSsdpHeaders(rawSsdp);
      expect(
        headers['location'],
        'http://192.168.1.15:5000/ssdp/desc-DSM-eth0.xml',
      );

      const xml = '''
<root xmlns="urn:schemas-upnp-org:device-1-0">
  <device>
    <manufacturer>Synology</manufacturer>
    <modelName>DS920+</modelName>
    <friendlyName>LivingRoomNAS</friendlyName>
    <presentationURL>http://192.168.1.15:5000/</presentationURL>
  </device>
</root>''';
      final device = parseUpnpDeviceXml(
        xml,
        Uri.parse(headers['location']!),
        serverHeader: headers['server'],
      );
      expect(device, isNotNull);
      expect(device!.host, '192.168.1.15');
      expect(device.name, 'LivingRoomNAS');
      expect(device.model, 'DS920+');
      expect(device.httpPort, 5000);
      expect(device.source, 'SSDP');
      final location = Uri.parse(headers['location']!);
      expect(parseUpnpDeviceXml(xml.replaceAll(':5000', ':65536'), location),
          isNull);
      expect(parseUpnpDeviceXml(xml.replaceAll('.1.15', '.1.16'), location),
          isNull);
      expect(mergeLanDevices([device, device]), [device]);

      // 公网地址必须被拒绝
      expect(
        parseUpnpDeviceXml(xml.replaceAll('192.168.1.15', '1.1.1.1'),
            Uri.parse('http://1.1.1.1:5000/desc.xml')),
        isNull,
      );
      // 非群晖设备必须过滤
      expect(
        parseUpnpDeviceXml(
          xml.replaceAll('Synology', 'OtherCorp'),
          Uri.parse('http://192.168.1.15:5000/desc.xml'),
        ),
        isNull,
      );
    });
  });

  group('Synology Finder UDP 9999 与合并去重', () {
    test('解析含魔数与 TLV 的回包并安全拒绝坏包', () {
      final host = utf8.encode('MyDS');
      final model = utf8.encode('DS224+');
      final version = utf8.encode('7.2.1');
      final packet = Uint8List.fromList([
        0x12, 0x34, 0x56, 0x78, 0x53, 0x59, 0x4E, 0x4F,
        0x11, host.length, ...host,
        0x78, model.length, ...model,
        0x77, version.length, ...version,
        0x4A, 2, 0x88, 0x13, // 5000 LE
      ]);
      final device = parseSynologyFindResponse(packet, '192.168.1.30');
      expect(device, isNotNull);
      expect(device!.host, '192.168.1.30');
      expect(device.name, 'MyDS');
      expect(device.model, 'DS224+');
      expect(device.version, 'DSM 7.2.1');
      expect(device.httpPort, 5000);
      expect(device.source, 'UDP');

      // 错误魔数 / 长度越界
      expect(
        parseSynologyFindResponse(
          Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7, 0x11, 1, 0x41]),
          '192.168.1.30',
        ),
        isNull,
      );
      expect(
        parseSynologyFindResponse(
          Uint8List.fromList([
            0x12,
            0x34,
            0x56,
            0x78,
            0x53,
            0x59,
            0x4E,
            0x4F,
            0x11,
            20,
            0x41,
          ]),
          '192.168.1.30',
        ),
        isNull,
      );
      final query = buildSynologyFindQuery();
      expect(query.sublist(0, 8), equals(packet.sublist(0, 8)));
      expect(
        query.sublist(8),
        equals([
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
        ]),
      );
      var qOffset = 8;
      while (qOffset < query.length) {
        final len = query[qOffset + 1];
        qOffset += 2 + len;
      }
      expect(qOffset, equals(query.length));
    });

    test('UDP 忽略回显、空字段、仅版本、截断 TLV 和公网来源', () {
      final query = buildSynologyFindQuery();
      const ip = '192.168.1.10';
      expect(parseSynologyFindResponse(query, ip), isNull);
      for (final fields in [
        [17, 1, 32],
        [119, 1, 55],
        [17, 1, 65, 120]
      ]) {
        expect(
            parseSynologyFindResponse(
                Uint8List.fromList([...query.take(8), ...fields]), ip),
            isNull);
      }
      expect(
          parseSynologyFindResponse(
              Uint8List.fromList([...query, 17, 1, 65]), '8.8.8.8'),
          isNull);
    });

    test('UDP 无效或有歧义的端口不影响其他协议确认的端口', () {
      const ip = '169.254.1.2';
      for (final port in [
        [0, 0],
        [0x20, 0x13],
        [0x20, 0x13, 0, 0]
      ]) {
        final packet = Uint8List.fromList(
            [...buildSynologyFindQuery(), 17, 1, 65, 74, port.length, ...port]);
        final d = parseSynologyFindResponse(packet, ip)!;
        expect(d.httpPort, 5000);
        expect(
            mergeLanDevices([
              d,
              d,
              const LanNasDevice(
                  host: ip, name: 'A', source: 'mDNS', httpPort: 5100)
            ]).single.httpPort,
            5100);
      }
    });

    test('跨通道设备按 host 去重合并并保留更完整信息', () {
      final merged = mergeLanDevices(const [
        LanNasDevice(
          host: '192.168.1.20',
          name: '192.168.1.20',
          source: 'UDP',
        ),
        LanNasDevice(
          host: '192.168.1.20',
          name: 'HomeNAS',
          model: 'DS920+',
          version: 'DSM 7.2',
          httpsPort: 5443,
          source: 'mDNS',
        ),
      ]);
      expect(merged, hasLength(1));
      expect(merged.single.name, 'HomeNAS');
      expect(merged.single.model, 'DS920+');
      expect(merged.single.version, 'DSM 7.2');
      expect(merged.single.httpsPort, 5443);
      expect(merged.single.source, 'UDP/mDNS');
    });
  });
}
