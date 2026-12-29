part of 'page.dart';

Widget _editButton(
  BuildContext context,
  CinemaCubit c,
  CinemaProfile profile, {
  OnlineMediaKind? onlineKind,
  Future<Uint8List> Function()? extractFrame,
}) =>
    TextButton.icon(
        onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => _ProfileEditor(
                  c,
                  profile,
                  onlineKind: onlineKind,
                  extractFrame: extractFrame,
                )),
        icon: const Icon(Icons.edit_outlined),
        label: Text(context.english ? 'Edit on this device' : '编辑本机资料'));

Future<Uint8List> _resizePoster(Uint8List raw) async {
  if (raw.isEmpty || raw.length > 8388608) throw const FormatException();
  final buffer = await ui.ImmutableBuffer.fromUint8List(raw);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (descriptor.width <= 0 ||
          descriptor.height <= 0 ||
          descriptor.width * descriptor.height > 32000000) {
        throw const FormatException();
      }
      final codec = await descriptor.instantiateCodec(
          targetWidth: descriptor.width > descriptor.height
              ? descriptor.width.clamp(1, 320)
              : null,
          targetHeight: descriptor.height >= descriptor.width
              ? descriptor.height.clamp(1, 320)
              : null);
      try {
        final frame = await codec.getNextFrame();
        try {
          final png =
              await frame.image.toByteData(format: ui.ImageByteFormat.png);
          final bytes = png?.buffer.asUint8List();
          if (bytes == null || bytes.isEmpty || bytes.length > 512000) {
            throw const FormatException();
          }
          return bytes;
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

typedef _OnlineSelection = ({
  String title,
  int? year,
  String summary,
  Uint8List? poster,
});

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor(
    this.c,
    this.profile, {
    this.onlineKind,
    this.extractFrame,
  });
  final CinemaCubit c;
  final CinemaProfile profile;
  final OnlineMediaKind? onlineKind;
  final Future<Uint8List> Function()? extractFrame;
  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  late final p = widget.profile;
  late final title = TextEditingController(text: p.title);
  late final year = TextEditingController(text: p.year?.toString() ?? '');
  late final summary = TextEditingController(text: p.summary);
  late Uint8List? poster = p.poster;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    title.dispose();
    year.dispose();
    summary.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    final en = context.english;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = (await FilePicker.platform
              .pickFiles(type: FileType.image, withData: true))
          ?.files
          .single;
      if (file == null || !mounted) return;
      if (file.size > 8388608 || file.bytes == null) {
        throw const FormatException();
      }
      final resized = await _resizePoster(file.bytes!);
      if (mounted) poster = resized;
    } catch (_) {
      error = en
          ? 'Choose a readable image up to 8 MB and 32 MP.'
          : '请选择可读取的图片，最大 8 MB、3200 万像素';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> captureFrame() async {
    final fn = widget.extractFrame;
    if (fn == null) return;
    final en = context.english;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final raw = await fn();
      final resized = await _resizePoster(raw);
      if (mounted) poster = resized;
    } catch (_) {
      if (mounted) {
        error = en ? 'Unable to capture a frame from this video.' : '无法从视频截取封面';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> matchOnline() async {
    final kind = widget.onlineKind;
    if (kind == null) return;
    final picked = await showDialog<_OnlineSelection>(
      context: context,
      builder: (_) => _OnlineMatchDialog(
        widget.c,
        p,
        kind,
        initialTitle: title.text,
        initialYear: int.tryParse(year.text.trim()),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      title.text = picked.title;
      year.text = picked.year?.toString() ?? '';
      summary.text = picked.summary;
      if (picked.poster != null) poster = picked.poster;
      error = null;
    });
  }

  Future<void> save() async {
    final en = context.english;
    final y = year.text.trim();
    if (title.text.trim().isEmpty ||
        y.isNotEmpty && !RegExp(r'^[1-9]\d{3}$').hasMatch(y)) {
      setState(() => error = en
          ? 'Enter a title and an optional four-digit year.'
          : '请填写片名，年份可留空或填写四位数字');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.c.saveProfile(
          p, title.text.trim(), int.tryParse(y), summary.text.trim(), poster);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = en ? 'Cannot save local changes' : '本机保存失败';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = context.english;
    return BlocBuilder<CinemaCubit, int>(
        bloc: widget.c,
        builder: (context, _) {
          if (!p.available()) {
            return AlertDialog(
                content: Text(en ? 'Item unavailable' : '影片已不可用'),
                actions: const [CloseButton()]);
          }
          return AlertDialog(
              scrollable: true,
              title: Text(en ? 'Edit on this device' : '编辑本机资料'),
              content: SizedBox(
                  width: 400,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(en
                            ? 'Only for this account on this device. NAS files stay unchanged.'
                            : '仅对本机当前账号生效，不会修改 NAS 文件。'),
                        const SizedBox(height: 12),
                        GlassPanel(
                            child: Row(children: [
                          if (poster != null)
                            ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(poster!,
                                    width: 72,
                                    height: 108,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                        Icons.broken_image_outlined))),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(title.text,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                if (year.text.isNotEmpty) Text(year.text),
                                if (summary.text.isNotEmpty)
                                  Text(summary.text,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis)
                              ]))
                        ])),
                        Wrap(children: [
                          TextButton(
                              onPressed: busy ? null : pick,
                              child: Text(en ? 'Choose poster' : '选择本机海报')),
                          if (CinemaFrames.supported &&
                              widget.extractFrame != null)
                            TextButton(
                                onPressed: busy ? null : captureFrame,
                                child:
                                    Text(en ? 'Capture video frame' : '从视频截帧')),
                          if (widget.onlineKind != null)
                            TextButton(
                                onPressed: busy ? null : matchOnline,
                                child: Text(en ? 'Online match' : '在线匹配')),
                          if (poster != null)
                            TextButton(
                                onPressed: busy
                                    ? null
                                    : () => setState(() => poster = null),
                                child: Text(en ? 'Clear poster' : '清除海报'))
                        ]),
                        for (final (controller, label) in [
                          (title, en ? 'Title' : '片名'),
                          (year, en ? 'Year' : '年份'),
                          (summary, en ? 'Synopsis' : '简介')
                        ])
                          TextField(
                              controller: controller,
                              enabled: !busy,
                              onChanged: (_) => setState(() => error = null),
                              maxLines: controller == summary ? 4 : 1,
                              keyboardType: controller == year
                                  ? TextInputType.number
                                  : null,
                              decoration: InputDecoration(labelText: label)),
                        if (error != null)
                          Text(error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)),
                        TextButton(
                            onPressed: busy
                                ? null
                                : () => setState(() {
                                      title.text = p.originalTitle;
                                      year.text =
                                          p.originalYear?.toString() ?? '';
                                      summary.text = p.originalSummary;
                                      error = null;
                                    }),
                            child: Text(
                                en ? 'Restore original text' : '恢复原始资料（保留海报）'))
                      ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.tr('取消'))),
                FilledButton(
                    onPressed: busy ? null : save,
                    child: Text(context.tr('保存')))
              ]);
        });
  }
}

class _OnlineMatchDialog extends StatefulWidget {
  const _OnlineMatchDialog(
    this.c,
    this.profile,
    this.kind, {
    required this.initialTitle,
    this.initialYear,
  });

  final CinemaCubit c;
  final CinemaProfile profile;
  final OnlineMediaKind kind;
  final String initialTitle;
  final int? initialYear;

  @override
  State<_OnlineMatchDialog> createState() => _OnlineMatchDialogState();
}

class _OnlineMatchDialogState extends State<_OnlineMatchDialog> {
  late OnlineProvider provider = widget.kind == OnlineMediaKind.anime
      ? OnlineProvider.bangumi
      : OnlineProvider.tmdb;
  late final queryController =
      TextEditingController(text: cleanOnlineQuery(widget.initialTitle));
  late final yearController =
      TextEditingController(text: widget.initialYear?.toString() ?? '');
  final tmdbKeyController = TextEditingController();
  bool busy = false, applying = false, searched = false;
  String? error, keyNotice;
  List<OnlineMatch> results = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadKey());
  }

  Future<void> _loadKey() async {
    final saved = await widget.c.loadTmdbKey();
    if (mounted && saved != null && tmdbKeyController.text.isEmpty) {
      setState(() => tmdbKeyController.text = saved);
    }
  }

  @override
  void dispose() {
    queryController.dispose();
    yearController.dispose();
    tmdbKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveKey({bool clear = false}) async {
    final en = context.english;
    try {
      await widget.c.saveTmdbKey(clear ? null : tmdbKeyController.text);
      if (!mounted) return;
      if (clear && provider == OnlineProvider.tmdb) _invalidate();
      setState(() {
        if (clear) tmdbKeyController.clear();
        keyNotice = clear
            ? (en ? 'TMDB key cleared' : '已清除 TMDB 密钥')
            : (en ? 'TMDB key saved securely' : '已安全保存 TMDB 密钥');
        error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => error =
            en ? 'Unable to save key in secure storage' : '无法保存到系统安全存储');
      }
    }
  }

  int _generation = 0;

  void _invalidate({OnlineProvider? source}) {
    if (source == provider) return;
    setState(() {
      _generation++;
      provider = source ?? provider;
      busy = false;
      searched = false;
      results = const [];
      error = null;
      keyNotice = null;
    });
  }

  Future<void> _search() async {
    if (busy || applying) return;
    _invalidate();
    final generation = _generation;
    bool current() => mounted && generation == _generation;
    final en = context.english;
    final rawYear = yearController.text.trim();
    if (rawYear.isNotEmpty && !RegExp(r'^[1-9]\d{3}$').hasMatch(rawYear)) {
      setState(() => error =
          en ? 'Enter a four-digit year or leave empty.' : '请输入四位年份或留空');
      return;
    }
    if (provider == OnlineProvider.tmdb &&
        tmdbKeyController.text.trim().isEmpty) {
      setState(() => error = en
          ? 'Enter a TMDB API Key or Read Access Token first.'
          : '请先填写 TMDB API Key 或 Read Access Token');
      return;
    }
    setState(() {
      busy = true;
    });
    try {
      final matches = await widget.c.onlineMetadata.search(
        provider: provider,
        kind: widget.kind,
        query: queryController.text,
        year: int.tryParse(rawYear),
        tmdbKey: provider == OnlineProvider.tmdb
            ? tmdbKeyController.text.trim()
            : null,
        english: en,
      );
      if (!current()) return;
      setState(() {
        results = matches.where((match) => match.provider == provider).toList();
        searched = true;
      });
    } on ArgumentError {
      if (current()) {
        setState(() =>
            error = en ? 'Enter a valid title to search.' : '请输入有效的片名关键词');
      }
    } catch (_) {
      if (current()) {
        setState(() => error = en
            ? 'Online search failed. Check network or key.'
            : '在线查询失败，请检查网络或密钥');
      }
    } finally {
      if (current()) setState(() => busy = false);
    }
  }

  Future<void> _apply(OnlineMatch match) async {
    if (busy || applying || !results.contains(match)) return;
    setState(() {
      applying = true;
      error = null;
    });
    Uint8List? poster;
    final url = match.posterUrl;
    if (url != null) {
      try {
        final raw = await widget.c.onlineMetadata.downloadPoster(url);
        poster = await _resizePoster(raw);
      } catch (_) {
        // Text metadata can still be applied if poster download fails.
      }
    }
    if (!mounted) return;
    Navigator.pop<_OnlineSelection>(context, (
      title: match.title,
      year: match.year,
      summary: match.summary,
      poster: poster,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final en = context.english;
    return BlocBuilder<CinemaCubit, int>(
      bloc: widget.c,
      builder: (context, _) {
        if (!widget.profile.available()) {
          return AlertDialog(
            content: Text(en ? 'Item unavailable' : '影片已不可用'),
            actions: const [CloseButton()],
          );
        }
        return AlertDialog(
          scrollable: true,
          title: Text(en ? 'Online match' : '在线匹配'),
          content: SizedBox(
            width: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  en
                      ? 'Sends only title, year, and type. No paths or credentials. Sources: TMDB / Bangumi.'
                      : '仅发送片名、年份与类型，不上传路径或账号信息。数据来源：TMDB / Bangumi。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      showCheckmark: false,
                      label: const Text('TMDB'),
                      selected: provider == OnlineProvider.tmdb,
                      onSelected: applying
                          ? null
                          : (_) => _invalidate(source: OnlineProvider.tmdb),
                    ),
                    ChoiceChip(
                      showCheckmark: false,
                      label: const Text('Bangumi'),
                      selected: provider == OnlineProvider.bangumi,
                      onSelected: applying
                          ? null
                          : (_) => _invalidate(source: OnlineProvider.bangumi),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: queryController,
                  enabled: !busy && !applying,
                  onChanged: (_) => _invalidate(),
                  decoration: InputDecoration(
                    labelText: en ? 'Search title' : '搜索片名',
                  ),
                ),
                TextField(
                  controller: yearController,
                  enabled: !busy && !applying,
                  onChanged: (_) => _invalidate(),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: en ? 'Year (optional)' : '年份（可选）',
                  ),
                ),
                if (provider == OnlineProvider.tmdb) ...[
                  TextField(
                    controller: tmdbKeyController,
                    enabled: !busy && !applying,
                    onChanged: (_) => _invalidate(),
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: en
                          ? 'TMDB API Key / Bearer Token'
                          : 'TMDB API Key / 访问令牌',
                    ),
                  ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: busy || applying ? null : () => _saveKey(),
                        child: Text(en ? 'Save key' : '保存密钥'),
                      ),
                      TextButton(
                        onPressed: busy || applying
                            ? null
                            : () => _saveKey(clear: true),
                        child: Text(en ? 'Clear key' : '清除密钥'),
                      ),
                    ],
                  ),
                  if (keyNotice != null)
                    Text(keyNotice!,
                        style: Theme.of(context).textTheme.bodySmall),
                ],
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: busy || applying ? null : _search,
                  child: Text(en ? 'Search candidates' : '搜索候选'),
                ),
                if (busy || applying)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                if (searched && !busy && results.isEmpty && error == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(en ? 'No matching results' : '未找到匹配结果'),
                  ),
                for (final match in results)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(match.title),
                    subtitle: Text(
                      [
                        if (match.year != null) '${match.year}',
                        if (match.originalTitle != null) match.originalTitle!,
                        if (match.summary.isNotEmpty) match.summary,
                      ].join(' · '),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: TextButton(
                      onPressed: busy || applying ? null : () => _apply(match),
                      child: Text(en ? 'Apply to preview' : '应用到预览'),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: applying ? null : () => Navigator.pop(context),
              child: Text(context.tr('取消')),
            ),
          ],
        );
      },
    );
  }
}
