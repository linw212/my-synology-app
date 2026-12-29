import 'package:flutter/foundation.dart';
import 'package:my_synology_app/core/cinema/config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:my_synology_app/features/cinema/page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/api/synology_api.dart';
import 'package:my_synology_app/core/cinema/catalog.dart';
import 'package:my_synology_app/core/cinema/cubit.dart';
import 'package:my_synology_app/core/cinema/scan.dart';
import 'package:my_synology_app/core/cinema/video_station.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const file = CinemaItem(
      path: '/movie.mp4',
      title: 'Original',
      library: 'library',
      source: 'source');
  const lib = VideoLibrary(VideoKind.movie, 1, 'Films');
  final row = {'id': 2, 'library_id': 1, 'title': 'Film'};
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  CinemaCubit open([String server = 'nas', String user = 'user']) {
    final c = CinemaCubit(SynologyApi(Dio()), server, 'sid', user, prefs, () {})
      ..items.add(file)
      ..videoLibraries = [lib];
    addTearDown(c.close);
    return c;
  }

  test('local edits follow visible media, scoped across sessions and removable',
      () async {
    final c = open();
    final profile = c.fileProfile(file);
    await c.saveProfile(
        profile, 'Edited', 2025, 'Intro', Uint8List.fromList([1, 2]));
    expect(open().fileProfile(file).poster, [1, 2]);
    expect(open().fileProfile(file).year, 2025);
    expect(open('other').fileProfile(file).title, 'Original');
    expect(open('nas', 'other').fileProfile(file).title, 'Original');
    expect(file.title, 'Original');
    expect(identical(c.fileProfile(file).poster, c.fileProfile(file).poster),
        isTrue);
    c.items.clear();
    expect(c.fileProfile(file).title, 'Original');
    expect(c.fileProfile(file).poster, isNull);
    await expectLater(
        c.saveProfile(profile, 'Bad', null, '', null), throwsStateError);
    c.items.add(file);
    await c.saveProfile(profile, 'Original', null, '', null);
    expect(open().fileProfile(file).poster, isNull);
    expect(prefs.getKeys(), isEmpty);
  });
  test('station edits ignore stale libraries and mismatched rows', () async {
    final c = open();
    final profile = c.stationProfile(lib, row);
    await c.saveProfile(profile, 'Local', null, 'Note', null);
    expect(open().stationProfile(lib, row).title, 'Local');
    expect(c.stationProfile(lib, {...row, 'library_id': 3}).title, 'Film');
    c.videoLibraries = [];
    expect(c.stationProfile(lib, row).title, 'Film');
    await expectLater(
        c.saveProfile(profile, 'Bad', null, '', null), throwsStateError);
  });

  for (final type in ['anime', 'other']) {
    testWidgets('主动在线匹配入口和隐私限制 $type', (t) async {
      final c = open()
        ..videoLibraries = []
        ..sources = [
          CinemaSource(
              library: 'library',
              id: 'source',
              type: type,
              name: 'demo',
              path: '/video')
        ];
      await t.pumpWidget(MaterialApp(
          home: BlocProvider.value(value: c, child: const CinemaPage())));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.search));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Orig');
      await t.pumpAndSettle();
      await t.tap(find.text('Original'));
      await t.pumpAndSettle();
      await t.tap(find.text('编辑本机资料'));
      await t.pumpAndSettle();
      final button = find.text('在线匹配');
      if (type == 'other') {
        expect(button, findsNothing);
        return;
      }
      expect(button, findsOneWidget);
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('Bangumi'), findsWidgets);
      expect(find.text('搜索候选'), findsOneWidget);
      expect(prefs.getKeys(), isEmpty);
      c.cancel(hide: true);
      await t.pumpAndSettle();
      expect(find.text('搜索候选'), findsNothing);
    });
  }
  testWidgets('编辑时预览，保存后展示并可恢复原始资料', (t) async {
    final c = open()..videoLibraries = [];
    await t.pumpWidget(MaterialApp(
        home: BlocProvider.value(value: c, child: const CinemaPage())));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.search));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Orig');
    await t.pumpAndSettle();
    await t.tap(find.text('Original'));
    await t.pumpAndSettle();
    Future<void> press(String label) async {
      final target = find.text(label).last;
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await press('编辑本机资料');
    final fields = find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField));
    await t.enterText(fields.first, 'New title');
    await t.pump();
    expect(find.text('New title'), findsNWidgets(2));
    expect(c.fileProfile(file).title, 'Original');
    await press('保存');
    expect(c.fileProfile(file).title, 'New title');
    expect(find.text('New title'), findsWidgets);
    await press('编辑本机资料');
    await press('恢复原始资料（保留海报）');
    await press('保存');
    expect(c.fileProfile(file).title, 'Original');
  });

  if (!kIsWeb) {
    testWidgets('Android 编辑框支持手动截帧预览与错误提示', (t) async {
      final c = open()..videoLibraries = [];
      await t.pumpWidget(MaterialApp(
          home: BlocProvider.value(value: c, child: const CinemaPage())));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.search));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Orig');
      await t.pumpAndSettle();
      await t.tap(find.text('Original'));
      await t.pumpAndSettle();
      await t.tap(find.text('编辑本机资料'));
      await t.pumpAndSettle();
      expect(find.text('从视频截帧'), findsOneWidget);
      await t.ensureVisible(find.text('从视频截帧'));
      await t.tap(find.text('从视频截帧'));
      await t.pumpAndSettle();
      expect(find.text('无法从视频截取封面'), findsOneWidget);
      expect(prefs.getKeys(), isEmpty);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
