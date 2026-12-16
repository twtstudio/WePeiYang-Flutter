import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:we_pei_yang_flutter/schedule/model/course_provider.dart';
import 'package:we_pei_yang_flutter/schedule/model/edit_provider.dart';
import 'package:we_pei_yang_flutter/schedule/view/edit_widgets.dart';

void main() {
  for (final weekPicker in [true, false]) {
    final name = weekPicker ? 'week' : 'period';
    testWidgets('$name picker stays usable on a shorter display', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(669, 951);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => EditProvider()),
            ChangeNotifierProvider(create: (_) => CourseProvider()),
          ],
          child: WpyTheme(
            themeData: WpyThemeData.brightThemeList.first,
            child: AdaptiveViewport(
              child: MaterialApp(
                home: Scaffold(
                  body: ListView(
                    controller: scroll,
                    children: [
                      const SizedBox(height: 490),
                      TimeFrameWidget(0, false, scroll),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final triggers = find.textContaining('点击选择');
      await tester.tap(weekPicker ? triggers.first : triggers.last);
      await tester.pumpAndSettle();
      final wheel = find.byType(CupertinoPicker).first;
      expect(tester.getTopLeft(wheel).dy, greaterThan(466));

      tester.view
        ..physicalSize = const Size(678, 466)
        ..padding = const FakeViewPadding(left: 84, bottom: 34)
        ..viewPadding = const FakeViewPadding(left: 84, bottom: 34);
      await tester.pumpAndSettle();
      final card = find
          .descendant(
            of: find.byType(weekPicker ? WeekPicker : UnitPicker),
            matching: find.byType(Material),
          )
          .first;
      final rect = tester.getRect(card);
      expect(rect.left, greaterThanOrEqualTo(84));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(678));
      expect(rect.bottom, lessThanOrEqualTo(466 - 34 + 1e-6));
      expect(wheel.hitTestable(), findsOneWidget);
      if (weekPicker) {
        await tester.tap(find.text('单周'));
        await tester.pumpAndSettle();
        expect(find.text('单周').hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
