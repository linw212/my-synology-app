part of 'notes_page.dart';

class _Reader extends StatefulWidget {
  const _Reader(
      {this.note,
      required this.book,
      required this.font,
      this.file,
      this.smart,
      this.version});
  final Note? note;
  final String book;
  final int font;
  final PendingFile? file;
  final String? smart, version;
  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> {
  final title = TextEditingController(), body = TextEditingController();
  final undo = UndoHistoryController();
  final focus = FocusNode();
  final pending = <PendingFile>[];
  final removed = <String>{};
  final uploadedImages = <String>{};
  late final NotesCubit c = context.station;
  Note? note;
  late String book;
  List<String> tags = [];
  String initial = '', initialTitle = '';
  List<String> originalTags = [];
  bool editing = false, busy = false, search = false;
  Object? error;
  String find = '';
  int hit = 0;
  final anchor = GlobalKey();
  String? createdId;
  Note? copySource;
  bool get snapshot => widget.version != null;
  bool get dirty =>
      body.text != initial ||
      title.text != initialTitle ||
      book != (note?.parent ?? widget.book) ||
      jsonEncode(tags) != jsonEncode(originalTags) ||
      copySource != null ||
      uploadedImages.isNotEmpty ||
      pending.isNotEmpty ||
      removed.isNotEmpty;
  @override
  void initState() {
    super.initState();
    book = widget.book;
    if (widget.note == null) {
      editing = true;
      if (widget.file != null) pending.add(widget.file!);
    } else {
      load();
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    undo.dispose();
    focus.dispose();
    super.dispose();
  }

  void bind(Note n) {
    note = n;
    createdId = null;
    copySource = null;
    initialTitle = title.text = n.title;
    initial = body.text = noteSource(n.html);
    book = n.parent;
    tags = originalTags =
        List.of(n.hasTags || snapshot ? n.tags : c.state.tags[n.id] ?? []);
    pending.clear();
    uploadedImages.clear();
    removed.clear();
    error = null;
    editing = false;
    search = false;
    find = '';
  }

  Future<void> load() async {
    final id = note?.id ?? widget.note?.id ?? createdId;
    if (id == null) return;
    try {
      final data =
          await c.repo.get(id, smart: widget.smart, version: widget.version);
      if (snapshot && data.version != widget.version) {
        throw const FormatException();
      }
      if (mounted && c.active) setState(() => bind(data));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> edit() async {
    if (complexHtml(note!.html) &&
        !await context.confirm(
            context.t(
                '轻量编辑可能简化网页端排版', 'Light editing may simplify web formatting'),
            detail: context.t('修改正文将转换为轻量格式，未修改的正文会保留原样。',
                'Editing the body converts its formatting. Unchanged content is preserved.'))) {
      return;
    }
    if (mounted) {
      setState(() {
        editing = true;
        search = false;
        find = '';
      });
    }
  }

  Future<void> cancel() async {
    if (busy) return;
    if (dirty &&
        !await context.confirm(
            context.t('放弃未保存的修改？', 'Discard unsaved changes?'),
            danger: true)) {
      return;
    }
    if (!mounted) return;
    if (note == null) {
      Navigator.pop(context);
    } else {
      setState(() => bind(note!));
    }
  }

  Future<void> conflict() async {
    final t = context.t;
    final choice = await context.choose({
      0: t('另存为新便签', 'Save as new note'),
      1: t('重新加载（放弃修改）', 'Reload and discard changes'),
      2: context.cancel
    });
    if (!mounted) return;
    if (choice == 1) {
      await load();
    } else if (choice == 0) {
      if (note!.files.isNotEmpty &&
          !await context.confirm(t('另存时不复制原附件和内嵌图片，继续？',
              'Save without the original attachments and inline images?'))) {
        return;
      }
      if (mounted && c.active) await save(copy: true);
    }
  }

  Future<void> save({bool copy = false}) async {
    if (busy) return;
    setState(() => busy = true);
    bool changed = false, stale = false;
    try {
      if (copy) {
        copySource ??= note;
        uploadedImages.clear();
        createdId = null;
      }
      final source = copySource;
      var base =
          copy || createdId != null || identical(source, note) ? null : note;
      if (base == null) {
        createdId ??= await c.repo.create(title.text, book);
        changed = true;
        base = await c.repo.get(createdId!);
        if (!mounted || !c.active) return;
        note = base;
        createdId = null;
      } else {
        final current = await c.repo.get(base.id, smart: widget.smart);
        if (current.version != base.version) {
          stale = true;
          return;
        }
      }
      if (!mounted || !c.active) return;
      final id = base.id;
      final changedBody = body.text != initial;
      String? html = changedBody ? noteHtml(body.text) : null;
      if (!changedBody && (source != null || removed.isNotEmpty)) {
        final original = source ?? base;
        final cleaned = withoutNoteImages(original.html, {
          for (final f in original.files)
            if (f.image &&
                f.ref.isNotEmpty &&
                (source != null || removed.contains(f.key)))
              f.ref
        });
        if (source != null || cleaned != original.html) html = cleaned;
      }
      if (changedBody && source == null) {
        for (final file in base.files.where(
            (f) => f.image && !removed.contains(f.key) && f.ref.isNotEmpty)) {
          html = '$html${_imageTag(file.ref)}';
        }
      }
      if (title.text != base.title ||
          html != null ||
          book != base.parent ||
          jsonEncode(tags) != jsonEncode(originalTags) ||
          removed.isNotEmpty) {
        await c.repo.save(base,
            title: title.text != base.title ? title.text : null,
            html: html,
            parent: book != base.parent ? book : null,
            tags: source != null || jsonEncode(tags) != jsonEncode(originalTags)
                ? tags
                : null,
            remove: source != null ? const [] : removed);
        changed = true;
        copySource = null;
        removed.clear();
        base = await c.repo.get(id);
        note = base;
        initial = body.text;
        initialTitle = title.text;
        originalTags = List.of(tags);
      }
      if (pending.isNotEmpty) {
        final files = List.of(pending);
        await c.repo.upload(base, files);
        changed = true;
        uploadedImages.addAll(files.map((f) => f.ref).whereType<String>());
        pending.clear();
        base = await c.repo.get(id);
        note = base;
      }
      if (uploadedImages.isNotEmpty) {
        final embedded = noteRuns(base.html).map((r) => r.image).toSet();
        final images = base.files
            .where((f) =>
                f.image &&
                uploadedImages.contains(f.ref) &&
                !embedded.contains(f.ref))
            .map((f) => _imageTag(f.ref))
            .join();
        if (images.isNotEmpty) {
          await c.repo.save(base, html: base.html + images);
          changed = true;
          base = await c.repo.get(id);
        }
      }
      if (mounted && c.active) setState(() => bind(base!));
    } catch (e) {
      if (mounted && c.active) {
        final old = note;
        if (old != null && e is StationError) {
          try {
            stale = (await c.repo.get(old.id)).version != old.version;
          } catch (_) {/* Keep the original request failure. */}
        }
        if (mounted && !stale) {
          context.message(
              '${context.problem(e)} · ${context.t('草稿已保留，请核实后重试', 'Draft retained. Check before retrying.')}');
        }
      }
    } finally {
      if (changed && c.active) await c.sync();
      if (mounted) setState(() => busy = false);
      if (stale && mounted && c.active) await conflict();
    }
  }

  String _imageTag(String ref) =>
      '<img class="syno-notestation-image-object" ref="${const HtmlEscape().convert(ref)}" adjust="true" border="0" />';
  Future<void> addFile(bool image) async {
    final file = await _pick(context, image);
    if (mounted && file != null) setState(() => pending.add(file));
  }

  void mark(String prefix, [String suffix = '']) {
    final range = body.selection;
    final value = body.text;
    final start = range.isValid ? range.start : value.length,
        end = range.isValid ? range.end : value.length;
    final at = suffix.isNotEmpty || start == 0
        ? start
        : value.lastIndexOf('\n', start - 1) + 1;
    body.value = TextEditingValue(
        text: value.replaceRange(
            at, end, '$prefix${value.substring(at, end)}$suffix'),
        selection: TextSelection.collapsed(offset: end + prefix.length));
    focus.requestFocus();
  }

  Widget tools() {
    final t = context.t;
    return _lens(
        context,
        _strip([
          _button(t('标题', 'Heading'), Icons.title, () => mark('# ')),
          _button(t('粗体', 'Bold'), Icons.format_bold, () => mark('**', '**')),
          _button(t('无序列表', 'Bullets'), Icons.format_list_bulleted,
              () => mark('- ')),
          _button(t('有序列表', 'Numbered list'), Icons.format_list_numbered,
              () => mark('1. ')),
          _button(t('复选框', 'Checklist'), Icons.check_box_outlined,
              () => mark('☐ ')),
          _button(t('图片', 'Image'), Icons.image_outlined, () => addFile(true)),
          _button(t('附件', 'Attach'), Icons.attach_file, () => addFile(false))
        ]));
  }

  Future<void> more() async {
    final t = context.t;
    final n = note!;
    final action = await context.choose({
      0: t('版本历史', 'Version history'),
      1: t('共享状态', 'Sharing'),
      if (n.editable) 2: t('移入回收站', 'Move to trash')
    });
    if (!mounted || action == null) return;
    if (action == 0) {
      await context.run(() async {
        final versions = await c.repo.history(n.id);
        if (!mounted) return;
        if (versions.isEmpty) {
          context.message(t('暂无历史版本', 'No versions'));
          return;
        }
        final version = await context.choose({
          for (final v in versions)
            v.version:
                '${_date(context, v.date)} ${v.date == null ? '' : TimeOfDay.fromDateTime(v.date!).format(context)} · ${v.author}'
        });
        if (version != null && mounted) {
          await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => _Reader(
                      note: n,
                      book: book,
                      font: widget.font,
                      smart: widget.smart,
                      version: version)));
        }
      }, sync: false);
    } else if (action == 1) {
      await context.run(() async {
        final mode = await c.repo.shareMode(n.id);
        if (mounted) {
          context.message(
              '${t('共享模式', 'Mode')} $mode · ${t('公开状态尚未确认', 'Public access unconfirmed')}');
        }
      }, sync: false);
    } else if (await context.run(() => c.repo.bulk(NoteAction.trash, [n.id])) &&
        mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> linked() async {
    await context.sheet((d) => SizedBox(
        height: MediaQuery.sizeOf(d).height * .55,
        child: _Todos(note: note!.id)));
  }

  Widget bar(NotesState s) {
    final t = context.t;
    final n = note;
    final star = s.stars.contains(n?.id);
    final count = s.todos.where((v) => v.note == n?.id && !v.done).length;
    return Row(children: [
      _lens(
          context,
          editing
              ? _button(context.cancel, Icons.close, cancel)
              : _button(t('返回', 'Back'), Icons.arrow_back,
                  () => Navigator.pop(context))),
      const Spacer(),
      if (editing)
        Flexible(
            flex: 6,
            child: _lens(
                context,
                ListenableBuilder(
                    listenable: undo,
                    builder: (context, _) => _strip([
                          _button(t('保存', 'Save'), Icons.check, save),
                          _button(t('撤销', 'Undo'), Icons.undo,
                              undo.value.canUndo ? undo.undo : null),
                          _button(t('重做', 'Redo'), Icons.redo,
                              undo.value.canRedo ? undo.redo : null)
                        ]))))
      else if (snapshot)
        Expanded(flex: 6, child: Text(t('历史版本 · 只读', 'Version · Read only')))
      else if (n != null && !n.locked)
        Flexible(
            flex: 12,
            child: _lens(
                context,
                _strip([
                  if (!n.recycled)
                    _button(
                        star ? t('取消收藏', 'Unfavorite') : t('收藏', 'Favorite'),
                        star ? Icons.star : Icons.star_border,
                        () => context.run(() => c.repo.bulk(
                            star ? NoteAction.unstar : NoteAction.star,
                            [n.id]))),
                  Badge.count(
                      count: count,
                      isLabelVisible: count > 0,
                      child: _button(t('关联待办', 'Linked tasks'),
                          Icons.check_box_outlined, linked)),
                  _button(
                      t('页内查找', 'Find'),
                      Icons.search,
                      () => setState(() {
                            search = !search;
                            find = '';
                          })),
                  if (n.editable)
                    _button(t('编辑', 'Edit'), Icons.edit_outlined, edit),
                  _button(t('更多', 'More'), Icons.more_horiz, more)
                ])))
    ]);
  }

  Widget chips(NotesState s) {
    final b = s.books.where((b) => b.id == book).firstOrNull;
    final bookLabel = b == null
        ? null
        : Text(
            [if (b.stack.isNotEmpty) b.stack, context.bookName(b)].join(' / '));
    final t = context.t;
    return Wrap(spacing: 6, children: [
      if (!snapshot && (editing || note?.editable == true))
        _button(t('添加标签', 'Add tag'), Icons.add, () async {
          if (!editing) await edit();
          if (!editing || !mounted) return;
          final tag = await context.ask(t('标签', 'Tag'));
          if (mounted && tag != null) {
            setState(() => tags = {...tags, tag}.toList());
          }
        }),
      if (bookLabel != null)
        if (editing)
          ActionChip(
              label: bookLabel,
              onPressed: () async {
                final id = await context.pickBook();
                if (mounted && id != null) setState(() => book = id);
              })
        else
          Chip(label: bookLabel),
      for (final tag in tags)
        Chip(
            label: Text('#$tag'),
            onDeleted: editing
                ? () =>
                    setState(() => tags = tags.where((v) => v != tag).toList())
                : null)
    ]);
  }

  void jump(String value, int index) {
    setState(() {
      find = value;
      hit = index;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = anchor.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target,
            alignment: .35, duration: glassMotion(target));
      }
    });
  }

  Widget reading(Note n) {
    final parts = <Widget>[];
    final spans = <InlineSpan>[];
    int matches = 0;
    final regex =
        find.isEmpty ? null : RegExp(RegExp.escape(find), caseSensitive: false);
    void flush() {
      if (spans.isEmpty) return;
      parts.add(Text.rich(TextSpan(children: List.of(spans)),
          style: TextStyle(
              fontSize: [15.0, 18.0, 22.0][widget.font], height: 1.66)));
      spans.clear();
    }

    for (final r in noteRuns(n.html)) {
      if (r.image != null) {
        final file =
            n.files.where((f) => f.ref == r.image && f.image).firstOrNull;
        if (file != null) {
          flush();
          parts.add(_Photo(n, file.key,
              smart: widget.smart,
              key: ValueKey((n.version, file.key, parts.length))));
        }
        continue;
      }
      final style = TextStyle(
          fontWeight: r.bold || r.heading ? FontWeight.bold : null,
          fontSize: r.heading ? 24 : null);
      int start = 0;
      if (regex != null) {
        for (final m in regex.allMatches(r.value)) {
          spans.add(
              TextSpan(text: r.value.substring(start, m.start), style: style));
          final current = matches++ == hit;
          if (current) {
            spans.add(WidgetSpan(child: SizedBox.shrink(key: anchor)));
          }
          spans.add(TextSpan(
              text: m[0],
              style: style.copyWith(
                  color: Colors.black,
                  backgroundColor: current ? Colors.orange : Colors.yellow)));
          start = m.end;
        }
      }
      spans.add(TextSpan(text: r.value.substring(start), style: style));
    }
    flush();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (search)
        Row(children: [
          Expanded(
              child: TextField(
                  autofocus: true,
                  onChanged: (s) => jump(s, 0),
                  decoration:
                      InputDecoration(hintText: context.t('页内查找', 'Find')))),
          Text('${matches == 0 ? 0 : hit + 1}/$matches'),
          _button(context.t('上一个', 'Previous'), Icons.keyboard_arrow_up,
              matches == 0 ? null : () => jump(find, (hit - 1) % matches)),
          _button(context.t('下一个', 'Next'), Icons.keyboard_arrow_down,
              matches == 0 ? null : () => jump(find, (hit + 1) % matches))
        ]),
      Text(n.title, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 16),
      ...parts
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NotesCubit>().state;
    final n = note;
    final t = context.t;
    return PopScope(
        canPop: !editing && !busy,
        onPopInvokedWithResult: (did, _) {
          if (!did && editing) cancel();
        },
        child: Scaffold(
            backgroundColor: GlassLayout.background(isNight(context)),
            resizeToAvoidBottomInset: true,
            body: SafeArea(
                child: AbsorbPointer(
                    absorbing: busy,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Column(children: [
                          bar(state),
                          if (busy) const LinearProgressIndicator(),
                          if (error != null)
                            TextButton(
                                onPressed: load,
                                child: Text(
                                    '${context.problem(error)} · ${context.retry}')),
                          if (n?.locked == true)
                            Text(t('加密便签', 'Encrypted note'))
                          else if (!editing && n == null && error == null)
                            const LinearProgressIndicator()
                          else if (n != null || editing)
                            Expanded(
                                child: SingleChildScrollView(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                  chips(state),
                                  if (editing) ...[
                                    TextField(
                                        controller: title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall,
                                        decoration: InputDecoration(
                                            hintText: t('标题', 'Title'),
                                            border: InputBorder.none)),
                                    TextField(
                                        key: const Key('note-body'),
                                        focusNode: focus,
                                        controller: body,
                                        undoController: undo,
                                        minLines: 6,
                                        maxLines: null,
                                        style: const TextStyle(height: 1.66),
                                        decoration: InputDecoration(
                                            hintText:
                                                t('开始记录…', 'Write a note…'),
                                            border: InputBorder.none))
                                  ] else
                                    reading(n!),
                                  for (final file in n?.files ?? <NoteFile>[])
                                    if (!removed.contains(file.key)) ...[
                                      if (!editing &&
                                          file.image &&
                                          (file.ref.isEmpty ||
                                              !n!.html.contains(file.ref)))
                                        _Photo(n!, file.key,
                                            smart: widget.smart,
                                            key: ValueKey(
                                                (n.version, file.key))),
                                      _Attachment(n!, file, widget.smart,
                                          remove: editing
                                              ? () => setState(
                                                  () => removed.add(file.key))
                                              : null)
                                    ],
                                  for (final file in pending)
                                    ListTile(
                                        title: Text(file.name),
                                        trailing: _button(
                                            context.cancel,
                                            Icons.close,
                                            () => setState(
                                                () => pending.remove(file))))
                                ]))),
                          if (editing) tools()
                        ]))))));
  }
}
