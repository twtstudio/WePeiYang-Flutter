import 'dart:async';

import 'package:dio/dio.dart';

import 'canteen_content_actions.dart';
import 'canteen_content_fields.dart';
import 'canteen_dish_item.dart';
import 'canteen_image_submission_item.dart';
import 'canteen_reply_item.dart';
import 'canteen_review_item.dart';
import 'canteen_tag_item.dart';
import 'canteen_window_item.dart';
import 'canteen_wish_item.dart';

class CanteenListItem {
  const CanteenListItem({
    this.id,
    this.campus,
    this.name,
    this.description,
    this.isEnabled,
    this.sortOrder,
  });

  factory CanteenListItem.fromJson(Map<String, Object?> json) {
    return CanteenListItem(
      id: _readOptional<int>(json, 'id'),
      campus: _readOptional<int>(json, 'campus'),
      name: _readOptional<String>(json, 'name'),
      description: _readOptional<String>(json, 'description'),
      isEnabled: _readOptional<bool>(json, 'is_enabled'),
      sortOrder: _readOptional<int>(json, 'sort_order'),
    );
  }

  final int? id;
  final int? campus;
  final String? name;
  final String? description;
  final bool? isEnabled;
  final int? sortOrder;

  static T? _readOptional<T extends Object>(
      Map<String, Object?> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is T) return value;
    throw FormatException('食堂列表字段 $key 的类型不符合接口文档');
  }
}

class CanteenApiException implements Exception {
  const CanteenApiException(this.code, this.message, {this.httpStatus});

  final int code;
  final String? message;
  final int? httpStatus;

  @override
  String toString() {
    final detail = message?.trim();
    return detail == null || detail.isEmpty
        ? '食堂接口返回业务错误（$code）'
        : '食堂接口返回业务错误（$code）：$detail';
  }
}

typedef CanteenReviewTokenProvider = FutureOr<String?> Function();

class CanteenAuthorizationException implements Exception {
  const CanteenAuthorizationException();
}

typedef CanteenReviewAuthorizationException = CanteenAuthorizationException;

/// 获取食堂登录凭证失败（如换取湖底 token 时断网），请求尚未发出。
class CanteenCredentialException implements Exception {
  const CanteenCredentialException(this.cause);

  final Object cause;

  @override
  String toString() => '食堂登录凭证获取失败：$cause';
}

const canteenWishTitleLimit = 50;
const canteenWishDescriptionLimit = 300;

class CanteenResponseFormatException extends FormatException {
  const CanteenResponseFormatException(this.httpStatus, String message)
      : super(message);

  final int? httpStatus;
}

typedef CanteenReviewResponseException = CanteenResponseFormatException;

class CanteenService {
  CanteenService(this._dio, {CanteenReviewTokenProvider? reviewTokenProvider})
      : _reviewTokenProvider = reviewTokenProvider;

  final Dio _dio;
  final CanteenReviewTokenProvider? _reviewTokenProvider;
  static const _browseHistoryPath = '/api/v1/users/me/browse-history';
  final _browseHistoryWrites = <int?, Future<void>>{};

  bool get canCreateDishReviews => _reviewTokenProvider != null;

  /// 不传 campus 时查询全部校区。
  Future<List<CanteenListItem>> fetchCanteens({int? campus}) {
    return _getList(
      '/api/v1/canteens',
      CanteenListItem.fromJson,
      queryParameters: {if (campus != null) 'campus': campus},
    );
  }

  Future<CanteenListItem> fetchCanteenDetail(int canteenId) async {
    final json = await _getData('/api/v1/canteens/$canteenId');
    final detail = CanteenListItem.fromJson(_readObject(json));
    if (detail.id != null && detail.id != canteenId) {
      throw const FormatException('详情返回了不同的食堂 ID');
    }
    return detail;
  }

  /// 用食堂列表返回的 ID 查询该食堂的窗口。
  Future<List<CanteenWindowItem>> fetchWindows(int canteenId) {
    return _getList(
      '/api/v1/canteens/$canteenId/windows',
      CanteenWindowItem.fromJson,
    );
  }

  Future<CanteenDishPage> fetchCanteenDishes(
    int canteenId, {
    String sort = 'rating',
    int page = 1,
    int pageSize = 20,
    int? minPriceCents,
    int? maxPriceCents,
  }) async {
    final json = await _getData(
      '/api/v1/canteens/$canteenId/dishes',
      queryParameters: {
        'sort': sort,
        'page': page,
        'page_size': pageSize,
        if (minPriceCents != null) 'min_price': minPriceCents,
        if (maxPriceCents != null) 'max_price': maxPriceCents,
      },
    );
    return CanteenDishPage.fromJson(_readObject(json));
  }

  Future<CanteenDishPage> searchDishes({
    String? query,
    int? canteenId,
    int? campus,
    int? windowId,
    List<int> tagIds = const [],
    int? minPriceCents,
    int? maxPriceCents,
    double? minRating,
    String sort = 'rating',
    int page = 1,
    int pageSize = 20,
  }) async {
    final keyword = query?.trim();
    final json = await _getData(
      '/api/v1/dishes',
      queryParameters: {
        if (keyword != null && keyword.isNotEmpty) 'q': keyword,
        if (canteenId != null) 'canteen_id': canteenId,
        if (campus != null) 'campus': campus,
        if (windowId != null) 'window_id': windowId,
        if (tagIds.isNotEmpty) 'tag_ids': tagIds.join(','),
        if (minPriceCents != null) 'min_price': minPriceCents,
        if (maxPriceCents != null) 'max_price': maxPriceCents,
        if (minRating != null) 'min_rating': minRating.toString(),
        'sort': sort,
        'page': page,
        'page_size': pageSize,
      },
    );
    return CanteenDishPage.fromJson(_readObject(json));
  }

  Future<List<CanteenTagItem>> fetchTags() {
    return _getList('/api/v1/tags', CanteenTagItem.fromJson);
  }

  Future<List<CanteenDishItem>> fetchRecommendations({
    int? canteenId,
    int limit = 10,
  }) {
    return _getList(
      '/api/v1/recommendations',
      CanteenDishItem.fromPageJson,
      queryParameters: {
        if (canteenId != null) 'canteen_id': canteenId,
        'limit': limit,
      },
    );
  }

  Future<List<CanteenDishItem>> fetchWindowDishes(int windowId) {
    return _getList(
      '/api/v1/windows/$windowId/dishes',
      CanteenDishItem.fromDetailJson,
    );
  }

  Future<List<String>> fetchPublicWishTitles({
    int? canteenId,
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _getData(
      '/api/v1/wishes',
      queryParameters: {
        if (canteenId != null) 'canteen_id': canteenId,
        'page': page,
        'page_size': pageSize,
      },
    );
    final data = _readObject(response);
    final items = data['list'];
    if (items == null && data['total'] == 0) return const [];
    if (items is! List<Object?>) {
      throw const FormatException('公开许愿接口返回了无效的列表');
    }
    final titles = <String>[];
    for (final item in items) {
      final value = _readObject(item)['title'];
      if (value is String) {
        final title = value.trim();
        if (title.isNotEmpty) titles.add(title);
      }
    }
    return titles;
  }

  Future<CanteenMyWishesResult> fetchMyWishes({
    int page = 1,
    int pageSize = 20,
  }) {
    return _fetchMyCollection(
      '/api/v1/users/me/wishes',
      page: page,
      pageSize: pageSize,
      label: '我的许愿',
      decode: CanteenWishItem.fromJson,
    );
  }

  Future<({List<CanteenDishItem> items, bool hasMore})> fetchMyFavorites({
    int page = 1,
    int pageSize = 20,
  }) {
    return _fetchMyCollection(
      '/api/v1/users/me/favorites',
      page: page,
      pageSize: pageSize,
      label: '我的收藏',
      decode: CanteenDishItem.fromFavoriteJson,
    );
  }

  Future<({List<CanteenDishItem> items, bool hasMore})> fetchMyBrowseHistory({
    int page = 1,
    int pageSize = 20,
  }) {
    return _fetchMyCollection(
      _browseHistoryPath,
      page: page,
      pageSize: pageSize,
      label: '历史浏览',
      decode: CanteenDishItem.fromBrowseHistoryJson,
    );
  }

  Future<void> recordDishBrowse(int dishId) =>
      _writeBrowseHistory(dishId, 'POST');

  Future<void> deleteMyBrowseHistoryEntry(int dishId) =>
      _writeBrowseHistory(dishId, 'DELETE');

  Future<void> clearMyBrowseHistory() => _writeBrowseHistory(null, 'DELETE');

  Future<void> _writeBrowseHistory(int? dishId, String method) async {
    if (dishId != null && dishId < 1) {
      throw ArgumentError.value(dishId, 'dishId', '菜品 ID 须大于 0');
    }
    final pending = dishId == null
        ? _browseHistoryWrites.values.toList()
        : [
            if (_browseHistoryWrites[null] case final clearing?) clearing,
            if (_browseHistoryWrites[dishId] case final previous?) previous,
          ];

    Future<void> send() async {
      final options = (await _authenticatedOptions()).copyWith(method: method);
      if (pending.isNotEmpty) await Future.wait(pending);
      final response = await _dio.request<Object?>(
        dishId == null ? _browseHistoryPath : '$_browseHistoryPath/$dishId',
        options: options,
      );
      _validateResponseWithoutResult(response);
    }

    // 同一菜品的写入按顺序执行。清空排在已有写入之后，新写入等清空结束。
    final request = send();
    final settled = request.then<void>((_) {},
        onError: (Object error, StackTrace stack) {});
    _browseHistoryWrites[dishId] = settled;
    try {
      await request;
    } finally {
      if (identical(_browseHistoryWrites[dishId], settled)) {
        _browseHistoryWrites.remove(dishId);
      }
    }
  }

  Future<bool> isDishFavorite(int dishId) async {
    final state = await fetchMyDishState(dishId);
    if (state['is_favorite'] case final bool saved) return saved;
    throw const FormatException('收藏接口返回了无效的收藏状态');
  }

  Future<bool> setDishFavorite(int dishId, bool isFavorite) async {
    final response = await _dio.put<Object?>(
      '/api/v1/dishes/$dishId/favorite',
      data: {'is_favorite': isFavorite},
      options:
          await _authenticatedOptions(contentType: Headers.jsonContentType),
    );
    final data = _readOk(response);
    if (data case {'my_state': {'is_favorite': bool saved}}) return saved;
    return isDishFavorite(dishId);
  }

  Future<({List<T> items, bool hasMore})> _fetchMyCollection<T extends Object>(
    String path, {
    required int page,
    required int pageSize,
    required String label,
    required T? Function(Map<String, Object?>) decode,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', '页码须从 1 开始');
    if (pageSize < 1 || pageSize > 50) {
      throw ArgumentError.value(pageSize, 'pageSize', '每页须为 1 至 50 条');
    }

    final response = await _getData(
      path,
      queryParameters: {'page': page, 'page_size': pageSize},
      options: await _authenticatedOptions(),
    );
    final data = _readObject(response);
    final currentPage = data['page'];
    if (currentPage != null && currentPage != page) {
      throw FormatException('${label}接口返回了不同的页码');
    }

    final rows = data['list'];
    final total = data['total'];
    if (rows == null && total == 0) {
      return (items: <T>[], hasMore: false);
    }
    if (rows is! List<Object?>) {
      throw FormatException('${label}接口返回了无效的列表');
    }

    final totalPages = data['total_pages'];
    final returnedPageSize = data['page_size'];
    final size = returnedPageSize is int && returnedPageSize > 0
        ? returnedPageSize
        : pageSize;
    final hasMore = totalPages is int && totalPages >= 0
        ? page < totalPages
        : total is int && total >= 0
            ? page * size < total
            : rows.length >= size;

    return (
      items: [
        for (final row in rows)
          if (decode(_readObject(row)) case final item?) item,
      ],
      hasMore: hasMore,
    );
  }

  Future<String> createWish({
    required String title,
    required String description,
    int? canteenId,
  }) async {
    final wishTitle = title.trim();
    final wishDescription = description.trim();
    if (wishTitle.isEmpty || wishTitle.runes.length > canteenWishTitleLimit) {
      throw ArgumentError('菜品名称须为 1 至 $canteenWishTitleLimit 字符');
    }
    if (wishDescription.runes.length > canteenWishDescriptionLimit) {
      throw ArgumentError('许愿说明最多 $canteenWishDescriptionLimit 字符');
    }
    if (canteenId != null && canteenId < 1) {
      throw ArgumentError.value(canteenId, 'canteenId', '食堂 ID 须大于 0');
    }

    final response = await _dio.post<Object?>(
      '/api/v1/users/me/wishes',
      data: {
        if (canteenId != null) 'canteen_id': canteenId,
        'title': wishTitle,
        'description': wishDescription,
      },
      options:
          await _authenticatedOptions(contentType: Headers.jsonContentType),
    );
    final status = response.statusCode;
    try {
      final data = _readResponseData(
        response.data,
        httpStatus: status,
        acceptCreatedCode: true,
      );
      if (status != 200 && status != 201) {
        throw const FormatException('创建许愿接口返回了意外的 HTTP 状态');
      }
      final wish = _readObject(data);
      final id = wish['id'];
      if (id is! int || id < 1) {
        throw const FormatException('创建许愿响应缺少有效的许愿 ID');
      }
      final wishStatus = wish['status'];
      return wishStatus is String ? wishStatus.trim().toUpperCase() : '';
    } on FormatException catch (error) {
      throw CanteenResponseFormatException(status, error.message);
    }
  }

  Future<void> withdrawMyWish(int wishId) async {
    if (wishId < 1) {
      throw ArgumentError.value(wishId, 'wishId', '许愿 ID 须大于 0');
    }
    await _deleteWithoutResult('/api/v1/users/me/wishes/$wishId');
  }

  Future<List<CanteenImageSubmissionItem>> submitDishImages(
    int dishId,
    List<String> images,
  ) async {
    _checkContentId(dishId, 'dishId');
    final keys = [
      for (final image in images)
        if (image.trim().isNotEmpty) image.trim(),
    ];
    if (keys.isEmpty ||
        keys.length != images.length ||
        keys.length > canteenDishImageSubmissionLimit) {
      throw ArgumentError(
          '图片投稿须提交 1 至 $canteenDishImageSubmissionLimit 张有效图片');
    }

    final response = await _dio.post<Object?>(
      '/api/v1/dishes/$dishId/image-submissions',
      data: {'images': keys},
      options:
          await _authenticatedOptions(contentType: Headers.jsonContentType),
    );
    final status = response.statusCode;
    if (!_acceptsStatus(status, 201)) {
      throw CanteenResponseFormatException(status, '意外的 HTTP 状态码');
    }
    try {
      final data = _readResponseData(
        response.data,
        httpStatus: status,
        acceptCreatedCode: true,
      );
      if (data is! List<Object?>) {
        throw const FormatException('图片投稿接口返回了无效的列表');
      }
      return [
        for (final item in data)
          CanteenImageSubmissionItem.fromJson(_readObject(item)),
      ];
    } on FormatException catch (error) {
      throw CanteenResponseFormatException(status, error.message);
    }
  }

  Future<CanteenMyImageSubmissionsResult> fetchMyDishImageSubmissions({
    int page = 1,
    int pageSize = 20,
  }) {
    return _fetchMyCollection(
      '/api/v1/users/me/dish-image-submissions',
      page: page,
      pageSize: pageSize,
      label: '我的图片投稿',
      decode: CanteenImageSubmissionItem.fromJson,
    );
  }

  Future<void> withdrawMyDishImageSubmission(int submissionId) async {
    if (submissionId < 1) {
      throw ArgumentError.value(submissionId, 'submissionId', '投稿 ID 须大于 0');
    }
    await _deleteWithoutResult(
        '/api/v1/users/me/dish-image-submissions/$submissionId');
  }

  Future<CanteenDishItem> fetchDishDetail(int dishId) async {
    final details = _fetchDishDetailData(dishId);
    final experience = _optional(() => fetchDishExperience(dishId));
    final state = _optional(() => fetchMyDishState(dishId));
    final data = await details;
    final extras = await experience;
    final mine = await state;
    final statistics = extras?['statistics'];
    final tags = extras?['tags'];
    return CanteenDishItem.fromDetailJson(
      {
        ...data,
        if (statistics is Map<String, Object?>)
          'statistics': {
            for (final key in [
              'like_count',
              'dislike_count',
              'favorite_count',
              'rating_average',
              'rating_count',
            ])
              if (data.containsKey(key)) key: data[key],
            if (data['statistics'] case Map<String, Object?> values) ...values,
            ...statistics,
          },
        if (tags is List<Object?>) 'tags': tags,
        if (mine != null)
          'my_state': {
            if (data['my_state'] case Map<String, Object?> values) ...values,
            ...mine,
          },
      },
      includeMyState: true,
    );
  }

  Future<Map<String, Object?>> fetchDishExperience(int dishId) async =>
      _readObject(await _getData('/api/v1/dishes/$dishId/experience'));

  Future<Map<String, Object?>> fetchMyDishState(int dishId) async =>
      _readObject(
        await _getData(
          '/api/v1/dishes/$dishId/my-state',
          options: await _authenticatedOptions(),
        ),
      );

  Future<T?> _optional<T>(Future<T> Function() load) async {
    try {
      return await load();
    } on Exception {
      return null;
    }
  }

  Future<Map<String, Object?>> _fetchDishDetailData(int dishId) async {
    final path = '/api/v1/dishes/$dishId';
    final options = await _optional(_authenticatedOptions);
    if (options != null) {
      try {
        return _readObject(await _getData(path, options: options));
      } on CanteenApiException catch (error) {
        if (!_canUsePublicDishDetail(error.code) &&
            !_canUsePublicDishDetail(error.httpStatus)) {
          rethrow;
        }
      } on DioException catch (error) {
        if (!_canUsePublicDishDetail(error.response?.statusCode)) rethrow;
      }
    }
    return {..._readObject(await _getData(path)), 'my_state': null};
  }

  bool _canUsePublicDishDetail(int? status) =>
      status == 401 ||
      status == 403 ||
      (status != null && status >= 500 && status < 600);

  Future<CanteenDishInteraction> setDishReaction(
    int dishId,
    CanteenDishReaction reaction,
  ) async {
    final response = await _dio.put<Object?>(
      '/api/v1/dishes/$dishId/reaction',
      data: {'reaction': reaction.name.toUpperCase()},
      options:
          await _authenticatedOptions(contentType: Headers.jsonContentType),
    );
    final data = _readOk(response);
    final result = data is Map<String, Object?> ? data : <String, Object?>{};
    var interaction = CanteenDishInteraction.fromJson(result);
    if (interaction.reaction == null) {
      interaction = CanteenDishInteraction.fromJson({
        ...result,
        'my_state': await fetchMyDishState(dishId),
      });
    }
    if (interaction.reaction == null) {
      throw const FormatException('未能确认当前菜品态度');
    }
    return interaction;
  }

  Future<CanteenReviewItem> createDishReview(
    int dishId, {
    required int score,
    required String content,
    List<String> images = const [],
  }) async {
    final message = _validatedReviewContent(score, content);
    if (images.length > 3) {
      throw ArgumentError('评价最多可附 3 张图片');
    }

    final response = await _dio.post<Object?>(
      '/api/v1/dishes/$dishId/reviews',
      data: {
        'score': score,
        'content': message,
        if (images.isNotEmpty) 'images': images,
      },
      options:
          await _authenticatedOptions(contentType: Headers.jsonContentType),
    );
    final status = response.statusCode;
    if (status != 200 && status != 201) {
      throw CanteenReviewResponseException(status, '意外的 HTTP 状态码');
    }
    return _readReviewResponse(
      response,
      dishId: dishId,
      acceptCreatedCode: true,
    );
  }

  Future<CanteenReviewItem> updateDishReview(
    int reviewId, {
    required int dishId,
    required int score,
    required String content,
  }) async {
    if (reviewId < 1) {
      throw ArgumentError.value(reviewId, 'reviewId', '评价 ID 须大于 0');
    }
    final message = _validatedReviewContent(score, content);
    final response = await _dio.put<Object?>(
      '/api/v1/reviews/$reviewId',
      data: {'score': score, 'content': message},
      options:
          await _authenticatedOptions(contentType: Headers.jsonContentType),
    );
    if (response.statusCode != 200) {
      throw CanteenReviewResponseException(response.statusCode, '意外的 HTTP 状态码');
    }
    return _readReviewResponse(
      response,
      dishId: dishId,
      reviewId: reviewId,
    );
  }

  Future<void> deleteDishReview(int reviewId) async {
    if (reviewId < 1) {
      throw ArgumentError.value(reviewId, 'reviewId', '评价 ID 须大于 0');
    }
    await _deleteWithoutResult('/api/v1/reviews/$reviewId');
  }

  Future<void> _deleteWithoutResult(String path) async {
    final response = await _dio.delete<Object?>(
      path,
      options: await _authenticatedOptions(),
    );
    _validateResponseWithoutResult(response);
  }

  void _validateResponseWithoutResult(Response<Object?> response) {
    final status = response.statusCode;
    if (status != 200) {
      throw CanteenResponseFormatException(status, '意外的 HTTP 状态码');
    }
    try {
      final data = _readResponseData(response.data, httpStatus: status);
      if (data is! Map) {
        throw const FormatException('食堂接口的响应数据不是对象');
      }
    } on FormatException catch (error) {
      throw CanteenResponseFormatException(status, error.message);
    }
  }

  String _validatedReviewContent(int score, String content) {
    final message = content.trim();
    if (score < 1 || score > 5) {
      throw ArgumentError.value(score, 'score', '评分只能为 1 至 5 星');
    }
    if (message.runes.length > canteenReviewContentLimit) {
      throw ArgumentError('评价正文最多 $canteenReviewContentLimit 字符');
    }
    return message;
  }

  CanteenReviewItem _readReviewResponse(
    Response<Object?> response, {
    int? dishId,
    int? reviewId,
    bool acceptCreatedCode = false,
  }) {
    final status = response.statusCode;
    try {
      final data = _readResponseData(
        response.data,
        httpStatus: status,
        acceptCreatedCode: acceptCreatedCode,
      );
      final review = CanteenReviewItem.fromJson(_readObject(data));
      if ((review.id ?? 0) <= 0) {
        throw const FormatException('评价响应缺少有效的评价 ID');
      }
      if (reviewId != null && review.id != reviewId) {
        throw const FormatException('评价响应的评价 ID 不匹配');
      }
      if (dishId != null && review.dishId != null && review.dishId != dishId) {
        throw const FormatException('评价响应的菜品 ID 不匹配');
      }
      return review;
    } on FormatException catch (error) {
      throw CanteenReviewResponseException(status, error.message);
    } on TypeError {
      throw CanteenReviewResponseException(status, '评价字段类型不符合接口文档');
    }
  }

  Future<CanteenReviewItem> fetchReviewDetail(int reviewId) async {
    if (reviewId < 1) {
      throw ArgumentError.value(reviewId, 'reviewId', '评价 ID 须大于 0');
    }
    final response = await _dio.get<Object?>('/api/v1/reviews/$reviewId');
    if (response.statusCode != 200) {
      throw CanteenReviewResponseException(response.statusCode, '意外的 HTTP 状态码');
    }
    return _readReviewResponse(response, reviewId: reviewId);
  }

  Future<CanteenReplyPage> fetchReviewReplies(
    int reviewId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (reviewId < 1) {
      throw ArgumentError.value(reviewId, 'reviewId', '评价 ID 须大于 0');
    }
    return _fetchReplyPage('/api/v1/reviews/$reviewId/replies', page, pageSize);
  }

  Future<CanteenReplyItem> createReply(
    int reviewId, {
    required String content,
    required List<String> images,
    int? parentReplyId,
  }) async {
    _checkContentId(reviewId, 'reviewId');
    if (parentReplyId != null) _checkContentId(parentReplyId, 'parentReplyId');
    final data = await _writeContent(
      'POST',
      '/api/v1/reviews/$reviewId/replies',
      {
        ..._replyBody(content, images),
        if (parentReplyId != null) 'parent_reply_id': parentReplyId,
      },
      status: 201,
    );
    final reply = CanteenReplyItem.fromJson(data);
    if (reply.id == null ||
        (reply.reviewId != null && reply.reviewId != reviewId)) {
      throw const FormatException('创建回复的响应缺少有效标识');
    }
    return reply;
  }

  Future<CanteenReplyItem> updateReply(
    int replyId, {
    required String content,
    required List<String> images,
  }) async {
    _checkContentId(replyId, 'replyId');
    final data = await _writeContent(
      'PUT',
      '/api/v1/replies/$replyId',
      _replyBody(content, images),
    );
    final reply = CanteenReplyItem.fromJson(data);
    if (reply.id != replyId) {
      throw const FormatException('修改回复的响应 ID 不匹配');
    }
    return reply;
  }

  Future<void> deleteReply(int replyId) async {
    _checkContentId(replyId, 'replyId');
    await _deleteWithoutResult('/api/v1/replies/$replyId');
  }

  Map<String, Object?> _replyBody(String content, List<String> images) {
    final trimmed = content.trim();
    if ((trimmed.isEmpty && images.isEmpty) ||
        trimmed.runes.length > canteenReplyTextLimit ||
        images.length > canteenReplyImageLimit ||
        images.any((image) => image.trim().isEmpty)) {
      throw ArgumentError('回复需要文字或图片，最多 3000 字和 3 张图片');
    }
    return {'content': trimmed, 'images': images};
  }

  Future<CanteenLikeStates> fetchContentLikeStates({
    Iterable<int> reviewIds = const [],
    Iterable<int> replyIds = const [],
  }) async {
    final reviews = reviewIds.toSet();
    final replies = replyIds.toSet();
    if (reviews.length + replies.length > 100 ||
        [...reviews, ...replies].any((id) => id < 1)) {
      throw ArgumentError('每次可查询最多 100 个有效内容 ID');
    }
    if (reviews.isEmpty && replies.isEmpty) {
      return (reviews: <int>{}, replies: <int>{});
    }
    final data = await _writeContent(
      'POST',
      '/api/v1/users/me/content-like-states',
      {'review_ids': reviews.toList(), 'reply_ids': replies.toList()},
    );
    Set<int> readIds(String key, Set<int> requested) {
      final value = data[key];
      if (value == null || requested.isEmpty) return <int>{};
      if (value is! List<Object?> || value.any((id) => id is! int)) {
        throw const FormatException('点赞状态响应包含无效 ID');
      }
      return value.cast<int>().where(requested.contains).toSet();
    }

    return (
      reviews: readIds('liked_review_ids', reviews),
      replies: readIds('liked_reply_ids', replies),
    );
  }

  Future<CanteenLikeResult> setContentLike(
    CanteenContentTarget target,
    int id,
    bool liked,
  ) async {
    _checkContentId(id, 'targetId');
    final data = await _writeContent(
      'PUT',
      '/api/v1/${target.path}/$id/like',
      {'is_liked': liked},
    );
    if (data
        case {
          'target_id': int returnedId,
          'is_liked': bool saved,
          'like_count': int count
        } when returnedId == id && count >= 0) {
      return (liked: saved, count: count);
    }
    throw const FormatException('点赞响应与操作内容不匹配');
  }

  Future<void> reportContent(
    CanteenContentTarget target,
    int id,
    CanteenReportReason reason, {
    String detail = '',
  }) async {
    _checkContentId(id, 'targetId');
    final note = detail.trim();
    if (note.runes.length > 500) throw ArgumentError('举报说明不能超过 500 字');
    final data = await _writeContent(
      'POST',
      '/api/v1/${target.path}/$id/reports',
      {'reason': reason.wireValue, if (note.isNotEmpty) 'detail': note},
      status: 201,
    );
    final reportId = data['id'];
    if (reportId is! int ||
        reportId < 1 ||
        (data['target_id'] != null && data['target_id'] != id) ||
        (data['target_type'] != null &&
            data['target_type'] != target.wireType)) {
      throw const FormatException('举报响应与操作内容不匹配');
    }
  }

  Future<CanteenAccount> fetchCurrentUser() async =>
      CanteenAccount.fromJson(_readObject(await _getData(
        '/api/v1/users/me',
        options: await _authenticatedOptions(),
      )));

  Future<CanteenAccount> syncCurrentUser() async => CanteenAccount.fromJson(
        await _writeContent('POST', '/api/v1/users/me/sync', null),
      );

  Future<Map<String, Object?>> _writeContent(
    String method,
    String path,
    Map<String, Object?>? body, {
    int status = 200,
  }) async {
    final options = await _authenticatedOptions(
      contentType: body == null ? null : Headers.jsonContentType,
    );
    final response = await _dio.request<Object?>(
      path,
      data: body,
      options: options.copyWith(method: method),
    );
    if (!_acceptsStatus(response.statusCode, status)) {
      throw CanteenResponseFormatException(response.statusCode, '意外的 HTTP 状态码');
    }
    return _readObject(_readResponseData(
      response.data,
      httpStatus: response.statusCode,
      acceptCreatedCode: status == 201,
    ));
  }

  // 创建接口按文档返回 201，与创建许愿、评价一致，也接受网关改写的 200。
  bool _acceptsStatus(int? actual, int expected) =>
      actual == expected || (expected == 201 && actual == 200);

  void _checkContentId(int id, String argument) {
    if (id < 1) throw ArgumentError.value(id, argument, 'ID 须大于 0');
  }

  Future<CanteenReplyPage> fetchReplyChildren(
    int rootReplyId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (rootReplyId < 1) {
      throw ArgumentError.value(rootReplyId, 'rootReplyId', '回复 ID 须大于 0');
    }
    return _fetchReplyPage(
      '/api/v1/replies/$rootReplyId/children',
      page,
      pageSize,
      includeChildPreview: false,
    );
  }

  Future<CanteenReplyPage> _fetchReplyPage(
    String path,
    int page,
    int pageSize, {
    bool includeChildPreview = true,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', '页码须大于 0');
    if (pageSize < 1 || pageSize > 50) {
      throw ArgumentError.value(pageSize, 'pageSize', '每页须为 1 至 50 条');
    }
    final data = await _getData(
      path,
      queryParameters: {'page': page, 'page_size': pageSize},
    );
    final result = _readContentPage(
      data,
      '回复',
      (json) => CanteenReplyItem.fromJson(
        json,
        includeChildPreview: includeChildPreview,
      ),
    );
    if (result.page != page ||
        result.pageSize < 1 ||
        result.total < 0 ||
        result.totalPages < 0) {
      throw const FormatException('回复接口返回了无效的分页数据');
    }
    return result;
  }

  Future<CanteenReviewPage> fetchDishReviews(
    int dishId, {
    String rating = 'all',
    String sort = 'hot',
    int page = 1,
    int pageSize = 20,
  }) async {
    final data = await _getData(
      '/api/v1/dishes/$dishId/reviews',
      queryParameters: {
        'rating': rating,
        'sort': sort,
        'page': page,
        'page_size': pageSize,
      },
    );
    return _readContentPage(data, '公开评价', CanteenReviewItem.fromJson);
  }

  Future<CanteenReviewPage> fetchMyReviews({
    int page = 1,
    int pageSize = 20,
  }) async {
    return _fetchMyReviewsPage(page, pageSize, await _authenticatedOptions());
  }

  Future<CanteenReviewItem?> findMyDishReview(int dishId,
      {int? reviewId}) async {
    final options = await _authenticatedOptions();
    if (reviewId != null) {
      try {
        final review = await fetchReviewDetail(reviewId);
        if (review.dishId == dishId && review.isEnabled) return review;
      } on DioException catch (error) {
        if (!const {403, 404, 410}.contains(error.response?.statusCode))
          rethrow;
      } on CanteenApiException catch (error) {
        if (!const {403, 404, 410}.contains(error.code)) rethrow;
      }
    }
    // Hidden reviews are still available to their author through /users/me.
    for (var page = 1;; page++) {
      final result = await _fetchMyReviewsPage(page, 50, options);
      if (result.page != page) {
        throw const FormatException('我的评价接口返回了不同的页码');
      }
      for (final review in result.items) {
        if (review.dishId == dishId ||
            (review.dishId == null &&
                reviewId != null &&
                review.id == reviewId)) {
          return review;
        }
      }
      if (page >= result.totalPages) return null;
    }
  }

  Future<CanteenReviewPage> _fetchMyReviewsPage(
    int page,
    int pageSize,
    Options options,
  ) async {
    final data = await _getData(
      '/api/v1/users/me/reviews',
      queryParameters: {'page': page, 'page_size': pageSize},
      options: options,
    );
    return _readContentPage(data, '我的评价', CanteenReviewItem.fromJson);
  }

  CanteenContentPage<T> _readContentPage<T>(
    Object? data,
    String name,
    T Function(Map<String, Object?>) decode,
  ) {
    if (data
        case {
          'list': List<Object?> items,
          'page': int currentPage,
          'page_size': int currentPageSize,
          'total': int total,
          'total_pages': int totalPages,
        }) {
      return (
        items: [
          for (final item in items) decode(_readObject(item)),
        ],
        page: currentPage,
        pageSize: currentPageSize,
        total: total,
        totalPages: totalPages,
      );
    }
    throw FormatException('${name}接口返回了无效的分页数据');
  }

  Future<Options> _authenticatedOptions({String? contentType}) async {
    final String? token;
    try {
      token = (await _reviewTokenProvider?.call())?.trim();
    } on CanteenAuthorizationException {
      rethrow;
    } on Exception catch (error) {
      throw CanteenCredentialException(error);
    }
    if (token == null || token.isEmpty) {
      throw const CanteenAuthorizationException();
    }
    return Options(
      contentType: contentType,
      headers: {'Authorization': 'Bearer $token'},
    );
  }

  Future<List<T>> _getList<T>(
    String path,
    T Function(Map<String, Object?>) decode, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final data = await _getData(path, queryParameters: queryParameters);
    if (data is! List<Object?>) {
      throw const FormatException('食堂接口的 data 不是列表');
    }
    return [for (final item in data) decode(_readObject(item))];
  }

  Future<Object?> _getData(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final response = await _dio.get<Object?>(
      path,
      queryParameters: queryParameters,
      options: options,
    );

    return _readOk(response);
  }

  Object? _readOk(Response<Object?> response) {
    if (response.statusCode != 200) {
      throw CanteenResponseFormatException(response.statusCode, '意外的 HTTP 状态码');
    }
    return _readResponseData(response.data, httpStatus: response.statusCode);
  }

  Object? _readResponseData(
    Object? json, {
    int? httpStatus,
    bool acceptCreatedCode = false,
  }) {
    final body = _readObject(json);
    final code = body['code'];
    if (code is! int) {
      throw const FormatException('食堂接口缺少有效的业务状态码');
    }
    // 创建接口有的会把 HTTP 201 同步写到响应体的业务码中。
    if (code != 200 && !(acceptCreatedCode && code == 201)) {
      final message = body['msg'];
      throw CanteenApiException(
        code,
        message is String ? message : null,
        httpStatus: httpStatus,
      );
    }
    return body['data'];
  }

  Map<String, Object?> _readObject(Object? value) {
    if (value is Map<String, Object?>) return value;
    throw const FormatException('食堂接口返回了无效的 JSON 对象');
  }
}
