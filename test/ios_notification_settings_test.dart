import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/auth/view/settings/general_setting_page.dart';
import 'package:we_pei_yang_flutter/commons/channel/push/push_manager.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

// 缓存大小是同页独立显示项，测试中不扫描宿主机文件系统。
class _CacheStub extends PathProviderPlatform {
  @override
  Future<String?> getTemporaryPath() => Completer<String?>().future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _CacheStub();
    addTearDown(() => PathProviderPlatform.instance = previous);
    addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
  });

  Future<void> openPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => WpyTheme(
        themeData: WpyThemeData.brightThemeList.first,
        child: ChangeNotifierProvider(
          create: (_) => PushManager(),
          child: const MaterialApp(home: GeneralSettingPage()),
        ),
      ),
    ));
    await tester.ensureVisible(find.text('消息通知'));
    await tester.pumpAndSettle();
  }

  Future<void> resume(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('iOS 初次读取系统权限，从设置返回后重新读取，不调用个推开关', (tester) async {
    final first = Completer<int>();
    var status = PermissionStatus.granted;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(permissions, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'checkPermissionStatus':
          expect(call.arguments, Permission.notification.value);
          return calls.length == 1 ? first.future : status.index;
        case 'openAppSettings':
          return true;
        default:
          fail('意外调用 ${call.method}');
      }
    });
    await openPage(tester);
    expect(find.text('读取中'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    first.complete(PermissionStatus.permanentlyDenied.index);
    await tester.pumpAndSettle();
    expect(find.text('已关闭'), findsOneWidget);

    await tester.tap(find.text('消息通知'));
    await tester.pumpAndSettle();
    expect(calls, ['checkPermissionStatus', 'openAppSettings']);
    expect(find.text('已关闭'), findsOneWidget); // 打开设置不代表已经授权。
    await resume(tester);
    expect(find.text('已开启'), findsOneWidget);
    status = PermissionStatus.permanentlyDenied;
    await resume(tester);
    expect(find.text('已关闭'), findsOneWidget);
    expect(calls, [
      'checkPermissionStatus',
      'openAppSettings',
      'checkPermissionStatus',
      'checkPermissionStatus'
    ]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Android 保留原开关，不读取 iOS 权限状态', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(permissions, (call) async {
      calls.add(call.method);
      return PermissionStatus.granted.index;
    });
    await openPage(tester);
    expect(find.byType(Switch), findsOneWidget);
    expect(calls, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
