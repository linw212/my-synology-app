import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/utils/session_error_helper.dart';
import 'package:flutter/material.dart';
import '../../../core/file/bloc/file_bloc.dart';

class BackgroundTasksPage extends StatefulWidget {
  final FileBloc bloc;
  const BackgroundTasksPage({super.key, required this.bloc});
  @override
  State<BackgroundTasksPage> createState() => _BackgroundTasksPageState();
}

class _BackgroundTasksPageState extends State<BackgroundTasksPage> {
  Timer? timer;
  bool loading = false;
  String? error;
  List<Map<String, dynamic>>? tasks;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool refreshSession(Object error) {
    if (!mounted || !SynologyErrorHelper.isSessionExpired(error)) return false;
    context.read<AuthBloc>().add(const AuthRefreshSession());
    return true;
  }

  Future<void> load() async {
    if (loading || widget.bloc.isClosed) return;
    timer?.cancel();
    loading = true;
    final bloc = widget.bloc;
    try {
      final data = await bloc.repository
          .getBackgroundTasks(server: bloc.server, sid: bloc.sid);
      if (!mounted) return;
      setState(() {
        tasks = data;
        error = null;
      });
      if (data.any((task) => task['finished'] != true)) {
        timer = Timer(const Duration(seconds: 2), load);
      }
    } catch (e) {
      if (refreshSession(e)) return;
      if (mounted) setState(() => error = context.tr('读取后台任务失败，请下拉刷新'));
    } finally {
      loading = false;
    }
  }

  Future<void> stop(String id) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => GlassAlert(
                title: Text(context.tr('停止任务？')),
                content: Text(context.tr('已经完成的部分不会撤销。')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(context.tr('返回'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(context.tr('停止')))
                ]));
    if (ok != true || !mounted || widget.bloc.isClosed) return;
    final bloc = widget.bloc;
    try {
      await bloc.repository
          .stopBackgroundTask(server: bloc.server, sid: bloc.sid, taskId: id);
      if (mounted) await load();
    } catch (e) {
      if (refreshSession(e)) return;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('无法停止任务，请刷新状态'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => GlassScaffold(
        appBar: GlassBar(title: Text(context.tr('后台任务')), actions: [
          IconButton(
              tooltip: context.tr('刷新'),
              onPressed: load,
              icon: const Icon(CupertinoIcons.arrow_clockwise))
        ]),
        body: tasks == null && error == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: GlassLayout.page,
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (error != null)
                        NasProblem(message: error!, retry: load),
                      if (tasks?.isEmpty == true)
                        GlassPanel(
                            child: ListTile(
                                leading: const Icon(CupertinoIcons.tray),
                                title: Text(context.tr('暂无后台任务')))),
                      for (final t in tasks ?? const <Map<String, dynamic>>[])
                        GlassPanel(margin: GlassLayout.row, child: tile(t)),
                    ])),
      );
  Widget tile(Map<String, dynamic> task) {
    final copy = task['api'] == 'SYNO.FileStation.CopyMove';
    final name = copy
        ? ((task['params']?['remove_src'] == true)
            ? context.tr('移动')
            : context.tr('复制'))
        : (task['api'] ?? context.tr('任务')).toString().split('.').last;
    final progress =
        double.tryParse(task['progress'].toString())?.clamp(0.0, 1.0);
    final done = task['finished'] == true;
    final id = task['taskid']?.toString() ?? '';
    final failed = task['error'] != null && task['error'].toString() != '0';
    final status = failed
        ? context.tr('失败')
        : done
            ? (context.english ? 'Ended' : '已结束')
            : progress == null
                ? (context.english ? 'Processing' : '处理中')
                : '${(progress * 100).round()}%';
    return ListTile(
      leading: GlassGlyph(
          failed
              ? CupertinoIcons.exclamationmark_circle_fill
              : done
                  ? CupertinoIcons.check_mark
                  : CupertinoIcons.arrow_2_circlepath,
          failed
              ? Theme.of(context).colorScheme.error
              : const Color(0xff007aff)),
      title: Text('$name · $status'),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text((task['processing_path'] ?? task['path'] ?? '').toString(),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        if (!done && !failed) LinearProgressIndicator(value: progress),
      ]),
      trailing: !done && !failed && copy && id.isNotEmpty
          ? IconButton(
              tooltip: context.tr('停止'),
              icon: const Icon(CupertinoIcons.stop_circle),
              onPressed: () => stop(id))
          : null,
    );
  }
}
