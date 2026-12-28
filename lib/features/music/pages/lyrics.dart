import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../app/l10n.dart';
import '../../../core/music/audio_station.dart';
import '../../../core/music/music_cubit.dart';
import '../../../shared/widgets/glass.dart';

typedef LyricLine = ({Duration time, String text});

class Lyrics {
  final List<LyricLine> lines;
  Lyrics.parse(String raw) : lines = [] {
    final stamp = RegExp(r'\[(\d{1,4}):([0-5]\d)(?:[.:](\d{1,3}))?\]');
    final offset = RegExp(r'\[offset:([+-]?\d{1,8})\]', caseSensitive: false)
        .firstMatch(raw);
    final advance = int.parse(offset?[1] ?? '0');
    for (final row in const LineSplitter().convert(raw)) {
      final text = row.replaceAll(stamp, '').trim();
      if (text.isEmpty) continue;
      for (final match in stamp.allMatches(row)) {
        final time = Duration(
            minutes: int.parse(match[1]!),
            seconds: int.parse(match[2]!),
            milliseconds:
                int.parse((match[3] ?? '').padRight(3, '0')) - advance);
        lines.add((time: time.isNegative ? Duration.zero : time, text: text));
      }
    }
    lines.sort((a, b) => a.time.compareTo(b.time));
  }

  int active(Duration position) {
    int start = 0, end = lines.length;
    while (start < end) {
      final mid = (start + end) ~/ 2;
      if (lines[mid].time <= position) {
        start = mid + 1;
      } else {
        end = mid;
      }
    }
    return start - 1;
  }
}

class LyricsView extends StatefulWidget {
  final String raw;
  final Song song;
  const LyricsView(this.song, this.raw, {super.key});
  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  late final lyrics = Lyrics.parse(widget.raw);
  final scroll = ScrollController();
  bool follow = true;
  int? last;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final music = context.read<MusicCubit>();
    try {
      final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['lrc', 'txt'],
          withData: true);
      if (!mounted || result == null) return;
      final bytes = result.files.single.bytes;
      if (bytes == null || bytes.length > 256 * 1024) {
        throw const FormatException();
      }
      final text = utf8.decode(bytes).trim();
      if (text.isEmpty) throw const FormatException();
      music.shelf.setLyrics(widget.song, text);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr('导入失败，请选择不超过 256 KB 的 UTF-8 歌词'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicCubit>();
    final state = music.state;
    final active = lyrics.active(state.position);
    final extent = MediaQuery.textScalerOf(context).scale(18) * 2.8 + 12;
    if (follow && last != active) {
      last = active;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !follow || !scroll.hasClients) return;
        final target =
            (extent * active).clamp(0.0, scroll.position.maxScrollExtent);
        final duration = glassMotion(context);
        if (duration == Duration.zero) {
          scroll.jumpTo(target);
        } else {
          scroll.animateTo(target, duration: duration, curve: Curves.easeOut);
        }
      });
    }
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      if (lyrics.lines.isNotEmpty)
        Expanded(
            child: LayoutBuilder(
                builder: (_, box) =>
                    NotificationListener<ScrollStartNotification>(
                        onNotification: (n) {
                          if (n.dragDetails != null && follow) {
                            setState(() => follow = false);
                          }
                          return false;
                        },
                        child: ListView.builder(
                            controller: scroll,
                            itemCount: lyrics.lines.length,
                            itemExtent: extent,
                            padding: EdgeInsets.symmetric(
                                vertical: ((box.maxHeight - extent) / 2)
                                    .clamp(0.0, double.infinity)),
                            itemBuilder: (_, i) {
                              final line = lyrics.lines[i];
                              return InkWell(
                                  onTap: state.duration > Duration.zero &&
                                          state.error == null &&
                                          line.time <= state.duration
                                      ? () => music.seek(line.time)
                                      : null,
                                  child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(line.text,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 18,
                                              height: 1.3,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  DefaultTextStyle.of(context)
                                                      .style
                                                      .color
                                                      ?.withValues(
                                                          alpha: i == active
                                                              ? 1
                                                              : .54)))));
                            }))))
      else if (widget.raw.isNotEmpty)
        Expanded(
            child: SingleChildScrollView(
                child: Text(widget.raw,
                    style: const TextStyle(fontSize: 18, height: 1.6)))),
      if (!follow)
        TextButton(
            onPressed: () => setState(() {
                  last = null;
                  follow = true;
                }),
            child: Text(context.tr('回到当前行')))
      else
        TextButton.icon(
            onPressed: _import,
            icon: const Icon(Icons.file_open_outlined),
            label: Text(context.tr('导入歌词')))
    ]);
  }
}
