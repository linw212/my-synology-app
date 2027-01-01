import '../../../core/music/music_cubit.dart';
import '../../../shared/widgets/nas_problem.dart';
import '../../../shared/widgets/glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../../app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/gallery/bloc/gallery_bloc.dart';
import '../../../core/gallery/models/photo_item.dart';
import '../../../shared/widgets/syno_thumbnail.dart';
import 'photo_viewer_page.dart';
import '../../../core/auth/bloc/auth_bloc.dart';
import '../../../core/utils/session_error_helper.dart';

class PhotoFolders extends StatefulWidget {
  final bool shared;
  final ValueChanged<bool>? onSharedChanged;
  final VoidCallback? onExit;
  final double bottomPadding;
  const PhotoFolders({
    super.key,
    required this.shared,
    this.onSharedChanged,
    this.onExit,
    this.bottomPadding = 28,
  });
  @override
  State<PhotoFolders> createState() => PhotoFoldersState();
}

class PhotoFoldersState extends State<PhotoFolders> {
  final trail = <(int, String)>[];
  List<Map<String, dynamic>> folders = [];
  List<PhotoItem> photos = [];
  bool busy = false, more = false;
  String? error;
  int revision = 0;
  bool goUp() {
    if (trail.length <= 1) return false;
    trail.removeLast();
    _load();
    return true;
  }

  @override
  void didUpdateWidget(PhotoFolders oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shared != widget.shared) {
      trail.clear();
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    if (append && busy) return;
    final request = ++revision;
    final bloc = context.read<GalleryBloc>();
    final repo = bloc.repository;
    setState(() {
      busy = true;
      error = null;
      if (!append) {
        photos = [];
        folders = [];
        more = false;
      }
    });
    try {
      if (trail.isEmpty) {
        final root =
            await repo.rootFolder(bloc.server, bloc.sid, widget.shared);
        if (!mounted || revision != request) return;
        trail.add(
            (root, widget.shared ? context.tr('共享空间') : context.tr('个人空间')));
      }
      final id = trail.last.$1;
      final items = append
          ? folders
          : await repo.folders(bloc.server, bloc.sid, id, widget.shared);
      if (!mounted || revision != request) return;
      final images = await repo.folderPhotos(
          bloc.server, bloc.sid, id, widget.shared, photos.length);
      if (!mounted || revision != request) return;
      setState(() {
        folders = items;
        photos = [...photos, ...images];
        more = images.length == 100;
      });
    } catch (e) {
      if (mounted && revision == request) {
        if (SynologyErrorHelper.isSessionExpired(e)) {
          context.read<AuthBloc>().add(const AuthRefreshSession());
          return;
        }
        setState(() => error = SynologyErrorHelper.message(e));
      }
    } finally {
      if (mounted && revision == request) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = trail.length <= 1 && widget.onSharedChanged != null
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(children: [
              Expanded(
                child: GlassSegments<bool>(
                  groupValue: widget.shared,
                  children: {
                    false: Text(context.tr('个人空间')),
                    true: Text(context.tr('共享空间')),
                  },
                  onValueChanged: (value) {
                    if (value != null) widget.onSharedChanged!(value);
                  },
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: context.tr('刷新'),
                onPressed: busy ? null : _load,
                icon: const Icon(CupertinoIcons.arrow_clockwise),
              ),
            ]),
          )
        : ListTile(
            leading: trail.length > 1
                ? IconButton(
                    onPressed: goUp,
                    icon: const Icon(CupertinoIcons.chevron_back))
                : widget.onExit == null
                    ? null
                    : IconButton(
                        onPressed: widget.onExit,
                        icon: const Icon(CupertinoIcons.chevron_back)),
            title: Text(
                trail.isEmpty
                    ? context.tr(widget.shared ? '共享空间' : '个人空间')
                    : trail.last.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            trailing: IconButton(
                tooltip: context.tr('刷新'),
                onPressed: busy ? null : _load,
                icon: const Icon(CupertinoIcons.arrow_clockwise)),
          );

    return Column(children: [
      header,
      if (busy) const LinearProgressIndicator(),
      Expanded(
          child: CustomScrollView(slivers: [
        if (error != null)
          SliverToBoxAdapter(
              child: NasProblem(
                  message: error!,
                  retry: () {
                    if (trail.length <= 1) trail.clear();
                    _load();
                  })),
        if (folders.isNotEmpty)
          SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      crossAxisCount: MediaQuery.sizeOf(context).width < 355 ||
                              MediaQuery.textScalerOf(context).scale(14) > 18
                          ? 1
                          : 2,
                      mainAxisExtent:
                          36 + MediaQuery.textScalerOf(context).scale(42)),
                  itemCount: folders.length,
                  itemBuilder: (ctx, i) {
                    final item = folders[i];
                    final name = item['name'].toString().split('/').last;
                    return GlassPanel(
                        radius: 16,
                        child: InkWell(
                            onTap: () {
                              final id = int.tryParse(item['id'].toString());
                              if (id != null) {
                                trail.add((id, name));
                                _load();
                              }
                            },
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(children: [
                                  Icon(CupertinoIcons.folder_fill,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child: Text(name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis)),
                                ]))));
                  })),
        if (photos.isEmpty && folders.isEmpty && !busy && error == null)
          SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text(context.tr('此文件夹为空')))),
        SliverPadding(
            padding: EdgeInsets.fromLTRB(
                12, 8, 12, more ? 12 : widget.bottomPadding),
            sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 164,
                    crossAxisSpacing: 3,
                    mainAxisSpacing: 3),
                itemCount: photos.length,
                itemBuilder: (ctx, i) => InkWell(
                      onTap: () {
                        context.read<MusicCubit?>()?.pause();
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => PhotoViewerPage(
                                      photos: photos,
                                      initialIndex: i,
                                      buildOriginalUrl: (p) => p.originalUrl!,
                                    )));
                      },
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SynoThumbnail(
                              thumbnailUrl: photos[i].thumbnailUrl!,
                              fit: BoxFit.cover)),
                    ))),
        if (more)
          SliverToBoxAdapter(
              child: Padding(
                  padding: EdgeInsets.only(bottom: widget.bottomPadding),
                  child: TextButton(
                      onPressed: busy ? null : () => _load(append: true),
                      child: Text(context.tr('加载更多'))))),
      ])),
    ]);
  }
}
