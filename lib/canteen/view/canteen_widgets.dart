import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_service.dart';
import 'canteen_catalog.dart';
import 'canteen_dish_detail_page.dart';
import 'canteen_live_catalog.dart';
import 'canteen_personal_store.dart';

Future<Map<String, double>> readCanteenRatings(
    Iterable<CanteenDish> dishes) async {
  Map<String, Object?> local;
  try {
    local = await SharedPreferencesAsync().getAll(
      allowList: dishes.map((dish) => canteenReviewKey(dish.id)).toSet(),
    );
  } on Exception {
    local = const {};
  }
  final ratings = <String, double>{};
  for (final dish in dishes) {
    if (!dish.isDemo) continue;
    final ownReview = decodeCanteenReview(local[canteenReviewKey(dish.id)]);
    final score = canteenAverageRating([
      if (ownReview != null) ownReview,
      ...dish.reviews,
    ]);
    if (score != null) ratings[dish.id] = score;
  }
  return ratings;
}

Future<void> openCanteenDish(
  BuildContext context,
  CanteenDish dish, {
  CanteenService? service,
  bool? initialFavorite,
  ValueChanged<bool>? onFavoriteChanged,
  VoidCallback? onVisitRecorded,
}) async {
  final dishService = service ?? canteenService;
  Future<bool>? recording;
  final navigation = Navigator.of(context).push(
    PaneRoute<void>(
      builder: (_) => dish.isDemo
          ? _detailPage(dish)
          : _RemoteDishDetail(
              dish: dish,
              service: dishService,
              initialFavorite: initialFavorite,
              onFavoriteChanged: onFavoriteChanged,
              onViewed: (dishId) {
                recording ??= _recordDishBrowse(dishService, dishId);
              },
            ),
    ),
  );
  if (dish.isDemo) await recordCanteenDishVisit(dish);
  await navigation;
  final visit = recording;
  if (onVisitRecorded != null &&
      visit != null &&
      await visit &&
      context.mounted) {
    onVisitRecorded();
  }
}

Future<bool> _recordDishBrowse(CanteenService service, int dishId) async {
  try {
    await service.recordDishBrowse(dishId);
    return true;
  } on CanteenAuthorizationException {
    return false;
  } catch (error) {
    if (kDebugMode) {
      final status = switch (error) {
        DioException failure => failure.response?.statusCode,
        CanteenApiException failure => failure.httpStatus,
        CanteenResponseFormatException failure => failure.httpStatus,
        _ => null,
      };
      final code = switch (error) {
        CanteenApiException failure => failure.code,
        DioException(response: Response(data: {'code': int code})) => code,
        _ => null,
      };
      final reason =
          error is DioException ? error.type.name : error.runtimeType;
      debugPrint(
        '[CanteenHistory] POST /api/v1/users/me/browse-history/{dishId} '
        'http=${status ?? '-'} code=${code ?? '-'} reason=$reason',
      );
    }
    return false;
  }
}

Widget _detailPage(
  CanteenDish dish, {
  CanteenService? service,
  VoidCallback? refreshReviewStats,
  bool? initialFavorite,
  ValueChanged<bool>? onFavoriteChanged,
  CanteenDishInteraction? interaction,
}) {
  final remoteId = dish.remoteId;
  return CanteenDishDetailPage(
    dishId: dish.id,
    name: dish.name,
    campus: dish.venue.campus,
    canteen: dish.venue.name,
    price: dish.price,
    listedPrice: dish.listedPrice,
    description: dish.description,
    imageUrl: dish.imageUrl,
    counter: dish.counter,
    waitMinutes: dish.waitMinutes,
    tags: dish.tags,
    reviews: dish.reviews,
    averageRating: dish.rating,
    ratingCount: dish.ratingCount,
    loadPublicReviews: service != null && remoteId != null
        ? (page, pageSize) =>
            service.fetchDishReviews(remoteId, page: page, pageSize: pageSize)
        : null,
    loadReviewDetail: service?.fetchReviewDetail,
    replyService: service,
    loadOwnReview:
        service != null && service.canCreateDishReviews && remoteId != null
            ? () => service.findMyDishReview(
                  remoteId,
                  reviewId: interaction?.reviewId,
                )
            : null,
    publishReview:
        service != null && service.canCreateDishReviews && remoteId != null
            ? (review) => service.createDishReview(
                  remoteId,
                  score: review.stars,
                  content: review.content,
                )
            : null,
    updateReview:
        service != null && service.canCreateDishReviews && remoteId != null
            ? (reviewId, review) => service.updateDishReview(
                  reviewId,
                  dishId: remoteId,
                  score: review.stars,
                  content: review.content,
                )
            : null,
    deleteReview:
        service != null && service.canCreateDishReviews && remoteId != null
            ? service.deleteDishReview
            : null,
    refreshReviewStats: refreshReviewStats,
    initialFavorite: interaction?.isFavorite ?? initialFavorite,
    initialInteraction: interaction,
    setReaction: service != null && remoteId != null
        ? (reaction) => service.setDishReaction(remoteId, reaction)
        : null,
    loadFavorite: service != null && remoteId != null
        ? () => service.isDishFavorite(remoteId)
        : null,
    setFavorite: service != null && remoteId != null
        ? (value) async {
            final saved = await service.setDishFavorite(remoteId, value);
            onFavoriteChanged?.call(saved);
            return saved;
          }
        : null,
    isDemo: dish.isDemo,
  );
}

class _RemoteDishDetail extends StatefulWidget {
  const _RemoteDishDetail({
    required this.dish,
    required this.service,
    required this.onViewed,
    this.initialFavorite,
    this.onFavoriteChanged,
  });

  final CanteenDish dish;
  final CanteenService service;
  final ValueChanged<int> onViewed;
  final bool? initialFavorite;
  final ValueChanged<bool>? onFavoriteChanged;

  @override
  State<_RemoteDishDetail> createState() => _RemoteDishDetailState();
}

typedef _LoadedDishDetail = ({
  CanteenDish dish,
  CanteenDishInteraction interaction,
});

class _RemoteDishDetailState extends State<_RemoteDishDetail> {
  late Future<_LoadedDishDetail> _dish = _load();

  Future<_LoadedDishDetail> _load() async {
    final initial = widget.dish;
    final item = await widget.service.fetchDishDetail(initial.remoteId!);
    if (item.id != initial.remoteId) {
      throw const FormatException('详情返回了不同菜品 ID');
    }
    final detail = presentCanteenDish(
      item,
      venue: CanteenVenue(
        id: item.canteenId?.toString() ?? initial.venue.id,
        name: item.canteenName ?? initial.venue.name,
        campus: initial.venue.campus,
      ),
    );
    if (mounted && ModalRoute.of(context)?.isActive == true) {
      widget.onViewed(item.id);
    }
    return (dish: detail, interaction: item.interaction);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_LoadedDishDetail>(
      future: _dish,
      builder: (context, snapshot) {
        final detail = snapshot.data;
        if (detail != null) {
          return _detailPage(
            detail.dish,
            service: widget.service,
            interaction: detail.interaction,
            initialFavorite: widget.initialFavorite,
            onFavoriteChanged: widget.onFavoriteChanged,
            refreshReviewStats: () {
              setState(() {
                _dish = _load().catchError((Object _) => detail);
              });
            },
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('菜品详情')),
          body: Center(
            child: snapshot.hasError
                ? TextButton(
                    onPressed: () {
                      setState(() {
                        _dish = _load();
                      });
                    },
                    child: const Text('菜品详情加载失败，点击重试'),
                  )
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

class CanteenNavigationBar extends StatelessWidget {
  const CanteenNavigationBar({
    super.key,
    required this.index,
    required this.onSelected,
  });

  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    return NavigationBar(
      height: 64,
      backgroundColor: theme.get(WpyColorKey.primaryBackgroundColor),
      indicatorColor: theme.get(WpyColorKey.linkBlue).withValues(alpha: .16),
      selectedIndex: index,
      onDestinationSelected: onSelected,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: '首页',
        ),
        NavigationDestination(
          icon: Icon(Icons.lightbulb_outline),
          selectedIcon: Icon(Icons.lightbulb),
          label: '许愿',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: '我的',
        ),
      ],
    );
  }
}

class DishPhoto extends StatelessWidget {
  const DishPhoto({super.key, this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final accent = WpyTheme.of(context).get(WpyColorKey.linkBlue);
    final uri = Uri.tryParse(imageUrl?.trim() ?? '');
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: uri != null &&
              (uri.scheme == 'https' || uri.scheme == 'http') &&
              uri.host.isNotEmpty
          ? LayoutBuilder(
              builder: (_, constraints) => WpyPic(
                uri.toString(),
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                fit: BoxFit.cover,
              ),
            )
          : ColoredBox(
              color: accent.withValues(alpha: .09),
              child: Center(child: Icon(Icons.restaurant, color: accent)),
            ),
    );
  }
}

class CanteenDishCard extends StatelessWidget {
  const CanteenDishCard({
    super.key,
    required this.dish,
    required this.onTap,
    this.trailing,
    this.rating,
    this.featured = false,
  });

  final CanteenDish dish;
  final VoidCallback? onTap;
  final Widget? trailing;
  final double? rating;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.linkBlue);
    final displayedRating = rating ?? dish.rating;

    return Card(
      color: theme.get(WpyColorKey.primaryBackgroundColor),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final photoSize = constraints.maxWidth * (featured ? .43 : .25);
              return Row(
                children: [
                  SizedBox.square(
                    dimension: photoSize
                        .clamp(38.0, featured ? 128.0 : 72.0)
                        .toDouble(),
                    child: DishPhoto(imageUrl: dish.imageUrl),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dish.name,
                          style: TextStyle(
                            color: textColor,
                            fontSize: featured ? 20 : 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (displayedRating != null)
                          Text('★ ${displayedRating.toStringAsFixed(1)}',
                              style: TextStyle(color: accent)),
                        if (dish.tags.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 3,
                              children: [
                                for (final tag in dish.tags.take(2))
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: accent.withValues(alpha: .28),
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      child: Text(
                                        tag,
                                        style: TextStyle(
                                          color: accent,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        if (dish.venue.name.isNotEmpty ||
                            dish.counter.isNotEmpty)
                          Text(
                            [dish.venue.name, dish.counter]
                                .where((part) => part.isNotEmpty)
                                .join(' · '),
                            style: TextStyle(color: secondary, fontSize: 12),
                          ),
                        Text(
                          dish.priceText,
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onTap == null)
                    Text(
                      '暂不可访问',
                      style: TextStyle(color: secondary, fontSize: 12),
                    ),
                  if (trailing != null)
                    trailing!
                  else if (onTap != null)
                    Icon(Icons.chevron_right, size: 18, color: secondary),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class CanteenPersonalScaffold extends StatelessWidget {
  const CanteenPersonalScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });

  final String title;
  final Widget child;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final accent = theme.get(WpyColorKey.linkBlue);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: Text(title),
        actions: actions,
        backgroundColor: background,
        foregroundColor: textColor,
        flexibleSpace: ColoredBox(color: accent.withValues(alpha: .16)),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .72],
            colors: [accent.withValues(alpha: .16), background],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: child,
            ),
          ),
        ),
      ),
      bottomNavigationBar: CanteenNavigationBar(
        index: 2,
        onSelected: (index) => Navigator.of(context).pop(index),
      ),
    );
  }
}

class CanteenDishFeed extends StatefulWidget {
  const CanteenDishFeed({
    super.key,
    required this.request,
    required this.loadPage,
    required this.toDish,
    required this.onOpen,
    required this.padding,
    this.header,
  });

  final Object request;
  final Future<CanteenDishPage> Function(int page) loadPage;
  final CanteenDish Function(CanteenDishItem item) toDish;
  final ValueChanged<CanteenDish> onOpen;
  final EdgeInsets padding;
  final Widget? header;

  @override
  State<CanteenDishFeed> createState() => _CanteenDishFeedState();
}

class _CanteenDishFeedState extends State<CanteenDishFeed> {
  final _dishes = <CanteenDish>[];
  final _dishIds = <String>{};
  var _generation = 0;
  var _nextPage = 1;
  var _loading = false;
  var _failed = false;
  var _hasNextPage = true;

  @override
  void initState() {
    super.initState();
    _loadNext();
  }

  @override
  void didUpdateWidget(CanteenDishFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request != widget.request) {
      _generation++;
      _nextPage = 1;
      _loading = false;
      _hasNextPage = true;
      _dishes.clear();
      _dishIds.clear();
      _loadNext();
    }
  }

  Future<void> _loadNext() async {
    if (_loading || !_hasNextPage) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.loadPage(_nextPage);
      if (!mounted || generation != _generation) return;
      final dishes = page.items
          .where((item) => item.isAvailable != false)
          .map(widget.toDish)
          .toList();
      setState(() {
        for (final dish in dishes) {
          if (_dishIds.add(dish.id)) _dishes.add(dish);
        }
        _hasNextPage = page.hasNextPage && page.page >= _nextPage;
        _nextPage = page.page + 1;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: LinearProgressIndicator(),
      );
    }
    if (_failed) {
      return TextButton(
        onPressed: _loadNext,
        child: const Text('菜品加载失败，点击重试'),
      );
    }
    if (_hasNextPage) {
      return TextButton(onPressed: _loadNext, child: const Text('加载更多菜品'));
    }
    if (_dishes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: Text('没有找到匹配的菜品')),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final header = widget.header;
    final headerCount = header == null ? 0 : 1;
    return ListView.builder(
      primary: false,
      padding: widget.padding,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: headerCount + _dishes.length + 1,
      itemBuilder: (context, index) {
        if (header != null && index == 0) return header;
        final dishIndex = index - headerCount;
        if (dishIndex == _dishes.length) return _footer();
        final dish = _dishes[dishIndex];
        return CanteenDishCard(
          key: ValueKey('dish-' + dish.id),
          dish: dish,
          onTap: () => widget.onOpen(dish),
        );
      },
    );
  }
}
