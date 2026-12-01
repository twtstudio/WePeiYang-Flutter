import 'package:dio/dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/token/lake_token_manager.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_service.dart';
import '../network/canteen_window_item.dart';
import 'canteen_catalog.dart';

final canteenService = createCanteenService(
  Dio(BaseOptions(
    baseUrl: 'https://i.twt.edu.cn/wpy-canteen',
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 12),
  )),
);

CanteenService createCanteenService(
  Dio dio, {
  CanteenReviewTokenProvider? tokenProvider,
}) {
  ({String loginToken, Future<String> lookup})? pendingToken;
  return CanteenService(
    dio,
    reviewTokenProvider: tokenProvider ??
        () async {
          if (!CommonPreferences.isLogin.value) return null;
          final loginToken = CommonPreferences.token.value;
          final pending = pendingToken;
          final lookup = pending?.loginToken == loginToken
              ? pending!.lookup
              : LakeTokenManager().token;
          pendingToken = (loginToken: loginToken, lookup: lookup);
          try {
            final token = await lookup;
            return CommonPreferences.isLogin.value &&
                    CommonPreferences.token.value == loginToken
                ? token
                : null;
          } finally {
            if (identical(pendingToken?.lookup, lookup)) pendingToken = null;
          }
        },
  );
}

String _campusLabel(int? id) => switch (id) {
      1 => '北洋园',
      null => '',
      _ => '校区 $id',
    };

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
