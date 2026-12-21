import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/auth/auth_router.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';

import '../network/canteen_content_actions.dart';
import '../network/canteen_service.dart';
import 'canteen_content_controls.dart';
import 'canteen_favorites_page.dart';
import 'canteen_feedback_page.dart';
import 'canteen_live_catalog.dart';
import 'canteen_my_image_submissions_page.dart';
import 'canteen_my_reviews_page.dart';
import 'canteen_my_wishes_page.dart';
import 'canteen_session_route.dart';
import 'canteen_theme.dart';
import 'canteen_ui_helpers.dart';

class CanteenProfilePage extends StatefulWidget {
  const CanteenProfilePage(
      {super.key,
      required this.onTabSelected,
      this.service,
      this.active = true});

  final ValueChanged<int> onTabSelected;
  final CanteenService? service;
  final bool active;

  @override
  State<CanteenProfilePage> createState() => _CanteenProfilePageState();
}

class _CanteenProfilePageState extends State<CanteenProfilePage> {
  CanteenAccount? _account;
  int _loadGeneration = 0;
  bool _syncing = false;

  CanteenService get _service => widget.service ?? canteenService;

  @override
  void initState() {
    super.initState();
    if (widget.active) _loadAccount();
  }

  @override
  void didUpdateWidget(CanteenProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !_syncing) _loadAccount();
  }

  Future<void> _loadAccount({bool sync = false}) async {
    final generation = ++_loadGeneration;
    if (!CommonPreferences.isLogin.value) {
      if (_account != null) setState(() => _account = null);
      return;
    }
    if (sync) setState(() => _syncing = true);
    try {
      final account = sync
          ? await _service.syncCurrentUser()
          : await _service.fetchCurrentUser();
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _account = account);
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      if (error is CanteenAuthorizationException ||
          (error is DioException &&
              const {401, 403}.contains(error.response?.statusCode)) ||
          (error is CanteenApiException &&
              const {401, 403}.contains(error.code))) {
        setState(() => _account = null);
      }
      _notify(canteenContentError(error, sync ? '同步资料' : '读取食堂资料'));
    } finally {
      if (mounted && sync) setState(() => _syncing = false);
    }
  }

  Future<void> _handleRefresh() async {
    if (_syncing) return;
    await _loadAccount(sync: CommonPreferences.isLogin.value);
  }

  void _notify(String message) =>
      showCanteenToast(context, message, isError: true);

  Future<void> _open(Widget page) async {
    final tab = await Navigator.of(context).push<int>(
      CanteenPaneRoute<int>(builder: (_) => page),
    );
    if (tab != null && mounted) widget.onTabSelected(tab);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).pushNamed(AuthRouter.setting);
    if (!mounted) return;
    setState(() => _account = null);
    if (!_syncing) await _loadAccount();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final text = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final homeNickname = CommonPreferences.lakeNickname.value.trim();
    final fallbackNickname = homeNickname.isEmpty
        ? CommonPreferences.nickname.value.trim()
        : homeNickname;
    final account = CommonPreferences.isLogin.value ? _account : null;
    final nickname = (account?.nickname ?? '').isNotEmpty
        ? account!.nickname!
        : fallbackNickname;
    final studentId = CommonPreferences.userNumber.value.trim();
    final avatar = Uri.tryParse(
      account?.avatarUrl ?? CommonPreferences.avatar.value.trim(),
    );
    final showAvatar = avatar != null &&
        (avatar.scheme == 'https' || avatar.scheme == 'http') &&
        avatar.host.isNotEmpty;

    final bottomSurface = wpyIsDark(theme)
        ? background
        : Color.alphaBlend(accent.withValues(alpha: .04), const Color(0xFFF6F8FB));
    final cardDecoration = BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: wpyIsDark(theme) ? .20 : .05),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .28, .56, 1],
          colors: [
            accent.withValues(alpha: wpyIsDark(theme) ? .45 : .78),
            accent.withValues(alpha: wpyIsDark(theme) ? .18 : .26),
            bottomSurface,
            bottomSurface,
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              children: [
                if (Navigator.of(context).canPop())
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: '返回',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(
                        Icons.arrow_back,
                        color: canteenForeground(
                          Colors.white,
                          Color.alphaBlend(
                            accent.withValues(alpha: .78),
                            bottomSurface,
                          ),
                          minContrast: 3.0,
                        ),
                      ),
                    ),
                  ),
                Container(
                  decoration: cardDecoration,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      SizedBox.square(
                        dimension: 56,
                        child: showAvatar
                            ? ClipOval(
                                child: WpyPic(
                                  avatar.toString(),
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : CircleAvatar(
                                backgroundColor: accent.withValues(alpha: .14),
                                foregroundColor: accent,
                                child: const Icon(Icons.person),
                              ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nickname.isEmpty ? '微北洋用户' : nickname,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: text,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              studentId.isNotEmpty
                                  ? '今天也要好好吃饭 · $studentId'
                                  : '今天也要好好吃饭',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: secondary, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '微北洋设置',
                        onPressed: _openSettings,
                        icon: Icon(Icons.settings_outlined, color: accent),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: cardDecoration,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SectionCard(
                        title: '历史浏览',
                        subtitle: 'History Browse',
                        icon: Icons.assignment_outlined,
                        primaryTile: true,
                        onTap: () => _open(
                          CanteenBrowseHistoryPage(
                            service: widget.service ?? canteenService,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _SectionCard(
                              title: '我的喜欢',
                              subtitle: 'My Favorites',
                              icon: Icons.favorite_border,
                              onTap: () => _open(
                                CanteenFavoritesPage(
                                  service: widget.service ?? canteenService,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _SectionCard(
                              title: '意见反馈',
                              subtitle: 'Feedback',
                              icon: Icons.edit_outlined,
                              onTap: () => _open(const CanteenFeedbackPage()),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: cardDecoration,
                  clipBehavior: Clip.antiAlias,
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      children: [
                        ListTile(
                          leading:
                              Icon(Icons.rate_review_outlined, color: accent),
                          title: Text('我的评价', style: TextStyle(color: text)),
                          trailing:
                              Icon(Icons.chevron_right, color: secondary),
                          onTap: () => _open(
                            CanteenMyReviewsPage(
                              service: widget.service ?? canteenService,
                            ),
                          ),
                        ),
                        Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: secondary.withValues(alpha: .16),
                        ),
                        ListTile(
                          leading: Icon(Icons.stars_outlined, color: accent),
                          title: Text('我的许愿', style: TextStyle(color: text)),
                          trailing:
                              Icon(Icons.chevron_right, color: secondary),
                          onTap: () => _open(
                            CanteenMyWishesPage(
                              service: widget.service ?? canteenService,
                            ),
                          ),
                        ),
                        Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: secondary.withValues(alpha: .16),
                        ),
                        ListTile(
                          leading: Icon(Icons.add_photo_alternate_outlined,
                              color: accent),
                          title: Text('我的图片投稿', style: TextStyle(color: text)),
                          trailing:
                              Icon(Icons.chevron_right, color: secondary),
                          onTap: () => _open(
                            CanteenMyImageSubmissionsPage(
                              service: widget.service ?? canteenService,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      ),
    );
  }
}

bool wpyIsDark(WpyTheme theme) => theme.brightness == Brightness.dark;

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.primaryTile = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool primaryTile;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final surface = theme.get(WpyColorKey.primaryBackgroundColor);
    final dark = wpyIsDark(theme);
    final start = Color.alphaBlend(
      accent.withValues(alpha: primaryTile ? (dark ? .72 : .68) : (dark ? .46 : .44)),
      surface,
    );
    final end = Color.alphaBlend(
      accent.withValues(alpha: primaryTile ? (dark ? .56 : .52) : (dark ? .34 : .32)),
      surface,
    );
    final fg = start.computeLuminance() > 0.58 ? Colors.black87 : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [start, end],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: fg, size: 26),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: TextStyle(
                    color: fg,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: fg.withValues(alpha: .88),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
