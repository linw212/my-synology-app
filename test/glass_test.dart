import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_synology_app/app/themes/app_theme.dart';
import 'package:my_synology_app/shared/widgets/glass.dart';
import 'package:my_synology_app/shared/widgets/glass_dock.dart';
import 'package:my_synology_app/shared/widgets/glass_lens.dart';

void main() {
  testWidgets('套件底栏仅标注正数并保留完整读屏数量', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(bottomNavigationBar:
      GlassDock(index:0,onSelect:(_){},badges:const {0:0,1:135},
        items:const [(Icons.apps,Icons.apps,'全部套件'),(Icons.save,Icons.save,'已安装')]))));
    expect(find.text('99+'),findsOneWidget);
    expect(find.text('0'),findsNothing);
    expect(find.bySemanticsLabel(RegExp('135')),findsOneWidget);
  });
  for (final theme in [SynoTheme.lightTheme, SynoTheme.darkTheme]) {
    testWidgets('内容卡片保持不透明，背景与卡片分层 ${theme.brightness}', (t) async {
      await t.pumpWidget(MaterialApp(
          theme: theme,
          home: const GlassScaffold(body: GlassPanel(child: Text('content')))));
      final panel = glassSurface(t.element(find.text('content')));
      expect(panel.color?.a, 1);
      expect(panel.boxShadow, isNull);
      expect(panel.border, isNull);
      expect(t.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          isNot(panel.color));
      expect(find.byType(GlassLens), findsNothing);
    });
  }
  testWidgets('胶囊导航拖动时预览，放手后只选择一次，点按仍可切换', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final changes = <int>[];
    await tester.pumpWidget(MaterialApp(
        theme: SynoTheme.lightTheme,
        home: StatefulBuilder(builder: (context, update) {
          return GlassScaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: GlassDock(
                  index: changes.lastOrNull ?? 0,
                  onSelect: (i) => update(() => changes.add(i))));
        })));
    await tester.pumpAndSettle();
    expect(find.byType(GlassLens), findsOneWidget);
    final finger =
        await tester.startGesture(tester.getCenter(find.text('Home')));
    await finger.moveBy(const Offset(45, 0));
    await tester.pump();
    await finger.moveTo(tester.getCenter(find.text('Music')));
    await tester.pump();
    expect(changes, isEmpty);
    await finger.up();
    await tester.pumpAndSettle();
    expect(changes, [4]);
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(changes, [4, 1]);
  });
  testWidgets('高对比度和减少动态效果下保持深色面板可读且可操作', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        theme: SynoTheme.darkTheme,
        home: MediaQuery(
            data: const MediaQueryData(
                highContrast: true, disableAnimations: true),
            child: GlassScaffold(
                body: Center(
                    child: GlassPanel(
                        blur: true,
                        onTap: () => taps++,
                        child: const Text('Test')))))));
    final context = tester.element(find.text('Test'));
    expect(glassMotion(context), Duration.zero);
    expect(
        glassSurface(context).gradient!.colors.every((c) => c.a == 1), isTrue);
    expect(find.byType(GlassLens), findsNothing);
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}
