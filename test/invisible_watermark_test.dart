import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/invisible_watermark.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CommonPreferences.init();
  });

  group('InvisibleWatermarkOverlay 格式化与状态联动', () {
    test('formatWatermarkText 过滤无效 UID 并格式化有效 UID', () {
      expect(InvisibleWatermarkOverlay.formatWatermarkText(''), isNull);
      expect(InvisibleWatermarkOverlay.formatWatermarkText('   '), isNull);
      expect(InvisibleWatermarkOverlay.formatWatermarkText('0'), isNull);
      expect(InvisibleWatermarkOverlay.formatWatermarkText('null'), isNull);
      expect(InvisibleWatermarkOverlay.formatWatermarkText('NULL'), isNull);
      expect(
        InvisibleWatermarkOverlay.formatWatermarkText(' 123456 '),
        'UID 123456',
      );
    });

    test('CommonPreferences.lakeUid 写入、清空与 clearAllPrefs 会同步通知', () {
      expect(CommonPreferences.lakeUidNotifier.value, '');

      CommonPreferences.lakeUid.value = '654321';
      expect(CommonPreferences.lakeUidNotifier.value, '654321');

      CommonPreferences.lakeUid.clear();
      expect(CommonPreferences.lakeUidNotifier.value, '');

      CommonPreferences.lakeUid.value = '998877';
      expect(CommonPreferences.lakeUidNotifier.value, '998877');

      CommonPreferences.clearAllPrefs();
      expect(CommonPreferences.lakeUidNotifier.value, '');
    });
  });

  group('InvisibleWatermarkOverlay 渲染、交互与像素级验证', () {
    Future<({int changedPixels, int maxDelta})> measurePixelDiff(
      WidgetTester tester, {
      required Color backgroundColor,
      required Brightness brightness,
      required String uid,
    }) async {
      final boundaryKey = GlobalKey();
      final uidNotifier = ValueNotifier<String>(uid);
      addTearDown(uidNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: RepaintBoundary(
            key: boundaryKey,
            child: InvisibleWatermarkOverlay(
              uidListenable: uidNotifier,
              child: ColoredBox(
                color: backgroundColor,
                child: const SizedBox(width: 240, height: 180),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final boundary = boundaryKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final byteData = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1.0);
        try {
          return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
      });

      expect(byteData, isNotNull);
      final bytes = byteData!.buffer.asUint8List();
      final bgR = (backgroundColor.r * 255).round();
      final bgG = (backgroundColor.g * 255).round();
      final bgB = (backgroundColor.b * 255).round();

      var changedPixels = 0;
      var maxDelta = 0;
      for (var i = 0; i < bytes.length; i += 4) {
        final dr = (bytes[i] - bgR).abs();
        final dg = (bytes[i + 1] - bgG).abs();
        final db = (bytes[i + 2] - bgB).abs();
        final delta = math.max(dr, math.max(dg, db));
        if (delta > 0) {
          changedPixels++;
          if (delta > maxDelta) maxDelta = delta;
        }
      }
      return (changedPixels: changedPixels, maxDelta: maxDelta);
    }

    testWidgets('未登录时不叠加任何像素变化，且不拦截点击手势', (tester) async {
      final result = await measurePixelDiff(
        tester,
        backgroundColor: Colors.white,
        brightness: Brightness.light,
        uid: '',
      );
      expect(result.changedPixels, 0);
      expect(result.maxDelta, 0);

      var tapped = 0;
      final uidNotifier = ValueNotifier<String>('102400');
      addTearDown(uidNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: InvisibleWatermarkOverlay(
            uidListenable: uidNotifier,
            child: Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => tapped++,
                  child: const Text('点我'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('点我'));
      await tester.pump();
      expect(tapped, 1);
    });

    testWidgets('浅色纯白与深色纯黑背景下均保留微弱且可提取的水印像素信号', (tester) async {
      final lightResult = await measurePixelDiff(
        tester,
        backgroundColor: Colors.white,
        brightness: Brightness.light,
        uid: '302001',
      );
      // 浅色白底：必须有水印像素落入，且单通道偏移控制在肉眼不可见范围（<= 6/255）
      expect(lightResult.changedPixels, greaterThan(100));
      expect(lightResult.maxDelta, inInclusiveRange(2, 6));

      final darkResult = await measurePixelDiff(
        tester,
        backgroundColor: Colors.black,
        brightness: Brightness.dark,
        uid: '302001',
      );
      // 深色纯黑底：白色微差层生效，同样保持肉眼不可见且可提取
      expect(darkResult.changedPixels, greaterThan(100));
      expect(darkResult.maxDelta, inInclusiveRange(2, 6));
    });

    testWidgets('全部 14 套内置主题的主色与主背景色均保持肉眼不可见且可提取', (tester) async {
      for (final theme in WpyThemeData.themeList) {
        final surfaces = <String, Color>{
          'primary': theme.data.primaryColor ?? theme.meta.representativeColor,
          'background': theme.data.get(WpyColorKey.primaryBackgroundColor),
        };
        for (final entry in surfaces.entries) {
          final boundaryKey = GlobalKey();
          final uidNotifier = ValueNotifier<String>('76752');
          addTearDown(uidNotifier.dispose);

          await tester.pumpWidget(
            WpyTheme(
              themeData: theme,
              child: MaterialApp(
                theme: ThemeData(brightness: theme.meta.brightness),
                home: RepaintBoundary(
                  key: boundaryKey,
                  child: InvisibleWatermarkOverlay(
                    uidListenable: uidNotifier,
                    child: ColoredBox(
                      color: entry.value,
                      child: const SizedBox(width: 240, height: 180),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          final boundary = boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
          final byteData = await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.0);
            try {
              return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
            } finally {
              image.dispose();
            }
          });

          final bytes = byteData!.buffer.asUint8List();
          final bgR = (entry.value.r * 255).round();
          final bgG = (entry.value.g * 255).round();
          final bgB = (entry.value.b * 255).round();

          var changedPixels = 0;
          var maxDelta = 0;
          for (var i = 0; i < bytes.length; i += 4) {
            final dr = (bytes[i] - bgR).abs();
            final dg = (bytes[i + 1] - bgG).abs();
            final db = (bytes[i + 2] - bgB).abs();
            final delta = math.max(dr, math.max(dg, db));
            if (delta > 0) {
              changedPixels++;
              if (delta > maxDelta) maxDelta = delta;
            }
          }

          expect(
            changedPixels,
            greaterThan(100),
            reason: '${theme.meta.themeId} (${theme.meta.name}) ${entry.key} 水印信号缺失',
          );
          expect(
            maxDelta,
            inInclusiveRange(2, 6),
            reason: '${theme.meta.themeId} (${theme.meta.name}) ${entry.key} 像素偏移异常: $maxDelta',
          );
        }
      }
    });
  });
}
