import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:we_pei_yang_flutter/commons/widgets/ios_window_viewport.dart';

import 'package:we_pei_yang_flutter/auth/view/login/widgets/auth_widgets.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';

void main() {
  testWidgets(
    'Duo regions follow the window through folding and rotation',
    (tester) async {
      const channel = EventChannel('com.twt.service/reserved_regions');
      final messenger = tester.binding.defaultBinaryMessenger;
      late MockStreamHandlerEventSink events;
      messenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(onListen: (_, sink) {
          events = sink;
        }),
      );
      addTearDown(() => messenger.setMockStreamHandler(channel, null));
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(951, 669);
      tester.view.padding = const FakeViewPadding(left: 54);
      tester.view.viewPadding = const FakeViewPadding(left: 54);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);

      late MediaQueryData page;
      late ViewportSpec spec;
      late IosWindowControls controls;
      await tester.pumpWidget(
        IosWindowViewport(
          backgroundColor: Colors.white,
          child: AdaptiveViewport(
            child: MaterialApp(
              onGenerateRoute: (settings) => PaneRoute(
                settings: settings,
                builder: (context) {
                  page = MediaQuery.of(context);
                  spec = AdaptiveViewport.of(context);
                  controls = IosWindowControls.maybeOf(context)!;
                  return const SizedBox.expand(key: Key('legacy-content'));
                },
              ),
            ),
          ),
        ),
      );
      final leftEdge = <String, Object>{
        'isIPhoneDuo': true,
        'width': 951.0,
        'height': 669.0,
        'verticalEdge': 'left',
        'regions': [
          {
            'kind': 'division',
            'left': 456.0,
            'top': 0.0,
            'right': 496.0,
            'bottom': 669.0,
          },
          {
            'kind': 'occlusion',
            'left': 0.0,
            'top': 0.0,
            'right': 64.0,
            'bottom': 120.0,
          },
        ],
      };
      events.success(leftEdge);
      await tester.pumpAndSettle();
      expect(controls.verticalEdge, AxisDirection.left);
      expect(tester.getTopLeft(find.byKey(const Key('legacy-content'))).dx, 64);
      expect(page.size, const Size(887, 669));
      expect(page.padding.left, 0);
      expect(page.viewPadding.left, 0);
      expect(page.viewInsets.bottom, 200);
      expect(page.displayFeatures.single.type, DisplayFeatureType.fold);
      expect(spec.leftPane!.right, 392);
      expect(spec.rightPane!.left, 432);
      await tester.tapAt(const Offset(444, 200));
      expect(AdaptiveViewport.lastPointerDown, const Offset(380, 200));

      events.success({...leftEdge, 'isIPhoneDuo': false});
      await tester.pumpAndSettle();
      expect(controls.isIPhoneDuo, isFalse);
      expect(controls.followSystemRotation, isFalse);
      expect(controls.verticalEdge, isNull);
      expect(controls.tabBarBounds(page, 4), isNull);
      expect(page.displayFeatures, isEmpty);
      expect(tester.getTopLeft(find.byKey(const Key('legacy-content'))).dx, 0);
      expect(page.padding.left, 54);
      expect(page.size, const Size(951, 669));
      events.success(leftEdge);
      await tester.pumpAndSettle();

      // Ignore the previous display's coordinates before the native resize
      // event arrives. A landscape cover should remain a single column.
      tester.view.physicalSize = const Size(678, 466);
      tester.view.padding = const FakeViewPadding(right: 84);
      tester.view.viewPadding = const FakeViewPadding(right: 84);
      await tester.pumpAndSettle();
      expect(page.size, const Size(594, 466));
      expect(page.displayFeatures, isEmpty);
      expect(spec.isSplit, isFalse);
      expect(AdaptiveViewport.lastPointerDown, isNull);
      expect(controls.followSystemRotation, isTrue);

      events.success({
        'isIPhoneDuo': true,
        'width': 678.0,
        'height': 466.0,
        'verticalEdge': 'right',
        'regions': [],
      });
      await tester.pumpAndSettle();
      expect(controls.verticalEdge, AxisDirection.right);

      // A horizontal fold is available to Flutter dialogs in inner portrait.
      tester.view.physicalSize = const Size(669, 951);
      tester.view.padding = const FakeViewPadding(top: 82, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 82, bottom: 34);
      events.success({
        'isIPhoneDuo': true,
        'width': 669.0,
        'height': 951.0,
        'verticalEdge': null,
        'regions': [
          {
            'kind': 'division',
            'left': 0.0,
            'top': 455.5,
            'right': 669.0,
            'bottom': 495.5,
          },
          {
            'kind': 'occlusion',
            'left': 525.0,
            'top': 0.0,
            'right': 669.0,
            'bottom': 82.0,
          },
        ],
      });
      await tester.pumpAndSettle();
      expect(page.size, const Size(669, 951));
      expect(page.padding.top, 82);
      expect(
        page.displayFeatures.first.bounds,
        const Rect.fromLTRB(0, 455.5, 669, 495.5),
      );
      expect(controls.verticalEdge, isNull);
      expect(controls.followSystemRotation, isTrue);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
      'Duo welcome paints to the edge while controls stay in the safe column',
      (tester) async {
    const data = MediaQueryData(
      size: Size(466, 678),
      padding: EdgeInsets.only(right: 84, bottom: 34),
      viewPadding: EdgeInsets.only(right: 84, bottom: 34),
      displayFeatures: [
        DisplayFeature(
          bounds: Rect.fromLTRB(382, 0, 466, 174),
          type: DisplayFeatureType.cutout,
          state: DisplayFeatureState.unknown,
        )
      ],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = data.size;
    addTearDown(tester.view.reset);
    const content = Rect.fromLTWH(0, 0, 382, 678);
    final controls = IosWindowControls(
        isIPhoneDuo: true,
        window: data.size,
        content: content,
        verticalEdge: AxisDirection.right,
        followSystemRotation: true,
        child: MaterialApp(
          onGenerateRoute: (settings) => PaneRoute(
            settings: settings,
            edgeToEdge: true,
            builder: (_) => const Scaffold(
              body: AuthBackground(
                  child: SafeArea(child: SizedBox.expand(key: Key('form')))),
            ),
          ),
        ));
    await tester.pumpWidget(WpyTheme(
        themeData: WpyThemeData.brightThemeList.first,
        child: MediaQuery(data: data, child: controls)));
    await tester.pumpAndSettle();
    expect(
        tester.getRect(find.byType(AuthBackground)), Offset.zero & data.size);
    expect(tester.getRect(find.byKey(const Key('form'))),
        const Rect.fromLTWH(0, 0, 382, 644));
    final pill = controls.tabBarBounds(data, 4)!;
    expect(pill, const Rect.fromLTWH(396, 428, 56, 204));
    expect(controls.tabBarBounds(data, 3)!.bottomCenter, pill.bottomCenter);
    expect(
        controls.tabBarBounds(
            data.copyWith(viewInsets: const EdgeInsets.only(bottom: 300)), 4),
        isNull);
    expect(controls.tabBarBounds(data.copyWith(size: const Size(320, 678)), 4),
        isNull);
    expect(tester.takeException(), isNull);
  });
}
