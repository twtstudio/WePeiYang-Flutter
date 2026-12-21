import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_service.dart';
import 'canteen_catalog.dart';
import 'canteen_live_catalog.dart';
import 'canteen_ui_helpers.dart';
import 'canteen_widgets.dart';
import 'canteen_session_route.dart';

class CanteenFavoritesPage extends StatelessWidget {
  const CanteenFavoritesPage({super.key, required this.service});

  final CanteenService service;

  @override
  Widget build(BuildContext context) =>
      _AccountDishListPage(service: service, kind: _DishListKind.favorites);
}

class CanteenBrowseHistoryPage extends StatelessWidget {
  const CanteenBrowseHistoryPage({super.key, required this.service});

  final CanteenService service;

  @override
  Widget build(BuildContext context) =>
      _AccountDishListPage(service: service, kind: _DishListKind.history);
}

enum _DishListKind {
  favorites('我的喜欢', '收藏', '暂无喜欢的菜品', 'favorites'),
  history('历史浏览', '浏览记录', '暂无浏览记录', 'browse-history');

  const _DishListKind(this.title, this.label, this.emptyMessage, this.endpoint);

  final String title;
  final String label;
  final String emptyMessage;
  final String endpoint;
}

class _AccountDishListPage extends StatefulWidget {
  const _AccountDishListPage({required this.service, required this.kind});

  final CanteenService service;
  final _DishListKind kind;

  @override
  State<_AccountDishListPage> createState() => _AccountDishListPageState();
}

class _AccountDishListPageState extends State<_AccountDishListPage> {
  final _dishes = <({CanteenDish dish, bool available})>[];
  final _dishIds = <int>{};
  int _nextPage = 1;
  int _requestGeneration = 0;
  int? _deletingHistoryId;
  int? _removingFavoriteId;
  bool _clearingHistory = false;
  bool _hasMore = true;
  bool _loading = false;
  bool _retryRefresh = false;
  String? _error;
  String _query = '';

  bool get _isHistory => widget.kind == _DishListKind.history;
  bool get _changingHistory => _clearingHistory || _deletingHistoryId != null;
  bool get _canClearHistory =>
      !_changingHistory && (_dishes.isNotEmpty || (_nextPage > 1 && _hasMore));

  @override
  void initState() {
    super.initState();
    canteenRatingsRevision.addListener(_reloadRatings);
    _load();
  }

  void _reloadRatings() => _load(refresh: true);

  @override
  void dispose() {
    canteenRatingsRevision.removeListener(_reloadRatings);
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    if (!refresh && (_loading || !_hasMore)) return;
    final generation = ++_requestGeneration;
    final page = refresh ? 1 : _nextPage;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = _isHistory
          ? await widget.service.fetchMyBrowseHistory(page: page)
          : await widget.service.fetchMyFavorites(page: page);
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        if (refresh) {
          _dishes.clear();
          _dishIds.clear();
        }
        for (final item in result.items) {
          if (_dishIds.add(item.id)) {
            _dishes.add((
              dish: presentCanteenDish(item),
              available: _isHistory
                  ? item.isAvailable != false
                  : item.isAvailable == true,
            ));
          }
        }
        _nextPage = page + 1;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final status = _requestStatus(
        'GET /api/v1/users/me/${widget.kind.endpoint}',
        error,
      );
      final needsLogin =
          error is CanteenAuthorizationException || status == 401;
      setState(() {
        if (needsLogin || status == 403) {
          _dishes.clear();
          _dishIds.clear();
          _nextPage = 1;
          _hasMore = true;
        }
        _loading = false;
        _retryRefresh = refresh;
        _error = needsLogin
            ? '请登录微北洋后查看${widget.kind.label}'
            : status == 403
                ? '当前账号无法查看${widget.kind.label}'
                : '加载${widget.kind.label}失败';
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
        '[${_isHistory ? 'CanteenHistory' : 'CanteenFavorite'}] '
        '$request http=${http ?? '-'} code=${code ?? '-'} reason=$reason',
      );
    }
    return http != null && http >= 400 ? http : code;
  }

  Future<void> _removeHistory({CanteenDish? dish}) async {
    final dishId = dish?.remoteId;
    if (dish != null && dishId == null) return;
    final clearing = dish == null;
    bool canRemove() => clearing
        ? _canClearHistory
        : !_changingHistory && _dishIds.contains(dishId);
    if (!canRemove()) return;

    final action = clearing ? '清空' : '删除';
    final confirmed = await showCanteenDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(clearing ? '清空浏览历史' : '删除浏览记录'),
        content: Text(
          dish == null ? '将删除当前账号的全部浏览记录，此操作无法撤销。' : '删除「${dish.name}」的浏览记录？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !canRemove()) return;
    setState(() {
      _clearingHistory = clearing;
      _deletingHistoryId = dishId;
    });
    try {
      if (dishId == null) {
        await widget.service.clearMyBrowseHistory();
      } else {
        await widget.service.deleteMyBrowseHistoryEntry(dishId);
      }
    } catch (error) {
      if (!mounted) return;
      final status = _requestStatus(
        clearing
            ? 'DELETE /api/v1/users/me/browse-history'
            : 'DELETE /api/v1/users/me/browse-history/{dishId}',
        error,
      );
      final message = switch (status) {
        401 => '登录已失效，请重新登录后$action',
        403 => '当前账号无法$action${clearing ? '' : '这条'}浏览记录',
        _ when error is CanteenAuthorizationException => '请先登录微北洋',
        _ => '暂时无法确认${action}结果，请刷新后再试',
      };
      setState(() {
        _clearingHistory = false;
        _deletingHistoryId = null;
      });
      showCanteenToast(context, message, isError: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _clearingHistory = false;
      _deletingHistoryId = null;
      if (dishId == null) {
        ++_requestGeneration;
        _dishes.clear();
        _dishIds.clear();
        _nextPage = 1;
        _hasMore = false;
        _loading = false;
        _retryRefresh = false;
        _error = null;
      } else {
        _dishIds.remove(dishId);
        _dishes.removeWhere((entry) => entry.dish.remoteId == dishId);
      }
    });
    showCanteenToast(
      context,
      clearing ? '浏览历史已清空' : '浏览记录已删除',
      isSuccess: true,
    );
    if (!clearing) await _load(refresh: true);
  }

  Future<void> _removeUnavailableFavorite(CanteenDish dish, int dishId) async {
    if (_removingFavoriteId != null || !_dishIds.contains(dishId)) return;
    setState(() => _removingFavoriteId = dishId);
    try {
      final saved = await widget.service.setDishFavorite(dishId, false);
      if (!mounted) return;
      setState(() {
        _removingFavoriteId = null;
        if (!saved) {
          _dishIds.remove(dishId);
          _dishes.removeWhere((entry) => entry.dish.remoteId == dishId);
        }
      });
      showCanteenToast(
        context,
        saved ? '暂时无法取消收藏，请重试' : '已取消收藏',
        isError: saved,
        isSuccess: !saved,
      );
      if (!saved) await _load(refresh: true);
    } catch (error) {
      if (!mounted) return;
      final status =
          _requestStatus('PUT /api/v1/dishes/{dishId}/favorite', error);
      final message = switch (status) {
        401 => '登录已失效，请重新登录后取消收藏',
        403 => '当前账号无法取消收藏',
        _ when error is CanteenAuthorizationException => '请先登录微北洋',
        _ => '暂时无法确认取消收藏结果，请重试',
      };
      setState(() => _removingFavoriteId = null);
      showCanteenToast(context, message, isError: true);
    }
  }

  Widget _unavailableFavoriteAction(CanteenDish dish, int dishId) {
    if (_removingFavoriteId == dishId) {
      return const SizedBox.square(
        dimension: 48,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: '正在取消收藏',
            ),
          ),
        ),
      );
    }
    return TextButton(
      onPressed: _removingFavoriteId != null
          ? null
          : () => _removeUnavailableFavorite(dish, dishId),
      child: const Text('取消收藏'),
    );
  }

  Widget _historyMenu(CanteenDish dish, int dishId) {
    if (_deletingHistoryId == dishId) {
      return const SizedBox.square(
        dimension: 48,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: '正在删除浏览记录',
            ),
          ),
        ),
      );
    }
    return PopupMenuButton<bool>(
      enabled: !_changingHistory,
      tooltip: '管理${dish.name}的浏览记录',
      onSelected: (_) => _removeHistory(dish: dish),
      itemBuilder: (_) => const [
        PopupMenuItem(value: true, child: Text('删除浏览记录')),
      ],
    );
  }

  void _openDish(CanteenDish dish) {
    FocusScope.of(context).unfocus();
    if (_isHistory) {
      if (_clearingHistory || _deletingHistoryId == dish.remoteId) return;
      openCanteenDish(
        context,
        dish,
        service: widget.service,
        onVisitRecorded: () => _load(refresh: true),
      );
      return;
    }
    openCanteenDish(
      context,
      dish,
      service: widget.service,
      initialFavorite: true,
      onFavoriteChanged: (saved) {
        if (!mounted) return;
        if (!saved) {
          setState(() {
            _dishes.removeWhere((entry) => entry.dish.id == dish.id);
            _dishIds.remove(dish.remoteId);
          });
        }
        _load(refresh: true);
      },
    );
  }

  Widget _footer({required bool hasMatches, required Color secondary}) {
    if (_loading) {
      return CanteenLoadingIndicator(
          semanticsLabel: '正在加载${widget.kind.label}');
    }
    final error = _error;
    if (error != null) {
      return Column(
        children: [
          Text(error, style: TextStyle(color: secondary)),
          TextButton(
            onPressed: () => _load(refresh: _retryRefresh),
            child: const Text('重试'),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (!hasMatches)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              _dishes.isEmpty && !_hasMore
                  ? widget.kind.emptyMessage
                  : '已加载的${widget.kind.label}没有匹配的菜品',
              style: TextStyle(color: secondary),
            ),
          ),
        if (_hasMore)
          TextButton(onPressed: _load, child: Text('加载更多${widget.kind.label}')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final text = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final query = _query.trim().toLowerCase();
    final visible =
        _dishes.where((entry) => entry.dish.matches(query)).toList();

    return CanteenPersonalScaffold(
      title: widget.kind.title,
      actions: _isHistory
          ? [
              TextButton(
                onPressed: _canClearHistory ? _removeHistory : null,
                child: Text(_clearingHistory ? '清空中…' : '清空'),
              ),
            ]
          : null,
      child: RefreshIndicator(
        onRefresh: () => _load(refresh: true),
        child: CanteenInfiniteScroll(
          hasMore: _hasMore,
          loading: _loading,
          hasError: _error != null,
          onLoadMore: _load,
          child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          itemCount: visible.length + 2,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  onChanged: (value) => setState(() => _query = value),
                  style: TextStyle(color: text),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: '搜索菜品或食堂',
                    hintStyle: TextStyle(color: secondary),
                    prefixIcon: Icon(Icons.search, color: accent),
                    filled: true,
                    fillColor: theme.get(WpyColorKey.primaryBackgroundColor),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              );
            }
            if (index == visible.length + 1) {
              return _footer(
                  hasMatches: visible.isNotEmpty, secondary: secondary);
            }
            final entry = visible[index - 1];
            final dish = entry.dish;
            final remoteId = dish.remoteId;
            return CanteenDishCard(
              key:
                  ValueKey('${_isHistory ? 'history' : 'favorite'}-${dish.id}'),
              dish: dish,
              onTap: entry.available ? () => _openDish(dish) : null,
              trailing: _isHistory
                  ? (remoteId == null ? null : _historyMenu(dish, remoteId))
                  : (!entry.available && remoteId != null
                      ? _unavailableFavoriteAction(dish, remoteId)
                      : null),
            );
          },
        ),
        ),
      ),
    );
  }
}
