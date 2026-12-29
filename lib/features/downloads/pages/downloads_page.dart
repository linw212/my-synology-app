import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/downloads/bloc/download_bloc.dart';
import '../../../core/downloads/models/download_task.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  String _filter = 'all';
  @override
  Widget build(BuildContext context) {
    return SafeArea(
        child: BlocConsumer<DownloadBloc, DownloadState>(
      listener: (context, state) {
        if (state is DownloadLoaded && state.message != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.message!)));
        }
      },
      builder: (context, state) {
        if (state is DownloadLoaded) return _buildContent(context, state);
        return Column(children: [
          GlassHeading(context.tr('下载'), leading: const BackButton()),
          Expanded(
              child: state is DownloadError
                  ? _buildError(context, state.message)
                  : const Center(child: CircularProgressIndicator())),
        ]);
      },
    ));
  }

  Widget _buildContent(BuildContext context, DownloadLoaded state) {
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxHeight < 470;
      return Column(children: [
        GlassHeading(context.tr('下载'), leading: const BackButton(), actions: [
          IconButton(
              tooltip: context.tr('粘贴链接'),
              onPressed: () => _pasteAndCreate(context),
              icon: const Icon(CupertinoIcons.doc_on_clipboard)),
          IconButton(
              tooltip: context.tr('新建'),
              onPressed: () => _showCreateDialog(context),
              icon: const Icon(CupertinoIcons.plus)),
        ]),
        if (!compact)
          GlassPanel(
              blur: true,
              radius: 26,
              margin:
                  const EdgeInsets.symmetric(horizontal: GlassLayout.gutter),
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Row(children: [
                _speed(
                    context,
                    CupertinoIcons.arrow_down_circle_fill,
                    const Color(0xff007aff),
                    context.tr('下载'),
                    state.stat.speedDownload),
                Container(
                    color: Theme.of(context).dividerColor,
                    width: 1,
                    height: 42),
                _speed(
                    context,
                    CupertinoIcons.arrow_up_circle_fill,
                    const Color(0xff10ae79),
                    context.tr('上传'),
                    state.stat.speedUpload)
              ])),
        _buildStatsCards(context, state),
        if (!compact || _filter == 'finished') _buildToolbar(context, state),
        Expanded(child: _buildTaskList(context, state))
      ]);
    });
  }

  Widget _speed(BuildContext context, IconData icon, Color color, String label,
      int rate) {
    return Expanded(
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 6),
                Flexible(
                    child: Text(label,
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis))
              ]),
              const SizedBox(height: 5),
              FittedBox(
                  child: Text(DownloadTask.formatSpeed(rate),
                      style: Theme.of(context).textTheme.titleLarge))
            ])));
  }

  Widget _buildStatsCards(BuildContext context, DownloadLoaded state) {
    return Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
        child: SizedBox(
            width: double.infinity,
            child: GlassSegments<String>(
                groupValue: _filter,
                onValueChanged: (v) {
                  if (v != null) setState(() => _filter = v);
                },
                children: {
                  for (final (value, label, count) in [
                    ('all', context.tr('全部'), state.totalCount),
                    ('downloading', context.tr('下载中'), state.downloadingCount),
                    ('finished', context.tr('已完成'), state.finishedCount),
                    ('error', context.tr('失败'), state.errorCount),
                  ])
                    value: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(label,
                                  style:
                                      Theme.of(context).textTheme.labelMedium),
                              const SizedBox(width: 3),
                              Text('$count',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                          color: value == 'error' && count > 0
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .error
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .primary))
                            ])))
                })));
  }

  Widget _buildToolbar(BuildContext context, DownloadLoaded state) {
    final ids =
        state.tasks.where((t) => t.isFinished).map((t) => t.id).toList();
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: GlassLayout.gutter),
        child: Row(children: [
          Expanded(
              child: Text(context.english ? 'Tasks' : '任务列表',
                  style: Theme.of(context).textTheme.titleMedium)),
          TextButton(
              onPressed: ids.isEmpty
                  ? null
                  : () async {
                      final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => GlassAlert(
                                title: Text(context.tr('清除已完成任务')),
                                content: Text(context.english
                                    ? 'Remove ${ids.length} tasks and keep the files?'
                                    : '移除 ${ids.length} 条下载记录，保留已下载的文件。'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: Text(context.tr('取消'))),
                                  FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text(context.tr('清除')))
                                ],
                              ));
                      if (ok == true && context.mounted) {
                        context
                            .read<DownloadBloc>()
                            .add(DownloadClearCompleted(ids));
                      }
                    },
              child: Text(context.tr('清除已完成'))),
        ]));
  }

  Widget _buildTaskList(BuildContext context, DownloadLoaded state) {
    final tasks = state.tasks
        .where((t) => _filter == 'all' || t.status == _filter)
        .toList();
    return RefreshIndicator.adaptive(
      onRefresh: () async {
        final bloc = context.read<DownloadBloc>();
        final done = bloc.stream.firstWhere((s) => s is! DownloadLoading);
        bloc.add(DownloadLoadTasks());
        await done;
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
        itemCount: tasks.isEmpty ? 1 : tasks.length,
        itemBuilder: (context, index) => tasks.isEmpty
            ? Padding(
                padding: const EdgeInsets.only(top: 64),
                child: Center(
                    child: Column(children: [
                  const GlassGlyph(
                      CupertinoIcons.arrow_down_circle, Color(0xff007aff),
                      size: 56),
                  const SizedBox(height: 12),
                  Text(_filter == 'all'
                      ? context.tr('暂无下载任务')
                      : context.tr('没有符合条件的任务'))
                ])))
            : _buildTaskItem(context, tasks[index]),
      ),
    );
  }

  Widget _buildTaskItem(BuildContext context, DownloadTask task) {
    Color statusColor;
    IconData statusIcon;

    switch (task.status) {
      case 'downloading':
        statusColor = const Color(0xFF2563EB);
        statusIcon = CupertinoIcons.arrow_down_circle;
        break;
      case 'finished':
        statusColor = const Color(0xFF10B981);
        statusIcon = CupertinoIcons.check_mark;
        break;
      case 'error':
        statusColor = const Color(0xFFEF4444);
        statusIcon = CupertinoIcons.xmark;
        break;
      case 'paused':
        statusColor = const Color(0xFFF59E0B);
        statusIcon = CupertinoIcons.pause;
        break;
      default:
        statusColor = const Color(0xFF6B7280);
        statusIcon = CupertinoIcons.hourglass;
    }

    return GlassPanel(
      margin: GlassLayout.row,
      onTap: () => _showTaskDetails(context, task),
      radius: 21,
      padding: const EdgeInsets.fromLTRB(16, 16, 6, 16),
      child: Row(
        children: [
          // 状态图标
          GlassGlyph(statusIcon, statusColor, size: 38),
          const SizedBox(width: 12),

          // 任务信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text(
                      context.tr(task.statusText),
                      style: TextStyle(
                        fontSize: 12,
                        color: statusColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      DownloadTask.formatSize(task.size),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (task.isDownloading) ...[
                      Text(
                        DownloadTask.formatSpeed(task.speed),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                if (task.isDownloading) ...[
                  const SizedBox(height: 9),
                  LinearProgressIndicator(
                    value: task.progress,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ],
              ],
            ),
          ),

          // 操作按钮
          PopupMenuButton<String>(
            icon: Icon(
              CupertinoIcons.ellipsis,
              size: 21,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onSelected: (value) => _handleAction(context, value, task),
            itemBuilder: (context) => [
              if (task.canPause)
                PopupMenuItem(
                  value: 'pause',
                  child: Text(context.tr('暂停')),
                ),
              if (task.canResume)
                PopupMenuItem(
                  value: 'resume',
                  child: Text(context.tr('继续')),
                ),
              if (task.canRetry)
                PopupMenuItem(
                  value: 'retry',
                  child: Text(context.tr('重试')),
                ),
              if (task.canDelete)
                PopupMenuItem(
                  value: 'delete',
                  child: Text(context.tr('删除')),
                ),
              PopupMenuItem(
                value: 'details',
                child: Text(context.tr('详情')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildError(BuildContext context, String message) => NasProblem(
      message: message,
      fullPage: true,
      retry: () => context.read<DownloadBloc>().add(DownloadLoadTasks()));

  void _handleAction(BuildContext context, String action, DownloadTask task) {
    final bloc = context.read<DownloadBloc>();

    switch (action) {
      case 'pause':
        bloc.add(DownloadPauseTask(taskId: task.id));
        break;
      case 'resume':
        bloc.add(DownloadResumeTask(taskId: task.id));
        break;
      case 'retry':
        bloc.add(DownloadRetryTask(taskId: task.id));
        break;
      case 'delete':
        _showDeleteConfirm(context, task);
        break;
      case 'details':
        _showTaskDetails(context, task);
        break;
    }
  }

  void _showDeleteConfirm(BuildContext context, DownloadTask task) {
    final bloc = context.read<DownloadBloc>();
    showDialog(
      context: context,
      builder: (context) => GlassAlert(
        title: Text(context.tr('删除任务')),
        content: Text(context.english
            ? 'Delete “${task.title}”?'
            : '确定要删除 "${task.title}" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('取消')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              bloc.add(DownloadDeleteTask(taskId: task.id));
            },
            child: Text(context.tr('删除')),
          ),
        ],
      ),
    );
  }

  void _showTaskDetails(BuildContext context, DownloadTask task) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollController) => Container(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Text(
                task.title,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              _buildDetailRow(
                  ctx, context.tr('状态'), context.tr(task.statusText)),
              _buildDetailRow(
                  ctx, context.tr('大小'), DownloadTask.formatSize(task.size)),
              _buildDetailRow(ctx, context.tr('已下载'),
                  DownloadTask.formatSize(task.downloaded)),
              if (task.isDownloading)
                _buildDetailRow(ctx, context.tr('速度'),
                    DownloadTask.formatSpeed(task.speed)),
              if (task.progress > 0)
                _buildDetailRow(ctx, context.tr('进度'),
                    '${(task.progress * 100).toStringAsFixed(1)}%'),
              _buildDetailRow(ctx, context.tr('上传速度'),
                  DownloadTask.formatSpeed(task.uploadSpeed)),
              if (task.createTime != null)
                _buildDetailRow(ctx, context.tr('创建时间'),
                    task.createTime.toString().split('.').first),
              if (task.url != null) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                Text(context.tr('下载链接'),
                    style: const TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.url!,
                          style: const TextStyle(fontSize: 12),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(CupertinoIcons.doc_on_doc, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: task.url!));
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(context.tr('已复制链接'))),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              if (task.destination != null) ...[
                const SizedBox(height: 12),
                Text(context.tr('保存位置'),
                    style: const TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text(task.destination!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pasteAndCreate(BuildContext context) async {
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (context.mounted) _showCreateDialog(context, text?.trim() ?? '');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('请在新建窗口手动粘贴链接'))));
      }
    }
  }

  Future<void> _showCreateDialog(BuildContext context,
      [String initial = '']) async {
    final task = await showDialog<DownloadCreateTask>(
        context: context, builder: (_) => _CreateDialog(initial));
    if (task != null && context.mounted) {
      setState(() => _filter = 'all');
      context.read<DownloadBloc>().add(task);
    }
  }
}

class _CreateDialog extends StatefulWidget {
  final String initial;
  const _CreateDialog(this.initial);
  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final form = GlobalKey<FormState>();
  PlatformFile? file;
  String url = '', path = '', username = '', password = '', unzip = '';
  String? error;
  Future<void> _pick() async {
    try {
      final files = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['torrent', 'nzb'],
          withData: true);
      if (files == null || !mounted) return;
      final picked = files.files.single;
      if (picked.bytes?.isNotEmpty != true) throw const FormatException();
      setState(() {
        file = picked;
        error = null;
      });
    } catch (_) {
      if (mounted) setState(() => error = context.tr('无法读取文件，请重新选择'));
    }
  }

  @override
  Widget build(BuildContext context) => GlassAlert(
        title: Text(context.tr('新建下载')),
        content: Form(
            key: form,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (file == null) ...[
                    TextFormField(
                        initialValue: widget.initial,
                        autofocus: false,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        maxLines: 2,
                        minLines: 1,
                        decoration: InputDecoration(
                            labelText: context.tr('下载链接'),
                            hintText: context.tr('HTTP、FTP、磁力链、ED2K')),
                        validator: (v) {
                          final raw = v?.trim() ?? '';
                          final link = Uri.tryParse(raw);
                          if (link != null &&
                              (['http', 'https', 'ftp', 'ftps']
                                          .contains(link.scheme) &&
                                      link.host.isNotEmpty ||
                                  link.scheme == 'magnet' &&
                                      link.queryParameters.containsKey('xt') ||
                                  raw.startsWith('ed2k://|file|'))) {
                            return null;
                          }
                          return context.tr('请输入有效链接或选择种子文件');
                        },
                        onSaved: (v) => url = v!.trim()),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48)),
                        onPressed: _pick,
                        icon: const Icon(CupertinoIcons.cloud_upload),
                        label: Text(context.tr('选择种子或 NZB 文件'))),
                  ] else
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(file!.name),
                        trailing: IconButton(
                            onPressed: () => setState(() => file = null),
                            icon: const Icon(CupertinoIcons.xmark))),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  const SizedBox(height: 20),
                  TextFormField(
                      decoration: InputDecoration(
                          labelText: context.tr('保存目录（可选）'),
                          hintText: context.tr('downloads/电影')),
                      onSaved: (v) =>
                          path = v!.trim().replaceFirst(RegExp(r'^/+'), '')),
                  const SizedBox(height: 12),
                  ExpansionTile(
                      shape: const Border(),
                      childrenPadding: const EdgeInsets.only(top: 10),
                      title: Text(context.tr('高级选项')),
                      maintainState: true,
                      tilePadding: EdgeInsets.zero,
                      children: [
                        if (file == null) ...[
                          TextFormField(
                              decoration:
                                  InputDecoration(labelText: context.tr('用户名')),
                              onSaved: (v) => username = v!.trim()),
                          const SizedBox(height: 16),
                          TextFormField(
                              decoration:
                                  InputDecoration(labelText: context.tr('密码')),
                              obscureText: true,
                              onSaved: (v) => password = v!),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                            decoration:
                                InputDecoration(labelText: context.tr('解压密码')),
                            obscureText: true,
                            onSaved: (v) => unzip = v!),
                      ]),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('取消'))),
          FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                form.currentState!.save();
                Navigator.pop(
                    context,
                    DownloadCreateTask(
                        url: url,
                        destination: path,
                        username: username,
                        password: password,
                        unzipPassword: unzip,
                        fileName: file?.name,
                        fileBytes: file?.bytes));
              },
              child: Text(context.tr('下载'))),
        ],
      );
}
