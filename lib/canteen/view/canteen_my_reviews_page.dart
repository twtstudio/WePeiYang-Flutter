import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_review_item.dart';
import '../network/canteen_service.dart';
import 'canteen_catalog.dart';
import 'canteen_live_catalog.dart';
import 'canteen_public_reviews.dart';
import 'canteen_ui_helpers.dart';
import 'canteen_widgets.dart';

class CanteenMyReviewsPage extends StatefulWidget {
  const CanteenMyReviewsPage({super.key, required this.service});

  final CanteenService service;

  @override
  State<CanteenMyReviewsPage> createState() => _CanteenMyReviewsPageState();
}

class _CanteenMyReviewsPageState extends State<CanteenMyReviewsPage> {
  final _reviews = <CanteenReviewItem>[];
  final _reviewIds = <int>{};
  int _nextPage = 1;
  int _requestGeneration = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _retryRefresh = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    canteenRatingsRevision.addListener(_onRatingsChanged);
    _load();
  }

  void _onRatingsChanged() => _load(refresh: true);

  @override
  void dispose() {
    canteenRatingsRevision.removeListener(_onRatingsChanged);
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    if (!refresh && (_loading || !_hasMore)) return;
    final generation = ++_requestGeneration;
    final page = refresh ? 1 : _nextPage;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.service.fetchMyReviews(page: page);
      if (!mounted || generation != _requestGeneration) return;
      if (result.page != page) {
        throw const FormatException('我的评价接口返回了不同的页码');
      }
      setState(() {
        if (refresh) {
          _reviews.clear();
          _reviewIds.clear();
        }
        for (final review in result.items) {
          final id = review.id;
          if (id == null || _reviewIds.add(id)) {
            _reviews.add(review);
          }
        }
        _nextPage = result.page + 1;
        _hasMore = result.page < result.totalPages;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final status = _requestStatus(error);
      final needsLogin =
          error is CanteenAuthorizationException || status == 401;
      setState(() {
        if (needsLogin || status == 403) {
          _reviews.clear();
          _reviewIds.clear();
          _nextPage = 1;
          _hasMore = true;
        }
        _loading = false;
        _retryRefresh = refresh;
        _errorMessage = needsLogin
            ? '请登录微北洋后查看评价'
            : status == 403
                ? '当前账号无法查看评价'
                : '加载我的评价失败';
      });
    }
  }

  int? _requestStatus(Object error) {
    final http = switch (error) {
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
    if (kDebugMode) {
      final reason =
          error is DioException ? error.type.name : error.runtimeType;
      debugPrint(
        '[CanteenReview] GET /api/v1/users/me/reviews '
        'http=${http ?? '-'} code=${code ?? '-'} reason=$reason',
      );
    }
    return http != null && http >= 400 ? http : code;
  }

  void _openDish(CanteenReviewItem review) {
    final dishId = review.dishId;
    if (dishId == null || review.isDishAvailable == false) return;
    final cents = review.dishPriceCents;
    final dish = CanteenDish(
      id: dishId.toString(),
      name: review.dishName ?? '菜品 #$dishId',
      venue: CanteenVenue(
        id: review.canteenId?.toString() ?? '',
        name: review.canteenName ?? '',
        campus: canteenCampusLabel(review.campus),
      ),
      counter: review.windowName ?? '',
      price: cents == null ? null : cents / 100,
      listedPrice: review.dishPriceText,
      imageUrl: review.dishCoverUrl,
      tags: const [],
    );
    openCanteenDish(context, dish, service: widget.service);
  }

  Widget _footer(Color secondaryText) {
    if (_loading) {
      return const CanteenLoadingIndicator(semanticsLabel: '正在加载我的评价');
    }
    if (_errorMessage case final message?) {
      return Column(
        children: [
          Text(message, style: TextStyle(color: secondaryText)),
          TextButton(
            onPressed: () => _load(refresh: _retryRefresh),
            child: const Text('重试'),
          ),
        ],
      );
    }
    if (_hasMore) {
      return TextButton(
        onPressed: _load,
        child: const Text('加载更多评价'),
      );
    }
    if (_reviews.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('暂无评价记录', style: TextStyle(color: secondaryText)),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final secondaryText =
        WpyTheme.of(context).get(WpyColorKey.secondaryTextColor);
    return CanteenPersonalScaffold(
      title: '我的评价',
      child: RefreshIndicator(
        onRefresh: () => _load(refresh: true),
        child: CanteenInfiniteScroll(
          hasMore: _hasMore,
          loading: _loading,
          hasError: _errorMessage != null,
          onLoadMore: _load,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            itemCount: _reviews.length + 1,
            itemBuilder: (_, index) {
              if (index == _reviews.length) return _footer(secondaryText);
              final review = _reviews[index];
              final canOpen =
                  review.dishId != null && review.isDishAvailable != false;
              return _MyReviewCard(
                review: review,
                onTap: canOpen ? () => _openDish(review) : null,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MyReviewCard extends StatelessWidget {
  const _MyReviewCard({required this.review, this.onTap});

  final CanteenReviewItem review;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final location = [
      review.canteenName ?? '',
      review.windowName ?? '',
    ].where((part) => part.isNotEmpty).join(' · ');
    final created = review.createdAt;
    final date = created == null
        ? null
        : MaterialLocalizations.of(context).formatCompactDate(created.toLocal());
    final content = review.content;
    final score = review.score;
    final likes = review.likeCount;
    final replies = review.replyCount;

    final body = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 52,
                child: DishPhoto(imageUrl: review.dishCoverUrl),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.dishName ?? '菜品 #${review.dishId ?? '-'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (location.isNotEmpty)
                      Text(
                        location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: secondary, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (onTap == null)
                Text('暂不可访问', style: TextStyle(color: secondary, fontSize: 12))
              else
                Icon(Icons.chevron_right, size: 18, color: secondary),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (score != null)
                CanteenReviewStars(score: score.toDouble(), color: accent),
              if (date != null)
                Text(date, style: TextStyle(color: secondary, fontSize: 12)),
              Text(
                review.isEnabled ? '已公开' : '暂未公开',
                style: TextStyle(color: secondary, fontSize: 12),
              ),
            ],
          ),
          if (content != null && content.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(content, style: TextStyle(color: textColor)),
          ],
          if (review.imageUrls.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < review.imageUrls.length; i++)
                  GestureDetector(
                    onTap: () => openCanteenImageViewer(
                      context,
                      review.imageUrls,
                      initialIndex: i,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        review.imageUrls[i],
                        width: 68,
                        height: 68,
                        fit: BoxFit.cover,
                        semanticLabel: '评价图片',
                        errorBuilder: (_, __, ___) => const SizedBox.square(
                          dimension: 68,
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (likes != null || replies != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              children: [
                if (likes != null)
                  Text('点赞 $likes',
                      style: TextStyle(color: secondary, fontSize: 12)),
                if (replies != null)
                  Text('回复 $replies',
                      style: TextStyle(color: secondary, fontSize: 12)),
              ],
            ),
          ],
        ],
      ),
    );

    return Card(
      color: background,
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? body : InkWell(onTap: onTap, child: body),
    );
  }
}
