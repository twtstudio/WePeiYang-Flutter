import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_image_submission_item.dart';
import '../network/canteen_service.dart';
import 'canteen_catalog.dart';
import 'canteen_content_controls.dart';
import 'canteen_live_catalog.dart';
import 'canteen_session_route.dart';
import 'canteen_theme.dart';
import 'canteen_ui_helpers.dart';
import 'canteen_widgets.dart';

class CanteenMyImageSubmissionsPage extends StatefulWidget {
  const CanteenMyImageSubmissionsPage({super.key, required this.service});

  final CanteenService service;

  @override
  State<CanteenMyImageSubmissionsPage> createState() =>
      _CanteenMyImageSubmissionsPageState();
}

class _CanteenMyImageSubmissionsPageState
    extends State<CanteenMyImageSubmissionsPage> {
  final _items = <CanteenImageSubmissionItem>[];
  final _itemIds = <int>{};
  final _withdrawnIds = <int>{};
  int _nextPage = 1;
  int _requestGeneration = 0;
  bool _withdrawDialogOpen = false;
  bool _hasMore = true;
  bool _loading = false;
  bool _retryRefresh = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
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
      final result =
          await widget.service.fetchMyDishImageSubmissions(page: page);
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        if (refresh) {
          _items.clear();
          _itemIds.clear();
        }
        for (final item in result.items) {
          final id = item.id;
          if (id == null ||
              (!_withdrawnIds.contains(id) && _itemIds.add(id))) {
            _items.add(item);
          }
        }
        _nextPage = page + 1;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final status =
          _requestStatus('GET /api/v1/users/me/dish-image-submissions', error);
      final needsLogin =
          error is CanteenAuthorizationException || status == 401;
      setState(() {
        if (needsLogin || status == 403) {
          _items.clear();
          _itemIds.clear();
          _nextPage = 1;
          _hasMore = true;
        }
        _loading = false;
        _retryRefresh = refresh;
        _errorMessage = needsLogin
            ? '请登录微北洋后查看图片投稿'
            : status == 403
                ? '当前账号无法查看图片投稿'
                : '加载图片投稿失败';
      });
    }
  }

  int? _requestStatus(String request, Object error) {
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
        '[CanteenImageSubmission] $request '
        'http=${http ?? '-'} code=${code ?? '-'} reason=$reason',
      );
    }
    return http != null && http >= 400 ? http : code;
  }

  bool _canWithdraw(CanteenImageSubmissionItem item) =>
      item.id != null && item.status == 'PENDING';

  Future<void> _withdraw(CanteenImageSubmissionItem item) async {
    final id = item.id;
    if (_withdrawDialogOpen || id == null || !_canWithdraw(item)) return;
    _withdrawDialogOpen = true;
    bool? confirmed;
    try {
      confirmed = await showCanteenDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _WithdrawSubmissionDialog(
          dishName: item.dishName ?? '该菜品',
          onConfirm: () => _submitWithdrawal(id),
        ),
      );
    } finally {
      _withdrawDialogOpen = false;
    }
    if (!mounted || confirmed != true) return;
    setState(() {
      _withdrawnIds.add(id);
      _itemIds.remove(id);
      _items.removeWhere((entry) => entry.id == id);
    });
    showCanteenToast(context, '图片投稿已撤回', isSuccess: true);
    await _load(refresh: true);
  }

  Future<String?> _submitWithdrawal(int id) async {
    try {
      await widget.service.withdrawMyDishImageSubmission(id);
      return null;
    } catch (error) {
      return switch (_requestStatus(
        'DELETE /api/v1/users/me/dish-image-submissions/{submissionId}',
        error,
      )) {
        401 => '登录已失效，请重新登录后撤回',
        403 => '当前账号无法撤回这条投稿',
        404 => '这条投稿已不存在，请刷新列表',
        409 => '这条投稿当前状态不可撤回，请刷新确认',
        429 => '操作过于频繁，请稍后再试',
        _ when error is CanteenAuthorizationException => '请先登录微北洋',
        _ when error is CanteenCredentialException =>
          '登录凭证获取失败，请检查网络后重试',
        _ when canteenRequestNotSent(error) => '网络连接失败，请稍后重试',
        _ => '暂时无法确认撤回结果，请重试',
      };
    }
  }

  void _openDish(CanteenImageSubmissionItem item) {
    final dishId = item.dishId;
    if (dishId == null) return;
    final dish = CanteenDish(
      id: dishId.toString(),
      name: item.dishName ?? '菜品 #$dishId',
      venue: CanteenVenue(
        id: item.canteenId?.toString() ?? '',
        name: item.canteenName ?? '',
        campus: canteenCampusLabel(item.campus),
      ),
      counter: item.windowName ?? '',
      price: null,
      imageUrl: item.originalImageUrl ?? item.imageUrl,
      tags: const [],
    );
    openCanteenDish(context, dish, service: widget.service);
  }

  Widget _footer(Color secondaryText) {
    if (_loading) {
      return const CanteenLoadingIndicator(semanticsLabel: '正在加载我的图片投稿');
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
        child: const Text('加载更多投稿'),
      );
    }
    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('暂无图片投稿记录', style: TextStyle(color: secondaryText)),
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
      title: '我的图片投稿',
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
            itemCount: _items.length + 1,
            itemBuilder: (_, index) {
              if (index == _items.length) return _footer(secondaryText);
              final item = _items[index];
              return _SubmissionCard(
                item: item,
                onOpenDish: item.dishId == null ? null : () => _openDish(item),
                onWithdraw: _canWithdraw(item) ? () => _withdraw(item) : null,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SubmissionCard extends StatelessWidget {
  const _SubmissionCard({
    required this.item,
    this.onOpenDish,
    this.onWithdraw,
  });

  final CanteenImageSubmissionItem item;
  final VoidCallback? onOpenDish;
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = canteenForeground(
      theme.get(WpyColorKey.primaryActionColor),
      background,
    );
    final statusLabel = switch (item.status) {
      'PENDING' => '待审核',
      'APPROVED' => '已通过',
      'REJECTED' => '未通过',
      _ => '状态待确认',
    };
    final statusColor = item.status == 'REJECTED'
        ? Theme.of(context).colorScheme.error
        : accent;
    final location = [
      item.canteenName ?? '',
      item.windowName ?? '',
    ].where((part) => part.isNotEmpty).join(' · ');
    final created = item.createdAt;
    final date = created == null
        ? null
        : MaterialLocalizations.of(context).formatCompactDate(created.toLocal());

    return Card(
      color: background,
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenDish,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () {
                      final preview = item.originalImageUrl ?? item.imageUrl;
                      if (preview != null) {
                        openCanteenImageViewer(context, [preview]);
                      }
                    },
                    child: SizedBox.square(
                      dimension: 68,
                      child: DishPhoto(imageUrl: item.imageUrl),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.dishName ?? '菜品 #${item.dishId ?? '-'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              statusLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        if (location.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: secondary, fontSize: 12),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (date != null)
                              Text(
                                '投稿于 $date',
                                style:
                                    TextStyle(color: secondary, fontSize: 12),
                              ),
                            if (item.isDisplayed)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme
                                      .get(WpyColorKey.primaryActionColor)
                                      .withValues(alpha: .14),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    '已展示',
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (item.adminNote case final note?) ...[
                const SizedBox(height: 10),
                Text('管理员备注', style: TextStyle(color: secondary, fontSize: 12)),
                Text(note, style: TextStyle(color: textColor)),
              ],
              if (onWithdraw != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onWithdraw,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('撤回'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WithdrawSubmissionDialog extends StatefulWidget {
  const _WithdrawSubmissionDialog({
    required this.dishName,
    required this.onConfirm,
  });

  final String dishName;
  final Future<String?> Function() onConfirm;

  @override
  State<_WithdrawSubmissionDialog> createState() =>
      _WithdrawSubmissionDialogState();
}

class _WithdrawSubmissionDialogState extends State<_WithdrawSubmissionDialog> {
  bool _submitting = false;
  String? _error;

  Future<void> _confirm() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final error = await widget.onConfirm();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _submitting = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        scrollable: true,
        title: const Text('撤回图片投稿？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('撤回「${widget.dishName}」的这张待审核图片后将从列表中移除，但仍计入今日投稿配额。'),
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
                _submitting ? null : () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: _submitting ? null : _confirm,
            style: TextButton.styleFrom(foregroundColor: errorColor),
            child: Text(_submitting ? '撤回中…' : '确认撤回'),
          ),
        ],
      ),
    );
  }
}
