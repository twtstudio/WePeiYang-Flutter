import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/auth/auth_router.dart';
import 'package:we_pei_yang_flutter/auth/network/auth_service.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/main.dart' show WePeiYangApp;

class _TestSupportPath extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => '/tmp/wpy_cid_test';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestSupportPath();
    addTearDown(() => PathProviderPlatform.instance = previous);
  });

  for (final (scenario, user, token, loggedIn) in [
    ('同账号重新登录', 'A', 'new', true),
    ('切换账号', 'B', 'original', true),
    ('退出登录', 'A', 'original', false),
    ('当前会话', 'A', 'original', true),
  ]) {
    final expected = scenario == '当前会话' ? '登录页' : '首页';
    final description = '$scenario，CID 请求返回 40005 后显示$expected';
    testWidgets(description, (tester) async {
      SharedPreferences.setMockInitialValues({});
      await CommonPreferences.init();
      CommonPreferences.userNumber.value = 'A';
      CommonPreferences.isLogin.value = true;
      CommonPreferences.token.value = 'original';
      await tester.pumpWidget(MaterialApp(
        navigatorKey: WePeiYangApp.navigatorState,
        home: const Text('首页'),
        routes: {AuthRouter.login: (_) => const Text('登录页')},
      ));

      final dio = Dio();
      dio.interceptors.add(AuthDio().errorInterceptor!);
      dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
        CommonPreferences.userNumber.value = user;
        CommonPreferences.token.value = token;
        CommonPreferences.isLogin.value = loggedIn;
        handler.resolve(
          Response(requestOptions: request, data: {'error_code': 40005}),
          true,
        );
      }));

      final result = dio.post('notification/cid',
          options: Options(extra: {'cidUser': 'A'}));
      final rejected = expectLater(result, throwsA(isA<WpyDioException>()));
      await tester.pumpAndSettle();
      await rejected;
      expect(find.text(expected), findsOneWidget);
    });
  }

  testWidgets('过期 CID 仅导航一次、暂停发包并保留输入；换 token 后恢复', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await CommonPreferences.init();
    CommonPreferences.isLogin.value = true;
    CommonPreferences.userNumber.value = 'A';
    CommonPreferences.token.value = 'expired';
    await tester.pumpWidget(MaterialApp(
      navigatorKey: WePeiYangApp.navigatorState,
      home: const Text('首页'),
      routes: {
        AuthRouter.login: (_) => const Scaffold(body: TextField()),
      },
    ));

    final dio = Dio();
    final attempts = <(String, String)>[];
    dio.interceptors.add(AuthDio().errorInterceptor!);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      final token = request.headers['token'] as String;
      attempts.add((request.path, token));
      handler.resolve(
          Response(
            requestOptions: request,
            data: {'error_code': token == 'expired' ? 40005 : 0},
          ),
          true);
    }));
    final tag = Options(extra: {'cidUser': 'A'});
    Future<void> reject(String path, [Options? options]) async {
      final rejected = expectLater(
          dio.post(path, options: options), throwsA(isA<WpyDioException>()));
      await tester.pumpAndSettle();
      await rejected;
    }

    await reject('notification/cid', tag);
    await tester.enterText(find.byType(TextField), '还没输完');
    await reject('notification/cid', tag);
    expect(attempts, [('notification/cid', 'expired')]);
    expect(find.text('还没输完'), findsOneWidget);
    expect(CommonPreferences.isLogin.value, isTrue);
    expect(CommonPreferences.token.value, 'expired');

    // Ordinary requests, including the untagged Android CID call, still dispatch.
    await reject('notification/cid');
    expect(attempts.length, 2);
    expect(find.text('还没输完'), findsNothing);
    CommonPreferences.token.value = 'renewed';
    final renewed = dio.post('notification/cid', options: tag);
    await tester.pumpAndSettle();
    expect((await renewed).data['error_code'], 0);
    expect(attempts.last, ('notification/cid', 'renewed'));
  });
}
