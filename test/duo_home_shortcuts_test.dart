import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:we_pei_yang_flutter/commons/widgets/ios_window_viewport.dart';
import 'package:we_pei_yang_flutter/home/view/wpy_page.dart';
import 'package:we_pei_yang_flutter/commons/widgets/w_button.dart';

void main() {
  for (final width in [466.0, 951.0]) {
    for (final duo in [true, false]) {
      testWidgets('Shortcuts at width $width, Duo $duo', (tester) async {
        SharedPreferences.setMockInitialValues({});
        await CommonPreferences.init();
        final size = Size(width, 669);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        String? opened;
        await tester.pumpWidget(WpyTheme(
          themeData: WpyThemeData.brightThemeList.first,
          child: IosWindowControls(
            isIPhoneDuo: duo,
            window: size,
            content: Rect.fromLTWH(0, 0, width - 84, size.height),
            verticalEdge: AxisDirection.right,
            followSystemRotation: duo,
            child: AdaptiveViewport(
              child: MaterialApp(
                home: Scaffold(
                    body: IosWindowContent(child: Builder(builder: (context) {
                  return Column(children: [
                    SliverCardsWidget(CommonPreferences.displayedTool.value,
                        wrap: width > 600),
                  ]);
                }))),
                onGenerateRoute: (settings) {
                  opened = settings.name;
                  return MaterialPageRoute<void>(
                      builder: (_) => const SizedBox());
                },
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        if (duo) {
          final items = CommonPreferences.displayedTool.value.take(7).toList();
          final positions = items
              .map((item) => tester.getCenter(find.ancestor(
                  of: find.text(item.label), matching: find.byType(WButton))))
              .toList();
          for (int i = 0; i < items.length; i++) {
            expect(positions[i].dy, positions[i < 4 ? 0 : 4].dy);
            expect(positions[i].dx, lessThan(width - 84));
            if (i % 4 > 0)
              expect(positions[i].dx, greaterThan(positions[i - 1].dx));
          }
          expect(positions[4].dy, greaterThan(positions.first.dy));
          expect(positions[4].dx, positions.first.dx);
          await tester.tap(find.text('入校码'));
          await tester.pumpAndSettle();
          expect(opened, items[1].route);
        } else if (width < 600) {
          expect(find.byType(ReorderableListView), findsOneWidget);
          expect(tester.getCenter(find.text('入校码')).dy,
              tester.getCenter(find.text('课程表')).dy);
        } else {
          expect(
              find.descendant(
                  of: find.byType(SliverCardsWidget),
                  matching: find.byType(Wrap)),
              findsOneWidget);
          expect(find.byType(GridView), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
