part of 'music_page.dart';

const _rose = Color(0xffef365f);

class _MusicDock extends StatelessWidget {
  const _MusicDock(this.tab, this.select);
  final int tab;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicCubit>();
    final state = music.state;
    final song = state.song;
    final night = isNight(context);
    final buttons = [
      ('音乐首页', CupertinoIcons.house_fill),
      ('音乐库', CupertinoIcons.music_note_list),
      ('设置', CupertinoIcons.gear_solid)
    ];
    return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(8, 4, 8, 10),
        child: Align(
            heightFactor: 1,
            child: ClipRRect(
                borderRadius: BorderRadius.circular(44),
                child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Material(
                        color: night
                            ? const Color(0xda303034)
                            : const Color(0xeefafafa),
                        shape: StadiumBorder(
                            side: BorderSide(
                                color:
                                    night ? Colors.white24 : Colors.black12)),
                        child: Padding(
                            padding: const EdgeInsets.all(5),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              for (final (i, button) in buttons.indexed)
                                Semantics(
                                    selected: i == tab,
                                    child: AnimatedContainer(
                                        duration: glassMotion(context),
                                        decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: i == tab
                                                ? _rose.withValues(alpha: .17)
                                                : Colors.transparent),
                                        child: IconButton(
                                            tooltip: context.tr(button.$1),
                                            onPressed: () => select(i),
                                            icon: Icon(button.$2),
                                            color: i == tab ? _rose : null,
                                            style: IconButton.styleFrom(
                                                minimumSize:
                                                    const Size(52, 48))))),
                              if (song != null) ...[
                                const SizedBox(
                                    height: 24,
                                    child: VerticalDivider(width: 10)),
                                Tooltip(
                                    message: context.tr('正在播放'),
                                    child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () => nowPlaying(context),
                                        onLongPress: music.toggle,
                                        child: SizedBox.square(
                                            dimension: 48,
                                            child: Stack(
                                                alignment: Alignment.center,
                                                children: [
                                                  SizedBox.square(
                                                      dimension: 44,
                                                      child: CircularProgressIndicator(
                                                          color: _rose,
                                                          backgroundColor:
                                                              Colors.grey
                                                                  .withValues(
                                                                      alpha:
                                                                          .32),
                                                          strokeWidth: 2,
                                                          value: state.duration
                                                                      .inMilliseconds >
                                                                  0
                                                              ? (state.position
                                                                          .inMilliseconds /
                                                                      state
                                                                          .duration
                                                                          .inMilliseconds)
                                                                  .clamp(0, 1)
                                                              : 0)),
                                                  Hero(
                                                      tag: music,
                                                      child: ClipOval(
                                                          child: PlayerArt(
                                                              song, 39,
                                                              bytes:
                                                                  state.art))),
                                                  if (!state.playing)
                                                    const IgnorePointer(
                                                        child: CircleAvatar(
                                                            radius: 12,
                                                            backgroundColor:
                                                                Colors.black54,
                                                            child: Icon(
                                                                Icons
                                                                    .play_arrow,
                                                                size: 18,
                                                                color: Colors
                                                                    .white)))
                                                ])))),
                                IconButton(
                                    onPressed: music.stop,
                                    tooltip: context.tr('停止播放'),
                                    icon: const Icon(CupertinoIcons.xmark,
                                        size: 18))
                              ]
                            ])))))));
  }
}

class _MusicSpace extends StatelessWidget {
  const _MusicSpace(
      {required this.tab, required this.dock, required this.browse});
  final int tab;
  final Widget? dock;
  final ValueChanged<String> browse;
  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryCubit>();
    final music = context.read<MusicCubit>();
    context.select<MusicCubit, int>((m) => m.shelf.revision);
    final night = isNight(context);
    final state = lib.state;
    final songs = state.items;
    final recent = music.shelf.recent;
    void collection(String name) =>
        _open(context, _Collection(name, recent: name == '最近播放'));
    Widget group(List<(IconData, String, VoidCallback)> entries) => Material(
        color: GlassLayout.card(night),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, row) in entries.indexed) ...[
            if (i > 0) const Divider(indent: 52, height: 1),
            ListTile(
                minLeadingWidth: 22,
                leading: Icon(row.$1, color: _rose),
                title: Text(context.tr(row.$2),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: row.$3,
                trailing: const Icon(CupertinoIcons.chevron_right, size: 16))
          ]
        ]));
    final pages = <Widget>[
      if (tab == 0) ...[
        _MixCards(songs: songs, collection: collection),
        if (state.loading) const LinearProgressIndicator(color: _rose),
        if (state.error != null)
          NasProblem(message: state.error!, retry: lib.retry),
        if (!state.loading && songs.isEmpty && state.error == null)
          Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(context.tr('曲库为空，请检查音乐索引与访问权限'))),
        if (recent.isNotEmpty || songs.isNotEmpty) ...[
          const SizedBox(height: 22),
          _heading(
              context,
              recent.isEmpty ? '随便听听' : '最近播放',
              IconButton(
                  tooltip: context.tr(recent.isEmpty ? '全部歌曲' : '查看最近播放'),
                  onPressed: () =>
                      recent.isEmpty ? browse('歌曲') : collection('最近播放'),
                  icon: const Icon(CupertinoIcons.chevron_right, size: 18))),
          for (var i = 0;
              i < 4 && i < (recent.isEmpty ? songs : recent).length;
              i++)
            _Track(recent.isEmpty ? songs : recent, i,
                recent: recent.isNotEmpty)
        ],
        if (songs.isNotEmpty) ...[
          const SizedBox(height: 18),
          _heading(
              context,
              '专辑精选',
              IconButton(
                  onPressed: () => browse('专辑'),
                  tooltip: context.tr('全部专辑'),
                  icon: const Icon(CupertinoIcons.chevron_right, size: 18))),
          _Albums(_groups(songs, byArtist: false))
        ]
      ] else if (tab == 1) ...[
        group([
          (CupertinoIcons.music_note, '全部歌曲', () => browse('歌曲')),
          (CupertinoIcons.mic, '全部歌手', () => browse('艺人')),
          (CupertinoIcons.music_albums, '全部专辑', () => browse('专辑')),
        ]),
        const SizedBox(height: 20),
        group([
          (
            CupertinoIcons.music_note_list,
            '歌单',
            () => _open(context, const _Playlists())
          ),
          (CupertinoIcons.heart, '收藏', () => collection('我的收藏')),
          (CupertinoIcons.clock, '最近播放', () => collection('最近播放'))
        ])
      ] else ...[
        const _MusicPreferences(),
      ]
    ];
    return Scaffold(
        backgroundColor: GlassLayout.background(night),
        extendBody: true,
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            scrolledUnderElevation: 0,
            leading: const BackButton(),
            centerTitle: true,
            title: Text(context.tr(['音乐', '音乐库', '设置'][tab]),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              if (tab != 2)
                IconButton.filledTonal(
                    tooltip: context.tr('搜索'),
                    onPressed: () => browse('搜索'),
                    icon: const Icon(CupertinoIcons.search)),
              const SizedBox(width: 12)
            ]),
        bottomNavigationBar: dock,
        body: SafeArea(
            top: false,
            bottom: false,
            child: RefreshIndicator.adaptive(
                onRefresh: lib.load,
                notificationPredicate: (n) => tab == 0 && n.depth == 0,
                child: ListView(
                    key: PageStorageKey(('music', tab)),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(16, 14, 16,
                        110 + MediaQuery.viewPaddingOf(context).bottom),
                    children: pages))));
  }
}

class _MixCards extends StatelessWidget {
  const _MixCards({required this.songs, required this.collection});
  final List<Song> songs;
  final ValueChanged<String> collection;
  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        '漫游',
        CupertinoIcons.shuffle,
        const Color(0xff987fcf),
        const Color(0xff362654)
      ),
      (
        '收藏',
        CupertinoIcons.heart_fill,
        const Color(0xffffac44),
        const Color(0xffff493e)
      ),
      (
        '最近播放',
        CupertinoIcons.clock_fill,
        const Color(0xff4fc790),
        const Color(0xff134944)
      ),
    ];
    final covers =
        _groups(songs, byArtist: false).take(4).map((e) => e.first).toList();
    return SizedBox(
        height: 172,
        child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cards.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final (name, icon, from, to) = cards[i];
              return SizedBox(
                  width: 140,
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Stack(fit: StackFit.expand, children: [
                        DecoratedBox(
                            decoration: BoxDecoration(
                                gradient: LinearGradient(
                                    begin: Alignment.topRight,
                                    end: Alignment.bottomLeft,
                                    colors: [from, to]))),
                        if (i == 0 && covers.isNotEmpty)
                          OverflowBox(
                              maxWidth: 188,
                              maxHeight: 188,
                              child: Transform.rotate(
                                  angle: -.14,
                                  child: Wrap(children: [
                                    for (int j = 0; j < 4; j++)
                                      SizedBox.square(
                                          dimension: 94,
                                          child: Center(
                                              child: _Cover(
                                                  covers[j % covers.length],
                                                  94)))
                                  ])))
                        else
                          Center(
                              child:
                                  Icon(icon, color: Colors.white60, size: 52)),
                        const DecoratedBox(
                            decoration: BoxDecoration(
                                gradient: LinearGradient(
                                    begin: Alignment.center,
                                    end: Alignment.bottomCenter,
                                    colors: [
                              Colors.transparent,
                              Colors.black45
                            ]))),
                        Positioned(
                            bottom: 15,
                            left: 14,
                            right: 10,
                            child: Text(context.tr(name),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold))),
                        Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                                onTap: i == 0
                                    ? (songs.isEmpty
                                        ? null
                                        : () => _start(context,
                                            List<Song>.of(songs)..shuffle(), 0))
                                    : () =>
                                        collection(i == 1 ? '我的收藏' : '最近播放')))
                      ])));
            }));
  }
}

class _MusicPreferences extends StatefulWidget {
  const _MusicPreferences();
  @override
  State<_MusicPreferences> createState() => _MusicPreferencesState();
}

class _MusicPreferencesState extends State<_MusicPreferences> {
  @override
  Widget build(BuildContext context) {
    final music = context.read<MusicCubit>();
    final (song, deadline) = context.select<MusicCubit, (Song?, DateTime?)>(
        (m) => (m.state.song, m.deadline));
    return Material(
        color: GlassLayout.card(isNight(context)),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          ListTile(
              leading: const Icon(CupertinoIcons.timer, color: _rose),
              title: Text(context.tr('定时停止')),
              subtitle: Text(song == null
                  ? context.tr('当前没有播放')
                  : deadline == null
                      ? _title(context, song)
                      : TimeOfDay.fromDateTime(deadline).format(context)),
              onTap: song == null ? null : () => musicTimer(context, music)),
          const Divider(height: 1, indent: 52),
          ListTile(
              leading: const Icon(CupertinoIcons.photo, color: _rose),
              title: Text(context.tr('清除封面缓存')),
              trailing: Text(
                  '${(music.station.artworkBytes / 1048576).toStringAsFixed(1)} MB'),
              onTap: () => setState(music.station.clearArtwork)),
          if (song != null)
            ListTile(
                leading: const Icon(CupertinoIcons.stop_circle, color: _rose),
                title: Text(context.tr('停止播放')),
                onTap: music.stop),
        ]));
  }
}
