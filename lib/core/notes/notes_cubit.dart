import 'package:flutter_bloc/flutter_bloc.dart';
import 'notes_repository.dart';
export 'notes_repository.dart';

enum NoteSection {
  all,
  favorites,
  todos,
  shared,
  book,
  smart,
  tag,
  untagged,
  trash,
  search
}

class NoteFilter {
  const NoteFilter(
      [this.section = NoteSection.all, this.value = '', this.archive = false]);
  final NoteSection section;
  final String value;
  final bool archive;
  String? get smart => section == NoteSection.smart ? value : null;
}

class NotesState {
  const NotesState(
      {this.notes = const [],
      this.books = const [],
      this.smart = const [],
      this.tags = const {},
      this.stars = const {},
      this.todos = const [],
      this.count,
      this.trash,
      this.synced,
      this.loading = false,
      this.error,
      this.more = false,
      this.filter = const NoteFilter()});
  final List<Note> notes;
  final List<Notebook> books, smart;
  final Map<String, List<String>> tags;
  final Set<String> stars;
  final List<StationTodo> todos;
  final int? count, trash;
  final DateTime? synced;
  final bool loading, more;
  final Object? error;
  final NoteFilter filter;
  NotesState update(
          {List<Note>? items,
          bool loading = false,
          bool? more,
          Object? error,
          NoteFilter? filter,
          List<StationTodo>? todos}) =>
      NotesState(
          notes: items ?? notes,
          books: books,
          smart: smart,
          tags: tags,
          stars: stars,
          todos: todos ?? this.todos,
          count: count,
          trash: trash,
          synced: synced,
          loading: loading,
          error: error,
          more: more ?? this.more,
          filter: filter ?? this.filter);
  List<Note> get visible => notes
      .where((n) => switch (filter.section) {
            NoteSection.tag => tags[n.id]?.contains(filter.value) == true,
            NoteSection.untagged => tags[n.id]?.isNotEmpty != true,
            NoteSection.favorites => stars.contains(n.id),
            NoteSection.shared => n.shared,
            _ => true
          })
      .toList();
}

typedef BatchResult = ({int success, List<Note> failed, int uncertain});

class NotesCubit extends Cubit<NotesState> {
  NotesCubit(this.repo, {void Function(StationError)? onRevoke})
      : super(const NotesState()) {
    repo.onRevoke = (error) {
      clear();
      onRevoke?.call(error);
    };
  }
  final NotesRepository repo;
  int _generation = 0;
  String sort = 'mtime';
  bool descending = true;
  bool get active => !isClosed && !repo.closed;
  void clear() {
    _generation++;
    repo.close();
    if (!isClosed) emit(const NotesState());
  }

  @override
  Future<void> close() {
    clear();
    return super.close();
  }

  Future<NotesPageData> _page(NoteFilter filter, int offset) => repo.list(
      offset: offset,
      sort: sort == 'ctime' ? 'mtime' : sort,
      descending: descending,
      book: filter.section == NoteSection.book ? filter.value : null,
      smart: filter.smart,
      archive: filter.archive,
      trash: filter.section == NoteSection.trash,
      keyword: filter.section == NoteSection.search ? filter.value : '');
  bool _more(NotesPageData page, int end) => page.total == null
      ? page.notes.length == NotesRepository.limit
      : end < page.total!;
  Future<void> sync({NoteFilter? target}) async {
    if (!active) return;
    final ticket = ++_generation;
    final filter = target ?? state.filter;
    emit(state.update(loading: true));
    try {
      await repo.init();
      final books = (await repo.index('Notebook', 'notebooks'))
          .map(Notebook.new)
          .toList();
      for (final archive
          in (await repo.index('Notebook', 'notebooks', archived: true))
              .map(Notebook.new)) {
        if (!books.any((b) => b.id == archive.id)) books.add(archive);
      }
      final tags = <String, List<String>>{};
      for (final tag in await repo.index('Tag', 'tags')) {
        for (final id in tag['items'] as List? ?? []) {
          (tags[requiredId(id)] ??= []).add(requiredId(tag['title']));
        }
      }
      final stars = (await repo.index('Shortcut', 'shortcuts'))
          .where((s) => s['category'] == 'note')
          .map((s) => requiredId(s['id']))
          .toSet();
      final smart =
          (await repo.index('Smart', 'smarts')).map(Notebook.new).toList();
      final todos = await repo.todos();
      final all = await repo.list(
          sort: sort == 'ctime' ? 'mtime' : sort, descending: descending);
      final bin = await repo.list(
          trash: true,
          sort: sort == 'ctime' ? 'mtime' : sort,
          descending: descending);
      final page = switch (filter.section) {
        NoteSection.book ||
        NoteSection.search ||
        NoteSection.smart =>
          await _page(filter, 0),
        NoteSection.trash => bin,
        _ => all
      };
      if (active && ticket == _generation) {
        emit(NotesState(
            books: books,
            smart: smart,
            todos: todos,
            stars: stars,
            tags: tags,
            notes: page.notes,
            count: all.total,
            trash: bin.total,
            synced: DateTime.now(),
            filter: filter,
            more: _more(page, page.notes.length)));
      }
    } catch (e) {
      if (active && ticket == _generation) emit(state.update(error: e));
    }
  }

  Future<void> load(NoteFilter filter, {bool append = false}) async {
    if (!active || append && (state.loading || !state.more)) return;
    final ticket = ++_generation;
    if (state.synced == null) return sync(target: filter);
    final previous = append ? state.notes : <Note>[];
    emit(state.update(
        items: previous, loading: true, filter: filter, more: append));
    try {
      final page = await _page(filter, previous.length);
      if (!active || ticket != _generation) return;
      final items = [...previous, ...page.notes];
      if (items.map((n) => n.id).toSet().length != items.length) {
        throw const FormatException();
      }
      emit(state.update(items: items, more: _more(page, items.length)));
    } catch (e) {
      if (active && ticket == _generation) emit(state.update(error: e));
    }
  }

  Future<BatchResult> batch(List<Note> notes, NoteAction action,
      {String? value}) async {
    final failed = <Note>[];
    int success = 0;
    if (action == NoteAction.move || action == NoteAction.tag) {
      for (final n in notes) {
        if (!active) break;
        var submitted = false;
        try {
          List<String>? tags;
          if (action == NoteAction.tag) {
            // The index and the selected page are fetched at different times.
            final detail = await repo.get(n.id, smart: state.filter.smart);
            if (detail.version != n.version || !detail.editable) {
              failed.add(n);
              continue;
            }
            tags = {
              if (detail.hasTags)
                ...detail.tags
              else ...{...n.tags, ...?state.tags[n.id]},
              requiredId(value)
            }.toList();
          }
          submitted = true;
          await repo.save(n,
              parent: action == NoteAction.move ? requiredId(value) : null,
              tags: tags);
          success++;
        } on StationError catch (e) {
          if (e.revoked) break;
          if (!submitted || e.confirmed) failed.add(n);
        } on FormatException {
          if (!submitted) failed.add(n);
        }
      }
    } else if (notes.isNotEmpty) {
      try {
        await repo.bulk(action, notes.map((n) => n.id).toList());
        success = notes.length;
      } on StationError catch (e) {
        // An array error has no per-ID outcome or atomicity guarantee.
        if (!e.revoked && e.confirmed && notes.length == 1) {
          failed.add(notes.single);
        }
      } on FormatException {
        // Never offer to repeat a batch without an explicit rejection.
      }
    }
    if (active) await sync();
    return (
      success: success,
      failed: failed,
      uncertain: notes.length - success - failed.length
    );
  }
}
