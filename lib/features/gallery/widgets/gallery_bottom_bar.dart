import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/l10n.dart';
import '../../../shared/widgets/glass.dart';

class GalleryBottomBar extends StatelessWidget {
  const GalleryBottomBar({
    super.key,
    required this.section,
    required this.viewMode,
    required this.showViewPicker,
    required this.onSelectSection,
    required this.onToggleViewPicker,
    required this.onSelectViewMode,
    required this.onSearch,
  });

  /// 0 = 图库, 1 = 合集
  final int section;

  /// 'year', 'month', 'day', 'folder'
  final String viewMode;
  final bool showViewPicker;
  final ValueChanged<int> onSelectSection;
  final VoidCallback onToggleViewPicker;
  final ValueChanged<String> onSelectViewMode;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height < 490 ? 50.0 : 56.0;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Align(
        heightFactor: 1,
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: AnimatedSwitcher(
            duration: glassMotion(context, 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: showViewPicker
                ? _buildPickerBar(context, height)
                : _buildMainBar(context, height),
          ),
        ),
      ),
    );
  }

  Color _thumbColor(BuildContext context) {
    final dark = isNight(context);
    if (MediaQuery.highContrastOf(context)) {
      return Theme.of(context)
          .colorScheme
          .primary
          .withValues(alpha: dark ? 0.28 : 0.16);
    }
    return dark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.black.withValues(alpha: 0.09);
  }

  Widget _circleButton(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    required double size,
  }) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: GlassPanel(
        blur: true,
        radius: size / 2,
        child: SizedBox.square(
          dimension: size,
          child: Semantics(
            button: true,
            label: tooltip,
            child: InkWell(
              key: key,
              customBorder: const CircleBorder(),
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Icon(icon, size: 22, color: theme.colorScheme.onSurface),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainBar(BuildContext context, double height) {
    final colors = Theme.of(context).colorScheme;
    final innerHeight = height - 8;
    final pillRadius = BorderRadius.circular(innerHeight / 2);
    final items = [
      (
        CupertinoIcons.photo,
        CupertinoIcons.photo_fill_on_rectangle_fill,
        context.tr('图库')
      ),
      (
        CupertinoIcons.rectangle_stack,
        CupertinoIcons.rectangle_stack_fill,
        context.tr('合集')
      ),
    ];
    final activeIndex = section.clamp(0, 1);

    return Row(
      key: const ValueKey('gallery-bar-main'),
      children: [
        _circleButton(
          context,
          key: const ValueKey('gallery-view-toggle'),
          icon: Icons.grid_view_rounded,
          tooltip: context.tr('切换视图'),
          onTap: onToggleViewPicker,
          size: height,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GlassPanel(
            blur: true,
            radius: height / 2,
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: innerHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cell = constraints.maxWidth / items.length;
                  return Stack(
                    children: [
                      AnimatedPositioned(
                        left: activeIndex * cell,
                        width: cell,
                        top: 0,
                        bottom: 0,
                        duration: glassMotion(context, 240),
                        curve: Curves.easeOutCubic,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _thumbColor(context),
                            borderRadius: pillRadius,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < items.length; i++)
                            Expanded(
                              child: Semantics(
                                selected: activeIndex == i,
                                button: true,
                                child: InkWell(
                                  borderRadius: pillRadius,
                                  onTap: () {
                                    if (activeIndex != i) {
                                      HapticFeedback.selectionClick();
                                    }
                                    onSelectSection(i);
                                  },
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        activeIndex == i
                                            ? items[i].$2
                                            : items[i].$1,
                                        size: height > 52 ? 20 : 18,
                                        color: activeIndex == i
                                            ? colors.onSurface
                                            : colors.onSurfaceVariant,
                                      ),
                                      const SizedBox(height: 1),
                                      Flexible(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 4),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              items[i].$3,
                                              maxLines: 1,
                                              style: TextStyle(
                                                fontSize: 11,
                                                height: 1.15,
                                                fontWeight: activeIndex == i
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: activeIndex == i
                                                    ? colors.onSurface
                                                    : colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        _circleButton(
          context,
          key: const ValueKey('gallery-search-button'),
          icon: CupertinoIcons.search,
          tooltip: context.tr('搜索'),
          onTap: onSearch,
          size: height,
        ),
      ],
    );
  }

  Widget _buildPickerBar(BuildContext context, double height) {
    final colors = Theme.of(context).colorScheme;
    final innerHeight = height - 8;
    final pillRadius = BorderRadius.circular(innerHeight / 2);
    final modes = [
      ('year', context.tr('年'), 2),
      ('month', context.tr('月'), 2),
      ('day', context.tr('日'), 2),
      ('folder', context.tr('文件夹'), 3),
    ];
    const totalFlex = 9;
    final found = modes.indexWhere((m) => m.$1 == viewMode);
    final activeIndex = found >= 0 ? found : 2;
    var startFlex = 0;
    for (var i = 0; i < activeIndex; i++) {
      startFlex += modes[i].$3;
    }
    final activeFlex = modes[activeIndex].$3;

    return Row(
      key: const ValueKey('gallery-bar-picker'),
      children: [
        _circleButton(
          context,
          key: const ValueKey('gallery-view-toggle'),
          icon: CupertinoIcons.xmark,
          tooltip: context.tr('返回图库与合集'),
          onTap: onToggleViewPicker,
          size: height,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GlassPanel(
            blur: true,
            radius: height / 2,
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: innerHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final unit = constraints.maxWidth / totalFlex;
                  return Stack(
                    children: [
                      AnimatedPositioned(
                        left: startFlex * unit,
                        width: activeFlex * unit,
                        top: 0,
                        bottom: 0,
                        duration: glassMotion(context, 240),
                        curve: Curves.easeOutCubic,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _thumbColor(context),
                            borderRadius: pillRadius,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < modes.length; i++)
                            Expanded(
                              flex: modes[i].$3,
                              child: Semantics(
                                selected: activeIndex == i,
                                button: true,
                                child: InkWell(
                                  borderRadius: pillRadius,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    onSelectViewMode(modes[i].$1);
                                  },
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          modes[i].$2,
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: activeIndex == i
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: activeIndex == i
                                                ? colors.onSurface
                                                : colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
