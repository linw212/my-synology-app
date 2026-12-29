import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'glass.dart';

class GlassDock extends StatefulWidget {
  const GlassDock(
      {super.key, required this.index, required this.onSelect, this.items, this.badges = const {}});
  final Map<int,int> badges;
  final List<(IconData, IconData, String)>? items;
  static List<(IconData, IconData, String)> destinations(BuildContext context) {
    final en = Localizations.localeOf(context).languageCode == 'en';
    return [
      (CupertinoIcons.house, CupertinoIcons.house_fill, en ? 'Home' : '首页'),
      (CupertinoIcons.folder, CupertinoIcons.folder_fill, en ? 'Files' : '文件'),
      (Icons.movie_outlined, Icons.movie, en ? 'Cinema' : '影视'),
      (
        CupertinoIcons.photo_on_rectangle,
        CupertinoIcons.photo_fill_on_rectangle_fill,
        en ? 'Photos' : '图库'
      ),
      (Icons.music_note_outlined, Icons.music_note, en ? 'Music' : '音乐'),
    ];
  }

  final int index;
  final ValueChanged<int> onSelect;
  @override
  State<GlassDock> createState() => _GlassDockState();
}

class _GlassDockState extends State<GlassDock> {
  Widget _icon(int index, Icon icon) {
    final count = widget.badges[index] ?? 0;
    if (count <= 0) return icon;
    return Badge(
      label: Text(count > 99 ? '99+' : '$count', semanticsLabel: '$count'),
      child: icon,
    );
  }
  int? hover;
  void select(int index) {
    if (widget.index != index) HapticFeedback.selectionClick();
    widget.onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.items ?? GlassDock.destinations(context);
    final current = hover ?? widget.index;
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Align(
            heightFactor: 1,
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 510),
                child: GlassPanel(
                    blur: true,
                    radius: 42,
                    padding: const EdgeInsets.all(5),
                    child: LayoutBuilder(builder: (context, limits) {
                      final cell = limits.maxWidth / tabs.length;
                      final height =
                          MediaQuery.sizeOf(context).height < 490 ? 48.0 : 58.0;
                      return GestureDetector(
                          onHorizontalDragUpdate: (d) {
                            final next = (d.localPosition.dx / cell)
                                .floor()
                                .clamp(0, tabs.length - 1);
                            if (hover != next) setState(() => hover = next);
                          },
                          onHorizontalDragCancel: () =>
                              setState(() => hover = null),
                          onHorizontalDragEnd: (_) {
                            select(hover ?? widget.index);
                            setState(() => hover = null);
                          },
                          child: SizedBox(
                              height: height,
                              child: Stack(children: [
                                AnimatedPositioned(
                                    left: current * cell,
                                    width: cell,
                                    top: 0,
                                    bottom: 0,
                                    curve: Curves.easeOutCubic,
                                    duration: glassMotion(
                                        context, hover == null ? 290 : 110),
                                    child: DecoratedBox(
                                        decoration: BoxDecoration(
                                            color: colors.primary.withValues(
                                                alpha: isNight(context)
                                                    ? .24
                                                    : .14),
                                            borderRadius:
                                                BorderRadius.circular(35),
                                            border: Border.all(
                                                color: Colors.white38)))),
                                Row(children: [
                                  for (var i = 0; i < tabs.length; i++)
                                    Expanded(
                                        child: Semantics(
                                            selected: widget.index == i,
                                            button: true,
                                            child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(35),
                                                onTap: () => select(i),
                                                child: SizedBox.expand(
                                                    child: Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                      AnimatedScale(
                                                          scale: current == i &&
                                                                  hover != null
                                                              ? 1.13
                                                              : 1,
                                                          duration: glassMotion(
                                                              context, 160),
                                                          child: _icon(i, Icon(
                                                              current == i
                                                                  ? tabs[i].$2
                                                                  : tabs[i].$1,
                                                              size: height > 50
                                                                  ? 24
                                                                  : 20,
                                                              color: current ==
                                                                      i
                                                                  ? colors
                                                                      .primary
                                                                  : colors
                                                                      .onSurface))),
                                                      const SizedBox(height: 2),
                                                      Flexible(
                                                          child: Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          2),
                                                              child: FittedBox(
                                                                  fit: BoxFit
                                                                      .scaleDown,
                                                                  child: Text(
                                                                      tabs[i]
                                                                          .$3,
                                                                      style: TextStyle(
                                                                          fontSize:
                                                                              11,
                                                                          height:
                                                                              1.2,
                                                                          fontWeight: FontWeight
                                                                              .w600,
                                                                          color: current == i
                                                                              ? colors.primary
                                                                              : colors.onSurface)))))
                                                    ])))))
                                ])
                              ])));
                    })))));
  }
}
