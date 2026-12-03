import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show SystemNavigator, SystemUiOverlayStyle;
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/auth/network/auth_service.dart';
import 'package:we_pei_yang_flutter/commons/channel/push/push_manager.dart';
import 'package:we_pei_yang_flutter/commons/channel/statistics/umeng_statistics.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/util/mock_data.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/commons/util/text_util.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:we_pei_yang_flutter/commons/widgets/ios_window_viewport.dart';
import 'package:we_pei_yang_flutter/feedback/view/lake_home_page/home_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/lake_home_page/lake_notifier.dart';
import 'package:we_pei_yang_flutter/feedback/view/profile_page.dart';
import 'package:we_pei_yang_flutter/home/view/wpy_page.dart';
import 'package:we_pei_yang_flutter/main.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_provider.dart';
import 'package:we_pei_yang_flutter/xiaotian/view/page/xiaotian_page.dart';

import '../../auth/view/user/account_upgrade_dialog.dart';
import '../../commons/themes/wpy_theme.dart';
import '../../commons/widgets/colored_icon.dart';

import 'ios_glass_tab_bar.dart';

class HomePage extends StatefulWidget {
  final int? page;

  HomePage(this.page);

  @override
  _HomePageState createState() => _HomePageState();
}

enum _HomeTabId { home, feedback, ai, profile }

class _HomeTabItem {
  const _HomeTabItem({
    required this.id,
    required this.label,
    required this.page,
    required this.activeIcon,
    required this.inactiveIcon,
    required this.iconWidth,
  });

  final _HomeTabId id;
  final String label;
  final Widget page;
  final String activeIcon;
  final String inactiveIcon;
  final double iconWidth;
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  /// bottomNavigationBar对应的分页
  late List<_HomeTabItem> _tabs;
  int _currentIndex = 0;
  DateTime? _lastPressedAt;
  late TabController _tabController;
  bool _isDuo = false;
  final feedbackKey = GlobalKey<FeedbackHomePageState>();

  /// 底部导航栏 ↔ 侧边导航栏切换时保留各个分页的状态
  final _bodyKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tabs = _buildTabs();
    _currentIndex = _indexForLegacyPage(widget.page);
    _tabController = _createTabController(_currentIndex);
    CommonPreferences.showXiaotianTabNotifier
        .addListener(_handleXiaotianTabVisibilityChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      context.read<PushManager>().initGeTuiSdk();

      final manager = context.read<PushManager>();
      final cid = (await manager.getCid()) ?? '';
      final now = DateTime.now();
      final lastTime = DateTime.tryParse(CommonPreferences.pushTime.value) ??
          now.subtract(Duration(days: 3));
      if (cid != CommonPreferences.pushCid.value ||
          CommonPreferences.userNumber.value !=
              CommonPreferences.pushUser.value ||
          now.difference(lastTime).inDays >= 3) {
        AuthService.updateCid(cid, onResult: (_) {
          debugPrint('cid $cid 更新成功');
          CommonPreferences.pushCid.value = cid;
          CommonPreferences.pushUser.value = CommonPreferences.userNumber.value;
          CommonPreferences.pushTime.value =
              DateFormat('yyyy-MM-dd').format(now);
        }, onFailure: (_) {
          debugPrint('cid $cid 更新失败');
        });
      }

      // 检查当前是否有未处理的事件
      checkEventList(context);
      // 友盟统计账号信息
      UmengCommonSdk.onProfileSignIn(CommonPreferences.account.value);
      // 刷新自习室数据
      context.read<CampusProvider>().init();
    });
    if (widget.page != null) _tabController.animateTo(_currentIndex);
    // 调试：--dart-define=MOCK_DATA=true 时填充模拟数据（等真实数据加载完再覆盖）
    if (kMockData) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) injectMockData(context);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (CommonPreferences.accountUpgrade.value.isNotEmpty) {
        showDialog(
          context: context,
          barrierDismissible: true,
          builder: (_) => AccountUpgradeDialog(),
        );
      }
    });
  }

  List<_HomeTabItem> _buildTabs() {
    return [
      _HomeTabItem(
        id: _HomeTabId.home,
        label: '首页',
        page: WPYPage(),
        activeIcon: 'assets/images/home.png',
        inactiveIcon: 'assets/images/home_grey.png',
        iconWidth: 24,
      ),
      _HomeTabItem(
        id: _HomeTabId.feedback,
        label: '湖底',
        page: FeedbackHomePage(key: feedbackKey),
        activeIcon: 'assets/images/lake.png',
        inactiveIcon: 'assets/images/lake_grey.png',
        iconWidth: 29,
      ),
      if (CommonPreferences.showXiaotianTab.value)
        _HomeTabItem(
          id: _HomeTabId.ai,
          label: 'AI',
          page: AiPage(),
          activeIcon: 'assets/images/ai.png',
          inactiveIcon: 'assets/images/ai_grey.png',
          iconWidth: 24,
        ),
      _HomeTabItem(
        id: _HomeTabId.profile,
        label: '我的',
        page: ProfilePage(),
        activeIcon: 'assets/images/my.png',
        inactiveIcon: 'assets/images/my_grey.png',
        iconWidth: 24,
      ),
    ];
  }

  TabController _createTabController(int initialIndex) {
    late final TabController controller;
    controller = TabController(
      length: _tabs.length,
      animationDuration: _isDuo ? Duration.zero : kTabScrollDuration,
      vsync: this,
      initialIndex: initialIndex.clamp(0, _tabs.length - 1),
    )..addListener(() {
        if (controller.index != controller.previousIndex && mounted) {
          setState(() {
            _currentIndex = controller.index;
          });
        }
      });
    return controller;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isDuo = IosWindowControls.isDuoOf(context);
    if (isDuo == _isDuo) return;
    _isDuo = isDuo;
    final previous = _tabController;
    _tabController = _createTabController(_currentIndex);
    previous.dispose();
  }

  int _indexForLegacyPage(int? page) {
    final id = switch (page) {
      1 => _HomeTabId.feedback,
      2 => _HomeTabId.ai,
      3 => _HomeTabId.profile,
      _ => _HomeTabId.home,
    };
    return _indexForTabId(id);
  }

  int _indexForTabId(_HomeTabId id) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    return index == -1 ? 0 : index;
  }

  void _handleXiaotianTabVisibilityChanged() {
    final currentTab = _tabs[_currentIndex.clamp(0, _tabs.length - 1)].id;
    final oldController = _tabController;

    setState(() {
      _tabs = _buildTabs();
      _currentIndex = _indexForTabId(currentTab);
      _tabController = _createTabController(_currentIndex);
    });

    oldController.dispose();
  }

  @override
  void dispose() {
    CommonPreferences.showXiaotianTabNotifier
        .removeListener(_handleXiaotianTabVisibilityChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentTabId = _tabs[_currentIndex.clamp(0, _tabs.length - 1)].id;
    final data = MediaQuery.of(context);
    final controls = IosWindowControls.maybeOf(context);
    final pill = controls?.tabBarBounds(data, _tabs.length);
    final theme = WpyTheme.of(context);
    return Stack(fit: StackFit.expand, children: [
      IosWindowContent(
        enabled: pill == null,
        child: Builder(
            builder: (context) =>
                _buildPage(context, currentTabId, pill != null)),
      ),
      if (pill != null) ...[
        Positioned.fill(
            child:
                IosSideWash(color: theme.get(WpyColorKey.primaryActionColor))),
        Positioned.fromRect(
          rect: pill,
          child: IosGlassTabBar(
            tabs: {for (final tab in _tabs) tab.id.name: tab.label},
            selected: currentTabId.name,
            tint: theme.get(WpyColorKey.primaryActionColor),
            brightness: theme.brightness,
            onSelect: (id) {
              final index = _tabs.indexWhere((tab) => tab.id.name == id);
              if (index >= 0) _onTabTap(_tabs[index], index);
            },
          ),
        ),
      ],
    ]);
  }

  Widget _buildPage(
      BuildContext context, _HomeTabId currentTabId, bool hasGlassBar) {
    var bottomNavigationBar = Container(
      decoration: BoxDecoration(
        color: WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor),
        boxShadow: [
          BoxShadow(
              color: WpyTheme.of(context).get(WpyColorKey.dislikeSecondary),
              spreadRadius: -1,
              blurRadius: 2)
        ],
        borderRadius: BorderRadius.only(
            topLeft: Radius.circular(18.0), topRight: Radius.circular(18.0)),
      ),
      child: Container(
        width: MediaQuery.of(context).size.width,
        child: SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (var i = 0; i < _tabs.length; i++)
                _buildBottomNavigationItem(_tabs[i], i),
            ],
          ),
        ),
      ),
    );

    final railDirection = Directionality.of(context);
    final useRail = !hasGlassBar && context.windowClass != WindowClass.compact;
    final body = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        // 如果是通过系统返回键触发的 pop，且已经 pop，则直接返回
        if (didPop) return;

        // 重置最后一次显示对话框的时间
        CommonPreferences.lastActivityDialogShownDate.value = "";

        // _tabController 是控制 主页/论坛/个人页面 的 TabBarView 的 TabController
        // 如果是主页，则判断是否需要退出程序
        if (_tabController.index == 0) {
          // 检查是否为首次点击或点击间隔超过1秒
          if (_lastPressedAt == null ||
              DateTime.now().difference(_lastPressedAt!) >
                  Duration(seconds: 1)) {
            // 更新最后一次点击时间
            _lastPressedAt = DateTime.now();
            ToastProvider.running('再按一次退出程序'); // 提示用户再按一次以退出程序
          } else {
            SystemNavigator.pop(); // 退出程序
          }
        } else {
          // 如果已经在第一个 Tab，重新动画到第一个 Tab
          _tabController.animateTo(0);
        }
      },
      child: TabBarView(
        controller: _tabController,
        physics: NeverScrollableScrollPhysics(), // 禁止用户手动滑动 Tab
        children: [
          for (final tab in _tabs)
            if (_isDuo && tab.id == _HomeTabId.ai)
              ColoredBox(
                  color: WpyTheme.of(context)
                      .get(WpyColorKey.primaryBackgroundColor),
                  child: IosWindowContent(child: tab.page))
            else
              tab.page,
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (() {
        if (currentTabId == _HomeTabId.feedback) {
          if (WpyTheme.of(context).brightness == Brightness.light)
            return SystemUiOverlayStyle.dark.copyWith(
                systemNavigationBarColor: WpyTheme.of(context)
                    .get(WpyColorKey.primaryBackgroundColor));
          else
            return SystemUiOverlayStyle.light.copyWith(
                systemNavigationBarColor: WpyTheme.of(context)
                    .get(WpyColorKey.primaryBackgroundColor));
        } else if (currentTabId == _HomeTabId.profile) {
          return SystemUiOverlayStyle.light.copyWith(
              systemNavigationBarColor:
                  WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor));
        } else {
          return SystemUiOverlayStyle.dark.copyWith(
              systemNavigationBarColor:
                  WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor));
        }
      })(),
      child: Scaffold(
        extendBody: true,
        // 宽屏（Material 3 medium 及以上）使用侧边导航栏
        bottomNavigationBar:
            useRail || hasGlassBar ? null : bottomNavigationBar,
        body: Row(
          textDirection: railDirection,
          children: [
            if (useRail) ...[
              _buildNavigationRail(),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: WpyTheme.of(context).get(WpyColorKey.lightBorderColor),
              ),
            ],
            Expanded(
              child: LayoutBuilder(builder: (context, constraints) {
                final data = MediaQuery.of(context);
                final width =
                    constraints.maxWidth.clamp(0.0, data.size.width).toDouble();
                final left = railDirection == TextDirection.ltr
                    ? data.size.width - width
                    : 0.0;
                final bounds = Rect.fromLTWH(left, 0, width, data.size.height);
                return MediaQuery(
                  data: ViewportSpec.paneData(data, bounds),
                  child: KeyedSubtree(key: _bodyKey, child: body),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationRail() {
    final theme = WpyTheme.of(context);
    return NavigationRail(
      selectedIndex: _currentIndex.clamp(0, _tabs.length - 1),
      backgroundColor: theme.get(WpyColorKey.primaryBackgroundColor),
      labelType: NavigationRailLabelType.all,
      scrollable: true,
      groupAlignment: -0.6,
      indicatorColor:
          theme.get(WpyColorKey.primaryActionColor).withValues(alpha: 0.12),
      selectedLabelTextStyle:
          TextUtil.base.w600.sp(12).copyWith(color: theme.primary),
      unselectedLabelTextStyle: TextUtil.base.w400
          .sp(12)
          .copyWith(color: theme.get(WpyColorKey.secondaryTextColor)),
      onDestinationSelected: (index) => _onTabTap(_tabs[index], index),
      destinations: [
        for (var i = 0; i < _tabs.length; i++)
          NavigationRailDestination(
            icon: ColoredIcon(_tabs[i].inactiveIcon,
                key: ValueKey('${_tabs[i].id}-false'),
                width: _tabs[i].iconWidth.w),
            selectedIcon: ColoredIcon(_tabs[i].activeIcon,
                key: ValueKey('${_tabs[i].id}-true'),
                width: _tabs[i].iconWidth.w,
                color: theme.primary),
            label: Text(_tabs[i].label),
          ),
      ],
    );
  }

  Widget _buildBottomNavigationItem(_HomeTabItem tab, int index) {
    final selected = _currentIndex == index;

    return SizedBox(
      height: 70.h,
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: 300),
        child: IconButton(
          key: ValueKey('${tab.id}-$selected'),
          splashRadius: 1,
          icon: ColoredIcon(
            selected ? tab.activeIcon : tab.inactiveIcon,
            width: tab.iconWidth.h,
            color: selected ? WpyTheme.of(context).primary : null,
          ),
          color: WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor),
          onPressed: () => _onTabTap(tab, index),
        ),
      ),
    );
  }

  void _onTabTap(_HomeTabItem tab, int index) {
    // 再次点击湖底：回到顶部
    if (tab.id == _HomeTabId.feedback && _currentIndex == index) {
      feedbackKey.currentState?.listToTop();
      LakeUtil.getClipboardWeKoContents(context);
      return;
    }
    _tabController.animateTo(index);
  }
}
