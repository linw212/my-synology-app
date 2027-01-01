import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_photos_api.dart';
import 'package:my_synology_app/core/gallery/bloc/gallery_bloc.dart';
import 'package:my_synology_app/core/gallery/repositories/gallery_repository.dart';
import 'package:my_synology_app/features/gallery/pages/gallery_page.dart';
import 'package:my_synology_app/features/gallery/widgets/gallery_bottom_bar.dart';

Finder photo(int id) => find.byKey(ValueKey('media-$id'));

Future<void> gallery(WidgetTester tester,
    [String mode = 'day', Completer<void>? nextPage]) async {
  tester.view.physicalSize = const Size(360, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  var page = 0;
  final dio = Dio()
    ..interceptors.add(InterceptorsWrapper(onRequest: (r, h) async {
      final offset = nextPage == null ? 0 : page++ * 100;
      if (offset > 0) await nextPage?.future;
      h.resolve(Response(requestOptions: r, data: {
        'success': true,
        'data': {
          'list': [
            for (int i = offset + 1;
                i <= (nextPage == null ? 80 : 140) && i <= offset + 100;
                i++)
              {
                'id': i,
                'name': 'album$i',
                'filename': '$i.jpg',
                'type': 'photo',
                'time': i <= 4 ? 1700000000 : 1600000000
              }
          ]
        }
      }));
    }));
  final bloc = GalleryBloc(
      repository: GalleryRepository(SynologyPhotosApi(dio)),
      server: 'http://127.0.0.1:1',
      sid: 'fake');
  addTearDown(bloc.close);
  await tester.pumpWidget(MaterialApp(
      home: BlocProvider.value(value: bloc, child: const GalleryPage())));
  await tester.pumpAndSettle();
  if (mode == 'album') {
    await tester.tap(find.text('合集'));
    await tester.pumpAndSettle();
    bloc.add(GalleryOpenAlbum(albumId: '1', albumName: 'album1'));
  } else if (mode == 'search') {
    bloc.add(GallerySearch(keyword: 'jpg'));
  } else if (mode != 'day') {
    bloc.add(GalleryChangeViewMode(viewMode: mode));
  }
  await tester.pumpAndSettle();
}

Future<TestGesture> hold(WidgetTester tester, int id) async {
  final gesture = await tester.startGesture(tester.getCenter(photo(id)));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
  return gesture;
}

void main() {
  for (final mode in ['day', 'album']) {
    testWidgets('首次长按轻微移动不改变网格位置或误选 $mode', (t) async {
      await gallery(t, mode);
      final at = t.getCenter(photo(1));
      final drag = await hold(t, 1);
      expect(t.getCenter(photo(1)), at);
      await drag.moveBy(const Offset(4, 0));
      await t.pump();
      await drag.up();
      await t.pumpAndSettle();
      expect(find.text('已选择 1 项'), findsOneWidget);
    });
  }

  testWidgets('底栏图库切换合集，多选时最后一行位于操作栏上方', (tester) async {
    await gallery(tester);
    final bottomBar = find.byType(GalleryBottomBar);
    expect(find.text('时间线'), findsNothing);
    expect(find.descendant(of: bottomBar, matching: find.text('图库')),
        findsOneWidget);
    await tester.tap(find.descendant(of: bottomBar, matching: find.text('合集')));
    await tester.pumpAndSettle();
    for (final label in ['相册', '文件夹', '共享空间']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.descendant(of: bottomBar, matching: find.text('图库')));
    await tester.pumpAndSettle();
    await tester.longPress(photo(1));
    await tester.pumpAndSettle();
    expect(find.text('合集'), findsNothing);
    final position = Scrollable.of(tester.element(photo(1))).position;
    for (var i = 0; i < 3; i++) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    expect(tester.getBottomLeft(photo(80)).dy,
        lessThan(tester.getTopLeft(find.text('删除')).dy));
    await tester.tap(find.byTooltip(
        MaterialLocalizations.of(tester.element(photo(80)))
            .closeButtonTooltip));
    await tester.pumpAndSettle();
    expect(find.text('合集'), findsOneWidget);
    expect(find.text('删除'), findsNothing);
  });

  for (final mode in ['day', 'month', 'year', 'album', 'search']) {
    testWidgets('$mode 长按滑选可跨行或跨组，回滑时保留原选项', (tester) async {
      await gallery(tester, mode);
      await tester.longPress(photo(5));
      await tester.pumpAndSettle();
      final drag = await hold(tester, 2);
      await drag.moveTo(tester.getCenter(photo(6)));
      await tester.pump();
      expect(find.text('已选择 5 项'), findsOneWidget);
      await drag.moveTo(tester.getCenter(photo(3)));
      await drag.up();
      await tester.pump();
      expect(find.text('已选择 3 项'), findsOneWidget);
      await tester.tap(photo(5));
      await tester.pump();
      expect(find.text('已选择 2 项'), findsOneWidget);
    });
  }
  testWidgets('从已选照片滑动取消选择，清空后回滑可恢复', (tester) async {
    await gallery(tester);
    await tester.longPress(photo(1));
    await tester.pumpAndSettle();
    await tester.tap(photo(3));
    await tester.pump();
    final drag = await hold(tester, 1);
    await drag.moveTo(tester.getCenter(photo(3)));
    await tester.pump();
    expect(find.text('已选择 0 项'), findsOneWidget);
    await drag.moveTo(tester.getCenter(photo(2)));
    await drag.up();
    await tester.pump();
    expect(find.text('已选择 1 项'), findsOneWidget);
    await tester.tap(photo(3));
    await tester.pumpAndSettle();
    expect(find.text('全选'), findsNothing);
  });
  testWidgets('年视图在右边缘连续横滚滑选', (tester) async {
    await gallery(tester, 'year');
    final drag = await hold(tester, 5);
    final row = Scrollable.of(tester.element(photo(5)));
    await drag.moveTo(Offset(359, tester.getCenter(photo(5)).dy));
    for (int i = 0; i < 75; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(row.position.pixels, greaterThan(500));
    final count = tester.widget<Text>(find.textContaining('已选择 ')).data!;
    expect(int.parse(count.split(' ')[1]), greaterThan(7));
  });

  testWidgets('保留单张照片的无障碍长按操作', (tester) async {
    await gallery(tester);
    expect(
        tester.getSemantics(photo(1)), isSemantics(hasLongPressAction: true));
  });

  testWidgets('短滑保持原有滚动行为', (tester) async {
    await gallery(tester);
    final position = Scrollable.of(tester.element(photo(3))).position;
    await tester.drag(photo(3), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(find.text('全选'), findsNothing);
  });

  testWidgets('手指停在旧页底部，延迟加载下一页后继续滚动和滑选', (tester) async {
    final nextPage = Completer<void>();
    await gallery(tester, 'day', nextPage);
    final drag = await hold(tester, 1);
    final list = find.byKey(const PageStorageKey('timeline-3'));
    final position = Scrollable.of(tester.element(photo(1))).position;
    await drag.moveTo(tester.getRect(list).bottomCenter);
    for (int i = 0; i < 65; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final end = position.pixels;
    expect(end, position.maxScrollExtent);
    nextPage.complete();
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(end));
    final count = tester.widget<Text>(find.textContaining('已选择 ')).data!;
    expect(int.parse(count.split(' ')[1]), greaterThan(100));
  });

  testWidgets('滑选期间忽略第二指点按照片、全选与删除，抬手后恢复', (tester) async {
    await gallery(tester);
    final drag = await hold(tester, 1);
    await drag.moveTo(tester.getCenter(photo(2)));
    await tester.pump();
    for (final target in [photo(3), find.text('全选'), find.text('删除')]) {
      await tester.tapAt(tester.getCenter(target));
      await tester.pump();
      expect(find.text('已选择 2 项'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    }
    await drag.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pump();
    expect(find.text('已选择 80 项'), findsOneWidget);
  });

  for (final cancel in [false, true]) {
    testWidgets('边缘停留持续滚动，起点回收后仍可滑选，${cancel ? "取消" : "松手"}即停', (tester) async {
      await gallery(tester);
      final drag = await hold(tester, 1);
      final list = find.byKey(const PageStorageKey('timeline-3'));
      final position = Scrollable.of(tester.element(photo(1))).position;
      await drag.moveTo(tester.getRect(list).bottomCenter + const Offset(0, 8));
      for (int i = 0; i < 110; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(photo(1), findsNothing);
      final count = tester.widget<Text>(find.textContaining('已选择 ')).data!;
      expect(int.parse(count.split(' ')[1]), greaterThan(24));
      await drag.moveTo(tester.getCenter(list));
      await tester.pump();
      await drag.moveTo(tester.getRect(list).topCenter + const Offset(0, 8));
      final bottom = position.pixels;
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(position.pixels, lessThan(bottom));
      if (cancel) {
        await drag.cancel();
      } else {
        await drag.up();
      }
      final end = position.pixels;
      await tester.pump(const Duration(milliseconds: 300));
      // 工具栏折叠后新露出的缩略图会调度零延迟请求。
      await tester.pumpAndSettle();
      expect(position.pixels, end);
    });
  }
}
