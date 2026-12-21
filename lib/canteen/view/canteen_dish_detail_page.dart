import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_image_submission_item.dart';
import '../network/canteen_review_item.dart';
import '../network/canteen_service.dart';
import 'canteen_catalog.dart';
import 'canteen_content_controls.dart';
import 'canteen_image_submission_dialog.dart';
import 'canteen_my_image_submissions_page.dart';
import 'canteen_personal_store.dart';
import 'canteen_public_reviews.dart';
import 'canteen_session_route.dart';
import 'canteen_ui_helpers.dart';

export 'canteen_catalog.dart' show CanteenDishReview;

class CanteenDishDetailPage extends StatefulWidget {
  const CanteenDishDetailPage({
    super.key,
    required this.dishId,
    required this.name,
    required this.campus,
    required this.canteen,
    required this.price,
    this.listedPrice,
    this.description,
    this.averageRating,
    this.ratingCount,
    this.loadPublicReviews,
    this.loadReviewDetail,
    this.replyService,
    this.loadOwnReview,
    this.publishReview,
    this.updateReview,
    this.deleteReview,
    this.refreshReviewStats,
    this.initialFavorite,
    this.loadFavorite,
    this.setFavorite,
    this.initialInteraction,
    this.setReaction,
    this.submitImages,
    this.imageUrl,
    this.counter,
    this.waitMinutes,
    this.tags = const [],
    this.reviews = const [],
    this.isDemo = false,
  });

  final String dishId;
  final String name;
  final String campus;
  final String canteen;
  final num? price;
  final String? listedPrice;
  final String? description;
  final double? averageRating;
  final int? ratingCount;
  final CanteenReviewLoader? loadPublicReviews;
  final CanteenReviewDetailLoader? loadReviewDetail;
  final CanteenService? replyService;
  final Future<CanteenReviewItem?> Function()? loadOwnReview;
  final Future<CanteenReviewItem> Function(CanteenDishReview)? publishReview;
  final Future<CanteenReviewItem> Function(
      int reviewId, CanteenDishReview review)? updateReview;
  final Future<void> Function(int reviewId)? deleteReview;
  final VoidCallback? refreshReviewStats;
  final bool? initialFavorite;
  final Future<bool> Function()? loadFavorite;
  final Future<bool> Function(bool isFavorite)? setFavorite;
  final CanteenDishInteraction? initialInteraction;
  final Future<CanteenDishInteraction> Function(CanteenDishReaction reaction)?
      setReaction;
  final Future<List<CanteenImageSubmissionItem>> Function(List<String> keys)?
      submitImages;
  final String? imageUrl;
  final String? counter;
  final int? waitMinutes;
  final List<String> tags;
  final List<CanteenDishReview> reviews;
  final bool isDemo;

  @override
  State<CanteenDishDetailPage> createState() => _CanteenDishDetailPageState();
}

class _CanteenDishDetailPageState extends State<CanteenDishDetailPage> {
  late final _preferences = SharedPreferencesAsync();
  late Future<bool> _favorite = widget.initialFavorite == null
      ? _loadFavorite()
      : Future.value(widget.initialFavorite!);
  bool _savingFavorite = false;
  late CanteenDishReaction? _reaction = widget.initialInteraction?.reaction;
  late int? _likeCount = widget.initialInteraction?.likeCount;
  late int? _dislikeCount = widget.initialInteraction?.dislikeCount;
  bool _savingReaction = false;
  late Future<CanteenDishReview?> _myReview = _loadMyReview();
  late Future<CanteenReviewItem?>? _ownReview =
      widget.initialInteraction?.reviewStateKnown == true
          ? null
          : _loadOwnReview();
  CanteenReviewItem? _savedOwnReview;
  int? _deletedOwnReviewId;
  bool _editingReview = false;
  bool _openingPublisher = false;
  bool _submittingReview = false;
  bool _reviewSubmitted = false;
  bool _openingOwnReview = false;
  bool _openingImageSubmission = false;
  int _reviewVersion = 0;
  CanteenDishReview? _publishDraft;

  @override
  void didUpdateWidget(CanteenDishDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final interaction = widget.initialInteraction;
    if (interaction != oldWidget.initialInteraction && interaction != null) {
      if (!_savingReaction) {
        if (interaction.reaction != null) _reaction = interaction.reaction;
        if (interaction.likeCount != null) _likeCount = interaction.likeCount;
        if (interaction.dislikeCount != null) {
          _dislikeCount = interaction.dislikeCount;
        }
      }
      if (!_savingFavorite && interaction.isFavorite != null) {
        _favorite = Future.value(interaction.isFavorite!);
      }
    }
  }

  bool get _canWriteLocalReview => kDebugMode && widget.isDemo;
  bool get _hasOwnReview => _reviewSubmitted || _knownOwnReviewId != null;

  int? get _knownOwnReviewId {
    final id = widget.initialInteraction?.reviewId;
    return id == _deletedOwnReviewId ? null : id;
  }

  String get _favoriteKey => canteenFavoriteKey(widget.dishId);
  String get _reviewKey => canteenReviewKey(widget.dishId);

  Future<CanteenReviewItem?>? _loadOwnReview() {
    final lookup = widget.loadOwnReview?.call().then((review) {
      final id = review?.id ?? widget.initialInteraction?.reviewId;
      return _deletedOwnReviewId != null && id == _deletedOwnReviewId
          ? null
          : review;
    });
    // 先监听错误，FutureBuilder 仍可读取原始结果。
    lookup?.then<void>((_) {}, onError: (Object error, StackTrace _) {
      _logRequestFailure(
          'CanteenReview', 'GET /api/v1/users/me/reviews', error);
    }).ignore();
    return lookup;
  }

  Future<bool> _loadFavorite() {
    final load = widget.loadFavorite;
    final request = load?.call() ?? _loadDemoFavorite();
    request.then<void>((_) {}, onError: (Object error, StackTrace _) {
      if (load != null) {
        _logRequestFailure(
            'CanteenFavorite', 'GET /api/v1/dishes/{dishId}/my-state', error);
      }
    }).ignore();
    return request;
  }

  Future<bool> _loadDemoFavorite() async =>
      await _preferences.getBool(_favoriteKey) ?? false;

  Future<bool> _setDemoFavorite(bool value) async {
    await _preferences.setBool(_favoriteKey, value);
    return value;
  }

  bool _favoriteNeedsLogin(Object error) =>
      error is CanteenAuthorizationException || _requestErrorCode(error) == 401;

  void _showFavoriteMessage(String text) {
    showCanteenToast(context, text, isError: true);
  }

  Future<void> _toggleFavorite(bool current) async {
    if (_savingFavorite) return;
    final save = widget.setFavorite ?? _setDemoFavorite;
    setState(() => _savingFavorite = true);
    try {
      final saved = await save(!current);
      if (!mounted) return;
      setState(() {
        _favorite = Future.value(saved);
      });
    } catch (error) {
      if (!mounted) return;
      if (!widget.isDemo) {
        _logRequestFailure(
            'CanteenFavorite', 'PUT /api/v1/dishes/{dishId}/favorite', error);
      }
      _showFavoriteMessage(
        _favoriteNeedsLogin(error) ? '请登录微北洋后收藏菜品' : '暂时无法确认收藏状态，请重试',
      );
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  Widget _favoriteAction() {
    return FutureBuilder<bool>(
      future: _favorite,
      builder: (context, snapshot) {
        final favorite = snapshot.data == true;
        final loading =
            _savingFavorite || snapshot.connectionState != ConnectionState.done;
        final error = snapshot.error;
        final needsLogin = error != null && _favoriteNeedsLogin(error);
        final label = switch ((loading, needsLogin, error, favorite)) {
          (true, _, _, _) => _savingFavorite ? '正在更新收藏' : '正在读取收藏',
          (_, true, _, _) => '登录后收藏',
          (_, _, Object(), _) => '重试读取收藏',
          (_, _, null, true) => '取消收藏',
          _ => '收藏菜品',
        };

        void onPressed() {
          if (needsLogin) {
            _showFavoriteMessage('请登录微北洋后收藏菜品');
          } else if (error != null) {
            final request = _loadFavorite();
            setState(() {
              _favorite = request;
            });
          } else {
            _toggleFavorite(favorite);
          }
        }

        return IconButton(
          tooltip: label,
          icon: Icon(favorite ? Icons.favorite : Icons.favorite_border),
          onPressed: loading ? null : onPressed,
        );
      },
    );
  }

  Future<void> _toggleReaction(CanteenDishReaction target) async {
    final save = widget.setReaction;
    if (save == null || _savingReaction) return;
    final requested = _reaction == target ? CanteenDishReaction.none : target;
    setState(() => _savingReaction = true);
    try {
      final saved = await save(requested);
      if (!mounted) return;
      setState(() {
        _reaction = saved.reaction;
        _likeCount = saved.likeCount ?? _likeCount;
        _dislikeCount = saved.dislikeCount ?? _dislikeCount;
      });
    } catch (error) {
      if (!mounted) return;
      _logRequestFailure(
          'CanteenReaction', 'PUT /api/v1/dishes/{dishId}/reaction', error);
      final needsLogin = error is CanteenAuthorizationException ||
          _requestErrorCode(error) == 401;
      showCanteenToast(
        context,
        needsLogin ? '请登录微北洋后操作' : '暂时无法确认操作结果，请重试',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _savingReaction = false);
    }
  }

  Future<void> _openImageSubmission() async {
    final submit = widget.submitImages;
    if (submit == null || _openingImageSubmission) return;
    if (!CommonPreferences.isLogin.value) {
      showCanteenToast(context, '请登录微北洋后再投稿图片', isError: true);
      return;
    }
    _openingImageSubmission = true;
    try {
      final service = widget.replyService;
      final count = await showCanteenDialog<int>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CanteenImageSubmissionDialog(
          dishName: widget.name,
          submit: submit,
          onCheckMySubmissions: service == null
              ? null
              : () {
                  Navigator.of(context).push(
                    CanteenPaneRoute<void>(
                      builder: (_) =>
                          CanteenMyImageSubmissionsPage(service: service),
                    ),
                  );
                },
        ),
      );
      if (!mounted || count == null || count < 1) return;
      showCanteenToast(
        context,
        '已投稿 $count 张图片，审核通过后展示',
        isSuccess: true,
      );
    } finally {
      _openingImageSubmission = false;
    }
  }

  Widget _reactionActions(Color accent, Color secondaryText) {
    Widget button(
      CanteenDishReaction reaction,
      String label,
      IconData outline,
      IconData solid,
      int? count,
    ) {
      final selected = _reaction == reaction;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            isSelected: selected,
            tooltip: selected ? '取消$label' : label,
            icon: Icon(outline, color: _savingReaction ? null : secondaryText),
            selectedIcon: Icon(solid, color: _savingReaction ? null : accent),
            onPressed: _savingReaction ? null : () => _toggleReaction(reaction),
          ),
          if (count != null)
            Text('$count', style: TextStyle(color: secondaryText)),
        ],
      );
    }

    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        button(
          CanteenDishReaction.like,
          '点赞',
          Icons.thumb_up_outlined,
          Icons.thumb_up,
          _likeCount,
        ),
        button(
          CanteenDishReaction.dislike,
          '点踩',
          Icons.thumb_down_outlined,
          Icons.thumb_down,
          _dislikeCount,
        ),
        if (widget.submitImages != null)
          TextButton.icon(
            onPressed: _openImageSubmission,
            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
            label: const Text('投稿菜品图'),
          ),
      ],
    );
  }

  Future<CanteenDishReview?> _loadMyReview() async {
    return decodeCanteenReview(await _preferences.getString(_reviewKey));
  }

  Future<void> _editReview(CanteenDishReview? current) async {
    if (!_canWriteLocalReview || _editingReview) return;
    setState(() => _editingReview = true);

    try {
      final review = await showCanteenBottomSheet<CanteenDishReview>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ReviewEditor(initial: current),
      );
      if (!mounted || review == null) return;

      await _preferences.setString(
        _reviewKey,
        jsonEncode({'stars': review.stars, 'content': review.content}),
      );
      if (mounted) {
        setState(() {
          _myReview = Future.value(review);
        });
      }
    } on Exception {
      if (mounted) {
        showCanteenToast(context, '保存评价失败，请重试', isError: true);
      }
    } finally {
      if (mounted) setState(() => _editingReview = false);
    }
  }

  Future<void> _publishReview() async {
    final publish = widget.publishReview;
    if (publish == null ||
        _openingPublisher ||
        _submittingReview ||
        _hasOwnReview ||
        _editingReview) {
      return;
    }

    setState(() => _openingPublisher = true);
    try {
      final draft = await showCanteenBottomSheet<CanteenDishReview>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ReviewEditor(
          initial: _publishDraft,
          publicReview: true,
        ),
      );
      if (!mounted || draft == null) return;

      setState(() {
        _publishDraft = draft;
        _submittingReview = true;
      });
      final result = await publish(draft);
      if (!mounted) return;
      setState(() {
        _reviewSubmitted = true;
        _savedOwnReview = result;
        _deletedOwnReviewId = null;
        _publishDraft = null;
        if (result.isEnabled) _reviewVersion++;
      });
      if (result.isEnabled) widget.refreshReviewStats?.call();
      showCanteenToast(
        context,
        result.isEnabled ? '评价已发布' : '评价已提交，暂未公开',
        isSuccess: true,
      );
    } catch (error) {
      if (!mounted) return;
      _logRequestFailure(
          'CanteenReview', 'POST /api/v1/dishes/{dishId}/reviews', error);
      final code = _requestErrorCode(error);
      final alreadyReviewed = code == 409;
      final shouldCheckSubmission =
          !canteenRequestNotSent(error) && (code == null || code >= 500);
      if (alreadyReviewed || shouldCheckSubmission) {
        final lookup = _loadOwnReview();
        setState(() {
          _reviewSubmitted = alreadyReviewed;
          _ownReview = lookup;
        });
        CanteenReviewItem? found;
        try {
          found = await lookup;
        } catch (_) {
          // Keep the draft when verification is also unavailable.
        }
        if (!mounted) return;
        if (found != null) {
          setState(() {
            _savedOwnReview = found;
            _reviewSubmitted = true;
            _reviewVersion++;
          });
          widget.refreshReviewStats?.call();
          showCanteenToast(context, '已查到你对这道菜的评价，可查看确认');
          return;
        }
      }
      final message = switch (code) {
        401 => '食堂登录已失效，请重新登录后提交',
        403 => '当前账号没有发布评价的权限',
        409 => '你已经评价过这道菜',
        400 || 422 => '服务器未接受这条评价，请检查正文后再试',
        429 => '操作过于频繁，请稍后再试',
        _ when error is CanteenReviewAuthorizationException =>
          '还没有食堂登录凭证，请登录后再试',
        _ when error is CanteenCredentialException =>
          '登录凭证获取失败，评价未提交，请检查网络后重试',
        _ when canteenRequestNotSent(error) => '网络连接失败，评价未提交，请稍后重试',
        _ => '暂时无法确认是否发布成功，本页已保留评价内容',
      };
      showCanteenToast(context, message, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _openingPublisher = false;
          _submittingReview = false;
        });
      }
    }
  }

  int? _requestHttpStatus(Object error) => switch (error) {
        DioException failure => failure.response?.statusCode,
        CanteenApiException failure => failure.httpStatus,
        CanteenReviewResponseException failure => failure.httpStatus,
        _ => null,
      };

  int? _requestBusinessCode(Object error) => switch (error) {
        CanteenApiException failure => failure.code,
        DioException(response: Response(data: {'code': int code})) => code,
        _ => null,
      };

  int? _requestErrorCode(Object error) {
    final http = _requestHttpStatus(error);
    if (http != null && http >= 400) return http;
    final code = _requestBusinessCode(error);
    return code == 200 ? null : code;
  }

  void _logRequestFailure(String category, String request, Object error) {
    if (!kDebugMode) return;
    final http = _requestHttpStatus(error);
    final code = _requestBusinessCode(error);
    final reason = switch (error) {
      DioException failure => failure.type.name,
      CanteenReviewResponseException failure => failure.message,
      _ => error.runtimeType.toString(),
    };
    debugPrint(
      '[$category] $request http=${http ?? '-'} '
      'code=${code ?? '-'} reason=$reason',
    );
  }

  Widget _publicReviewAction() {
    return FutureBuilder<CanteenReviewItem?>(
      future: _ownReview,
      builder: (context, snapshot) {
        if (_openingPublisher) {
          return FilledButton(
            onPressed: null,
            child: Text(_submittingReview ? '提交中…' : '发布评价'),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            _savedOwnReview == null) {
          return FilledButton(
            onPressed: null,
            child: Text(_hasOwnReview ? '查看我的评价' : '发布评价'),
          );
        }

        final review = _savedOwnReview ?? snapshot.data;
        if (review != null) {
          return FilledButton(
            onPressed: () => _showOwnReview(review),
            child: const Text('查看我的评价'),
          );
        }

        if (_hasOwnReview) {
          return FilledButton(
            onPressed: widget.loadOwnReview == null ? null : _retryOwnReview,
            child: const Text('查看我的评价'),
          );
        }
        return FilledButton(
          onPressed: _publishReview,
          child: const Text('发布评价'),
        );
      },
    );
  }

  Future<void> _retryOwnReview() async {
    final lookup = _loadOwnReview();
    if (lookup == null) return;
    setState(() {
      _ownReview = lookup;
    });
    CanteenReviewItem? review;
    try {
      review = await lookup;
    } catch (_) {
      // _loadOwnReview 已记录调试信息。
    }
    if (!mounted) return;
    if (review != null) {
      await _showOwnReview(review);
      return;
    }
    showCanteenToast(context, '暂时无法读取我的评价，请稍后再试', isError: true);
  }

  Future<void> _showOwnReview(CanteenReviewItem review) async {
    if (_openingOwnReview) return;
    _openingOwnReview = true;
    try {
      final accent = WpyTheme.of(context).get(WpyColorKey.primaryActionColor);
      final score = review.score;
      final content = review.content;
      final id = review.id ?? _knownOwnReviewId;
      final update = widget.updateReview;
      final remove = widget.deleteReview;
      final edit = await showCanteenBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('我的评价', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(review.isEnabled ? '已公开' : '暂未公开'),
                if (score != null) ...[
                  const SizedBox(height: 12),
                  CanteenReviewStars(score: score.toDouble(), color: accent),
                ],
                if (content != null && content.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(content),
                ],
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
                              child: Text(
                                '图片加载失败',
                                style: TextStyle(
                                  color: WpyTheme.of(context)
                                      .get(WpyColorKey.secondaryTextColor),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (id != null &&
                    id > 0 &&
                    (update != null || remove != null)) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    children: [
                      if (update != null)
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('编辑评价'),
                        ),
                      if (remove != null)
                        TextButton(
                          onPressed: () =>
                              _confirmOwnReviewDeletion(context, id, remove),
                          style: TextButton.styleFrom(
                            foregroundColor:
                                Theme.of(context).colorScheme.error,
                          ),
                          child: const Text('删除评价'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      if (!mounted || edit != true || update == null || id == null || id < 1) {
        return;
      }

      final saved = await showCanteenBottomSheet<CanteenDishReview>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        builder: (_) => _ReviewEditor(
          publicReview: true,
          initial: (
            author: review.authorNickname ?? '',
            stars: score ?? 0,
            content: content ?? '',
          ),
          saveEdit: (draft) => _saveOwnReviewEdit(update, id, draft),
        ),
      );
      if (mounted && saved != null) {
        showCanteenToast(context, '评价已更新', isSuccess: true);
      }
    } finally {
      _openingOwnReview = false;
    }
  }

  Future<void> _confirmOwnReviewDeletion(
    BuildContext sheetContext,
    int reviewId,
    Future<void> Function(int) remove,
  ) async {
    final deleted = await showCanteenDialog<bool>(
      context: sheetContext,
      barrierDismissible: false,
      builder: (_) => _DeleteReviewDialog(
        onDelete: () => _deleteOwnReview(reviewId, remove),
      ),
    );
    if (!mounted || !sheetContext.mounted || deleted != true) return;
    Navigator.of(sheetContext).pop();
    showCanteenToast(context, '评价已删除', isSuccess: true);
  }

  Future<String?> _deleteOwnReview(
    int reviewId,
    Future<void> Function(int) remove,
  ) async {
    try {
      await remove(reviewId);
    } catch (error) {
      _logRequestFailure(
          'CanteenReview', 'DELETE /api/v1/reviews/{reviewId}', error);
      return switch (_requestErrorCode(error)) {
        401 => '登录已失效，请重新登录后删除',
        403 => '当前账号无法删除这条评价',
        404 => '评价已不存在，请重新打开页面确认',
        429 => '操作过于频繁，请稍后再试',
        _ when error is CanteenAuthorizationException => '请先登录微北洋',
        _ => '暂时无法确认删除结果，请重试',
      };
    }

    if (mounted) {
      setState(() {
        _deletedOwnReviewId = reviewId;
        _savedOwnReview = null;
        _reviewSubmitted = false;
        _publishDraft = null;
        _reviewVersion++;
        _ownReview = _loadOwnReview();
      });
      widget.refreshReviewStats?.call();
    }
    return null;
  }

  Future<String?> _saveOwnReviewEdit(
    Future<CanteenReviewItem> Function(int, CanteenDishReview) update,
    int reviewId,
    CanteenDishReview draft,
  ) async {
    try {
      final updated = await update(reviewId, draft);
      if (mounted) {
        setState(() {
          _reviewSubmitted = true;
          _savedOwnReview = updated;
          _reviewVersion++;
        });
        widget.refreshReviewStats?.call();
      }
      return null;
    } catch (error) {
      _logRequestFailure(
          'CanteenReview', 'PUT /api/v1/reviews/{reviewId}', error);
      return switch (_requestErrorCode(error)) {
        401 => '登录已失效，请重新登录后保存',
        403 => '当前账号无法修改这条评价',
        404 => '评价已不存在',
        400 || 422 => '请检查评分和评价正文后再试',
        429 => '操作过于频繁，请稍后再试',
        _ when error is CanteenAuthorizationException => '请先登录微北洋',
        _ => '暂时无法确认保存结果，已保留填写内容',
      };
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final cardColor = theme.get(WpyColorKey.secondaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondaryText = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final uri = Uri.tryParse(widget.imageUrl?.trim() ?? '');
    final showPhoto = uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
    final counter = widget.counter?.trim() ?? '';
    final waitMinutes = widget.waitMinutes;
    final price = canteenDisplayPrice(widget.price, widget.listedPrice);
    final description = widget.description?.trim();
    final loadPublicReviews = widget.loadPublicReviews;

    return FutureBuilder<CanteenDishReview?>(
      future: _canWriteLocalReview ? _myReview : null,
      builder: (context, snapshot) {
        final current = snapshot.data;
        final reviews = [if (current != null) current, ...widget.reviews];
        final rating = widget.isDemo
            ? canteenAverageRating(reviews)
            : widget.averageRating;
        final reviewCount =
            widget.isDemo ? reviews.length : widget.ratingCount ?? 0;
        final canEdit = _canWriteLocalReview &&
            !_editingReview &&
            !_openingPublisher &&
            snapshot.connectionState == ConnectionState.done;
        final VoidCallback? editLocal = !canEdit
            ? null
            : snapshot.hasError
                ? () => setState(() {
                      _myReview = _loadMyReview();
                    })
                : () => _editReview(current);
        final localAction = snapshot.hasError
            ? '重试读取评价'
            : current == null
                ? (loadPublicReviews == null ? '写评价' : '写本机评价')
                : (loadPublicReviews == null ? '编辑评价' : '编辑本机评价');

        return Scaffold(
          backgroundColor: background,
          appBar: AppBar(
            backgroundColor: background,
            foregroundColor: textColor,
            centerTitle: true,
            title: const Text('菜品详情'),
            flexibleSpace: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [accent.withValues(alpha: .17), background],
                ),
              ),
            ),
            actions: [
              if (widget.isDemo || widget.setFavorite != null)
                _favoriteAction(),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (showPhoto) ...[
                GestureDetector(
                  onTap: () => openCanteenImageViewer(
                    context,
                    [uri.toString()],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: LayoutBuilder(
                        builder: (context, constraints) => WpyPic(
                          uri.toString(),
                          width: constraints.maxWidth,
                          height: constraints.maxHeight,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (widget.isDemo) ...[
                Text('示例菜单', style: TextStyle(color: secondaryText)),
                const SizedBox(height: 6),
              ],
              Text(
                widget.name,
                style: TextStyle(
                  color: textColor,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                price,
                style: TextStyle(
                  color: accent,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                [
                  widget.campus,
                  widget.canteen,
                  if (counter.isNotEmpty) counter,
                ].where((part) => part.isNotEmpty).join(' · '),
                style: TextStyle(color: secondaryText),
              ),
              if (description != null && description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(description, style: TextStyle(color: textColor)),
              ],
              if (waitMinutes != null && waitMinutes >= 0) ...[
                const SizedBox(height: 4),
                Text('预计等待 $waitMinutes 分钟',
                    style: TextStyle(color: secondaryText)),
              ],
              if (widget.tags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final tag in widget.tags)
                      Chip(
                        label: Text(tag),
                        labelStyle: TextStyle(color: textColor),
                        backgroundColor: cardColor,
                      ),
                  ],
                ),
              ],
              if (widget.setReaction != null || widget.submitImages != null) ...[
                const SizedBox(height: 12),
                _reactionActions(accent, secondaryText),
              ],
              const SizedBox(height: 20),
              if (loadPublicReviews != null) ...[
                CanteenPublicReviews(
                  key: ValueKey((widget.dishId, _reviewVersion)),
                  loadPage: loadPublicReviews,
                  loadDetail: widget.loadReviewDetail,
                  replyService: widget.replyService,
                  averageRating: widget.averageRating,
                  initialTotal: widget.ratingCount,
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '评价（$reviewCount）',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (reviews.length > 2)
                      TextButton(
                        onPressed: () => _openAllReviews(reviews),
                        child: const Text('查看全部'),
                      ),
                  ],
                ),
                if (rating != null)
                  Row(
                    children: [
                      CanteenReviewStars(score: rating, color: accent),
                      const SizedBox(width: 8),
                      Text('${rating.toStringAsFixed(1)} 分',
                          style: TextStyle(color: textColor)),
                    ],
                  ),
                if (reviews.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      snapshot.hasError ? '评价读取失败' : '暂无评价',
                      style: TextStyle(color: secondaryText),
                    ),
                  ),
                for (final review in reviews.take(2))
                  _ReviewCard(review: review),
              ],
            ],
          ),
          bottomNavigationBar:
              widget.publishReview == null && !_canWriteLocalReview
                  ? null
                  : SafeArea(
                      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: widget.publishReview == null
                          ? FilledButton(
                              onPressed: editLocal,
                              child: Text(localAction),
                            )
                          : _publicReviewAction(),
                    ),
        );
      },
    );
  }

  void _openAllReviews(List<CanteenDishReview> reviews) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);

    Navigator.of(context).push(
      CanteenPaneRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: background,
          appBar: AppBar(
            backgroundColor: background,
            foregroundColor: textColor,
            title: Text('全部评价（${reviews.length}）'),
          ),
          body: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: reviews.length,
            itemBuilder: (_, index) => _ReviewCard(review: reviews[index]),
          ),
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});

  final CanteenDishReview review;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    return Card(
      color: theme.get(WpyColorKey.secondaryBackgroundColor),
      elevation: 0,
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(review.author, style: TextStyle(color: textColor)),
            const SizedBox(height: 4),
            CanteenReviewStars(
              score: review.stars.toDouble(),
              color: theme.get(WpyColorKey.primaryActionColor),
            ),
            const SizedBox(height: 8),
            Text(review.content, style: TextStyle(color: textColor)),
          ],
        ),
      ),
    );
  }
}

class _DeleteReviewDialog extends StatefulWidget {
  const _DeleteReviewDialog({required this.onDelete});

  final Future<String?> Function() onDelete;

  @override
  State<_DeleteReviewDialog> createState() => _DeleteReviewDialogState();
}

class _DeleteReviewDialogState extends State<_DeleteReviewDialog> {
  bool _deleting = false;
  String? _error;

  Future<void> _delete() async {
    if (_deleting) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    final error = await widget.onDelete();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _deleting = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        scrollable: true,
        title: const Text('删除这条评价？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('删除后，这条评价将从菜品的评价列表中移除。'),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: errorColor)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed:
                _deleting ? null : () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: _deleting ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: errorColor),
            child: Text(_deleting ? '删除中…' : '确认删除'),
          ),
        ],
      ),
    );
  }
}

class _ReviewEditor extends StatefulWidget {
  const _ReviewEditor({
    this.initial,
    this.publicReview = false,
    this.saveEdit,
  });

  final bool publicReview;
  final CanteenDishReview? initial;
  final Future<String?> Function(CanteenDishReview review)? saveEdit;

  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  late int _stars = widget.initial?.stars ?? 0;
  late String _content = widget.initial?.content ?? '';
  bool _saving = false;
  String? _error;

  Future<void> _submit() async {
    if (_saving) return;
    final draft = (
      author: widget.initial?.author ?? '我的本机评价',
      stars: _stars,
      content: _content.trim(),
    );
    final save = widget.saveEdit;
    if (save == null) {
      Navigator.of(context).pop(draft);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await save(draft);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(draft);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final maxLength = widget.publicReview ? canteenReviewContentLimit : 200;
    final content = _content.trim();
    final tooLong = widget.publicReview && content.runes.length > maxLength;
    final canSave = !_saving &&
        _stars > 0 &&
        (widget.publicReview || content.isNotEmpty) &&
        !tooLong;
    final editing = widget.saveEdit != null;
    final textColor = theme.get(WpyColorKey.basicTextColor);

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  editing ? '编辑评价' : (widget.publicReview ? '发布公开评价' : '本机评价'),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Wrap(
                  children: [
                    for (var value = 1; value <= 5; value++)
                      IconButton(
                        tooltip: '$value 星',
                        onPressed: _saving
                            ? null
                            : () => setState(() => _stars = value),
                        icon: Icon(
                          value <= _stars ? Icons.star : Icons.star_border,
                          color: theme.get(WpyColorKey.primaryActionColor),
                        ),
                      ),
                  ],
                ),
                TextFormField(
                  initialValue: _content,
                  readOnly: _saving,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(
                    labelText: widget.publicReview ? '说说这道菜（选填）' : '说说这道菜',
                    counterText: widget.publicReview
                        ? '${_content.runes.length}/$maxLength'
                        : null,
                    errorText: tooLong ? '评价正文超过长度限制' : null,
                    border: const OutlineInputBorder(),
                  ),
                  minLines: 2,
                  maxLines: 4,
                  maxLength: maxLength,
                  onChanged: (text) => setState(() => _content = text),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                FilledButton(
                  onPressed: canSave ? _submit : null,
                  child: Text(
                    _saving
                        ? '保存中…'
                        : widget.publicReview && !editing
                            ? '确认发布'
                            : '保存评价',
                  ),
                ),
                if (editing)
                  TextButton(
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
