import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/l10n.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../shared/widgets/glass.dart';
import '../widgets/auth_chrome.dart';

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
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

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
    _focus.removeListener(_refresh);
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
    final dark = isNight(context);
    final theme = Theme.of(context);
    final challenge = widget.challenge;
    final busy = challenge.verifying;
    final code = _controller.text;
    final showError = challenge.error != null && code.isEmpty;
    final primary = AuthPalette.primary(dark);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy) {
          context.read<AuthBloc>().add(const AuthOtpCancelled());
        }
      },
      child: AuthMistScaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(26, 12, 26, 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 40
                      ? constraints.maxHeight - 40
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AuthGlassCircleButton(
                            icon: CupertinoIcons.chevron_back,
                            tooltip: context.tr('返回登录'),
                            onPressed: busy
                                ? null
                                : () => context
                                    .read<AuthBloc>()
                                    .add(const AuthOtpCancelled()),
                          ),
                        ),
                        const SizedBox(height: 28),
                        const AuthGlassHalo(
                          size: 78,
                          child: GlassGlyph(
                            CupertinoIcons.lock_shield_fill,
                            Color(0xff096aec),
                            size: 56,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          context.tr('双重验证'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          context.tr('请输入验证器应用中的 6 位验证码'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 32),
                        _OtpBoxes(
                            controller: _controller,
                            focus: _focus,
                            busy: busy,
                            error: showError,
                            onSubmit: _verify,
                            onChanged: _refresh),
                        if (showError) ...[
                          const SizedBox(height: 12),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              challenge.error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.colorScheme.error,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                        if (challenge.rememberPassword) ...[
                          const SizedBox(height: 16),
                          Center(
                            child: AuthCircleCheckbox(
                              value: _trust,
                              label: context.tr('信任此设备'),
                              onChanged: busy
                                  ? null
                                  : (value) => setState(() => _trust = value),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            onPressed:
                                busy || code.length != 6 ? null : _verify,
                            style: FilledButton.styleFrom(
                              backgroundColor: primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              textStyle: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              busy ? context.tr('验证中…') : context.tr('验证并登录'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Center(
                          child: TextButton(
                            onPressed: busy
                                ? null
                                : () => context
                                    .read<AuthBloc>()
                                    .add(const AuthOtpCancelled()),
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                            child: Text(context.tr('返回登录')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// 一个原生输入连接保留数字键盘、整串粘贴和系统验证码填充。
class _OtpBoxes extends StatelessWidget {
  const _OtpBoxes(
      {required this.controller,
      required this.focus,
      required this.busy,
      required this.error,
      required this.onSubmit,
      required this.onChanged});
  final TextEditingController controller;
  final FocusNode focus;
  final bool busy, error;
  final VoidCallback onSubmit, onChanged;

  void _select(int index) {
    final end = controller.text.length;
    controller.selection = index < end
        ? TextSelection(baseOffset: index, extentOffset: index + 1)
        : TextSelection.collapsed(offset: end);
    if (focus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      focus.requestFocus();
    }
  }

  Future<void> _paste(
      BuildContext context, LongPressStartDetails details) async {
    final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(details.globalPosition);
    final paste = await showMenu<bool>(
        context: context,
        position: RelativeRect.fromSize(point & Size.zero, box.size),
        items: [
          PopupMenuItem(
              value: true,
              child: Text(MaterialLocalizations.of(context).pasteButtonLabel))
        ]);
    if (paste != true || !context.mounted) return;
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                context.english ? 'Cannot read clipboard' : '无法读取剪贴板，请手动输入')));
      }
      return;
    }
    if (!context.mounted || data?.text == null) return;
    final digits = data!.text!.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^[0-9]{6}$').hasMatch(digits)) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('请输入验证器应用中的 6 位验证码'))));
      return;
    }
    controller.value = TextEditingValue(
        text: digits, selection: const TextSelection.collapsed(offset: 6));
    focus.requestFocus();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isNight(context);
    final theme = Theme.of(context);
    return Stack(children: [
      Positioned.fill(
          child: IgnorePointer(
              child: Opacity(
                  opacity: 0,
                  alwaysIncludeSemantics: true,
                  child: TextField(
                      controller: controller,
                      focusNode: focus,
                      autofocus: true,
                      selectAllOnFocus: false,
                      readOnly: busy,
                      showCursor: false,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6)
                      ],
                      decoration: InputDecoration.collapsed(
                          hintText: context.tr('验证码')),
                      onChanged: (_) => onChanged(),
                      onSubmitted: (_) => onSubmit())))),
      TextFieldTapRegion(
          child: ExcludeSemantics(
              child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final code = value.text;
                    final cursor = value.selection.isValid
                        ? value.selection.start
                        : code.length;
                    return Row(children: [
                      for (var i = 0; i < 6; i++) ...[
                        if (i > 0) SizedBox(width: i == 3 ? 12 : 6),
                        Expanded(
                            child: AspectRatio(
                                aspectRatio: 1,
                                child: GestureDetector(
                                  key: ValueKey('otp-$i'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: busy ? null : () => _select(i),
                                  onLongPressStart: busy
                                      ? null
                                      : (details) => _paste(context, details),
                                  child: Builder(builder: (ctx) {
                                    final active =
                                        !busy && focus.hasFocus && cursor == i;
                                    return AnimatedContainer(
                                        duration: glassMotion(context, 140),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                            color: active
                                                ? AuthPalette.inputFocusFill(
                                                    dark)
                                                : AuthPalette.inputFill(dark),
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            border: Border.all(
                                                width: 1.5,
                                                color: error
                                                    ? theme.colorScheme.error
                                                    : active
                                                        ? AuthPalette.focusRing(
                                                            dark)
                                                        : theme.dividerColor
                                                            .withValues(
                                                                alpha: .14))),
                                        child: i < code.length
                                            ? FittedBox(
                                                child: Text(code[i],
                                                    style: theme
                                                        .textTheme.headlineSmall
                                                        ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures()
                                                        ])))
                                            : active
                                                ? Container(
                                                    width: 2,
                                                    height: 21,
                                                    color: AuthPalette.primary(
                                                        dark))
                                                : null);
                                  }),
                                )))
                      ]
                    ]);
                  })))
    ]);
  }
}
