import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/home/view/cas_qr_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'userNumber': '3020000001'});
    await CommonPreferences.init();
  });

  Widget buildApp(Widget home) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => WpyTheme(
        themeData: WpyThemeData.themeList[0],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              ToastProvider.init(context);
              return Scaffold(body: Center(child: home));
            },
          ),
        ),
      ),
    );
  }

  void configurePhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  testWidgets('多次进入并退出后，点击刷新仅触发当前页面刷新一次', (tester) async {
    configurePhoneViewport(tester);
    final notifier = RefreshNotifier();
    addTearDown(notifier.dispose);

    var loadCount = 0;
    Future<String> fakeLoader(String sid) async {
      loadCount++;
      return 'qr-$sid-$loadCount';
    }

    // 模拟第 1、2 次进入并退出入校码页面
    for (var i = 0; i < 2; i++) {
      await tester.pumpWidget(
        buildApp(
          QRRegionWidget(
            key: ValueKey('entry-$i'),
            refreshNotifier: notifier,
            qrContentLoader: fakeLoader,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 退出页面（销毁旧的 QRRegionWidget）
      await tester.pumpWidget(buildApp(const SizedBox.shrink()));
      await tester.pumpAndSettle();
    }

    final countAfterExits = loadCount;
    expect(countAfterExits, 2);

    // 页面已退出，再通知刷新不应触发任何加载
    notifier.refresh();
    await tester.pumpAndSettle();
    expect(loadCount, countAfterExits);

    // 第 3 次进入入校码页面
    await tester.pumpWidget(
      buildApp(
        QRRegionWidget(
          key: const ValueKey('entry-2'),
          refreshNotifier: notifier,
          qrContentLoader: fakeLoader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(loadCount, 3);

    // 超过 1 秒节流时间后，手动触发一次刷新，只应刷新 1 次而不是 3 次
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    notifier.refresh();
    await tester.pumpAndSettle();
    expect(loadCount, 4);

    // 排空 FToast 弹窗关闭定时器
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('刷新进行中重复触发不会并发发起多次请求', (tester) async {
    configurePhoneViewport(tester);
    final notifier = RefreshNotifier();
    addTearDown(notifier.dispose);

    var loadCount = 0;
    final completer = Completer<String>();
    Future<String> slowLoader(String sid) {
      loadCount++;
      return completer.future;
    }

    await tester.pumpWidget(
      buildApp(
        QRRegionWidget(
          refreshNotifier: notifier,
          qrContentLoader: slowLoader,
        ),
      ),
    );
    await tester.pump();
    expect(loadCount, 1);

    // 请求尚未完成时连续触发刷新
    notifier.refresh();
    notifier.refresh();
    await tester.pump();
    expect(loadCount, 1);

    completer.complete('qr-done');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  });
}
