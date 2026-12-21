enum CanteenDishReaction {
  like,
  dislike,
  none;

  static CanteenDishReaction? fromJson(Object? value) =>
      switch (value is String ? value.trim().toUpperCase() : null) {
        'LIKE' => like,
        'DISLIKE' => dislike,
        'NONE' => none,
        _ => null,
      };
}

class CanteenDishInteraction {
  const CanteenDishInteraction({
    this.isFavorite,
    this.reaction,
    this.reviewId,
    this.reviewStateKnown = false,
    this.likeCount,
    this.dislikeCount,
    this.favoriteCount,
  });

  factory CanteenDishInteraction.fromJson(
    Map<String, Object?> json, {
    bool includeMyState = true,
  }) {
    final value = json['my_state'];
    final state =
        includeMyState && value is Map<String, Object?> ? value : null;
    final favorite = state?['is_favorite'];
    final reviewId = state?['review_id'];
    return CanteenDishInteraction(
      reviewStateKnown: state != null &&
          state.containsKey('review_id') &&
          (reviewId == null || (reviewId is int && reviewId > 0)),
      reviewId: reviewId is int && reviewId > 0 ? reviewId : null,
      isFavorite: favorite is bool ? favorite : null,
      reaction: CanteenDishReaction.fromJson(state?['reaction']),
      likeCount: CanteenDishItem._statistic<int>(json, 'like_count'),
      dislikeCount: CanteenDishItem._statistic<int>(json, 'dislike_count'),
      favoriteCount: CanteenDishItem._statistic<int>(json, 'favorite_count'),
    );
  }

  final bool? isFavorite;
  final CanteenDishReaction? reaction;
  final int? reviewId;
  final bool reviewStateKnown;
  final int? likeCount;
  final int? dislikeCount;
  final int? favoriteCount;
}

class CanteenDishItem {
  CanteenDishItem._(
    Map<String, Object?> json, {
    required bool paginated,
    bool allowMissingCardFields = false,
    bool includeMyState = false,
  })  : id = _required<int>(json, paginated ? 'dish_id' : 'id'),
        name = allowMissingCardFields
            ? _accountCardName(json['dish_name'])
            : _required<String>(json, paginated ? 'dish_name' : 'name'),
        windowId = allowMissingCardFields
            ? json['window_id'] as int?
            : _required<int>(json, 'window_id'),
        windowName = json['window_name'] as String?,
        canteenId = json['canteen_id'] as int?,
        canteenName = json['canteen_name'] as String?,
        campus = json['campus'] as int?,
        description = json['description'] as String?,
        coverUrl = json['cover_url'] as String?,
        priceText = json['price_text'] as String?,
        priceCents = json['price_cents'] as int?,
        tags = _readTags(json['tags']),
        rating = _statistic<num>(json, 'rating_average')?.toDouble(),
        ratingCount = _statistic<int>(json, 'rating_count'),
        goodReviewCount = _readGoodReviewCount(json['rating_distribution']),
        interaction = CanteenDishInteraction.fromJson(
          json,
          includeMyState: includeMyState,
        ),
        isAvailable =
            (json[paginated ? 'is_available' : 'is_enabled']) as bool?;

  factory CanteenDishItem.fromPageJson(Map<String, Object?> json) =>
      CanteenDishItem._(json, paginated: true);

  factory CanteenDishItem.fromDetailJson(
    Map<String, Object?> json, {
    bool includeMyState = false,
  }) =>
      CanteenDishItem._(
        json,
        paginated: false,
        includeMyState: includeMyState,
      );

  static CanteenDishItem? fromFavoriteJson(Map<String, Object?> json) {
    return _fromAccountCard(
        {...json, 'is_available': json['is_available'] == true});
  }

  static CanteenDishItem? fromBrowseHistoryJson(Map<String, Object?> json) {
    final dish = json['dish'];
    return dish is Map<String, Object?> ? _fromAccountCard(dish) : null;
  }

  static CanteenDishItem? _fromAccountCard(Map<String, Object?> json) {
    final id = json['dish_id'];
    if (id is! int || id < 1) return null;
    return CanteenDishItem._(
      json,
      paginated: true,
      allowMissingCardFields: true,
    );
  }

  final int id;
  final String name;
  final int? windowId;
  final String? windowName;
  final int? canteenId;
  final String? canteenName;
  final int? campus;
  final String? description;
  final String? coverUrl;
  final String? priceText;
  final int? priceCents;
  final List<String> tags;
  final double? rating;
  final int? ratingCount;
  final int goodReviewCount;
  final CanteenDishInteraction interaction;
  final bool? isAvailable;

  static String _accountCardName(Object? value) {
    final name = value is String ? value.trim() : '';
    return name.isEmpty ? '未命名菜品' : name;
  }

  static T _required<T extends Object>(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is T) return value;
    throw FormatException('菜品字段 $key 缺失或类型不正确');
  }

  static T? _statistic<T extends num>(Map<String, Object?> json, String key) {
    final statistics = json['statistics'];
    final value =
        statistics is Map<String, Object?> ? statistics[key] : json[key];
    return value is T ? value : null;
  }

  static int _readGoodReviewCount(Object? value) {
    if (value is! Map<String, Object?>) return 0;
    int readStar(String key) => switch (value[key]) {
          int count when count > 0 => count,
          num count when count > 0 => count.toInt(),
          _ => 0,
        };
    return readStar('4') + readStar('5');
  }

  static List<String> _readTags(Object? value) {
    if (value is! List<Object?>) return const [];
    final names = <String>{};
    for (final item in value) {
      final name = item is Map<String, Object?>
          ? item['name'] ?? item['tag_name']
          : item;
      if (name is String && name.trim().isNotEmpty) names.add(name.trim());
    }
    return names.toList(growable: false);
  }
}

class CanteenDishPage {
  const CanteenDishPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  factory CanteenDishPage.fromJson(Map<String, Object?> json) {
    final items = json['list'];
    if (items is! List<Object?>) {
      throw const FormatException('菜品分页结果缺少 list 数组');
    }
    return CanteenDishPage(
      items: [
        for (final item in items)
          if (item is Map<String, Object?>)
            CanteenDishItem.fromPageJson(item)
          else
            throw const FormatException('菜品列表元素不是 JSON 对象'),
      ],
      page: CanteenDishItem._required<int>(json, 'page'),
      pageSize: CanteenDishItem._required<int>(json, 'page_size'),
      total: CanteenDishItem._required<int>(json, 'total'),
      totalPages: CanteenDishItem._required<int>(json, 'total_pages'),
    );
  }

  final List<CanteenDishItem> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  bool get hasNextPage => page < totalPages;
}
