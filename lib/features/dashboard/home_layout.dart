import '../../shared/widgets/glass_dock.dart';
import 'dart:convert';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/l10n.dart';
import '../../shared/widgets/glass.dart';

const defaultQuick = ['files', 'packages', 'downloads', 'settings'];
// Positions correspond to the stable destination IDs in MainShell.
const defaultDock = ['home', 'files', 'cinema', 'photos', 'music'];
const quickApps = {
  'files': (CupertinoIcons.folder_fill, Color(0xff1889f5)),
  'packages': (CupertinoIcons.cube_box_fill, Color(0xff8554df)),
  'docker': (Icons.layers_rounded, Color(0xff0874de)),
  'downloads': (CupertinoIcons.arrow_down_circle_fill, Color(0xff15ae87)),
  'settings': (CupertinoIcons.gear_solid, Color(0xff607392)),
  'photos': (CupertinoIcons.photo_fill, Color(0xffec8143)),
  'cinema': (Icons.movie, Color(0xff6652cf)),
  'notes': (Icons.sticky_note_2_rounded, Color(0xffe59a16)),
  'music': (Icons.music_note, Color(0xffdc4673)),
  'performance': (CupertinoIcons.gauge, Color(0xff118b99)),
};
String appLabel(BuildContext context, String id) => switch (id) {
      'files' => context.tr('文件管理'),
      'packages' => context.tr('套件中心'),
      'docker' => 'Docker',
      'downloads' => context.tr('下载管理'),
      'settings' => context.tr('设置'),
      'performance' => context.tr('系统监控'),
      'photos' => context.english ? 'Photos' : '图库',
      'cinema' => context.english ? 'Cinema' : '影视',
      'notes' => context.tr('便签'),
      'music' => context.english ? 'Music' : '音乐',
      _ => context.english ? 'Home' : '首页',
    };

class HomeLayout {
  final List<String> quick, dock;
  const HomeLayout._(this.quick, this.dock);
  static const defaults = HomeLayout._(defaultQuick, defaultDock);
  factory HomeLayout(Iterable<String> quick, Iterable<String> dock) {
    final apps = quick.where(quickApps.containsKey).toSet();
    return HomeLayout._(
        apps.isEmpty ? defaultQuick : List.unmodifiable(apps),
        List.unmodifiable(
            {...dock.where(defaultDock.contains), ...defaultDock}));
  }
}

class HomeLayoutCubit extends Cubit<HomeLayout> {
  final SharedPreferences prefs;
  final String _key;
  HomeLayoutCubit(SharedPreferences prefs, String server, String user)
      : this._(prefs, 'home.layout.v1.${jsonEncode([server, user])}');
  HomeLayoutCubit._(this.prefs, this._key) : super(_read(prefs.get(_key)));
  static HomeLayout _read(Object? raw) {
    if (raw is String) {
      try {
        final data = jsonDecode(raw);
        if (data case {'quick': List q, 'dock': List d}) {
          return HomeLayout(q.whereType<String>(), d.whereType<String>());
        }
      } on FormatException {
        return HomeLayout.defaults;
      }
    }
    return HomeLayout.defaults;
  }

  Future<void> save(List<String> quick, List<String> dock) async {
    final layout = HomeLayout(quick, dock);
    if (!await prefs.setString(
        _key, jsonEncode({'quick': layout.quick, 'dock': layout.dock}))) {
      throw StateError('Layout write failed');
    }
    if (!isClosed) emit(layout);
  }
}

class HomeEditor extends StatefulWidget {
  const HomeEditor(this.cubit, {super.key});
  final HomeLayoutCubit cubit;
  @override
  State<HomeEditor> createState() => _HomeEditorState();
}

class _HomeEditorState extends State<HomeEditor> {
  late List<String> quick = [...widget.cubit.state.quick],
      dock = [...widget.cubit.state.dock];
  bool saving = false;
  Future<void> save() async {
    setState(() => saving = true);
    try {
      await widget.cubit.save(quick, dock);
      if (mounted) Navigator.maybePop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text(context.english ? 'Could not save layout' : '布局保存失败')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget section(String title, List<String> items, {bool shortcuts = false}) {
    final kind = shortcuts ? 'quick' : 'dock';
    void move(String id, int delta) {
      final i = items.indexOf(id);
      if (i < 0 || i + delta < 0 || i + delta >= items.length) return;
      setState(() => items.insert(i + delta, items.removeAt(i)));
    }

    return GlassPanel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          for (final (i, id) in (shortcuts
                  ? [
                      ...items,
                      ...quickApps.keys.where((id) => !items.contains(id))
                    ]
                  : items)
              .indexed)
            Row(key: ValueKey('$kind-$id'), children: [
              if (shortcuts)
                Checkbox(
                    key: ValueKey('toggle-$id'),
                    value: items.contains(id),
                    onChanged: items.length == 1 && items.contains(id)
                        ? null
                        : (v) => setState(() {
                              if (v == true) {
                                items.add(id);
                              } else {
                                items.remove(id);
                              }
                            })),
              Expanded(child: Text(appLabel(context, id))),
              if (i < items.length) ...[
                IconButton(
                    key: ValueKey('up-$kind-$id'),
                    tooltip: context.english ? 'Move up' : '上移',
                    onPressed: i == 0 ? null : () => move(id, -1),
                    icon: const Icon(Icons.arrow_upward)),
                IconButton(
                    tooltip: context.english ? 'Move down' : '下移',
                    onPressed: i == items.length - 1 ? null : () => move(id, 1),
                    icon: const Icon(Icons.arrow_downward)),
              ]
            ])
        ]));
  }

  @override
  Widget build(BuildContext context) => GlassScaffold(
      appBar: AppBar(
          title: Text(context.english ? 'Home layout' : '首页布局'),
          actions: [
            TextButton(
                key: const ValueKey('save-layout'),
                onPressed: saving ? null : save,
                child: Text(context.english ? 'Save' : '保存'))
          ]),
      body: SafeArea(
          child: AbsorbPointer(
              absorbing: saving,
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    section(context.tr('快捷操作'), quick, shortcuts: true),
                    const SizedBox(height: 16),
                    section(context.english ? 'Navigation bar' : '底部导航', dock),
                    TextButton(
                        key: const ValueKey('reset-layout'),
                        onPressed: () => setState(() {
                              quick = [...defaultQuick];
                              dock = [...defaultDock];
                            }),
                        child:
                            Text(context.english ? 'Restore defaults' : '恢复默认'))
                  ])))));
}

class HomeDock extends StatelessWidget {
  const HomeDock(
      {super.key,
      required this.layout,
      required this.destination,
      required this.onSelect});
  final HomeLayout layout;
  final int destination;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    final order = layout.dock.map(defaultDock.indexOf).toList();
    final tabs = GlassDock.destinations(context);
    return GlassDock(
        items: [for (final id in order) tabs[id]],
        index: order.indexOf(destination),
        onSelect: (i) => onSelect(order[i]));
  }
}
