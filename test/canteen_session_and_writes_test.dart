import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/canteen/network/canteen_content_actions.dart';
import 'package:we_pei_yang_flutter/canteen/network/canteen_dish_item.dart';
import 'package:we_pei_yang_flutter/canteen/network/canteen_occupancy_service.dart';
import 'package:we_pei_yang_flutter/canteen/network/canteen_service.dart';
import 'package:we_pei_yang_flutter/canteen/network/canteen_review_item.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_content_controls.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_daily_recommender.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_dish_detail_page.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_public_reviews.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_favorites_page.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_image_submission_dialog.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_live_catalog.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_my_image_submissions_page.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_my_reviews_page.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_page.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_panel.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_profile_page.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_session_route.dart';
import 'package:we_pei_yang_flutter/canteen/view/canteen_wish_page.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/token/lake_token_manager.dart';

Widget host(Widget body) => WpyTheme(
      themeData: WpyThemeData.themeList.first,
      child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Scaffold(body: body)),
    );

Response<Object?> response(RequestOptions options, Object? data,
        {int status = 200, int code = 200}) =>
    Response(
      requestOptions: options,
      statusCode: status,
      data: {'code': code, 'data': data, 'msg': 'fixture'},
    );

double contrastRatio(Color a, Color b) {
  final values = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (values.last + .05) / (values.first + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({'login': true, 'token': 'A'});
    await CommonPreferences.init();
  });

  test('late QNHD exchange cannot overwrite the next login', () async {
    final exchange = Completer<Response<dynamic>>();
    final manager = LakeTokenManager.withExchange((_) => exchange.future);
    final pending = manager.refreshToken();
    CommonPreferences.beginAccountSession();
    CommonPreferences.token.value = 'B';
    CommonPreferences.lakeToken.value = 'B-lake';
    CommonPreferences.lakeUid.value = '2';
    exchange.complete(Response(requestOptions: RequestOptions(), data: {
      'data': {'token': 'A-lake', 'uid': 1},
    }));
    await expectLater(pending, throwsA(isA<DioException>()));
    expect(CommonPreferences.lakeToken.value, 'B-lake');
    expect(CommonPreferences.lakeUid.value, '2');
  });

  testWidgets('canteen follows the app theme across tabs, dialogs and routes',
      (t) async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      final data = switch (o.path) {
        '/api/v1/canteens' => [{'id': 1, 'campus': 1, 'name': '一食堂'}],
        '/api/v1/tags' => [{'id': 1, 'name': '微辣', 'is_enabled': true}],
        '/api/v1/recommendations' => [],
        '/api/v1/dishes' => {
          'page': 1, 'page_size': 20, 'total': 1, 'total_pages': 1,
          'list': [{'dish_id': 1, 'dish_name': '面条', 'window_id': 1, 'tags': ['手工']}],
        },
        '/api/v1/wishes' => {'list': [{'title': '拉面'}, {'title': '花卷'}]},
        _ => {'list': [], 'total': 0},
      };
      h.resolve(response(o, data));
    }));
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    final current = ValueNotifier(WpyThemeData.brightThemeList.first);
    addTearDown(current.dispose);
    await t.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(ValueListenableBuilder<WpyThemeData>(
      valueListenable: current,
      builder: (_, data, child) => WpyTheme(
        themeData: data,
        child: MaterialApp(
          theme: ThemeData(brightness: data.meta.brightness),
          themeAnimationDuration: Duration.zero,
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: page!,
          ),
          home: child,
        ),
      ),
      child: CanteenPage(service: service),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byType(FilterChip));
    await t.pumpAndSettle();
    await t.tap(find.byType(TextField));
    await t.pump();
    for (final data in WpyThemeData.themeList) {
      current.value = data;
      await t.pumpAndSettle();
      final bg = data.data.get(WpyColorKey.primaryBackgroundColor);
      final action = data.data.get(WpyColorKey.primaryActionColor);
      final field = t.widget<EditableText>(find.byType(EditableText));
      expect(field.cursorColor, data.data.get(WpyColorKey.cursorColor));
      expect(field.selectionColor, action.withValues(alpha: .24));
      for (final label in ['北洋园', '手工']) {
        expect(contrastRatio(t.widget<Text>(find.text(label)).style!.color!, bg),
            greaterThanOrEqualTo(4.5), reason: '${data.meta.themeId} $label');
      }
      final chipText = t.widget<RichText>(find.descendant(
          of: find.byType(FilterChip), matching: find.byType(RichText)));
      expect(contrastRatio(chipText.text.style!.color!,
          data.data.get(WpyColorKey.lightPrimaryContainer)), greaterThanOrEqualTo(4.5));
    }
    await t.tap(find.text('许愿'));
    await t.pumpAndSettle();
    for (final data in WpyThemeData.themeList) {
      current.value = data;
      await t.pumpAndSettle();
      final action = data.data.get(WpyColorKey.primaryActionColor);
      final header = t.widget<AppBar>(find.byType(AppBar));
      expect(header.backgroundColor, action, reason: data.meta.name);
      final scheme =
          Theme.of(t.element(find.byType(NavigationBar))).colorScheme;
      expect(scheme.brightness, data.meta.brightness);
      expect(scheme.primary, action);
      expect(header.foregroundColor, scheme.onPrimary);
      for (final bubble in {'拉面': WpyColorKey.primaryLightActionColor,
                                 '花卷': WpyColorKey.lightPrimaryContainer}.entries) {
        final text = t.widget<Text>(find.text(bubble.key));
        expect(contrastRatio(text.style!.color!, data.data.get(bubble.value)),
            greaterThanOrEqualTo(4.5), reason: data.meta.themeId);
      }
      final icon = t.widget<Icon>(find.byIcon(Icons.room_service));
      expect(contrastRatio(icon.color!, Color.alphaBlend(
          action.withValues(alpha: .16), scheme.surface)), greaterThanOrEqualTo(3));
      expect(contrastRatio(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5));
      expect(t.widget<NavigationBar>(find.byType(NavigationBar)).indicatorColor,
          action.withValues(alpha: .16));
    }

    await t.ensureVisible(find.text('写下想吃的菜品'));
    await t.tap(find.text('写下想吃的菜品'));
    await t.pumpAndSettle();
    current.value = WpyThemeData.brightThemeList.first;
    await t.pumpAndSettle();
    Color primaryAt(String text) =>
        Theme.of(t.element(find.text(text))).colorScheme.primary;
    expect(primaryAt('提交许愿'),
        current.value.data.get(WpyColorKey.primaryActionColor));
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('我的许愿'));
    await t.tap(find.text('我的许愿'));
    await t.pumpAndSettle();
    current.value = WpyThemeData.darkThemeList.last;
    await t.pumpAndSettle();
    expect(primaryAt('暂无许愿记录'),
        current.value.data.get(WpyColorKey.primaryActionColor));
  });

  testWidgets('host occupancy bars use the current palette for both states', (t) async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      h.resolve(Response(requestOptions: o, statusCode: 200, data: jsonEncode({
        'result': 0,
        'data': [
          for (final people in [40, 120])
            {'groupName': '食堂 $people', 'areaId': 1, 'useFlag': 1,
             'holdValue': people, 'seatNum': 100},
        ],
      })));
    }));
    final service = CanteenOccupancyService(dio);
    for (final data in WpyThemeData.themeList) {
      await t.pumpWidget(WpyTheme(themeData: data, child: MaterialApp(
        theme: ThemeData(brightness: data.meta.brightness),
        home: Scaffold(body: CanteenPanel(service: service)),
      )));
      await t.pumpAndSettle();
      final bars = t.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      final track = Color.alphaBlend(
        data.data.get(WpyColorKey.primaryActionColor).withValues(alpha: .14),
        data.data.get(WpyColorKey.secondaryBackgroundColor),
      );
      expect(bars.length, 2);
      for (final bar in bars) {
        expect(bar.backgroundColor, track);
        expect(bar.stopIndicatorColor, bar.color);
        expect(contrastRatio(bar.color!, track), greaterThanOrEqualTo(3), reason: data.meta.themeId);
      }
      expect(bars.first.color, isNot(bars.last.color));
      expect(find.textContaining('拥挤'), findsOneWidget);
    }
  });

  test('expired JWT is rejected', () {
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': exp})));
    expect(LakeTokenManager().checkTokenLocal('fixture.$payload.fixture'),
        isFalse);
  });

  test('stale service cannot dispatch with the new account', () async {
    final dio = Dio();
    final service = createCanteenService(dio, tokenProvider: () => 'fixture');
    var dispatched = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      dispatched++;
      h.resolve(response(o, {'uid': 2}));
    }));
    CommonPreferences.beginAccountSession();
    await expectLater(service.fetchCurrentUser(), throwsA(isA<DioException>()));
    expect(dispatched, 0);
  });

  test('interaction writes need HTTP 200 and confirmed server state', () async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var status = 200;
    var reads = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.method == 'GET') {
        expect(o.path, '/api/v1/dishes/1/my-state');
        reads++;
        h.resolve(response(o, {'is_favorite': false, 'reaction': 'DISLIKE'}));
      } else {
        h.resolve(response(o, null, status: status));
      }
    }));
    expect(await service.setDishFavorite(1, true), isFalse);
    expect(
        (await service.setDishReaction(1, CanteenDishReaction.like)).reaction,
        CanteenDishReaction.dislike);
    expect(reads, 2);
    status = 202;
    await expectLater(service.setDishFavorite(1, true),
        throwsA(isA<CanteenResponseFormatException>()));
  });

  testWidgets('account change removes private page with an outstanding read',
      (t) async {
    final dio = Dio();
    final service = createCanteenService(dio, tokenProvider: () => 'A');
    final release = Completer<void>();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
      await release.future;
      h.resolve(response(o, {
        'page': 1,
        'total': 1,
        'list': [
          {'dish_id': 1, 'dish_name': '甲的私有收藏', 'is_available': true}
        ]
      }));
    }));
    await t.pumpWidget(host(Builder(
        builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: canteenSessionRoute(
                        (_) => CanteenFavoritesPage(service: service)),
                  )),
              child: const Text('打开收藏'),
            ))));
    await t.tap(find.text('打开收藏'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('我的喜欢'), findsOneWidget);
    CommonPreferences.beginAccountSession();
    await t.pump();
    release.complete();
    await t.pumpAndSettle();
    expect(find.text('甲的私有收藏'), findsNothing);
    expect(find.text('我的喜欢'), findsNothing);
    expect(find.text('打开收藏'), findsOneWidget);
  });

  testWidgets(
      'ambiguous wish keeps draft, permits checking, requires explicit resend',
      (t) async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var posts = 0;
    final title = List.filled(26, '🍜').join();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.method == 'GET') {
        final wishes = [
          if (posts == 2 && o.path == '/api/v1/users/me/wishes')
            {'id': 2, 'status': 'PROCESSING', 'title': title, 'description': ''}
        ];
        h.resolve(response(o, {'list': wishes, 'total': wishes.length}));
        return;
      }
      expect(o.data, {'title': title, 'description': ''});
      posts++;
      if (posts == 1) {
        h.reject(DioException(
            requestOptions: o,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: o, statusCode: 502)));
      } else {
        h.resolve(response(o, {'id': 2, 'status': 'processing'},
            status: 201, code: 201));
      }
    }));
    await t.pumpWidget(host(CanteenWishPage(service: service)));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final button = find.text(label).last;
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
    }

    await tap('写下想吃的菜品');
    await tap('提交许愿');
    expect(find.text('请输入菜品名称'), findsOneWidget);
    expect(posts, 0);
    await t.enterText(find.byType(TextFormField).at(0), title);
    await tap('提交许愿');
    expect(posts, 1);
    await tap('查看我的许愿');
    expect(find.text('暂无许愿记录'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    await tap('再次提交许愿');
    await tap('返回核对');
    expect(posts, 1);
    await tap('再次提交许愿');
    await tap('仍要提交');
    expect(posts, 2);
    expect(find.text('许愿已提交'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await tap('我的许愿');
    expect(find.text('已提交'), findsOneWidget);
    expect(find.text('撤回'), findsOneWidget);
  });
  testWidgets('public review can be published and edited with stars alone',
      (t) async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    final writes = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      writes.add(o);
      h.resolve(response(o, {
        'id': 4,
        'dish_id': 7,
        'is_enabled': true,
        ...o.data as Map<String, dynamic>,
      }, status: o.method == 'POST' ? 201 : 200));
    }));
    await t.pumpWidget(host(CanteenDishDetailPage(
      dishId: '7',
      name: '面条',
      canteen: '一食堂',
      campus: '北洋园',
      price: 8,
      initialFavorite: false,
      publishReview: (review) => service.createDishReview(7,
          score: review.stars, content: review.content),
      updateReview: (id, review) => service.updateDishReview(id,
          dishId: 7, score: review.stars, content: review.content),
    )));
    await t.pumpAndSettle();
    await t.tap(find.text('发布评价'));
    await t.pumpAndSettle();
    final publish = find.widgetWithText(FilledButton, '确认发布');
    expect(t.widget<FilledButton>(publish).onPressed, isNull);
    await t.tap(find.byTooltip('3 星'));
    await t.pump();
    await t.tap(publish);
    await t.pumpAndSettle();
    expect(writes.single.method, 'POST');
    expect(writes.single.data, {'score': 3, 'content': ''});

    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.tap(find.text('查看我的评价'));
    await t.pumpAndSettle();
    await t.tap(find.text('编辑评价'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('5 星'));
    await t.pump();
    await t.tap(find.text('保存评价'));
    await t.pumpAndSettle();
    expect(writes.length, 2);
    expect(writes.last.method, 'PUT');
    expect(writes.last.data, {'score': 5, 'content': ''});
    expect(find.text('评价已更新'), findsOneWidget);
  });

  test('business 401 clears only the rejected bearer', () async {
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 1000;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': exp})));
    final token = 'fixture.$payload.fixture';
    CommonPreferences.lakeToken.value = token;
    final dio = Dio();
    final service = createCanteenService(dio);
    var replace = true;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      expect(o.headers['Authorization'], 'Bearer $token');
      if (replace) CommonPreferences.lakeToken.value = 'newer';
      h.resolve(response(o, {}, code: 401), true);
    }));
    await expectLater(
        service.fetchCurrentUser(), throwsA(isA<CanteenApiException>()));
    expect(CommonPreferences.lakeToken.value, 'newer');
    replace = false;
    CommonPreferences.lakeToken.value = token;
    await expectLater(
        service.fetchCurrentUser(), throwsA(isA<CanteenApiException>()));
    expect(CommonPreferences.lakeToken.value, isEmpty);
  });

  testWidgets('publishing a reply updates detail and preview counts',
      (t) async {
    var count = 0;
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    final reply = {
      'id': 2,
      'review_id': 1,
      'content': '新回复',
      'is_enabled': true
    };
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.path.endsWith('/replies')) {
        if (o.method == 'POST') {
          count++;
          h.resolve(response(o, reply, status: 201));
        } else {
          h.resolve(response(o, {
            'list': [if (count > 0) reply],
            'page': 1,
            'page_size': 20,
            'total': count,
            'total_pages': count
          }));
        }
      } else {
        h.resolve(response(
            o, {'uid': 1, 'liked_review_ids': [], 'liked_reply_ids': []}));
      }
    }));
    CanteenReviewItem review() => CanteenReviewItem(
          id: 1,
          dishId: 1,
          isEnabled: true,
          content: '测试评价',
          replyCount: count,
        );
    await t.pumpWidget(host(CanteenPublicReviews(
      loadPage: (p, size) async =>
          (items: [review()], page: p, pageSize: size, total: 1, totalPages: 1),
      loadDetail: (_) async => review(),
      replyService: service,
    )));
    await t.pumpAndSettle();
    await t.tap(find.text('测试评价'));
    await t.pumpAndSettle();
    await t.tap(find.text('写回复'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '新回复');
    await t.tap(find.text('发布回复'));
    await t.pumpAndSettle();
    expect(find.text('回复 1'), findsOneWidget);
    expect(find.text('新回复'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('回复 1'), findsOneWidget);
  });

  test('campus 2 maps to 卫津路 in venues and dishes', () async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      h.resolve(response(o, [
        {'id': 2, 'campus': 2, 'name': '学三食堂', 'is_enabled': true},
      ]));
    }));
    final venues = await loadCanteenVenues(CanteenService(dio));
    expect(venues.single.campus, '卫津路');

    final dish = presentCanteenDish(CanteenDishItem.fromPageJson({
      'dish_id': 9,
      'dish_name': '拉面',
      'window_id': 1,
      'canteen_id': 2,
      'canteen_name': '学三食堂',
      'campus': 2,
    }));
    expect(dish.venue.campus, '卫津路');
  });

  test('createReply and reportContent accept HTTP 200 and 201 with code 200/201',
      () async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var status = 200;
    var code = 200;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.path.endsWith('/replies')) {
        h.resolve(
          response(o, {'id': 10, 'review_id': 1, 'content': 'ok'},
              status: status, code: code),
        );
      } else {
        h.resolve(
          response(
            o,
            {'id': 20, 'target_id': 1, 'target_type': 'REVIEW'},
            status: status,
            code: code,
          ),
        );
      }
    }));

    for (final (s, c) in [(200, 200), (201, 200), (201, 201)]) {
      status = s;
      code = c;
      final reply = await service.createReply(1, content: 'ok', images: []);
      expect(reply.id, 10);
      await service.reportContent(
          CanteenContentTarget.review, 1, CanteenReportReason.spam);
    }
  });

  test('credential failure and connectionTimeout are not treated as sent writes',
      () async {
    final dio = Dio();
    final service = CanteenService(
      dio,
      reviewTokenProvider: () => Future.error(
        DioException.connectionTimeout(
          requestOptions: RequestOptions(path: '/auth/token'),
          timeout: const Duration(seconds: 5),
        ),
      ),
    );
    Object? caught;
    try {
      await service.createWish(title: '面条', description: '');
    } catch (e) {
      caught = e;
    }
    expect(caught, isA<CanteenCredentialException>());
    expect(canteenRequestNotSent(caught!), isTrue);
    expect(canteenWriteMayHaveSucceeded(caught), isFalse);

    final connTimeout = DioException.connectionTimeout(
      requestOptions: RequestOptions(path: '/api/v1/users/me/wishes'),
      timeout: const Duration(seconds: 8),
    );
    expect(canteenRequestNotSent(connTimeout), isTrue);
    expect(canteenWriteMayHaveSucceeded(connTimeout), isFalse);

    final receiveTimeout = DioException.receiveTimeout(
      requestOptions: RequestOptions(path: '/api/v1/users/me/wishes'),
      timeout: const Duration(seconds: 12),
    );
    expect(canteenWriteMayHaveSucceeded(receiveTimeout), isTrue);
  });

  testWidgets('unavailable favorite can be unfavorited from favorites page',
      (t) async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var removed = false;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.method == 'GET' && o.path == '/api/v1/users/me/favorites') {
        h.resolve(response(o, {
          'page': 1,
          'page_size': 20,
          'total': removed ? 0 : 1,
          'total_pages': removed ? 0 : 1,
          'list': [
            if (!removed)
              {'dish_id': 42, 'dish_name': '已下架菜品', 'is_available': false},
          ],
        }));
      } else if (o.method == 'PUT' && o.path == '/api/v1/dishes/42/favorite') {
        expect(o.data, {'is_favorite': false});
        removed = true;
        h.resolve(response(o, {'my_state': {'is_favorite': false}}));
      }
    }));

    await t.pumpWidget(host(CanteenFavoritesPage(service: service)));
    await t.pumpAndSettle();
    expect(find.text('已下架菜品'), findsOneWidget);
    expect(find.text('暂不可访问'), findsOneWidget);
    expect(find.text('取消收藏'), findsOneWidget);
    await t.tap(find.text('取消收藏'));
    await t.pumpAndSettle();
    expect(removed, isTrue);
    expect(find.text('已下架菜品'), findsNothing);
    expect(find.text('暂无喜欢的菜品'), findsOneWidget);
  });

  testWidgets('price slider raising min keeps max_price omitted at upper bound',
      (t) async {
    final dio = Dio();
    final queries = <Map<String, dynamic>>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.path == '/api/v1/dishes') {
        queries.add(Map<String, dynamic>.from(o.queryParameters));
        h.resolve(response(o, {
          'page': 1,
          'page_size': 20,
          'total': 0,
          'total_pages': 0,
          'list': [],
        }));
        return;
      }
      final data = switch (o.path) {
        '/api/v1/canteens' => <Object?>[],
        '/api/v1/tags' => <Object?>[],
        '/api/v1/recommendations' => <Object?>[],
        _ => <Object?>[],
      };
      h.resolve(response(o, data));
    }));
    final service = CanteenService(dio);
    await t.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(host(CanteenPage(service: service)));
    await t.pumpAndSettle();

    final sliderFinder = find.byType(RangeSlider);
    final slider = t.widget<RangeSlider>(sliderFinder);
    slider.onChanged!(const RangeValues(5, 30));
    slider.onChangeEnd!(const RangeValues(5, 30));
    await t.pumpAndSettle();

    expect(find.text('价格 5 元以上'), findsOneWidget);
    expect(queries.last['min_price'], 500);
    expect(queries.last.containsKey('max_price'), isFalse);
  });

  test('occupancy service handles closed, unavailable, paused, zero seats, and overflow',
      () async {
    final dio = Dio();
    late Map<String, Object?> payload;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      h.resolve(Response(
          requestOptions: o, statusCode: 200, data: jsonEncode(payload)));
    }));
    final service = CanteenOccupancyService(dio);

    payload = {'result': -2, 'msg': '非就餐时段'};
    final closed = await service.fetch();
    expect(closed.closureNotice, '非就餐时段');
    expect(closed.counts, isEmpty);

    payload = {'result': -1};
    await expectLater(
        service.fetch(), throwsA(isA<CanteenOccupancyUnavailable>()));

    payload = {
      'result': 0,
      'nowTime': '12:00',
      'data': [
        {
          'groupName': '停伙食堂',
          'areaId': 2,
          'useFlag': 3,
          'holdValue': 10,
          'seatNum': 100,
        },
        {
          'groupName': '零座食堂',
          'areaId': 2,
          'useFlag': 1,
          'holdValue': 12,
          'seatNum': 0,
        },
        {
          'groupName': '满座食堂',
          'areaId': 1,
          'useFlag': 1,
          'holdValue': 120,
          'seatNum': 100,
        },
      ],
    };
    final live = await service.fetch();
    expect(live.counts[0].paused, isTrue);
    expect(live.counts[0].occupancyRatio, isNull);
    expect(live.counts[1].people, 12);
    expect(live.counts[1].seats, isNull);
    expect(live.counts[1].occupancyRatio, isNull);
    expect(live.counts[2].occupancyRatio, closeTo(1.2, 1e-9));
  });

  test(
      'offline daily recommender enforces 30-day no-repeat, per-user diversity, and offline cache',
      () async {
    var offline = false;
    final disabledIds = <int>{};
    var recommendationEndpointCalls = 0;
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.path == '/api/v1/recommendations') {
        recommendationEndpointCalls++;
      }
      if (offline) {
        h.reject(DioException.connectionError(
          requestOptions: o,
          reason: 'offline',
        ));
        return;
      }
      // 构造 40 道候选菜：1..35 为不同梯度的好评/点赞菜，36..40 为高点踩差评菜
      final list = [
        for (var id = 1; id <= 40; id++)
          {
            'dish_id': id,
            'dish_name': '菜品 $id',
            'window_id': 1,
            'is_available': !disabledIds.contains(id),
            'like_count': id <= 35 ? (40 - id) * 2 : 0,
            'dislike_count': id <= 35 ? 0 : 30,
            'favorite_count': id <= 35 ? (40 - id) : 0,
            'rating_count': id <= 35 ? (45 - id) : 10,
            'rating_average': id <= 35 ? 4.6 : 1.5,
            'rating_distribution': id <= 35
                ? {'1': 0, '2': 0, '3': 2, '4': 10, '5': 35 - id}
                : {'1': 10, '2': 0, '3': 0, '4': 0, '5': 0},
          },
      ];
      h.resolve(response(o, {
        'page': 1,
        'page_size': 50,
        'total': list.length,
        'total_pages': 1,
        'list': list,
      }));
    }));
    final service = CanteenService(dio);

    // 1. 同一天多用户千人千面：12 个不同账号在同一天从高分 Top-8 候选中拿到不同菜品，且绝不命中差评菜（36..40）
    final fixedDay = DateTime.utc(2026, 12, 16, 4); // 北京时间 2026-12-16 12:00
    final sameDayAcrossUsers = <int>{};
    for (var uid = 1; uid <= 12; uid++) {
      final recommender = CanteenDailyRecommender(
        service,
        clock: () => fixedDay,
        userKeyOverride: 'u_$uid',
      );
      final dish = await recommender.recommend();
      expect(dish, isNotNull);
      expect(dish!.id, lessThanOrEqualTo(8));
      sameDayAcrossUsers.add(dish.id);
    }
    expect(sameDayAcrossUsers.length, greaterThan(1));
    expect(recommendationEndpointCalls, 0);

    // 2. 单用户连续 30 天（后 10 天完全断网离线）：一天一道不重样，且同一天多次打开保持锁定
    var currentDay = DateTime.utc(2026, 11, 1, 2);
    final recommender = CanteenDailyRecommender(
      service,
      clock: () => currentDay,
      userKeyOverride: 'student_3025',
    );
    final thirtyDaysPicked = <int>{};
    for (var day = 0; day < 30; day++) {
      currentDay = DateTime.utc(2026, 11, 1 + day, 2);
      if (day == 20) offline = true; // 第 21~30 天断网，测试纯本地离线候选池推荐
      final morning = await recommender.recommend();
      final evening = await recommender.recommend();
      expect(morning, isNotNull);
      expect(evening!.id, morning!.id, reason: '同一天内重复打开必须锁定同一道菜');
      expect(
        thirtyDaysPicked.add(morning.id),
        isTrue,
        reason: '第 ${day + 1} 天出现了 30 天内重复菜品 ID=${morning.id}',
      );
    }
    expect(thirtyDaysPicked.length, 30);

    // 3. 当天已锁定的菜品若被后台下架，联网刷新时自动替补新菜
    offline = false;
    final lockedToday = (await recommender.recommend())!.id;
    disabledIds.add(lockedToday);
    final replaced = await recommender.recommend();
    expect(replaced, isNotNull);
    expect(replaced!.id, isNot(lockedToday));
  });

  testWidgets('profile opens my reviews and my wishes, and my reviews renders dish metadata',
      (t) async {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.path == '/api/v1/users/me') {
        h.resolve(response(o, {'uid': 7, 'nickname': '测试同学'}));
      } else if (o.path == '/api/v1/users/me/reviews') {
        h.resolve(response(o, {
          'page': 1,
          'page_size': 20,
          'total': 1,
          'total_pages': 1,
          'list': [
            {
              'id': 501,
              'dish_id': 101,
              'score': 5,
              'content': '分量足味道好',
              'is_enabled': true,
              'is_available': true,
              'like_count': 3,
              'reply_count': 1,
              'dish_name': '招牌毛血旺',
              'canteen_name': '梅园',
              'window_name': '川湘窗口',
              'campus': 1,
            },
          ],
        }));
      } else {
        h.resolve(response(o, {'page': 1, 'page_size': 20, 'total': 0, 'total_pages': 0, 'list': []}));
      }
    }));
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    await t.pumpWidget(host(CanteenProfilePage(
      service: service,
      onTabSelected: (_) {},
    )));
    await t.pumpAndSettle();

    expect(find.text('我的评价'), findsOneWidget);
    expect(find.text('我的许愿'), findsOneWidget);
    await t.tap(find.text('我的评价'));
    await t.pumpAndSettle();

    expect(find.byType(CanteenMyReviewsPage), findsOneWidget);
    expect(find.text('招牌毛血旺'), findsOneWidget);
    expect(find.text('梅园 · 川湘窗口'), findsOneWidget);
    expect(find.text('分量足味道好'), findsOneWidget);
    expect(find.text('点赞 3'), findsOneWidget);
  });

  testWidgets('home discover sort dropdown reloads dishes with selected sort parameter',
      (t) async {
    final dio = Dio();
    final sorts = <String>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.path == '/api/v1/dishes') {
        sorts.add(o.queryParameters['sort'].toString());
        h.resolve(response(o, {
          'page': 1,
          'page_size': 20,
          'total': 0,
          'total_pages': 0,
          'list': [],
        }));
        return;
      }
      h.resolve(response(o, <Object?>[]));
    }));
    final service = CanteenService(dio);
    await t.binding.setSurfaceSize(const Size(600, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(host(CanteenPage(service: service)));
    await t.pumpAndSettle();

    expect(find.text('发现美味'), findsOneWidget);
    expect(find.text('评分优先'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('canteen-dish-sort')));
    await t.pumpAndSettle();
    await t.tap(find.text('价格从低到高').last);
    await t.pumpAndSettle();

    expect(sorts.last, 'price_asc');
  });

  testWidgets('occupancy panel closed state shows notice and retry button',
      (t) async {
    final dio = Dio();
    var calls = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      calls++;
      h.resolve(Response(
        requestOptions: o,
        statusCode: 200,
        data: jsonEncode(calls == 1
            ? {'result': -2, 'msg': '19:00-次日6:30 系统关闭'}
            : {
                'result': 0,
                'nowTime': '11:30:00',
                'data': [
                  {
                    'groupName': '梅园',
                    'areaId': 1,
                    'useFlag': 1,
                    'holdValue': 340,
                    'seatNum': 1000,
                  }
                ],
              }),
      ));
    }));
    await t.pumpWidget(host(CanteenPanel(service: CanteenOccupancyService(dio))));
    await t.pumpAndSettle();

    expect(find.text('人数统计系统已关闭'), findsOneWidget);
    expect(find.textContaining('19:00-次日6:30 系统关闭'), findsOneWidget);
    expect(find.text('重新获取'), findsOneWidget);

    await t.tap(find.text('重新获取'));
    await t.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('梅园'), findsOneWidget);
    expect(find.text('正常供餐'), findsOneWidget);
    expect(find.text('落座比例 34%'), findsOneWidget);
  });

  test('dish image submission service supports HTTP 200/201, code 200/201, fetch, and withdraw',
      () async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var status = 201;
    var code = 200;
    var deletedId = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.method == 'POST' && o.path == '/api/v1/dishes/101/image-submissions') {
        expect(o.data, {'images': ['img-1.jpg', 'img-2.jpg']});
        h.resolve(response(
          o,
          [
            {
              'id': 3001,
              'dish_id': 101,
              'dish_name': '毛血旺',
              'status': 'pending',
              'is_displayed': false,
              'image': {
                'key': 'img-1.jpg',
                'original_url': 'https://qnhdpic.twt.edu.cn/download/origin/img-1.jpg',
                'thumbnail_url': 'https://qnhdpic.twt.edu.cn/download/thumb/img-1.jpg',
              },
            },
            {
              'id': 3002,
              'dish_id': 101,
              'dish_name': '毛血旺',
              'status': 'PENDING',
              'is_displayed': false,
              'image': {
                'key': 'img-2.jpg',
                'original_url': 'https://qnhdpic.twt.edu.cn/download/origin/img-2.jpg',
              },
            },
          ],
          status: status,
          code: code,
        ));
      } else if (o.method == 'GET' && o.path == '/api/v1/users/me/dish-image-submissions') {
        h.resolve(response(o, {
          'page': 1,
          'page_size': 20,
          'total': 1,
          'total_pages': 1,
          'list': [
            {
              'id': 3001,
              'dish_id': 101,
              'dish_name': '毛血旺',
              'canteen_name': '梅园',
              'window_name': '川湘窗口',
              'status': 'approved',
              'is_displayed': true,
              'admin_note': '图片清晰',
            }
          ],
        }));
      } else if (o.method == 'DELETE' &&
          o.path == '/api/v1/users/me/dish-image-submissions/3001') {
        deletedId = 3001;
        h.resolve(response(o, <String, Object?>{}));
      }
    }));

    for (final (s, c) in [(201, 200), (201, 201), (200, 200)]) {
      status = s;
      code = c;
      final created = await service.submitDishImages(101, ['img-1.jpg', 'img-2.jpg']);
      expect(created.length, 2);
      expect(created.first.status, 'PENDING');
      expect(created.first.imageUrl, 'https://qnhdpic.twt.edu.cn/download/thumb/img-1.jpg');
    }

    final page = await service.fetchMyDishImageSubmissions();
    expect(page.items.single.isDisplayed, isTrue);
    expect(page.items.single.adminNote, '图片清晰');

    await service.withdrawMyDishImageSubmission(3001);
    expect(deletedId, 3001);
  });

  testWidgets('my image submissions page lists statuses and withdraws pending item',
      (t) async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var withdrawn = false;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (o.method == 'GET' && o.path == '/api/v1/users/me/dish-image-submissions') {
        h.resolve(response(o, {
          'page': 1,
          'page_size': 20,
          'total': withdrawn ? 1 : 2,
          'total_pages': 1,
          'list': [
            if (!withdrawn)
              {
                'id': 3001,
                'dish_id': 101,
                'dish_name': '待审毛血旺',
                'canteen_name': '梅园',
                'window_name': '川湘窗口',
                'status': 'pending',
                'is_displayed': false,
              },
            {
              'id': 3002,
              'dish_id': 102,
              'dish_name': '已展示红烧肉',
              'canteen_name': '棠园',
              'window_name': '小炒窗口',
              'status': 'approved',
              'is_displayed': true,
              'admin_note': '拍摄清晰',
            },
          ],
        }));
      } else if (o.method == 'DELETE' &&
          o.path == '/api/v1/users/me/dish-image-submissions/3001') {
        withdrawn = true;
        h.resolve(response(o, <String, Object?>{}));
      }
    }));

    await t.pumpWidget(host(CanteenMyImageSubmissionsPage(service: service)));
    await t.pumpAndSettle();

    expect(find.text('待审毛血旺'), findsOneWidget);
    expect(find.text('待审核'), findsOneWidget);
    expect(find.text('已展示红烧肉'), findsOneWidget);
    expect(find.text('已通过'), findsOneWidget);
    expect(find.text('已展示'), findsOneWidget);
    expect(find.text('拍摄清晰'), findsOneWidget);
    expect(find.text('撤回'), findsOneWidget);

    await t.tap(find.text('撤回'));
    await t.pumpAndSettle();
    await t.tap(find.text('确认撤回'));
    await t.pumpAndSettle();

    expect(withdrawn, isTrue);
    expect(find.text('待审毛血旺'), findsNothing);
    expect(find.text('已展示红烧肉'), findsOneWidget);
  });

  testWidgets('image submission dialog handles 502 uncertain retry and submits successfully',
      (t) async {
    final dio = Dio();
    final service = CanteenService(dio, reviewTokenProvider: () => 'fixture');
    var posts = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      posts++;
      if (posts == 1) {
        h.reject(DioException(
          requestOptions: o,
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: o, statusCode: 502),
        ));
      } else {
        h.resolve(response(
          o,
          [
            {'id': 3009, 'dish_id': 101, 'status': 'pending', 'is_displayed': false}
          ],
          status: 201,
        ));
      }
    }));

    int? result;
    await t.pumpWidget(host(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await showDialog<int>(
            context: context,
            builder: (_) => CanteenImageSubmissionDialog(
              dishName: '毛血旺',
              initialUploadedKeys: const ['img-1.jpg'],
              submit: (keys) => service.submitDishImages(101, keys),
            ),
          );
        },
        child: const Text('打开投稿'),
      ),
    )));
    await t.tap(find.text('打开投稿'));
    await t.pumpAndSettle();

    await t.tap(find.text('提交投稿'));
    await t.pumpAndSettle();
    expect(posts, 1);
    expect(find.text('再次投稿'), findsOneWidget);

    await t.tap(find.text('再次投稿'));
    await t.pumpAndSettle();
    await t.tap(find.text('仍要提交'));
    await t.pumpAndSettle();

    expect(posts, 2);
    expect(result, 1);
  });

  testWidgets(
      'home campus switcher stays hidden for single campus and appears automatically for dual campus',
      (t) async {
    Future<void> pumpWithCanteens(List<Map<String, Object?>> canteens) async {
      final dio = Dio();
      final service = CanteenService(dio);
      dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        if (o.path == '/api/v1/canteens') {
          h.resolve(response(o, canteens));
        } else if (o.path == '/api/v1/tags') {
          h.resolve(response(o, const <Object>[]));
        } else if (o.path == '/api/v1/dishes') {
          final cid = o.queryParameters['canteen_id'];
          final items = cid == 20
              ? [
                  {
                    'dish_id': 201,
                    'dish_name': '学一招牌面',
                    'window_id': 2001,
                    'window_name': '面食窗口',
                    'canteen_id': 20,
                    'canteen_name': '学一食堂',
                    'campus': 2,
                    'price_cents': 1200,
                    'price_text': '12元',
                    'rating_average': 4.8,
                    'rating_count': 10,
                    'is_available': true,
                  }
                ]
              : [
                  {
                    'dish_id': 101,
                    'dish_name': '梅园烤鱼',
                    'window_id': 1001,
                    'window_name': '川菜窗口',
                    'canteen_id': 10,
                    'canteen_name': '梅园',
                    'campus': 1,
                    'price_cents': 1800,
                    'price_text': '18元',
                    'rating_average': 4.9,
                    'rating_count': 20,
                    'is_available': true,
                  }
                ];
          h.resolve(response(o, {
            'list': items,
            'total': items.length,
            'page': 1,
            'page_size': 20,
            'total_pages': 1,
          }));
        } else {
          h.resolve(response(o, const <Object>[]));
        }
      }));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(host(CanteenPage(service: service)));
      await t.pumpAndSettle();
    }

    // Single campus: switcher is hidden.
    await pumpWithCanteens([
      {'id': 10, 'campus': 1, 'name': '梅园', 'is_enabled': true},
    ]);
    expect(find.byKey(const ValueKey('canteen-campus-all')), findsNothing);
    expect(find.byKey(const ValueKey('venue-10')), findsOneWidget);

    // Dual campus: switcher appears automatically and filters venues + dishes.
    await pumpWithCanteens([
      {'id': 10, 'campus': 1, 'name': '梅园', 'is_enabled': true},
      {'id': 20, 'campus': 2, 'name': '学一食堂', 'is_enabled': true},
    ]);
    expect(find.byKey(const ValueKey('canteen-campus-all')), findsOneWidget);
    expect(find.byKey(const ValueKey('canteen-campus-北洋园')), findsOneWidget);
    expect(find.byKey(const ValueKey('canteen-campus-卫津路')), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('canteen-campus-卫津路')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('venue-10')), findsNothing);
    expect(find.byKey(const ValueKey('venue-20')), findsOneWidget);
    expect(find.text('学一招牌面'), findsOneWidget);
    expect(find.text('梅园烤鱼'), findsNothing);
  });
}
