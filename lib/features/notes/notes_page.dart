import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/l10n.dart';
import '../../core/api/synology_api.dart';
import '../../core/auth/bloc/auth_bloc.dart';
import '../../core/auth/repositories/auth_repository.dart';
import '../../core/notes/notes_cubit.dart';
import '../../shared/widgets/glass.dart';
import '../../shared/widgets/glass_lens.dart';
part 'navigation.dart';
part 'reader.dart';
part 'todos.dart';
part 'attachments.dart';

extension _Words on BuildContext {
  String t(String zh, String en) => english ? en : zh;
  NotesCubit get station => read<NotesCubit>();
  String bookName(Notebook b) =>
      b.title.isEmpty ? t('我的记事本', 'My notebook') : b.title;
  String get cancel => t('取消', 'Cancel');
  String get ok => t('确定', 'OK');
  String get retry => t('重试', 'Retry');
  void message(String s) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  String problem(Object? e) => switch (e) {
        StationError(code: 102) =>
          t('未安装 Note Station', 'Note Station is not installed'),
        StationError(code: 104) => t('接口版本不兼容', 'Unsupported API version'),
        StationError(code: 105 || 401 || 403) => t('无访问权限', 'Access denied'),
        StationError(code: -1) =>
          t('网络连接失败，请检查连接', 'Check your network connection'),
        StationError(:final code) => t('操作失败（$code）', 'Request failed ($code)'),
        _ => t('无法读取数据', 'Could not read data')
      };
  Future<bool> run(Future<void> Function() task, {bool sync = true}) async {
    final c = station;
    try {
      await task();
      if (sync && c.active) await c.sync();
      return c.active && mounted;
    } catch (e) {
      if (mounted && c.active) message(problem(e));
      return false;
    }
  }

  Future<bool> confirm(String title,
          {String? detail, bool danger = false}) async =>
      await showDialog<bool>(
          context: this,
          useRootNavigator: false,
          builder: (c) => AlertDialog(
                  title: Text(title),
                  content: detail == null ? null : Text(detail),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c), child: Text(cancel)),
                    FilledButton(
                        style: danger
                            ? FilledButton.styleFrom(
                                backgroundColor: Theme.of(c).colorScheme.error)
                            : null,
                        onPressed: () => Navigator.pop(c, true),
                        child: Text(ok))
                  ])) ??
      false;
  Future<String?> ask(String title, {String initial = '', bool empty = false}) {
    String value = initial;
    return showDialog<String>(
        context: this,
        useRootNavigator: false,
        builder: (c) => StatefulBuilder(
            builder: (c, set) => AlertDialog(
                    title: Text(title),
                    content: TextFormField(
                        initialValue: initial,
                        autofocus: true,
                        onChanged: (s) => set(() => value = s)),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: Text(cancel)),
                      FilledButton(
                          onPressed: empty || value.trim().isNotEmpty
                              ? () => Navigator.pop(c, value.trim())
                              : null,
                          child: Text(ok))
                    ])));
  }

  Future<T?> sheet<T>(WidgetBuilder builder) => showModalBottomSheet<T>(
      context: this,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (c) => SafeArea(
          child: Padding(
              padding:
                  EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
              child: SingleChildScrollView(
                  padding: GlassLayout.page, child: builder(c)))));
  Future<T?> choose<T>(Map<T, String> options) =>
      sheet<T>((c) => Column(mainAxisSize: MainAxisSize.min, children: [
            for (final e in options.entries)
              ListTile(
                  title: Text(e.value), onTap: () => Navigator.pop(c, e.key))
          ]));
  Future<String?> pickBook() => choose({
        for (final b in station.state.books)
          if (b.writable) b.id: bookName(b)
      });
}

Widget _lens(BuildContext context, Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(30),
    child: GlassLens(
        radius: 30,
        child: DecoratedBox(
            decoration: glassSurface(context, raised: true, radius: 30),
            child: Material(type: MaterialType.transparency, child: child))));
Widget _button(String label, IconData icon, VoidCallback? tap) =>
    IconButton(tooltip: label, icon: Icon(icon, size: 21), onPressed: tap);
Widget _strip(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(mainAxisSize: MainAxisSize.min, children: children));
String _date(BuildContext c, DateTime? date) =>
    date == null ? '' : MaterialLocalizations.of(c).formatShortDate(date);

class NotesPage extends StatefulWidget {
  const NotesPage({super.key});
  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final nav = GlobalKey<NavigatorState>();
  NotesCubit? cubit;
  late final String scope;
  bool leaving = false;
  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthBloc>().state;
    if (auth is! Authenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) => exit());
      return;
    }
    final session = context.read<AuthRepository?>();
    final server = session?.server, sid = session?.sessionId;
    if (server == null || sid == null || sid.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => exit());
      return;
    }
    scope = 'notes.${sha256.convert(utf8.encode(jsonEncode([
          server,
          auth.user.username
        ])))}';
    cubit = NotesCubit(context.read<SynologyApi>().noteStation(server, sid),
        onRevoke: (error) {
      if (!mounted) return;
      if (error.expired) {
        context.read<AuthBloc>().add(const AuthRefreshSession());
      } else {
        context.message(context.problem(error));
      }
      exit();
    })
      ..sync();
  }

  void exit() {
    if (!mounted || leaving) return;
    cubit?.clear();
    setState(() => leaving = true);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive && Navigator.canPop(context)) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  void dispose() {
    cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (leaving || cubit == null) return const SizedBox.shrink();
    return BlocListener<AuthBloc, AuthState>(
        listener: (_, __) => exit(),
        child: BlocProvider.value(
            value: cubit!,
            child: NavigatorPopHandler<Object?>(
                onPopWithResult: (result) => nav.currentState?.maybePop(),
                child: Navigator(
                    key: nav,
                    onGenerateRoute: (_) => MaterialPageRoute(
                        builder: (_) => _Home(scope, exit))))));
  }
}

class _Home extends StatefulWidget {
  const _Home(this.scope, this.exit);
  final String scope;
  final VoidCallback exit;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  late final NotesCubit c = context.station;
  final search = TextEditingController();
  final selected = <String>{};
  bool selecting = false, busy = false, compact = false, defaultCompact = false;
  String defaultBook = '';
  int font = 1;
  DateTimeRange? range;
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      font = (p.getInt('${widget.scope}.font') ?? 1).clamp(0, 2);
      defaultBook = p.getString('${widget.scope}.book') ?? '';
      compact = defaultCompact = p.getBool('${widget.scope}.compact') ?? false;
    });
  }

  @override
  void dispose() {
    search.dispose();
    debounce?.cancel();
    super.dispose();
  }

  void change(void Function() fn) {
    if (mounted) setState(fn);
  }

  void resetSelection() {
    selected.clear();
    selecting = false;
  }

  void show(NoteFilter filter) {
    debounce?.cancel();
    search.clear();
    setState(resetSelection);
    c.load(filter);
  }

  void query(String s) {
    debounce?.cancel();
    setState(resetSelection);
    debounce = Timer(
        const Duration(milliseconds: 350),
        () => c.load(s.trim().isEmpty
            ? const NoteFilter()
            : NoteFilter(NoteSection.search, s.trim())));
  }

  List<Note> visible(NotesState state) {
    final items = state.visible;
    final period = range;
    if (period != null) {
      items.removeWhere((n) {
        final date = c.sort == 'ctime' ? n.created : n.modified;
        return date == null ||
            date.isBefore(period.start) ||
            date.isAfter(DateUtils.dateOnly(period.end)
                .add(const Duration(days: 1))
                .subtract(const Duration(microseconds: 1)));
      });
    }
    if (c.sort == 'ctime' || state.filter.section == NoteSection.search) {
      items.sort((a, b) {
        final d = switch (c.sort) {
          'title' => a.title.compareTo(b.title),
          'ctime' => (a.created?.millisecondsSinceEpoch ?? 0)
              .compareTo(b.created?.millisecondsSinceEpoch ?? 0),
          _ => (a.modified?.millisecondsSinceEpoch ?? 0)
              .compareTo(b.modified?.millisecondsSinceEpoch ?? 0)
        };
        return c.descending ? -d : d;
      });
    }
    return items;
  }

  Future<void> open({Note? note, PendingFile? file}) async {
    if (note?.locked == true) {
      context.message(context.t(
          '加密便签，请在官方客户端解锁', 'Unlock encrypted notes in Note Station'));
      return;
    }
    final state = c.state;
    final books = state.books.where((b) => b.writable);
    String book = note?.parent ?? '';
    if (note == null) {
      if (books.isEmpty) {
        context.message(context.t('请先新建记事本', 'Create a notebook first'));
        return;
      }
      final preferred = state.filter.section == NoteSection.book
          ? state.filter.value
          : defaultBook;
      book = (books.where((b) => b.id == preferred).firstOrNull ??
              books.where((b) => b.preset).firstOrNull ??
              books.first)
          .id;
    }
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => _Reader(
                note: note,
                book: book,
                font: font,
                file: file,
                smart: state.filter.smart)));
  }

  void toggle(Note n) {
    setState(() {
      selecting = true;
      if (!selected.add(n.id)) selected.remove(n.id);
    });
  }

  Future<void> batch(List<Note> notes, NoteAction action,
      {String? value, bool empty = false}) async {
    if (busy || notes.isEmpty) return;
    setState(() => busy = true);
    try {
      if (action == NoteAction.purge &&
          !await context.confirm(
              empty
                  ? context.t('清空回收站？', 'Empty trash?')
                  : context.t('彻底删除？', 'Delete permanently?'),
              detail: context.t('${notes.length} 项将无法恢复',
                  '${notes.length} items cannot be recovered'),
              danger: true)) {
        return;
      }
      if (!mounted) return;
      if (action == NoteAction.tag || action == NoteAction.move) {
        value ??= action == NoteAction.tag
            ? await context.ask(context.t('添加标签', 'Add tag'))
            : await context.pickBook();
        if (value == null) return;
      }
      if (!mounted || !c.active) return;
      final result = await c.batch(notes, action, value: value);
      if (!mounted || !c.active) return;
      setState(() {
        busy = false;
        resetSelection();
      });
      final ok = result.success,
          bad = result.failed.length,
          unknown = result.uncertain;
      final report = context.t('成功 $ok · 失败 $bad · 待核实 $unknown',
          'Succeeded $ok · Failed $bad · Unconfirmed $unknown');
      if (bad == 0) {
        context.message(report);
        return;
      }
      final again = await context
          .choose({true: context.t('重试失败项', 'Retry failed'), false: report});
      if (again == true && mounted) {
        busy = false;
        await batch(result.failed, action, value: value);
      }
    } catch (e) {
      if (mounted) context.message(context.problem(e));
    } finally {
      change(() => busy = false);
    }
  }

  Widget bottom(NotesState state, List<Note> items) {
    final t = context.t;
    if (selecting) {
      final targets = items.where((n) => selected.contains(n.id)).toList();
      final starred = targets.every((n) => state.stars.contains(n.id));
      Widget op(NoteAction a, IconData icon, String label) {
        final blocked = targets.any((n) => n.locked || !n.owner || n.archived);
        return _button(
            label,
            icon,
            targets.isEmpty || busy || blocked
                ? null
                : () => batch(targets, a));
      }

      return _lens(
          context,
          _strip([
            _button(context.cancel, Icons.close,
                busy ? null : () => setState(resetSelection)),
            if (state.filter.section == NoteSection.trash) ...[
              op(NoteAction.restore, Icons.restore, t('还原', 'Restore')),
              op(NoteAction.purge, Icons.delete_forever,
                  t('彻底删除', 'Delete permanently'))
            ] else ...[
              op(NoteAction.tag, Icons.sell_outlined, t('设置标签', 'Set tags')),
              op(NoteAction.move, Icons.drive_file_move_outline,
                  t('移动', 'Move')),
              op(
                  starred ? NoteAction.unstar : NoteAction.star,
                  starred ? Icons.star : Icons.star_border,
                  starred ? t('取消收藏', 'Unfavorite') : t('收藏', 'Favorite')),
              op(NoteAction.trash, Icons.delete_outline, t('删除', 'Delete'))
            ]
          ]));
    }
    return Row(children: [
      Expanded(
          child: _lens(
              context,
              TextButton(
                  onPressed: () => open(),
                  child: FittedBox(child: Text(t('点击新建便签', 'New note')))))),
      const SizedBox(width: 10),
      _lens(
          context,
          _button(t('待办', 'Tasks'), Icons.check_box_outlined,
              () => show(const NoteFilter(NoteSection.todos)))),
      const SizedBox(width: 10),
      _lens(
          context,
          DecoratedBox(
              decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                      colors: [Color(0xff338eff), Color(0xff096aec)])),
              child: IconButton(
                  tooltip: t('更多新建', 'Create'),
                  onPressed: createMenu,
                  icon: const Icon(Icons.add, color: Colors.white))))
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NotesCubit>().state;
    final t = context.t;
    final items = visible(state);
    final filter = state.filter;
    final tasks = filter.section == NoteSection.todos;
    return PopScope(
        canPop: !selecting && filter.section == NoteSection.all,
        onPopInvokedWithResult: (did, _) {
          if (!did) {
            if (selecting) {
              setState(resetSelection);
            } else {
              show(const NoteFilter());
            }
          }
        },
        child: Scaffold(
            backgroundColor: GlassLayout.background(isNight(context)),
            drawer: drawer(state),
            body: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(children: [
                      const SizedBox(height: 10),
                      if (selecting)
                        Row(children: [
                          Expanded(
                              child: Text(t('已选定 ${selected.length} 项',
                                  '${selected.length} selected'))),
                          TextButton(
                              onPressed: () => setState(() =>
                                  selected.addAll(items.map((n) => n.id))),
                              child: Text(state.more
                                  ? t('全选已加载', 'Select loaded')
                                  : t('全选', 'Select all')))
                        ])
                      else
                        Row(children: [
                          Builder(
                              builder: (c) => _lens(
                                  c,
                                  _button(t('菜单', 'Menu'), Icons.menu,
                                      () => Scaffold.of(c).openDrawer()))),
                          const SizedBox(width: 12),
                          Expanded(
                              child: _lens(
                                  context,
                                  TextField(
                                      controller: search,
                                      onChanged: query,
                                      textInputAction: TextInputAction.search,
                                      decoration: InputDecoration(
                                          prefixIcon: const Icon(Icons.search),
                                          hintText: t('搜索便签', 'Search notes'),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          filled: false,
                                          suffixIcon: filter.section ==
                                                  NoteSection.search
                                              ? _button(
                                                  context.cancel,
                                                  Icons.close,
                                                  () =>
                                                      show(const NoteFilter()))
                                              : null))))
                        ]),
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(children: [
                            Expanded(
                                child: Text(label(filter, state),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700))),
                            if (!tasks && !selecting)
                              _button(t('列表设置', 'List settings'), Icons.tune,
                                  settings),
                            if (filter.section == NoteSection.trash &&
                                state.notes.isNotEmpty &&
                                !state.more &&
                                !selecting)
                              _button(
                                  t('清空回收站', 'Empty trash'),
                                  Icons.delete_sweep_outlined,
                                  () => batch(state.notes, NoteAction.purge,
                                      empty: true))
                          ])),
                      if (state.loading || busy)
                        const LinearProgressIndicator(),
                      if (state.error != null)
                        TextButton(
                            onPressed: () => c.sync(),
                            child: Text(
                                '${context.problem(state.error)} · ${context.retry}')),
                      if (tasks)
                        const Expanded(child: _Todos())
                      else
                        Expanded(
                            child: Stack(children: [
                          Positioned.fill(
                              child: RefreshIndicator(
                                  onRefresh: c.sync,
                                  child: ListView.builder(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding:
                                          const EdgeInsets.only(bottom: 100),
                                      itemCount: items.length + 2,
                                      itemBuilder: (context, i) {
                                        if (i == 0) {
                                          return Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (filter.section ==
                                                    NoteSection.shared)
                                                  Text(t(
                                                      '仅显示已确认共享的便签，其他共享来源尚未确认',
                                                      'Only confirmed shares are shown. Other sources are unverified.')),
                                                if (state.more ||
                                                    range != null ||
                                                    c.sort == 'ctime')
                                                  Text(t(
                                                      '筛选和全选仅限已加载的 ${state.notes.length} 项',
                                                      'Filtering and selection cover ${state.notes.length} loaded items')),
                                                if (items.isEmpty &&
                                                    !state.loading &&
                                                    state.error == null)
                                                  Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 52),
                                                      child: Center(
                                                          child: Text(filter
                                                                      .section ==
                                                                  NoteSection
                                                                      .search
                                                              ? t('无搜索结果',
                                                                  'No results')
                                                              : t('暂无便签',
                                                                  'No notes'))))
                                              ]);
                                        }
                                        if (i > items.length) {
                                          return state.more
                                              ? TextButton(
                                                  onPressed: state.loading
                                                      ? null
                                                      : () => c.load(filter,
                                                          append: true),
                                                  child: Text(
                                                      t('加载更多', 'Load more')))
                                              : const SizedBox.shrink();
                                        }
                                        final n = items[i - 1];
                                        final pick = selected.contains(n.id);
                                        final tags = state.tags[n.id] ?? n.tags;
                                        return Padding(
                                            padding: GlassLayout.row,
                                            child: Material(
                                                color: GlassLayout.card(
                                                    isNight(context)),
                                                shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            24),
                                                    side: pick
                                                        ? BorderSide(
                                                            color: Theme.of(
                                                                    context)
                                                                .colorScheme
                                                                .primary,
                                                            width: 2)
                                                        : BorderSide.none),
                                                clipBehavior: Clip.antiAlias,
                                                child: InkWell(
                                                    onTap: () => selecting
                                                        ? toggle(n)
                                                        : open(note: n),
                                                    onLongPress: () =>
                                                        toggle(n),
                                                    child: Padding(
                                                        padding: EdgeInsets.all(
                                                            compact ? 12 : 18),
                                                        child: Row(children: [
                                                          if (selecting)
                                                            Icon(pick
                                                                ? Icons
                                                                    .check_circle
                                                                : Icons
                                                                    .radio_button_unchecked),
                                                          Expanded(
                                                              child: Column(
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .start,
                                                                  children: [
                                                                Text(
                                                                    n.title.isEmpty
                                                                        ? t('未命名',
                                                                            'Untitled')
                                                                        : n
                                                                            .title,
                                                                    maxLines: 2,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: Theme.of(
                                                                            context)
                                                                        .textTheme
                                                                        .titleMedium
                                                                        ?.copyWith(
                                                                            fontWeight:
                                                                                FontWeight.bold)),
                                                                if (!compact &&
                                                                    n.brief
                                                                        .isNotEmpty)
                                                                  Text(n.brief,
                                                                      maxLines:
                                                                          2,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis),
                                                                Wrap(
                                                                    spacing: 6,
                                                                    children: [
                                                                      if (n.locked ||
                                                                          state.stars.contains(n
                                                                              .id))
                                                                        Icon(
                                                                            n.locked
                                                                                ? Icons.lock_outline
                                                                                : Icons.star,
                                                                            color: isNight(context) ? const Color(0xfffbbf24) : const Color(0xffd97706),
                                                                            size: 18),
                                                                      Text(
                                                                          _date(
                                                                              context,
                                                                              n
                                                                                  .modified),
                                                                          style: Theme.of(context)
                                                                              .textTheme
                                                                              .bodySmall),
                                                                      if (!n
                                                                          .locked)
                                                                        for (final tag
                                                                            in tags)
                                                                          Text(
                                                                              '#$tag',
                                                                              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 13))
                                                                    ])
                                                              ])),
                                                          if (!compact &&
                                                              n.hasThumb)
                                                            _Photo(n, n.cover,
                                                                thumb: true,
                                                                smart: filter
                                                                    .smart,
                                                                key: ValueKey((
                                                                  n.id,
                                                                  n.version,
                                                                  n.cover
                                                                )))
                                                        ])))));
                                      }))),
                          if (state.synced != null)
                            Positioned(
                                bottom: 16,
                                left: 0,
                                right: 0,
                                child: bottom(state, items))
                        ]))
                    ])))));
  }
}
