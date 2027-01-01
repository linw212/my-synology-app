part of 'page.dart';

Widget _posterArtwork({
  required String title,
  required int seed,
  required String tag,
  Uint8List? bytes,
  Future<Uint8List?>? future,
  String? path,
  bool showTitleFallback = true,
}) {
  final hue =
      (title.runes.fold<int>(seed, (a, b) => (a * 31 + b) % 360)).toDouble();
  final fallback = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          HSLColor.fromAHSL(1, hue, .42, .36).toColor(),
          HSLColor.fromAHSL(1, (hue + 38) % 360, .44, .16).toColor(),
        ],
      ),
    ),
    child: showTitleFallback
        ? Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tag,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                    fontSize: 10,
                    color: Colors.white70,
                  ),
                ),
                const Spacer(),
                Flexible(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        height: 1.18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        : const SizedBox.shrink(),
  );

  if (bytes != null) {
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
  if (path != null) {
    return Stack(
      fit: StackFit.expand,
      children: [
        fallback,
        _Poster(key: ValueKey(path), path: path),
      ],
    );
  }
  if (future != null) {
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (_, snap) {
        final data = snap.data;
        if (data == null) return fallback;
        return Image.memory(
          data,
          cacheWidth: 560,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        );
      },
    );
  }
  return fallback;
}

class _CinemaHeroHeader extends StatelessWidget {
  const _CinemaHeroHeader({
    required this.title,
    required this.seed,
    required this.tag,
    this.subtitle,
    this.rating,
    this.year,
    this.posterBytes,
    this.posterFuture,
    this.posterPath,
    this.splitPoster = false,
    this.rounded = false,
    this.progress,
  });

  final String title, tag;
  final String? subtitle, rating, posterPath;
  final int seed;
  final int? year;
  final Uint8List? posterBytes;
  final Future<Uint8List?>? posterFuture;
  final bool splitPoster, rounded;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final bg = GlassLayout.background(isNight(context));
    final artwork = _posterArtwork(
      title: title,
      seed: seed,
      tag: tag,
      bytes: posterBytes,
      future: posterFuture,
      path: posterPath,
      showTitleFallback: false,
    );

    Widget content;
    if (splitPoster) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: artwork,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x9911141c),
                  const Color(0xc812151e),
                  bg,
                ],
                stops: const [0, .65, 1],
              ),
            ),
          ),
          Positioned(
            left: GlassLayout.gutter,
            right: GlassLayout.gutter,
            bottom: 18,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 92,
                    height: 134,
                    child: _posterArtwork(
                      title: title,
                      seed: seed,
                      tag: tag,
                      bytes: posterBytes,
                      future: posterFuture,
                      path: posterPath,
                      showTitleFallback: true,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: Colors.white,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                      if (rating != null || year != null) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (rating != null)
                              Text(
                                '$rating ${context.tr("分")}',
                                style: const TextStyle(
                                  color: Color(0xffffbe4f),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            if (year != null)
                              Text(
                                '$year',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      content = Stack(
        fit: StackFit.expand,
        children: [
          artwork,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x44000000),
                  Colors.transparent,
                  const Color(0xbb090c14),
                  rounded ? const Color(0xe0090c14) : bg,
                ],
                stops: const [0, .32, .78, 1],
              ),
            ),
          ),
          Positioned(
            left: GlassLayout.gutter,
            right: GlassLayout.gutter,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                    letterSpacing: -.5,
                    color: rounded || isNight(context)
                        ? Colors.white
                        : const Color(0xff131821),
                    shadows: rounded || isNight(context)
                        ? const [
                            Shadow(color: Color(0x66000000), blurRadius: 10)
                          ]
                        : null,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: rounded || isNight(context)
                          ? Colors.white70
                          : const Color(0xff3e434d),
                    ),
                  ),
                ],
                if (progress != null && progress! > 0) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progress!.clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: Colors.white24,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final sized = SizedBox(
      height: splitPoster ? 196 : 232,
      width: double.infinity,
      child: content,
    );
    return rounded
        ? ClipRRect(borderRadius: BorderRadius.circular(22), child: sized)
        : sized;
  }
}
