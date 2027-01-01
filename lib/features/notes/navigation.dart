part of 'notes_page.dart';

extension _Navigation on _HomeState {
  String label(NoteFilter filter, NotesState s) {
    final t = context.t;
    return switch (filter.section) {
      NoteSection.all => t('全部便签', 'All notes'),
      NoteSection.todos => t('待办', 'Tasks'),
      NoteSection.favorites => t('收藏夹', 'Favorites'),
      NoteSection.shared => t('共享便签', 'Shared notes'),
      NoteSection.trash => t('回收站', 'Trash'),
      NoteSection.untagged => t('无标签', 'Untagged'),
      NoteSection.tag => '#${filter.value}',
      NoteSection.search => t('搜索结果', 'Results'),
      NoteSection.book || NoteSection.smart => [...s.books, ...s.smart]
              .where((b) => b.id == filter.value)
              .map(context.bookName)
              .firstOrNull ??
          t('记事本', 'Notebook')
    };
  }

  Widget drawer(NotesState s) {
    final t = context.t;
    final theme = Theme.of(context);
    final dark = isNight(context);
    final accent = dark ? const Color(0xff8fc7ff) : const Color(0xff005fcc);
    final muted = theme.colorScheme.onSurfaceVariant;
    const inset = EdgeInsets.symmetric(horizontal: 10);

    Widget heading(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 22, 10, 6),
        child: Semantics(
            header: true,
            child: Text(title,
                style: theme.textTheme.labelMedium?.copyWith(
                    color: muted, fontSize: 13, fontWeight: FontWeight.w600))));

    Widget group(IconData icon, String title, List<Widget> children) =>
        ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: inset,
            childrenPadding: const EdgeInsets.only(left: 20),
            minTileHeight: 48,
            iconColor: muted,
            collapsedIconColor: muted,
            textColor: theme.colorScheme.onSurface,
            leading: Icon(icon, size: 20),
            title: Text(title),
            children: children);

    Widget row(IconData icon, NoteSection section,
        {String id = '', Notebook? book, int? count}) {
      final filter =
          NoteFilter(section, book?.id ?? id, book?.archive ?? false);
      final selected =
          s.filter.section == section && s.filter.value == filter.value;
      return Builder(
          builder: (d) => ListTile(
              selected: selected,
              selectedColor: accent,
              selectedTileColor: accent.withValues(alpha: dark ? .16 : .10),
              shape: const StadiumBorder(),
              leading: Icon(icon, size: 20),
              title: Text(label(filter, s),
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.normal)),
              trailing: count == null ? null : Text('$count'),
              onTap: () {
                Navigator.pop(d);
                show(filter);
              },
              onLongPress: book == null
                  ? null
                  : () {
                      Navigator.pop(d);
                      manage(book, section == NoteSection.smart);
                    }));
    }

    final stacks =
        s.books.map((b) => b.stack).where((v) => v.isNotEmpty).toSet();
    Widget bookRow(Notebook b) => row(
        b.archive ? Icons.archive_outlined : Icons.book_outlined,
        NoteSection.book,
        book: b);
    return Drawer(
        width: math.min(400, MediaQuery.sizeOf(context).width * .83),
        backgroundColor: GlassLayout.background(dark),
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(right: Radius.circular(32)),
            side: BorderSide(color: Colors.white24)),
        child: SafeArea(
            child: ListTileTheme(
                data: theme.listTileTheme.copyWith(
                    minTileHeight: 48,
                    minLeadingWidth: 20,
                    horizontalTitleGap: 12,
                    minVerticalPadding: 8,
                    contentPadding: inset,
                    iconColor: muted,
                    titleTextStyle:
                        theme.textTheme.bodyLarge?.copyWith(fontSize: 16)),
                child: SingleChildScrollView(
                    padding: GlassLayout.inset,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(t('便签', 'Notes'),
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold))),
                            Builder(
                                builder: (d) => ClipOval(
                                    child: _lens(
                                        d,
                                        SizedBox.square(
                                            dimension: 48,
                                            child: _button(t('更多', 'More'),
                                                Icons.more_horiz, () {
                                              Navigator.pop(d);
                                              menu();
                                            })))))
                          ]),
                          const SizedBox(height: 18),
                          row(Icons.notes, NoteSection.all, count: s.count),
                          row(Icons.star_border, NoteSection.favorites),
                          row(Icons.check_box_outlined, NoteSection.todos,
                              count: s.synced == null
                                  ? null
                                  : s.todos.where((e) => !e.done).length),
                          row(Icons.people_outline, NoteSection.shared),
                          heading(t('记事本', 'Notebooks')),
                          for (final b in s.books.where((b) => b.stack.isEmpty))
                            bookRow(b),
                          for (final stack in stacks)
                            group(Icons.library_books_outlined, stack, [
                              for (final b
                                  in s.books.where((b) => b.stack == stack))
                                bookRow(b)
                            ]),
                          heading(t('整理', 'Organize')),
                          group(Icons.local_offer_outlined, t('标签', 'Tags'), [
                            row(Icons.label_off_outlined, NoteSection.untagged),
                            for (final tag
                                in s.tags.values.expand((x) => x).toSet())
                              row(Icons.label_outline, NoteSection.tag, id: tag)
                          ]),
                          group(Icons.auto_awesome_outlined,
                              t('智能记事本', 'Smart notebooks'), [
                            for (final b in s.smart)
                              row(Icons.auto_awesome_outlined,
                                  NoteSection.smart,
                                  book: b),
                            Builder(
                                builder: (d) => ListTile(
                                    leading: const Icon(Icons.add, size: 20),
                                    title: Text(
                                        t('新建智能记事本', 'New smart notebook')),
                                    onTap: () {
                                      Navigator.pop(d);
                                      newBook(true);
                                    }))
                          ]),
                          row(Icons.delete_outline, NoteSection.trash,
                              count: (s.trash ?? 0) > 0 ? s.trash : null),
                          const SizedBox(height: 32),
                          Builder(
                              builder: (d) => ListTile(
                                  leading:
                                      const Icon(Icons.arrow_back, size: 20),
                                  title: Text(t('返回 NAS', 'Back to NAS')),
                                  onTap: () {
                                    Navigator.pop(d);
                                    widget.exit();
                                  })),
                          if (s.synced != null)
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(10, 10, 10, 16),
                                child: Text(
                                    '${t('上次同步', 'Last sync')} ${_date(context, s.synced)} ${TimeOfDay.fromDateTime(s.synced!).format(context)}',
                                    style: theme.textTheme.bodySmall
                                        ?.copyWith(color: muted)))
                        ])))));
  }

  Future<void> menu() async {
    final t = context.t;
    final options = [...c.state.books, ...c.state.smart];
    final i = await context.choose({
      0: t('立即同步', 'Sync now'),
      1: t('偏好设置', 'Preferences'),
      2: t('新建', 'Create'),
      if (options.isNotEmpty) 3: t('管理记事本', 'Manage notebooks')
    });
    if (!mounted) return;
    switch (i) {
      case 0:
        await c.sync();
      case 1:
        await preferences();
      case 2:
        await createMenu();
      case 3:
        final b = await context
            .choose({for (final b in options) b: context.bookName(b)});
        if (b != null && mounted) await manage(b, c.state.smart.contains(b));
    }
  }

  Future<void> manage(Notebook b, bool smart) async {
    final t = context.t;
    final choice = await context.choose({
      if (!smart && b.writable) ...{
        0: t('重命名', 'Rename'),
        1: t('设置书架（留空移出）', 'Shelf (clear to remove)')
      },
      if (!b.preset) 2: t('删除记事本', 'Delete notebook'),
      3: context.cancel
    });
    if (!mounted || choice == null || choice == 3) return;
    if (choice == 2) {
      if (!await context.confirm(
              '${t('删除记事本', 'Delete notebook')} ${context.bookName(b)}?',
              danger: true,
              detail: b.archive
                  ? t('将同时删除归档内容', 'Archived contents will also be deleted')
                  : null) ||
          !mounted) {
        return;
      }
      await context.run(() async {
        if (smart) {
          await c.repo.smartDelete(b.id);
        } else {
          await c.repo.deleteBook(b);
        }
        await c.sync(target: const NoteFilter());
      }, sync: false);
      return;
    }
    final value = await context.ask(
        choice == 0 ? t('名称', 'Name') : t('书架', 'Shelf'),
        initial: choice == 0 ? b.title : b.stack,
        empty: choice == 1);
    if (value != null && mounted) {
      await context.run(() => c.repo.book(
          id: b.id,
          title: choice == 0 ? value : null,
          stack: choice == 1 ? value : null));
    }
  }

  Future<void> newBook(bool smart) async {
    final title = await context.ask(context.t('记事本名称', 'Notebook name'));
    if (title == null || !mounted) return;
    final keyword = smart ? await context.ask(context.t('关键字', 'Keyword')) : '';
    if (keyword != null && mounted) {
      await context.run(() => smart
          ? c.repo.smartCreate(title, keyword)
          : c.repo.book(title: title));
    }
  }

  Future<void> createMenu() async {
    final t = context.t;
    final labels = [
      t('新建空白便签', 'Blank note'),
      t('从图片新建', 'From image'),
      t('从文件新建', 'From file'),
      t('新建待办', 'New task'),
      t('新建记事本', 'New notebook'),
      t('新建智能记事本', 'New smart notebook')
    ];
    const icons = [
      Icons.edit_note,
      Icons.image_outlined,
      Icons.attach_file,
      Icons.check_box_outlined,
      Icons.book_outlined,
      Icons.auto_awesome_outlined
    ];
    final i = await context.sheet<int>((d) => Column(children: [
          for (final (i, label) in labels.indexed)
            ListTile(
                leading: GlassGlyph(icons[i],
                    Colors.primaries[(i + 4) % Colors.primaries.length]),
                title: Text(label),
                onTap: () => Navigator.pop(d, i))
        ]));
    if (!mounted || i == null) return;
    if (i == 0) {
      await open();
    } else if (i <= 2) {
      final file = await _pick(context, i == 1);
      if (file != null && mounted) await open(file: file);
    } else if (i == 3) {
      final title = await context.ask(labels[i]);
      if (title != null && mounted) {
        await context.run(() => c.repo.todoCreate(title));
      }
    } else {
      await newBook(i == 5);
    }
  }

  Future<void> preferences() async {
    int size = font;
    bool view = defaultCompact;
    final books = c.state.books.where((b) => b.writable);
    String book = books.any((b) => b.id == defaultBook) ? defaultBook : '';
    final t = context.t;
    final save = await context.sheet<bool>((d) => StatefulBuilder(
        builder: (d, set) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(t('阅读字体大小', 'Reading size')),
              GlassSegments<int>(
                  groupValue: size,
                  children: {
                    0: Text(t('小', 'Small')),
                    1: Text(t('标准', 'Normal')),
                    2: Text(t('大', 'Large'))
                  },
                  onValueChanged: (i) => set(() => size = i ?? size)),
              DropdownButtonFormField<String>(
                  initialValue: book,
                  decoration: InputDecoration(
                      labelText: t('默认新建记事本', 'Default notebook')),
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(
                        value: '', child: Text(t('系统默认', 'System default'))),
                    for (final b in books)
                      DropdownMenuItem(
                          value: b.id, child: Text(context.bookName(b)))
                  ],
                  onChanged: (v) => book = v ?? ''),
              SwitchListTile(
                  title: Text(t('默认紧凑视图', 'Compact by default')),
                  value: view,
                  onChanged: (v) => set(() => view = v)),
              FilledButton(
                  onPressed: () => Navigator.pop(d, true),
                  child: Text(context.ok))
            ])));
    if (save != true || !mounted) return;
    final scope = widget.scope;
    await context.run(() async {
      final p = await SharedPreferences.getInstance();
      await Future.wait([
        p.setInt('$scope.font', size),
        p.setBool('$scope.compact', view),
        p.setString('$scope.book', book)
      ]);
      change(() {
        font = size;
        defaultBook = book;
        compact = defaultCompact = view;
      });
    }, sync: false);
  }

  Future<void> settings() async {
    final t = context.t;
    bool view = compact, desc = c.descending;
    String sort = c.sort;
    DateTimeRange? dates = range;
    final result = await context.sheet<int>((d) => StatefulBuilder(
        builder: (d, set) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(t('选择笔记', 'Select notes')),
                  onTap: () => Navigator.pop(d, 1)),
              GlassSegments<bool>(
                  groupValue: view,
                  children: {
                    false: Text(t('默认视图', 'Default')),
                    true: Text(t('紧凑视图', 'Compact'))
                  },
                  onValueChanged: (v) => set(() => view = v ?? view)),
              Card(
                  child: Column(children: [
                for (final item in {
                  'mtime': t('更新时间', 'Modified'),
                  'ctime': t('创建时间（已加载）', 'Created (loaded)'),
                  'title': t('标题', 'Title')
                }.entries)
                  ListTile(
                      title: Text(item.value),
                      selected: sort == item.key,
                      trailing:
                          sort == item.key ? const Icon(Icons.check) : null,
                      onTap: () => set(() => sort = item.key)),
                SwitchListTile(
                    title: Text(
                        desc ? t('降序', 'Descending') : t('升序', 'Ascending')),
                    value: desc,
                    onChanged: (v) => set(() => desc = v))
              ])),
              ListTile(
                  title: Text(t('日期范围（已加载）', 'Dates (loaded)')),
                  subtitle: dates == null
                      ? null
                      : Text(
                          '${_date(d, dates!.start)} – ${_date(d, dates!.end)}'),
                  trailing: dates == null
                      ? null
                      : _button(context.cancel, Icons.close,
                          () => set(() => dates = null)),
                  onTap: () async {
                    final range = await showDateRangePicker(
                        context: d,
                        useRootNavigator: false,
                        firstDate: DateTime(1970),
                        lastDate: DateTime(2100),
                        initialDateRange: dates);
                    if (range != null && d.mounted) set(() => dates = range);
                  }),
              TextButton(
                  onPressed: () => set(() {
                        sort = 'mtime';
                        desc = true;
                        view = defaultCompact;
                        dates = null;
                      }),
                  child: Text(t('恢复默认', 'Reset'))),
              FilledButton(
                  onPressed: () => Navigator.pop(d, 2), child: Text(context.ok))
            ])));
    if (!mounted || result == null) return;
    if (result == 1) {
      change(() => selecting = true);
      return;
    }
    change(() {
      compact = view;
      range = dates;
      c.sort = sort;
      c.descending = desc;
    });
    await c.load(c.state.filter);
  }
}
