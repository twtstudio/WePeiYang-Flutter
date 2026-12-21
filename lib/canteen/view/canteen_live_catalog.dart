import 'package:dio/dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/token/lake_token_manager.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_service.dart';
import '../network/canteen_window_item.dart';
import 'canteen_catalog.dart';

CanteenService? _service;
int? _serviceSession;

CanteenService get canteenService {
  final session = CommonPreferences.accountSession.value;
  if (_serviceSession == session) return _service!;
  final dio = Dio(BaseOptions(
    baseUrl: 'https://i.twt.edu.cn/wpy-canteen',
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 12),
  ));
  _serviceSession = session;
  return _service = createCanteenService(dio);
}

CanteenService createCanteenService(
  Dio dio, {
  CanteenReviewTokenProvider? tokenProvider,
}) {
  final session = CommonPreferences.accountSession.value;
  bool current() => CommonPreferences.accountSession.value == session;
  DioException expired(RequestOptions options) => DioException(
        requestOptions: options,
        type: DioExceptionType.cancel,
        error: '登录账号已变更',
      );
  void invalidate(RequestOptions options) {
    if (tokenProvider != null) return;
    final token = CommonPreferences.lakeToken.value;
    if (current() &&
        token.isNotEmpty &&
        options.headers['Authorization'] == 'Bearer $token') {
      CommonPreferences.lakeToken.clear();
    }
  }

  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) {
      if (!current()) return handler.reject(expired(options));
      handler.next(options);
    },
    onResponse: (response, handler) {
      if (!current()) return handler.reject(expired(response.requestOptions));
      if (response.data case {'code': 401}) invalidate(response.requestOptions);
      handler.next(response);
    },
    onError: (error, handler) {
      if (error.response?.statusCode == 401) invalidate(error.requestOptions);
      handler.next(error);
    },
  ));
  return CanteenService(
    dio,
    reviewTokenProvider: tokenProvider ??
        () async {
          if (!current() || !CommonPreferences.isLogin.value) return null;
          final token = await LakeTokenManager().token;
          return current() && CommonPreferences.isLogin.value ? token : null;
        },
  );
}

String canteenCampusLabel(int? id) => switch (id) {
      1 => '北洋园',
      // 与实时人数接口 areaId 一致；食堂接口的 campus 编号需后端确认。
      2 => '卫津路',
      null => '',
      _ => '校区 $id',
    };

String _campusLabel(int? id) => canteenCampusLabel(id);

Future<List<CanteenVenue>> loadCanteenVenues(CanteenService service) async {
  final items = await service.fetchCanteens();
  return [
    for (final item in items)
      if (item.id != null && item.isEnabled != false && item.name != null)
        CanteenVenue(
          id: item.id.toString(),
          name: item.name!,
          campus: _campusLabel(item.campus),
        ),
  ];
}

CanteenDish presentCanteenDish(
  CanteenDishItem item, {
  CanteenVenue? venue,
  CanteenWindowItem? window,
}) {
  final cents = item.priceCents;
  return CanteenDish(
    id: item.id.toString(),
    name: item.name,
    venue: venue ??
        CanteenVenue(
          id: item.canteenId?.toString() ?? '',
          name: item.canteenName ?? '',
          campus: _campusLabel(item.campus),
        ),
    counter: item.windowName ?? window?.name ?? '',
    price: cents == null ? null : cents / 100,
    listedPrice: item.priceText,
    description: item.description,
    imageUrl: item.coverUrl,
    tags: item.tags,
    rating: item.rating,
    ratingCount: item.ratingCount,
  );
}
