import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../app/l10n.dart';
import '../../../core/api/nas_transport.dart';
import '../../../core/api/nas_trust.dart';
import '../../../shared/widgets/glass.dart';

Future<bool?> askNasTrust(BuildContext context, Uri uri, NasCertificate cert) {
  final en = context.english;
  final changed = nasTrust.pin(uri) != null;
  final fingerprint =
      RegExp('.{16}').allMatches(cert.fingerprint).map((m) => m[0]!).join('\n');
  return showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlert(
              title: Text(changed
                  ? (en ? 'NAS certificate changed' : 'NAS 证书已更换')
                  : (en ? 'Verify NAS certificate' : '核对 NAS 证书')),
              content: Column(children: [
                Text(uri.authority, style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 12),
                Text(en
                    ? 'Compare the SHA-256 fingerprint with the certificate from a trusted device. If unsure, cancel.'
                    : '请在可信设备上核对 NAS 证书的 SHA-256 指纹。无法确认或指纹不一致时，请取消。'),
                const SizedBox(height: 12),
                SelectableText(fingerprint,
                    style:
                        const TextStyle(fontFamily: 'monospace', fontSize: 15)),
                const SizedBox(height: 8),
                Text(
                    '${en ? "Expires" : "有效期至"} ${cert.end.toLocal().toString().split(" ").first}'),
                const SizedBox(height: 8),
                Text(en
                    ? 'Always trust saves this certificate for this IP and port only.'
                    : '始终信任仅对当前 IP 和端口的这张证书生效。'),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(en ? 'Cancel' : '取消')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(en ? 'Trust this session' : '本次信任')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(en ? 'Always trust' : '始终信任')),
              ]));
}

Future<bool> confirmNas(BuildContext context, Uri uri) async {
  if (kIsWeb || !privateNasIp(uri)) return true;
  final en = context.english;
  final messenger = ScaffoldMessenger.of(context);
  var message = en
      ? 'Cannot check the NAS certificate. Check the IP and port.'
      : '无法读取 NAS 证书，请检查内网 IP、端口与网络。';
  try {
    if (nasTrust.unavailable) await nasTrust.load();
    final cert = await inspectNasCertificate(uri);
    if (!context.mounted) return false;
    if (cert == null) return true;
    if (validNasDates(cert)) {
      final always = await askNasTrust(context, uri, cert);
      if (always == null || !context.mounted) return false;
      message = en ? 'Could not save trust settings.' : '无法保存证书信任设置。';
      await nasTrust.accept(uri, cert.fingerprint, always: always);
      return true;
    }
    message = en
        ? 'Check certificate dates and device time.'
        : '证书已过期或尚未生效，请检查证书和设备时间。';
  } catch (_) {
    // 不暴露原始异常中的地址或请求数据。
  }
  if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(message)));
  return false;
}

class NasTrustOptions extends StatefulWidget {
  const NasTrustOptions({super.key, required this.uri});
  final Uri uri;
  @override
  State<NasTrustOptions> createState() => _NasTrustOptionsState();
}

class _NasTrustOptionsState extends State<NasTrustOptions> {
  bool saving = false;
  Future<void> change({bool remove = false}) async {
    if (saving) return;
    final uri = widget.uri;
    final en = context.english;
    String? ip;
    if (!remove) {
      var input = nasTrust.lan(uri) ?? '';
      final form = GlobalKey<FormState>();
      ip = await showDialog<String>(
          context: context,
          builder: (ctx) => GlassAlert(
                  title: Text(en ? 'Automatic switching' : '内外网自动切换'),
                  content: Form(
                      key: form,
                      child: Column(children: [
                        Text(uri.authority),
                        const SizedBox(height: 10),
                        Text(en
                            ? 'Try the LAN IP first, then the domain on the same port. Both verify the domain certificate.'
                            : '优先连接内网 IP，连不上时使用域名。两者使用相同端口，并校验域名证书。'),
                        TextFormField(
                            initialValue: input,
                            autofocus: true,
                            autocorrect: false,
                            enableSuggestions: false,
                            keyboardType: TextInputType.url,
                            decoration: InputDecoration(
                                labelText:
                                    en ? 'LAN IPv4 address' : '内网 IPv4 地址'),
                            onChanged: (v) => input = v.trim(),
                            validator: (_) => validLanIp(input)
                                ? null
                                : (en
                                    ? 'Enter a private IPv4 address'
                                    : '请填写内网 IPv4 地址，不含端口')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(en ? 'Cancel' : '取消')),
                    TextButton(
                        onPressed: () {
                          if (form.currentState!.validate()) {
                            Navigator.pop(ctx, input);
                          }
                        },
                        child: Text(en ? 'Save' : '保存')),
                  ]));
      if (!mounted || ip == null) return;
    }
    setState(() => saving = true);
    try {
      if (ip == null) {
        await nasTrust.forget(uri);
      } else {
        await nasTrust.pair(uri, ip);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(en ? 'Unable to save settings' : '无法保存连接设置')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = context.english;
    final uri = widget.uri;
    final pair = canPair(uri);
    final ip = nasTrust.lan(uri);
    return Column(children: [
      if (pair)
        TextButton(
            onPressed: saving ? null : () => change(),
            child: Text(
                '${en ? "Automatic switching" : "内外网自动切换"} · ${ip ?? (en ? "Set LAN IP" : "设置内网 IP")}')),
      if (ip != null || nasTrust.pin(uri) != null)
        TextButton(
            onPressed: saving ? null : () => change(remove: true),
            child: Text(pair
                ? (en ? 'Remove LAN IP' : '取消内外网配对')
                : (en ? 'Forget trusted certificate' : '忘记已信任的证书'))),
    ]);
  }
}
