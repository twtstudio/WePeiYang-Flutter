import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_service.dart';

/// 端侧每日推荐器：
/// 1. 不依赖后端 `/api/v1/recommendations`，基于菜品好评量、点赞、收藏、评论与点踩计算热度；
/// 2. 按用户（学号/UID 或本机随机访客种子）+ 食堂范围独立维护最近 30 条推荐历史，保证 30 天不重样；
/// 3. 从未推荐过的高热度前 K 名候选中按「用户种子 + 当天日期」加权抽取并锁定当日结果，实现千人千面；
/// 4. 本地缓存候选菜品快照，断网离线时仍可基于本地缓存完成当日推荐。
class CanteenDailyRecommender {
  CanteenDailyRecommender(
    this._service, {
    DateTime Function()? clock,
    String? userKeyOverride,
    this.topK = 8,
  })  : _clock = clock ?? DateTime.now,
        _userKeyOverride = userKeyOverride;

  static const windowDays = 30;
  static const _guestSeedPrefKey = 'canteen.daily_rec.v1.guest_seed';

  final CanteenService _service;
  final DateTime Function() _clock;
  final String? _userKeyOverride;
  final int topK;

  /// 按北京时间（UTC+8）切分自然日，相当于每晚 00:00 跨日后首次打开时重算。
  String _beijingDateKey() {
    final bj = _clock().toUtc().add(const Duration(hours: 8));
    final m = bj.month.toString().padLeft(2, '0');
    final d = bj.day.toString().padLeft(2, '0');
    return '${bj.year}-$m-$d';
  }

  Future<String> _resolveUserKey(SharedPreferences prefs) async {
    final override = _userKeyOverride?.trim();
    if (override != null && override.isNotEmpty) return override;

    if (CommonPreferences.isLogin.value) {
      for (final candidate in [
        CommonPreferences.lakeUid.value.trim(),
        CommonPreferences.userNumber.value.trim(),
        CommonPreferences.account.value.trim(),
      ]) {
        if (candidate.isNotEmpty) return 'u_$candidate';
      }
    }

    final existing = prefs.getString(_guestSeedPrefKey)?.trim();
    if (existing != null && existing.isNotEmpty) return existing;
    final random = math.Random.secure();
    final generated =
        'g_${random.nextInt(1 << 31)}_${random.nextInt(1 << 31)}';
    await prefs.setString(_guestSeedPrefKey, generated);
    return generated;
  }

  String _historyPrefKey(String userKey, int? canteenId) =>
      'canteen.daily_rec.v1.$userKey.${canteenId ?? 'all'}.history';

  String _poolPrefKey(int? canteenId) =>
      'canteen.daily_rec.v1.${canteenId ?? 'all'}.pool';

  /// 菜品综合热度分：重好评与点赞，兼顾收藏与评论量，惩罚点踩。
  static double popularityScore(CanteenDishItem item) {
    final good = item.goodReviewCount;
    final reviews = item.ratingCount ?? 0;
    final likes = item.interaction.likeCount ?? 0;
    final favorites = item.interaction.favoriteCount ?? 0;
    final dislikes = item.interaction.dislikeCount ?? 0;
    final avg = item.rating ?? 0.0;
    return good * 3.0 +
        likes * 1.5 +
        favorites * 1.0 +
        reviews * 0.5 +
        avg * 0.2 -
        dislikes * 2.0;
  }

  Future<CanteenDishItem?> recommend({int? canteenId}) async {
    final session = CommonPreferences.accountSession.value;
    final prefs = await SharedPreferences.getInstance();
    final userKey = await _resolveUserKey(prefs);
    final today = _beijingDateKey();
    final historyKey = _historyPrefKey(userKey, canteenId);
    final poolKey = _poolPrefKey(canteenId);

    final history = _readHistory(prefs, historyKey);
    final loaded = await _loadCandidates(prefs, poolKey, canteenId);
    if (CommonPreferences.accountSession.value != session) return null;
    final candidates = loaded.items;
    if (candidates.isEmpty) return null;

    // 1. 当天已锁定推荐：优先使用候选池中的最新数据展示；若明确已下架则重新选菜替补。
    for (final entry in history) {
      if (entry.date != today) continue;
      if (loaded.disabledIds.contains(entry.dishId)) break;
      for (final item in candidates) {
        if (item.id == entry.dishId) return item;
      }
      if (entry.snapshot != null && entry.snapshot!.isAvailable != false) {
        return entry.snapshot;
      }
    }

    // 2. 排除最近 30 条（若该食堂总菜数 <= 30，则最多排除 candidates.length - 1 条以完成最长无重复循环）。
    final pastEntries = [
      for (final entry in history)
        if (entry.date != today) entry,
    ];
    final maxExclude = candidates.length <= 1
        ? 0
        : math.min(windowDays, candidates.length - 1);
    final excludedIds = <int>{
      for (final entry in pastEntries.reversed.take(maxExclude)) entry.dishId,
    };

    var pool = [
      for (final item in candidates)
        if (!excludedIds.contains(item.id)) item,
    ];
    if (pool.isEmpty) pool = candidates;

    // 3. 按综合热度分排序；同分（如冷启动 0 评 0 赞）时按「用户 + 日期 + 菜品」稳定哈希打散。
    pool.sort((a, b) {
      final byScore = popularityScore(b).compareTo(popularityScore(a));
      if (byScore != 0) return byScore;
      final hashA = _fnv1a32('$userKey|$today|${a.id}');
      final hashB = _fnv1a32('$userKey|$today|${b.id}');
      return hashB.compareTo(hashA);
    });

    // 4. 取前几个高热度候选（Top K），按用户专属每日种子做排名加权抽取，实现每个用户看到不同好菜。
    final limit = math.max(1, math.min(topK, pool.length));
    final finalists = pool.sublist(0, limit);
    final picked = _pickWeightedForUser(
      finalists,
      seedKey: '$userKey|$today|${canteenId ?? 'all'}|pick',
    );

    // 5. 写入当日锁定记录并裁剪保留最近 30 条。
    if (CommonPreferences.accountSession.value == session) {
      final updated = <_HistoryEntry>[
        for (final entry in pastEntries)
          if (entry.dishId != picked.id) entry,
        _HistoryEntry(date: today, dishId: picked.id, snapshot: picked),
      ];
      final trimmed = updated.length > windowDays
          ? updated.sublist(updated.length - windowDays)
          : updated;
      await _writeHistory(prefs, historyKey, trimmed);
    }

    return picked;
  }

  CanteenDishItem _pickWeightedForUser(
    List<CanteenDishItem> finalists, {
    required String seedKey,
  }) {
    if (finalists.length == 1) return finalists.first;
    // 排名越靠前权重越高（K, K-1, ..., 1），兼顾菜品质量与不同用户间的差异化分布。
    final count = finalists.length;
    final totalWeight = count * (count + 1) ~/ 2;
    var bucket = _fnv1a32(seedKey) % totalWeight;
    for (var i = 0; i < count; i++) {
      final weight = count - i;
      if (bucket < weight) return finalists[i];
      bucket -= weight;
    }
    return finalists.first;
  }

  Future<({List<CanteenDishItem> items, Set<int> disabledIds})> _loadCandidates(
    SharedPreferences prefs,
    String poolKey,
    int? canteenId,
  ) async {
    try {
      final firstPage = await _service.searchDishes(
        canteenId: canteenId,
        sort: 'rating',
        page: 1,
        pageSize: 50,
      );
      final seen = <int>{};
      final disabledIds = <int>{};
      final items = <CanteenDishItem>[];
      void collect(Iterable<CanteenDishItem> source) {
        for (final item in source) {
          if (item.isAvailable == false) {
            disabledIds.add(item.id);
          } else if (seen.add(item.id)) {
            items.add(item);
          }
        }
      }

      collect(firstPage.items);
      if (firstPage.hasNextPage) {
        try {
          final secondPage = await _service.searchDishes(
            canteenId: canteenId,
            sort: 'rating',
            page: 2,
            pageSize: 50,
          );
          collect(secondPage.items);
        } on DioException catch (e) {
          if (e.type == DioExceptionType.cancel) rethrow;
        } on Exception {
          // 第 2 页补充拉取失败不影响使用第 1 页候选池。
        }
      }
      await _writePoolCache(prefs, poolKey, items);
      return (items: items, disabledIds: disabledIds);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      final cached = _readPoolCache(prefs, poolKey);
      if (cached.isNotEmpty) return (items: cached, disabledIds: const <int>{});
      rethrow;
    } on Exception {
      final cached = _readPoolCache(prefs, poolKey);
      if (cached.isNotEmpty) return (items: cached, disabledIds: const <int>{});
      rethrow;
    }
  }

  List<_HistoryEntry> _readHistory(SharedPreferences prefs, String key) {
    try {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          if (entry case {'date': String date, 'id': int id})
            _HistoryEntry(
              date: date,
              dishId: id,
              snapshot: _tryDecodeDishSnapshot(entry['dish']),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeHistory(
    SharedPreferences prefs,
    String key,
    List<_HistoryEntry> entries,
  ) async {
    try {
      await prefs.setString(
        key,
        jsonEncode([
          for (final entry in entries)
            {
              'date': entry.date,
              'id': entry.dishId,
              if (entry.snapshot != null)
                'dish': _encodeDishSnapshot(entry.snapshot!),
            },
        ]),
      );
    } catch (_) {}
  }

  List<CanteenDishItem> _readPoolCache(SharedPreferences prefs, String key) {
    try {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (_tryDecodeDishSnapshot(item) case final dish?
              when dish.isAvailable != false)
            dish,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writePoolCache(
    SharedPreferences prefs,
    String key,
    List<CanteenDishItem> items,
  ) async {
    try {
      await prefs.setString(
        key,
        jsonEncode([for (final item in items) _encodeDishSnapshot(item)]),
      );
    } catch (_) {}
  }

  static Map<String, Object?> _encodeDishSnapshot(CanteenDishItem item) => {
        'is_available': item.isAvailable ?? true,
        'dish_id': item.id,
        'dish_name': item.name,
        'window_id': item.windowId ?? 0,
        if (item.windowName != null) 'window_name': item.windowName,
        if (item.canteenId != null) 'canteen_id': item.canteenId,
        if (item.canteenName != null) 'canteen_name': item.canteenName,
        if (item.campus != null) 'campus': item.campus,
        if (item.description != null) 'description': item.description,
        if (item.coverUrl != null) 'cover_url': item.coverUrl,
        if (item.priceText != null) 'price_text': item.priceText,
        if (item.priceCents != null) 'price_cents': item.priceCents,
        'tags': item.tags,
        if (item.rating != null) 'rating_average': item.rating,
        if (item.ratingCount != null) 'rating_count': item.ratingCount,
        if (item.interaction.likeCount != null)
          'like_count': item.interaction.likeCount,
        if (item.interaction.dislikeCount != null)
          'dislike_count': item.interaction.dislikeCount,
        if (item.interaction.favoriteCount != null)
          'favorite_count': item.interaction.favoriteCount,
        'rating_distribution': {'5': item.goodReviewCount},
      };

  static CanteenDishItem? _tryDecodeDishSnapshot(Object? raw) {
    if (raw is! Map) return null;
    try {
      return CanteenDishItem.fromPageJson(Map<String, Object?>.from(raw));
    } catch (_) {
      return null;
    }
  }

  /// 确定性 31-bit FNV-1a 哈希（跨进程/跨重启稳定，不同于每次启动随机化的 Object.hash）。
  static int _fnv1a32(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}

class _HistoryEntry {
  const _HistoryEntry({
    required this.date,
    required this.dishId,
    this.snapshot,
  });

  final String date;
  final int dishId;
  final CanteenDishItem? snapshot;
}
