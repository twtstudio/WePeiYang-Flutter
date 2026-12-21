import 'package:we_pei_yang_flutter/commons/environment/config.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

import 'token_manager.dart';

class LakeTokenDio extends DioAbstract {
  @override
  String baseUrl = '${EnvConfig.QNHD}api/v1/f/';

  static final LakeTokenDio _instance = LakeTokenDio._internal();

  factory LakeTokenDio() {
    return _instance;
  }

  LakeTokenDio._internal();
}

class LakeTokenManager extends TokenManagerAbstract {
  static final LakeTokenManager _instance = LakeTokenManager.withExchange(
    (loginToken) => LakeTokenDio()
        .get('auth/token', queryParameters: {'token': loginToken}),
  );

  factory LakeTokenManager() {
    return _instance;
  }

  LakeTokenManager.withExchange(this._exchange);

  final Future<Response<dynamic>> Function(String loginToken) _exchange;

  @override
  Future<String> get token async {
    final token = CommonPreferences.lakeToken.value;
    if (checkTokenLocal(token)) return token;
    return refreshToken();
  }

  ({int session, Future<String> result})? _pending;

  @override
  Future<String> refreshToken() {
    final session = CommonPreferences.accountSession.value;
    final pending = _pending;
    if (pending != null && pending.session == session) return pending.result;
    final result = _refresh(session).whenComplete(() {
      if (_pending?.session == session) _pending = null;
    });
    _pending = (session: session, result: result);
    return result;
  }

  Future<String> _refresh(int session) async {
    final loginToken = CommonPreferences.token.value;
    final response = await _exchange(loginToken);
    if (session != CommonPreferences.accountSession.value) {
      throw WpyDioException(error: '登录账号已变更');
    }
    if (response.data['data'] != null &&
        response.data['data']['token'] != null) {
      CommonPreferences.lakeToken.value = response.data['data']['token'];
      CommonPreferences.lakeUid.value = response.data['data']['uid'].toString();
      if (response.data['data']['user'] != null) {
        CommonPreferences.isSuper.value =
            response.data['data']['user']['is_super'];
        CommonPreferences.isSchAdmin.value =
            response.data['data']['user']['is_sch_admin'];
        CommonPreferences.isStuAdmin.value =
            response.data['data']['user']['is_stu_admin'];
        CommonPreferences.isUser.value =
            response.data['data']['user']['is_user'];
        CommonPreferences.avatarBoxMyUrl.value =
            response.data['data']['user']['avatar_frame'];
      }
      return response.data['data']['token'];
    }
    throw WpyDioException(error: '刷新湖底token失败');
  }
}
