import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/file/bloc/file_bloc.dart';
import 'package:my_synology_app/core/file/models/file_item.dart';
import 'package:my_synology_app/core/file/repositories/file_repository.dart';
import 'package:my_synology_app/features/files/pages/files_page.dart';

class _Folders implements FileRepository {
  Completer<void>? gate;
  @override
  Future<FileListResult<SharedFolder>> listSharedFolders(
          {required String server,
          required String sid,
          int offset = 0,
          int limit = 50}) async =>
      const FileListResult(
          items: [SharedFolder(path: '/home', name: 'home')],
          total: 1,
          offset: 0);

  @override
  Future<FileListResult<FileItem>> listFiles(
      {required String server,
      required String sid,
      required String folderPath,
      int offset = 0,
      int limit = 50,
      String? sortBy,
      String? sortDirection}) async {
    if (offset > 0) await gate?.future;
    final total = folderPath == '/home' ? 100 : 0;
    return FileListResult(
        items: List.generate(
            (total - offset).clamp(0, limit),
            (i) => FileItem(
                path: '/home/${offset + i}',
                name: 'Folder ${offset + i}',
                isDir: true)),
        total: total,
        offset: offset);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('分页未返回时进入子目录再返回仍能加载下一页', (t) async {
    final repo = _Folders()..gate = Completer<void>();
    final bloc = FileBloc(repository: repo, server: 's', sid: 'x');
    addTearDown(bloc.close);
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: bloc, child: const FilesPage())));
    await t.pumpAndSettle();
    await t.tap(find.text('home').first);
    await t.pumpAndSettle();
    final scroll = Scrollable.of(t.element(find.text('Folder 0'))).position;
    scroll.jumpTo(scroll.maxScrollExtent);
    for (int i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 30));
    }
    final item = find.text('Folder 48');
    await t.tap(item);
    await t.pumpAndSettle();
    await t.tap(find.byIcon(CupertinoIcons.chevron_back).first);
    for (int i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 30));
    }
    repo.gate!.complete();
    for (int i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 30));
    }
    expect((bloc.state as FileListLoaded).files.length, 100);
  });

  testWidgets('directory restores scroll after opening a paginated child',
      (tester) async {
    final bloc = FileBloc(repository: _Folders(), server: 'test', sid: 'test');
    addTearDown(bloc.close);
    await tester.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: bloc, child: const FilesPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('home').first);
    await tester.pumpAndSettle();
    final target = find.text('Folder 65');
    await tester.scrollUntilVisible(target, 350,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    final y = tester.getTopLeft(target).dy;
    await tester.tap(target);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.chevron_back).first);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(target).dy, closeTo(y, 1));
    expect(find.byIcon(CupertinoIcons.square_grid_2x2), findsOneWidget);
  });
}
