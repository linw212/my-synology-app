import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/core/music/audio_station.dart';
import 'package:my_synology_app/core/music/music_cubit.dart';
import 'package:my_synology_app/features/music/pages/lyrics.dart';
import 'package:my_synology_app/features/music/pages/music_page.dart';

class _Music extends MusicCubit {
  int toggles = 0;
  @override
  void toggle() => toggles++;

  _Music() : super(AudioStation(Dio(), 'https://nas.invalid', 'dummy')) {
    emit(const PlayerState(
        entryIds: [1],
        queue: [Song('1', 'title', album: '晨光')],
        playing: true));
  }
}

void main() {
  testWidgets('窄屏独立底栏关闭播放后仍可切换栏目和搜索', (t) async {
    final music = _Music();
    addTearDown(music.close);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.binding.setSurfaceSize(const Size(320, 600));
    await t.pumpWidget(MaterialApp(
        home: MultiBlocProvider(providers: [
      BlocProvider<MusicCubit>.value(value: music),
      BlocProvider(create: (_) => LibraryCubit(music.station, () {})),
    ], child: const MusicPage())));
    expect(find.byTooltip('正在播放'), findsOneWidget);
    await t.longPress(find.byTooltip('正在播放'));
    await t.pumpAndSettle();
    expect(music.toggles, 1);
    expect(find.byType(PlayerPage), findsNothing);
    await t.tap(find.byTooltip('正在播放'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlayerPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final song = music.state.song!;
    music.shelf
      ..remember(song)
      ..favorite(song)
      ..create('通勤')
      ..add('通勤', song);
    music.sleep(const Duration(minutes: 15));
    await t.pump();
    await t.tap(find.byTooltip('停止播放'));
    await t.pumpAndSettle();
    expect(music.state.song, isNull);
    expect(music.state.queue, isEmpty);
    expect(music.deadline, isNull);
    expect(music.shelf.recent, [song]);
    expect(music.shelf.favorites, [song]);
    expect(music.shelf.playlists['通勤'], [song]);
    expect(find.byTooltip('正在播放'), findsNothing);
    await t.tap(find.byTooltip('设置'));
    await t.pumpAndSettle();
    expect(find.text('定时停止'), findsOneWidget);
    await t.tap(find.byTooltip('音乐首页'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue);
  });
  testWidgets('窄屏音乐迷你条可以直接关闭，取消定时并保留收藏', (tester) async {
    final music = _Music();
    addTearDown(music.close);
    final song = music.state.song!;
    music.shelf.favorite(song);
    music.sleep(const Duration(minutes: 15));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 520));
    await tester.pumpWidget(MaterialApp(
        home: BlocProvider<MusicCubit>.value(
            value: music,
            child: const Scaffold(bottomNavigationBar: MiniPlayer()))));
    await tester.tap(find.byTooltip('停止播放'));
    await tester.pumpAndSettle();
    expect(music.state.song, isNull);
    expect(music.state.queue, isEmpty);
    expect(music.deadline, isNull);
    expect(music.shelf.liked(song), isTrue);
    expect(find.text(song.title), findsNothing);
    expect(find.byType(PlayerPage), findsNothing);
  });
  testWidgets('迷你条展开后可收藏，设置前台定时并清空队列', (tester) async {
    final music = _Music();
    addTearDown(music.close);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(MaterialApp(
        home: BlocProvider<MusicCubit>.value(
            value: music,
            child: const Scaffold(bottomNavigationBar: MiniPlayer()))));
    await tester.tap(find.text('title'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(music.shelf.liked(music.state.song!), isTrue);
    await tester.tap(find.byTooltip('定时停止'));
    await tester.pumpAndSettle();
    expect(find.text('定时仅在前台有效'), findsOneWidget);
    await tester.tap(find.text('15 分钟'));
    await tester.pumpAndSettle();
    expect(music.deadline, isNotNull);
    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('移除'));
    await tester.pumpAndSettle();
    expect(music.state.queue, isEmpty);
    expect(find.byType(PlayerPage), findsNothing);
    expect(find.byType(MiniPlayer), findsOneWidget);
  });
  test('LRC 支持多个时间戳、提前偏移与毫秒精度', () {
    final lyrics = Lyrics.parse(
        '[ti:test]\n[00:03.25][00:01.5]a\n[00:02.345]b\n[offset:+100]');
    expect(lyrics.lines.map((e) => e.text), ['a', 'b', 'a']);
    expect(lyrics.lines.map((e) => e.time.inMilliseconds), [1400, 2245, 3150]);
    expect(lyrics.active(const Duration(milliseconds: 1399)), -1);
    expect(lyrics.active(const Duration(milliseconds: 2245)), 1);
    expect(lyrics.active(const Duration(seconds: 8)), 2);
  });
  test('无时间戳回退为纯文本', () {
    expect(Lyrics.parse('a\nb').lines, isEmpty);
  });
  testWidgets('小屏无封面显示专辑首字，禁用动画与未知时长定位', (tester) async {
    final music = _Music();
    addTearDown(music.close);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 520));
    await tester.pumpWidget(MaterialApp(
        home: BlocProvider<MusicCubit>.value(
            value: music,
            child: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: PlayerPage()))));
    await tester.pumpAndSettle();
    expect(find.text('晨'), findsOneWidget);
    final pause = tester.widget<IconButton>(
        find.byWidgetPredicate((w) => w is IconButton && w.iconSize == 30));
    expect(pause.style?.backgroundColor?.resolve({}), const Color(0xff151722));
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
    await tester.binding.setSurfaceSize(const Size(520, 320));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('晨')).dx,
        lessThan(tester.getCenter(find.text('title')).dx));
    await tester.ensureVisible(find.byTooltip('歌词'));
    await tester.tap(find.byTooltip('歌词'));
    await tester.pumpAndSettle();
    expect(find.text('导入歌词'), findsOneWidget);
  });
}
