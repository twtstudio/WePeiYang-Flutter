import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_service.dart';
import '../network/canteen_wish_item.dart';
import 'canteen_session_route.dart';
import 'canteen_ui_helpers.dart';

class CanteenMyWishesPage extends StatefulWidget {
  const CanteenMyWishesPage({
    super.key,
    required this.service,
    this.onWishWithdrawn,
  });

  final CanteenService service;
  final VoidCallback? onWishWithdrawn;

  @override
  State<CanteenMyWishesPage> createState() => _CanteenMyWishesPageState();
}

class _CanteenMyWishesPageState extends State<CanteenMyWishesPage> {
  final _wishes = <CanteenWishItem>[];
  final _wishIds = <int>{};
  final _withdrawnWishIds = <int>{};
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
      final result = await widget.service.fetchMyWishes(page: page);
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        if (refresh) {
          _wishes.clear();
          _wishIds.clear();
        }
        for (final wish in result.items) {
          final id = wish.id;
          if (id == null ||
              (!_withdrawnWishIds.contains(id) && _wishIds.add(id))) {
            _wishes.add(wish);
          }
        }
        _nextPage = page + 1;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final status = _requestStatus('GET /api/v1/users/me/wishes', error);
      final needsLogin =
          error is CanteenAuthorizationException || status == 401;
      setState(() {
        if (needsLogin || status == 403) {
          _wishes.clear();
          _wishIds.clear();
          _nextPage = 1;
          _hasMore = true;
        }
        _loading = false;
        _retryRefresh = refresh;
        _errorMessage = needsLogin
            ? '请登录微北洋后查看许愿'
            : status == 403
                ? '当前账号无法查看许愿'
                : '加载我的许愿失败';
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
        '[CanteenWish] $request http=${http ?? '-'} code=${code ?? '-'} reason=$reason',
      );
    }
    return http != null && http >= 400 ? http : code;
  }

  bool _canWithdraw(CanteenWishItem wish) =>
      wish.id != null &&
      (wish.status == 'PROCESSING' || wish.status == 'PUBLISHED');

  Future<void> _withdraw(CanteenWishItem wish) async {
    final id = wish.id;
    if (_withdrawDialogOpen || id == null || !_canWithdraw(wish)) return;

    _withdrawDialogOpen = true;
    bool? confirmed;
    try {
      confirmed = await showCanteenDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _WithdrawWishDialog(
          title: wish.title ?? '未命名菜品',
          onConfirm: () => _submitWithdrawal(id),
        ),
      );
    } finally {
      _withdrawDialogOpen = false;
    }
    if (!mounted || confirmed != true) return;
    setState(() {
      _withdrawnWishIds.add(id);
      _wishIds.remove(id);
      _wishes.removeWhere((item) => item.id == id);
    });
    widget.onWishWithdrawn?.call();
    showCanteenToast(context, '许愿已撤回', isSuccess: true);
    await _load(refresh: true);
  }

  Future<String?> _submitWithdrawal(int id) async {
    try {
      await widget.service.withdrawMyWish(id);
      return null;
    } catch (error) {
      return switch (
          _requestStatus('DELETE /api/v1/users/me/wishes/{wishId}', error)) {
        401 => '登录已失效，请重新登录后撤回',
        403 => '当前账号无法撤回这条许愿',
        404 => '这条许愿已不存在，请刷新列表',
        409 => '这条许愿当前无法撤回，请刷新后确认状态',
        429 => '操作过于频繁，请稍后再试',
        _ when error is CanteenAuthorizationException => '请先登录微北洋',
        _ => '暂时无法确认撤回结果，请重试',
      };
    }
  }

  Widget _footer(Color secondaryText) {
    final message = _errorMessage;
    if (_loading) {
      return const CanteenLoadingIndicator(semanticsLabel: '正在加载我的许愿');
    }
    if (message != null) {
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
        child: const Text('加载更多许愿'),
      );
    }
    if (_wishes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('暂无许愿记录', style: TextStyle(color: secondaryText)),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final text = theme.get(WpyColorKey.basicTextColor);
    final secondaryText = theme.get(WpyColorKey.secondaryTextColor);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text('我的许愿'),
        backgroundColor: background,
        foregroundColor: text,
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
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
                  itemCount: _wishes.length + 1,
                  itemBuilder: (_, index) {
                    if (index == _wishes.length) return _footer(secondaryText);
                    final wish = _wishes[index];
                    return _WishCard(
                      wish: wish,
                      onWithdraw:
                          _canWithdraw(wish) ? () => _withdraw(wish) : null,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WishCard extends StatelessWidget {
  const _WishCard({required this.wish, this.onWithdraw});

  final CanteenWishItem wish;
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondaryText = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryTextButtonColor);
    final status = switch (wish.status) {
      'PROCESSING' => '已提交',
      'PUBLISHED' => '已发布',
      'ACCEPTED' => '已受理',
      'FULFILLED' => '已实现',
      'REJECTED' => '未通过',
      _ => '状态待确认',
    };
    final description = wish.description;
    final note = wish.adminNote;

    return Card(
      color: theme.get(WpyColorKey.secondaryBackgroundColor),
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    wish.title ?? '未命名菜品',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(status, style: TextStyle(color: accent)),
              ],
            ),
            if (description != null) ...[
              const SizedBox(height: 8),
              Text(description, style: TextStyle(color: textColor)),
            ],
            if (note != null) ...[
              const SizedBox(height: 10),
              Text('管理员备注', style: TextStyle(color: secondaryText)),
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
    );
  }
}

class _WithdrawWishDialog extends StatefulWidget {
  const _WithdrawWishDialog({required this.title, required this.onConfirm});

  final String title;
  final Future<String?> Function() onConfirm;

  @override
  State<_WithdrawWishDialog> createState() => _WithdrawWishDialogState();
}

class _WithdrawWishDialogState extends State<_WithdrawWishDialog> {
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
        title: const Text('撤回许愿？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('「${widget.title}」撤回后会从许愿列表中移除。'),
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
