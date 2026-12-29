import 'package:flutter/material.dart';
import 'package:my_synology_app/features/auth/widgets/nas_trust_prompt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:my_synology_app/core/api/nas_trust.dart';
import 'package:my_synology_app/core/crypto/crypto_service.dart';

void main() {
  final ip = Uri.parse('https://192.168.1.8:5001');
  final domain = Uri.parse('https://nas.example:5001');
  final pin = 'ab' * 32;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CryptoService.init();
  });
  test('内网信任按源站隔离，重启清临时信任，长期信任可撤销', () async {
    final t = NasTrust();
    await t.accept(ip, pin, always: false);
    expect(t.pin(ip), pin);
    expect(t.pin(ip.replace(port: 443)), isNull);
    t.endSession();
    expect(t.pin(ip), isNull);
    await t.accept(ip, pin, always: true);
    final next = NasTrust();
    await next.load();
    expect(next.pin(ip), pin);
    await next.forget(ip);
    final last = NasTrust();
    await last.load();
    expect(last.pin(ip), isNull);
    for (final u in [
      domain,
      ip.replace(scheme: 'http'),
      ip.replace(host: '8.8.8.8'),
      ip.replace(host: '169.254.1.1')
    ]) {
      await expectLater(t.accept(u, pin, always: true), throwsFormatException);
    }
  });
  test('外网域名只使用显式配对的内网地址', () async {
    final t = NasTrust();
    await t.pair(domain, ip.host);
    final next = NasTrust();
    await next.load();
    expect(next.lan(domain), ip.host);
    expect(next.lan(domain.replace(port: 443)), isNull);
    await expectLater(next.pair(domain, '1.1.1.1'), throwsFormatException);
    await next.forget(domain);
    expect(next.lan(domain), isNull);
  });

  test('过期或未生效的证书不可用', () {
    final now = DateTime.now();
    expect(validNasDates((start: now, end: now, fingerprint: pin)), isFalse);
    expect(
        validNasDates((
          start: now.add(const Duration(days: 1)),
          end: now.add(const Duration(days: 2)),
          fingerprint: pin
        )),
        isFalse);
  });
  testWidgets('证书确认区分取消、本次和始终，换证时明确提示', (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    final ctx = tester.element(find.byType(Scaffold));
    final now = DateTime.now();
    await nasTrust.accept(ip, 'cd' * 32, always: false);
    addTearDown(nasTrust.endSession);
    for (final entry in {'取消': null, '本次信任': false, '始终信任': true}.entries) {
      final choice = askNasTrust(ctx, ip, (
        fingerprint: pin,
        start: now,
        end: now.add(const Duration(days: 1))
      ));
      await tester.pumpAndSettle();
      expect(find.text('NAS 证书已更换'), findsOneWidget);
      expect(find.text(ip.authority), findsOneWidget);
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(await choice, entry.value);
    }
  });

  testWidgets('配对拒绝公网地址，保存和取消内网地址', (tester) async {
    await nasTrust.load();
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: NasTrustOptions(uri: domain))));
    await tester.tap(find.textContaining('设置内网 IP'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '8.8.8.8');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(nasTrust.lan(domain), isNull);
    expect(find.textContaining('请填写内网'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ip.host);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(nasTrust.lan(domain), ip.host);
    await tester.tap(find.text('取消内外网配对'));
    await tester.pumpAndSettle();
    expect(nasTrust.lan(domain), isNull);
  });
}
