import 'package:we_pei_yang_flutter/auth/model/banner_pic.dart';
import 'package:we_pei_yang_flutter/commons/environment/config.dart';
import 'package:we_pei_yang_flutter/commons/network/cas_service.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/util/log/log.dart';

class SplashDio extends DioAbstract {
  @override
  String baseUrl = 'https://haitang.twt.edu.cn/api/v1/';

  @override
  List<Interceptor> interceptors = [
    InterceptorsWrapper(
      onResponse: (response, handler) {
        var code = response.data['error_code'] ?? 0;
        switch (code) {
          case 0: // 成功
            return handler.next(response);
          default: // 其他错误
            return handler.reject(
                WpyDioException(error: response.data['message']), true);
        }
      },
    )
  ];
}

final splashDio = SplashDio();

class SplashService with AsyncTimer {
  /// 开屏使用青年湖底的公开接口，不依赖登录态或首页弹窗。
  static Future<String?> getSplashUrl({required bool isDarkMode}) async {
    final dio = Dio();
    try {
      final response = await dio
          .get<Map<String, dynamic>>('${EnvConfig.QNHD}api/v1/f/splash')
          .timeout(const Duration(seconds: 3));
      final body = response.data;
      if (body == null || body['code'] != 200) return null;

      final splash = body['data']?['splash'];
      if (splash == null) return null;
      if (isDarkMode) {
        final darkUrl = (splash['image_url_dark'] as String?)?.trim();
        if (darkUrl != null && darkUrl.isNotEmpty) return darkUrl;
      }
      return (splash['image_url'] as String?)?.trim();
    } finally {
      dio.close(force: true);
    }
  }

  static Future<List<BannerPic>> getBanner() async {
    try {
      final response =
          await splashDio.get('${EnvConfig.QNHD}api/v1/f/popup-banners');
      var result = response.data['result'];
      var list = <BannerPic>[];
      result.forEach((e) {
        list.add(BannerPic.fromJson(e));
      });
      return list;
    } catch (e, stack) {
      Log.e(e, stack, 'splash');
      return [];
    }
  }

  static Future<KeyPair?> getKeyPair() async {
    try {
      var response = await splashDio.get("keypair");
      var result = response.data['result'];
      return KeyPair.fromJson(result);
    } catch (e, stack) {
      Log.e(e, stack, 'splash');
      return null;
    }
  }
}
