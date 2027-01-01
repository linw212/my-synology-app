part of 'notes_page.dart';

class _Todos extends StatefulWidget {
  const _Todos({this.note});
  final String? note;
  @override
  State<_Todos> createState() => _TodosState();
}

class _TodosState extends State<_Todos> {
  final title = TextEditingController();
  int category = 0;
  bool busy = false;
  List<StationTodo>? linked;
  Object? error;
  late final c = context.station;
  @override
  void initState() {
    super.initState();
    if (widget.note != null) reload();
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    try {
      final list = await c.repo.todos(note: widget.note);
      if (mounted) {
        setState(() {
          linked = list;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> write(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    if (await context.run(action) && mounted) {
      if (widget.note != null) await reload();
    }
    if (mounted) setState(() => busy = false);
  }

  bool match(StationTodo task) {
    if (widget.note != null) return true;
    if (category == 5) return task.done;
    if (task.done) return false;
    if (category == 0) return true;
    if (category == 1) return task.star;
    final date = task.due;
    if (date == null) return false;
    final today = DateUtils.dateOnly(DateTime.now());
    return switch (category) {
      2 => DateUtils.isSameDay(today, date),
      3 => !date.isBefore(today) &&
          date.isBefore(DateUtils.addDaysToDate(today, 7)),
      _ => date.isBefore(today)
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final all = context.watch<NotesCubit>().state.todos;
    final labels = [
      t('所有任务', 'All tasks'),
      t('星标', 'Starred'),
      t('今日', 'Today'),
      t('未来 7 天', 'Next 7 days'),
      t('过期', 'Overdue'),
      t('完成', 'Completed')
    ];
    final tasks = (widget.note == null ? all : linked ?? <StationTodo>[])
        .where(match)
        .toList();
    return Column(children: [
      if (widget.note == null) ...[
        _strip([
          for (final (i, label) in labels.indexed)
            Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                    label: Text(label),
                    selected: i == category,
                    onSelected: (_) => setState(() => category = i)))
        ]),
        TextField(
            controller: title,
            enabled: !busy,
            decoration: InputDecoration(
                hintText: t('快速添加待办', 'Add a task'),
                suffixIcon: _button(t('添加', 'Add'), Icons.add, add)),
            onSubmitted: (_) => add())
      ],
      if (error != null)
        TextButton(onPressed: reload, child: Text(context.retry))
      else if (busy || widget.note != null && linked == null)
        const LinearProgressIndicator()
      else if (tasks.isEmpty)
        Text(t('暂无待办', 'No tasks')),
      Expanded(
          child: ListView.builder(
              itemCount: tasks.length,
              itemBuilder: (d, i) {
                final task = tasks[i];
                return Row(children: [
                  Checkbox(
                      value: task.done,
                      onChanged: busy
                          ? null
                          : (v) =>
                              write(() => c.repo.todoSet(task.id, done: v))),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(task.title,
                            style: TextStyle(
                                decoration: task.done
                                    ? TextDecoration.lineThrough
                                    : null)),
                        if (task.source.isNotEmpty || task.due != null)
                          Text('${task.source} ${_date(context, task.due)}',
                              style: Theme.of(context).textTheme.bodySmall)
                      ])),
                  _button(
                      labels[1],
                      task.star ? Icons.star : Icons.star_outline,
                      busy
                          ? null
                          : () => write(
                              () => c.repo.todoSet(task.id, star: !task.star))),
                  _button(
                      t('删除', 'Delete'),
                      Icons.delete_outline,
                      busy
                          ? null
                          : () async {
                              if (await context.confirm(
                                      t('删除待办？', 'Delete task?'),
                                      danger: true) &&
                                  mounted) {
                                await write(() => c.repo.todoDelete(task.id));
                              }
                            })
                ]);
              }))
    ]);
  }

  void add() {
    final value = title.text.trim();
    if (value.isEmpty) return;
    write(() async {
      await c.repo.todoCreate(value);
      if (mounted) title.clear();
    });
  }
}
