import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/auth/bloc/auth_bloc.dart';

class OtpPage extends StatefulWidget {
  final AuthRequiresOtp challenge;

  const OtpPage({super.key, required this.challenge});

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _trust = false;

  @override
  void didUpdateWidget(OtpPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.challenge != widget.challenge &&
        widget.challenge.error != null) {
      _controller.clear();
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _verify() {
    if (widget.challenge.verifying || _controller.text.length != 6) return;
    context.read<AuthBloc>().add(AuthOtpVerified(
          otp: _controller.text,
          trustDevice: _trust,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final challenge = widget.challenge;
    final busy = challenge.verifying;
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !busy) {
            context.read<AuthBloc>().add(const AuthOtpCancelled());
          }
        },
        child: GlassScaffold(
            vivid: true,
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: GlassLayout.page,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(22),
                      blur: true,
                      radius: 32,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                              child: GlassGlyph(CupertinoIcons.lock_shield_fill,
                                  Color(0xff007aff),
                                  size: 62)),
                          const SizedBox(height: 20),
                          Text(context.tr('双重验证'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineMedium),
                          const SizedBox(height: 8),
                          Text(context.tr('请输入验证器应用中的 6 位验证码'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant)),
                          const SizedBox(height: 32),
                          TextField(
                            controller: _controller,
                            focusNode: _focus,
                            autofocus: true,
                            readOnly: busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6)
                            ],
                            decoration: InputDecoration(
                              labelText: context.tr('验证码'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18)),
                              errorText: challenge.error,
                              errorMaxLines: 3,
                            ),
                            style: theme.textTheme.headlineSmall?.copyWith(
                                letterSpacing:
                                    MediaQuery.textScalerOf(context).scale(14) >
                                            18
                                        ? 3
                                        : 7,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ]),
                            textAlign: TextAlign.center,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _verify(),
                          ),
                          if (challenge.rememberPassword)
                            CheckboxListTile(
                              value: _trust,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(context.tr('信任此设备')),
                              onChanged: busy
                                  ? null
                                  : (value) =>
                                      setState(() => _trust = value ?? false),
                            ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: busy || _controller.text.length != 6
                                ? null
                                : _verify,
                            style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16)),
                            child: Text(busy
                                ? context.tr('验证中…')
                                : context.tr('验证并登录')),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => context
                                    .read<AuthBloc>()
                                    .add(const AuthOtpCancelled()),
                            child: Text(context.tr('返回登录')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )));
  }
}
