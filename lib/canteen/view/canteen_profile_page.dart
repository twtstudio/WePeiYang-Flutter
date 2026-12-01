import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/auth/auth_router.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';

import '../network/canteen_content_actions.dart';
import '../network/canteen_service.dart';
import 'canteen_content_controls.dart';
import 'canteen_favorites_page.dart';
import 'canteen_feedback_page.dart';
import 'canteen_live_catalog.dart';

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
      if (sync) _notify('食堂资料已同步');
    } catch (error) {
      if (mounted && sync) _notify(canteenContentError(error, '同步资料'));
    } finally {
      if (mounted && sync) setState(() => _syncing = false);
    }
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _open(Widget page) async {
    final tab = await Navigator.of(context).push<int>(
      PaneRoute<int>(builder: (_) => page),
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
    final accent = theme.get(WpyColorKey.linkBlue);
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

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .62],
          colors: [accent.withValues(alpha: .26), background],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: background,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 50,
                          child: showAvatar
                              ? ClipOval(
                                  child: WpyPic(
                                    avatar.toString(),
                                    width: 50,
                                    height: 50,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : CircleAvatar(
                                  backgroundColor:
                                      accent.withValues(alpha: .15),
                                  foregroundColor: accent,
                                  child: const Icon(Icons.person),
                                ),
                        ),
                        const SizedBox(width: 12),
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
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (studentId.isNotEmpty)
                                Text(studentId,
                                    style: TextStyle(color: secondary)),
                            ],
                          ),
                        ),
                        if (CommonPreferences.isLogin.value)
                          IconButton(
                            tooltip: '同步食堂资料',
                            onPressed: _syncing
                                ? null
                                : () => _loadAccount(sync: true),
                            icon: _syncing
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : Icon(Icons.sync, color: accent),
                          ),
                        IconButton(
                          tooltip: '微北洋设置',
                          onPressed: _openSettings,
                          icon: Icon(Icons.settings_outlined, color: accent),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _SectionCard(
                  title: '历史浏览',
                  icon: Icons.history,
                  onTap: () => _open(
                    CanteenBrowseHistoryPage(
                      service: widget.service ?? canteenService,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SectionCard(
                        title: '我的喜欢',
                        icon: Icons.favorite_border,
                        onTap: () => _open(
                          CanteenFavoritesPage(
                            service: widget.service ?? canteenService,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SectionCard(
                        title: '意见反馈',
                        icon: Icons.edit_note,
                        onTap: () => _open(const CanteenFeedbackPage()),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final accent = theme.get(WpyColorKey.linkBlue);
    final text = theme.get(WpyColorKey.basicTextColor);
    return Card(
      color: Color.alphaBlend(
        accent.withValues(alpha: .15),
        theme.get(WpyColorKey.primaryBackgroundColor),
      ),
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accent),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(color: text, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
