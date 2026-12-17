import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/auth/auth_router.dart';
import 'package:we_pei_yang_flutter/auth/network/auth_service.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/main.dart' show WePeiYangApp;

void main() {
  for (final relogin in [true, false]) {
    final description = relogin
        ? '同账号重新登录后，旧 CID 请求返回 40005 时保留首页'
        : '当前会话的 CID 请求返回 40005 时跳转登录页';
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
      dio.interceptors.add(authDio.errorInterceptor!);
      dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
        if (relogin) CommonPreferences.token.value = 'new';
        handler.resolve(
          Response(requestOptions: request, data: {'error_code': 40005}),
          true,
        );
      }));

      final result = dio.post('notification/cid',
          options: Options(extra: {'iosCidUser': 'A'}));
      final rejected = expectLater(result, throwsA(isA<WpyDioException>()));
      await tester.pumpAndSettle();
      await rejected;
      expect(find.text(relogin ? '首页' : '登录页'), findsOneWidget);
    });
  }
}
