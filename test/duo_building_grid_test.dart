import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:we_pei_yang_flutter/commons/widgets/ios_window_viewport.dart';
import 'package:we_pei_yang_flutter/commons/widgets/scroll_synchronizer.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_models.dart';
import 'package:we_pei_yang_flutter/studyroom/view/widget/building_grid_view.dart';

void main() {
  for (final width in [466.0, 951.0]) {
    for (final duo in [false, true]) {
      testWidgets('Building grid at width $width, Duo $duo', (tester) async {
        final size = Size(width, 669);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final buildings = List.generate(
            14, (i) => Building(100 + i, i == 1 ? '二教（45楼、46楼）' : '楼栋 $i', 1));
        Object? selected;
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
                  body: IosWindowContent(
                      child: Provider(
                          create: (_) => ScrollSynchronizer(),
                          child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 22),
                              child: BuildingGrid(buildings))))),
              onGenerateRoute: (settings) {
                selected = settings.arguments;
                return MaterialPageRoute<void>(
                    builder: (_) => const SizedBox());
              },
            )),
          ),
        ));
        await tester.pumpAndSettle();
        final grid = tester.widget<GridView>(find.byType(GridView));
        if (duo) {
          final columns =
              (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
                  .crossAxisCount;
          expect(columns, inInclusiveRange(3, 6));
          expect(tester.getTopLeft(find.text('楼栋 13')).dy,
              greaterThan(tester.getTopLeft(find.text('楼栋 0')).dy));
          expect(tester.getRect(find.byType(GridView)).right,
              lessThan(width - 84));
        } else {
          expect(grid.gridDelegate,
              isA<SliverGridDelegateWithMaxCrossAxisExtent>());
          expect(tester.getRect(find.byType(GridView)).right, width - 22);
        }
        await tester.tap(find.text('二教（45楼、46楼）'));
        await tester.pumpAndSettle();
        expect(selected, 101);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
