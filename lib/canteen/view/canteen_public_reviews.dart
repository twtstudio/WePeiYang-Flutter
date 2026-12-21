import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_content_actions.dart';
import '../network/canteen_review_item.dart';
import '../network/canteen_service.dart';
import 'canteen_content_controls.dart';
import 'canteen_review_replies.dart';
import 'canteen_session_route.dart';
import 'canteen_ui_helpers.dart';

typedef CanteenReviewLoader = Future<CanteenReviewPage> Function(
  int page,
  int pageSize,
);
typedef CanteenReviewDetailLoader = Future<CanteenReviewItem> Function(int id);

class CanteenPublicReviews extends StatefulWidget {
  const CanteenPublicReviews({
    super.key,
    required this.loadPage,
    this.loadDetail,
    this.replyService,
    this.initialTotal,
    this.averageRating,
  });

  final CanteenReviewLoader loadPage;
  final CanteenReviewDetailLoader? loadDetail;
  final CanteenService? replyService;
  final int? initialTotal;
  final double? averageRating;

  @override
  State<CanteenPublicReviews> createState() => _CanteenPublicReviewsState();
}

class _CanteenPublicReviewsState extends State<CanteenPublicReviews> {
  late Future<CanteenReviewPage> _preview = widget.loadPage(1, 2);

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _preview = widget.loadPage(1, 2);
    });
  }

  void _openAll() {
    Navigator.of(context).push(
      CanteenPaneRoute<void>(
        builder: (_) => _AllPublicReviewsPage(
          onChanged: _refresh,
          loadPage: widget.loadPage,
          loadDetail: widget.loadDetail,
          replyService: widget.replyService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final rating = widget.averageRating;
    final ratingLabel = rating?.toStringAsFixed(1);

    return FutureBuilder<CanteenReviewPage>(
      future: _preview,
      builder: (context, snapshot) {
        final page = snapshot.data;
        final total = page?.total ?? widget.initialTotal ?? 0;
        final reviews = page?.items.where((review) => review.isEnabled).take(2);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '评价（$total）',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (page != null && total > 0)
                  TextButton(
                    onPressed: _openAll,
                    child: const Text('查看全部'),
                  ),
              ],
            ),
            if (rating != null)
              Row(
                children: [
                  CanteenReviewStars(score: rating, color: accent),
                  const SizedBox(width: 8),
                  Text('$ratingLabel 分', style: TextStyle(color: textColor)),
                ],
              ),
            if (snapshot.connectionState != ConnectionState.done)
              const CanteenLoadingIndicator(
                padding: EdgeInsets.only(top: 8),
              )
            else if (snapshot.hasError)
              TextButton(
                onPressed: () {
                  setState(() {
                    _preview = widget.loadPage(1, 2);
                  });
                },
                child: const Text('公开评价加载失败，点击重试'),
              )
            else if (reviews == null || reviews.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('暂无公开评价', style: TextStyle(color: secondary)),
              )
            else
              for (final review in reviews)
                _PublicReviewCard(
                  onChanged: _refresh,
                  review: review,
                  loadDetail: widget.loadDetail,
                  replyService: widget.replyService,
                ),
          ],
        );
      },
    );
  }
}

class _AllPublicReviewsPage extends StatefulWidget {
  final VoidCallback onChanged;
  const _AllPublicReviewsPage({
    required this.onChanged,
    required this.loadPage,
    this.loadDetail,
    this.replyService,
  });

  final CanteenReviewLoader loadPage;
  final CanteenReviewDetailLoader? loadDetail;
  final CanteenService? replyService;

  @override
  State<_AllPublicReviewsPage> createState() => _AllPublicReviewsPageState();
}

class _AllPublicReviewsPageState extends State<_AllPublicReviewsPage> {
  final _reviews = <CanteenReviewItem>[];
  final _reviewIds = <int>{};
  int? _total;
  var _nextPage = 1;
  var _generation = 0;
  var _hasMore = true;
  var _loading = false;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _loadNext();
  }

  void _refresh() {
    if (!mounted) return;
    widget.onChanged();
    _generation++;
    _nextPage = 1;
    _hasMore = true;
    _loading = false;
    _total = null;
    _reviews.clear();
    _reviewIds.clear();
    _loadNext();
  }

  Future<void> _loadNext() async {
    final generation = _generation;
    if (_loading || !_hasMore) return;
    final requestedPage = _nextPage;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.loadPage(requestedPage, 20);
      if (!mounted || generation != _generation) return;
      if (page.page != requestedPage) {
        throw const FormatException('评价接口返回了不同的页码');
      }
      setState(() {
        for (final review in page.items) {
          if (!review.isEnabled) continue;
          final id = review.id;
          if (id == null || _reviewIds.add(id)) _reviews.add(review);
        }
        _total = page.total;
        _nextPage = page.page + 1;
        _hasMore = page.page < page.totalPages;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Widget _footer() {
    if (_loading) {
      return const CanteenLoadingIndicator();
    }
    if (_failed) {
      return TextButton(
        onPressed: _loadNext,
        child: const Text('评价加载失败，点击重试'),
      );
    }
    if (_hasMore) {
      return TextButton(
        onPressed: _loadNext,
        child: const Text('加载更多评价'),
      );
    }
    if (_reviews.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: Text('暂无公开评价')),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final total = _total;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: textColor,
        title: Text(total == null ? '全部评价' : '全部评价（$total）'),
      ),
      body: CanteenInfiniteScroll(
        hasMore: _hasMore,
        loading: _loading,
        hasError: _failed,
        onLoadMore: _loadNext,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _reviews.length + 1,
          itemBuilder: (_, index) => index == _reviews.length
              ? _footer()
              : _PublicReviewCard(
                  onChanged: _refresh,
                  review: _reviews[index],
                  loadDetail: widget.loadDetail,
                  replyService: widget.replyService,
                ),
        ),
      ),
    );
  }
}

class _PublicReviewDetailPage extends StatefulWidget {
  final VoidCallback? onChanged;
  const _PublicReviewDetailPage({
    this.onChanged,
    required this.loadReview,
    required this.reviewId,
    this.replyService,
  });

  final Future<CanteenReviewItem> Function() loadReview;
  final int reviewId;
  final CanteenService? replyService;

  @override
  State<_PublicReviewDetailPage> createState() =>
      _PublicReviewDetailPageState();
}

class _PublicReviewDetailPageState extends State<_PublicReviewDetailPage> {
  late Future<CanteenReviewItem> _review = widget.loadReview();

  void _refresh() {
    if (!mounted) return;
    widget.onChanged?.call();
    setState(() {
      _review = widget.loadReview();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: theme.get(WpyColorKey.basicTextColor),
        title: const Text('评价详情'),
      ),
      body: SafeArea(
        child: FutureBuilder<CanteenReviewItem>(
          future: _review,
          builder: (context, snapshot) {
            if (!snapshot.hasData &&
                snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final status = switch (snapshot.error) {
              DioException failure => failure.response?.statusCode,
              CanteenApiException failure => failure.code,
              _ => null,
            };
            final review = snapshot.data;
            if (status == 403 ||
                status == 404 ||
                status == 410 ||
                review?.isEnabled == false) {
              return const Center(child: Text('这条评价已不可查看'));
            }
            if (review == null) {
              return Center(
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _review = widget.loadReview();
                    });
                  },
                  child: const Text('评价详情加载失败，点击重试'),
                ),
              );
            }
            final replyService = widget.replyService;
            final header = _PublicReviewCard(
              review: review,
              onChanged: _refresh,
              showDetails: true,
              replyService: replyService,
            );
            if (replyService != null) {
              return CanteenReviewReplies(
                reviewId: widget.reviewId,
                service: replyService,
                header: header,
                onChanged: _refresh,
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [header],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PublicReviewCard extends StatelessWidget {
  final VoidCallback? onChanged;
  const _PublicReviewCard({
    this.onChanged,
    required this.review,
    this.loadDetail,
    this.replyService,
    this.showDetails = false,
  });

  final CanteenReviewItem review;
  final CanteenReviewDetailLoader? loadDetail;
  final CanteenService? replyService;
  final bool showDetails;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final score = review.score;
    final content = review.content;
    final nickname = review.authorNickname;
    final hasNickname = nickname != null && nickname.isNotEmpty;
    final avatar = showDetails ? review.authorAvatarUrl : null;
    final likes = review.likeCount;
    final replies = review.replyCount;
    final created = review.createdAt;
    final updated = review.updatedAt;
    final localizations = MaterialLocalizations.of(context);
    final date = created == null
        ? null
        : localizations.formatCompactDate(created.toLocal());
    final updatedDate = showDetails &&
            updated != null &&
            (created == null || updated.isAfter(created))
        ? localizations.formatCompactDate(updated.toLocal())
        : null;
    final id = review.id;
    final load = loadDetail;
    final service = replyService;
    final canOpen = id != null && id > 0 && load != null;
    final showControls = showDetails && service != null && id != null && id > 0;
    final body = Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasNickname || avatar != null || canOpen)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  if (avatar != null) ...[
                    ClipOval(
                      child: Image.network(
                        avatar,
                        width: 36,
                        height: 36,
                        fit: BoxFit.cover,
                        errorBuilder: (_, error, stack) =>
                            const SizedBox.square(
                          dimension: 36,
                          child: Icon(Icons.person_outline),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: hasNickname
                        ? Text(nickname, style: TextStyle(color: textColor))
                        : const SizedBox.shrink(),
                  ),
                  if (canOpen)
                    Icon(Icons.chevron_right, size: 20, color: secondary),
                ],
              ),
            ),
          if (score != null || date != null || updatedDate != null)
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (score != null)
                  CanteenReviewStars(score: score.toDouble(), color: accent),
                if (date != null)
                  Text(date, style: TextStyle(color: secondary, fontSize: 12)),
                if (updatedDate != null)
                  Text('更新于 $updatedDate',
                      style: TextStyle(color: secondary, fontSize: 12)),
              ],
            ),
          if (content != null && content.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(content, style: TextStyle(color: textColor)),
            ),
          if (showDetails)
            for (var i = 0; i < review.imageUrls.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: GestureDetector(
                  onTap: () => openCanteenImageViewer(
                    context,
                    review.imageUrls,
                    initialIndex: i,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Image.network(
                        review.imageUrls[i],
                        fit: BoxFit.contain,
                        semanticLabel: '评价图片',
                        errorBuilder: (_, error, stack) => Center(
                          child: Text('图片加载失败',
                              style: TextStyle(color: secondary)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          if (showControls)
            CanteenContentControls(
              service: service,
              target: CanteenContentTarget.review,
              targetId: id,
              count: likes,
              loadInitialLike: true,
              onLikeChanged: onChanged,
            ),
          if ((likes != null && !showControls) || replies != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 12,
                children: [
                  if (likes != null && !showControls)
                    Text('点赞 $likes', style: TextStyle(color: secondary)),
                  if (replies != null)
                    Text('回复 $replies', style: TextStyle(color: secondary)),
                ],
              ),
            ),
        ],
      ),
    );
    return Card(
      color: theme.get(WpyColorKey.secondaryBackgroundColor),
      elevation: 0,
      margin: const EdgeInsets.only(top: 10),
      clipBehavior: Clip.antiAlias,
      child: canOpen
          ? InkWell(
              onTap: () => Navigator.of(context).push(
                CanteenPaneRoute<void>(
                  builder: (_) => _PublicReviewDetailPage(
                    onChanged: onChanged,
                    loadReview: () => load(id),
                    reviewId: id,
                    replyService: replyService,
                  ),
                ),
              ),
              child: body,
            )
          : body,
    );
  }
}

class CanteenReviewStars extends StatelessWidget {
  const CanteenReviewStars({required this.score, required this.color});

  final double score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${score.toStringAsFixed(1)} 星',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < 5; index++)
            Icon(
              score >= index + 1
                  ? Icons.star
                  : score >= index + .5
                      ? Icons.star_half
                      : Icons.star_border,
              color: color,
              size: 18,
            ),
        ],
      ),
    );
  }
}
