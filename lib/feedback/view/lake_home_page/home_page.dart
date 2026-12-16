import 'dart:io';
import 'dart:math';

import 'package:extended_tabs/extended_tabs.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/tapping/tapGroup.dart';
import 'package:we_pei_yang_flutter/commons/token/lake_token_manager.dart';
import 'package:we_pei_yang_flutter/commons/util/text_util.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/commons/widgets/colored_icon.dart';
import 'package:we_pei_yang_flutter/commons/widgets/ios_window_viewport.dart';
import 'package:we_pei_yang_flutter/feedback/feedback_router.dart';
import 'package:we_pei_yang_flutter/feedback/model/feedback_notifier.dart';
import 'package:we_pei_yang_flutter/feedback/network/feedback_service.dart';
import 'package:we_pei_yang_flutter/feedback/network/post.dart';
import 'package:we_pei_yang_flutter/feedback/view/components/widget/tab.dart';
import 'package:we_pei_yang_flutter/feedback/view/lake_home_page/lake_notifier.dart';
import 'package:we_pei_yang_flutter/feedback/view/lake_home_page/normal_sub_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/new_post_page.dart';
import 'package:we_pei_yang_flutter/feedback/view/search_result_page.dart';
import 'package:we_pei_yang_flutter/message/feedback_message_page.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/w_button.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';
import 'package:we_pei_yang_flutter/home/view/web_views/festival_page.dart';
import 'package:we_pei_yang_flutter/message/model/message_provider.dart';

import 'package:badges/badges.dart' as badges;

class FeedbackHomePage extends StatefulWidget {
  FeedbackHomePage({Key? key}) : super(key: key);

  @override
  FeedbackHomePageState createState() => FeedbackHomePageState();
}

class FeedbackHomePageState extends State<FeedbackHomePage>
    with AutomaticKeepAliveClientMixin, TickerProviderStateMixin {

  final _fbKey = new GlobalKey<FbTagsWrapState>();

  bool _schoolAffairsExpanded=false;

  bool initializeRefresh = false;

  bool showFBDropdown = false;

  // double get _safeTop => MediaQuery.of(context).padding.top;

  /// 被底部导航栏遮住的高度：手机布局有悬浮的底部导航栏；
  /// 宽屏使用侧边导航栏，底部没有遮挡
  Rect? get _glassBar => IosWindowControls.maybeOf(context)?.tabBarBounds(
      MediaQuery.of(context), CommonPreferences.showXiaotianTab.value ? 4 : 3);

  double get _bottomBarInset =>
      _glassBar != null || Platform.isWindows || context.windowClass != WindowClass.compact
          ? 0
          : 52.h;
  /// 42.h
  static double get searchBarHeight => 42.h;

  /// 46.h
  double get tabBarHeight => 46.h;

  late final FbDepartmentsProvider _departmentsProvider;
  late Future<void> _tabListFuture;

  initPage() {
    _departmentsProvider.initDepartments();
    context.read<FbHotTagsProvider>().initRecTag(failure: (e) {
      ToastProvider.error(e.error.toString());
    });
    context.read<FbHotTagsProvider>().initHotTags();
    FeedbackService.getUserInfo(
        onSuccess: () {},
        onFailure: (e) {
          ToastProvider.error(e.error.toString());
        });
  }

  @override
  void initState() {
    super.initState();
    LakeUtil.tabListRevision.addListener(_onTabListChanged);
    _departmentsProvider =
        Provider.of<FbDepartmentsProvider>(context, listen: false);
    _tabListFuture = LakeUtil.initTabList();
    LakeUtil.getClipboardWeKoContents(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      initPage();
    });
  }

  @override
  bool get wantKeepAlive => true;

  LakePageController? _currentPageController() {
    if (tabController == null || LakeUtil.tabList.isEmpty) return null;

    final currentIndex =
        tabController!.index.clamp(0, LakeUtil.tabList.length - 1).toInt();
    LakeUtil.currentTab.value = currentIndex;

    final currentTabId = LakeUtil.tabList[currentIndex].id;
    return LakeUtil.lakePageControllers[currentTabId];
  }

  void listToTop({bool retryAfterFrame = true}) {
    // 当前 tab 由 TabController.index 唯一决定，对应的控制器已在子页 initState
    // 无条件挂上，这里直接取即可。
    final pageController = _currentPageController();
    final scrollController = pageController?.scrollController;
    final refreshController = pageController?.refreshController;

    if (scrollController == null ||
        refreshController == null ||
        !scrollController.hasClients) {
      // 极少数情况：当前 tab 刚切过来还没 build 完，下一帧再试一次
      if (retryAfterFrame && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) listToTop(retryAfterFrame: false);
        });
      }
      return;
    }

    void triggerRefresh() {
      // 动画结束后才触发刷新；中途页面被切走/卸载就放弃，避免对已失活的
      // ScrollController 继续操作导致崩溃
      if (!mounted || !scrollController.hasClients) return;
      if (refreshController.isRefresh) return;
      refreshController.requestRefresh(
        duration: Duration(milliseconds: 350),
        curve: Curves.easeOutCirc,
      );
    }

    // 距离太大先瞬移一段，避免动画太夸张
    if (scrollController.offset > 1500) {
      scrollController.jumpTo(1500.toDouble());
    }

    if (scrollController.offset > 0) {
      scrollController
          .animateTo(
            0.toDouble(),
            duration: Duration(milliseconds: 300),
            curve: Curves.easeOutCirc,
          )
          .whenComplete(triggerRefresh);
    } else {
      triggerRefresh();
    }
  }

  TabController? tabController;

  @override
  void dispose() {
    LakeUtil.tabListRevision.removeListener(_onTabListChanged);
    tabController?.dispose();
    super.dispose();
  }

  void _onTabListChanged() {
    if (!mounted || LakeUtil.tabList.isEmpty) return;

    final oldController = tabController;
    final selectedTabId = LakeUtil.tabIdToRestore;

    if (oldController == null) {
      setState(() {});
      return;
    }

    var newIndex = selectedTabId == null
        ? 0
        : LakeUtil.tabList.indexWhere((tab) => tab.id == selectedTabId);
    if (newIndex < 0) newIndex = 0;
    oldController.removeListener(_onTabChange);
    setState(() {
      tabController = _createTabController(
        LakeUtil.tabList.length,
        initialIndex: newIndex,
      );
      LakeUtil.currentTab.value = newIndex;
    });
    oldController.dispose();
  }

  void _onTabChange() {
    LakeUtil.currentTab.value = tabController!.index;
    // if (tabController != null && LakeUtil.tabList.isNotEmpty) {
    //   final currentTabIndex = tabController!.index;
    //   final isSchoolAffairsTab =
    //       LakeUtil.tabList[currentTabIndex].name == '校务专区';
    //
    //   if (!isSchoolAffairsTab) {
    //     fbKey.currentState?.hide();
    //   }
    // }
  }

  TabController _createTabController(int length, {int? initialIndex}) {
    return TabController(
      length: length,
      vsync: this,
      initialIndex: min(max(0, length - 1),initialIndex ?? LakeUtil.currentTab.value,
      ),
      )..addListener(() {
       _onTabChange();
   });
  }

  void _initializeTabController(int length) {
    tabController = _createTabController(length);
  }

  Widget _buildSearchBar() {
    return WButton(
      onPressed: () => Navigator.pushNamed(context, FeedbackRouter.search),
      child: Container(
        height: searchBarHeight - 8.h,
        margin: EdgeInsets.fromLTRB(15.h, 8.h, 10.h, 0),
        decoration: BoxDecoration(
            color:
                WpyTheme.of(context).get(WpyColorKey.secondaryBackgroundColor),
            borderRadius: BorderRadius.all(Radius.circular(15.h))),
        child: Row(children: [
          SizedBox(width: 14.h),
          Icon(
            Icons.search,
            size: 19,
            color: WpyTheme.of(context).get(WpyColorKey.infoTextColor),
          ),
          SizedBox(width: 12.h),
          // 推荐词按搜索框剩余宽度自适应省略
          Expanded(
            child: Consumer<FbHotTagsProvider>(
              builder: (_, data, __) => Row(children: [
                    Flexible(
                      child: Text(
                        data.recTag == null ? '搜索发现' : '#${data.recTag?.name}#',
                        overflow: TextOverflow.ellipsis,
                        style: TextUtil.base
                            .infoText(context)
                            .NotoSansSC
                            .w400
                            .sp(15),
                      ),
                    ),
                    //搜索栏文字
                    if (data.recTag != null) ...[
                      SizedBox(width: 10),
                      Text(
                        '为你推荐',
                        overflow: TextOverflow.ellipsis,
                        style: TextUtil.base
                            .infoText(context)
                            .NotoSansSC
                            .w400
                            .sp(15),
                      ),
                    ],
                  ]),
            ),
          ),
          SizedBox(width: 14.h),
        ]),
      ),
    );
  }

  Widget _buildReloadPage() {
    return HomeErrorContainer(
      onRetry: () => setState(() {
        _tabListFuture = LakeUtil.initTabList();
      }),
      errorText: "完全没有网络，论坛加载失败",
    );
  }

  Widget _buildLoadingPage() {
    final base = WpyTheme.of(context).get(WpyColorKey.infoTextColor);
    final highlight =
        WpyTheme.of(context).get(WpyColorKey.secondaryInfoTextColor);
    return Stack(
      children: [
        Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top),
            Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: _buildSearchBar()),
                    _buildMessageButton()
                  ],
                ),
                SizedBox(height: 16),
                SizedBox(
                  height: tabBarHeight - 14,
                  width: double.infinity,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(width: 16),
                      Expanded(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          physics: NeverScrollableScrollPhysics(),
                          children: [
                            for (int i = 0; i < 7; i++)
                              Shimmer.fromColors(
                                child: Container(
                                  width: 50,
                                  margin: EdgeInsets.only(right: 16),
                                  decoration: BoxDecoration(
                                    color: Colors.black12,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                baseColor: base,
                                highlightColor: highlight,
                              ),
                          ],
                        ),
                      ),
                      SizedBox(width: 4)
                    ],
                  ),
                )
              ],
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.only(
              // 因为上面的空要藏住搜索框
              top: max(MediaQuery.of(context).padding.top + searchBarHeight,
                  searchBarHeight + tabBarHeight),
              bottom: _bottomBarInset),
          child: RefreshSkeleton(),
        ),
      ],
    );
  }

  Widget _buildForumView(List<WPYTab> tabs) {
    return ExtendedTabBarView(
      cacheExtent: 0,
      controller: tabController!,
      children: List<Widget>.generate(
        tabs.length,
        (i) => NSubPage(
          key: PageStorageKey('lake-tab-${tabs[i].id}'),
          index: tabs[i].id,
        ),
      ),
    );
  }

  Widget _buildTabBar(List<WPYTab> tabList) {
    return Expanded(
      child: TabBar(
        dividerHeight: 0,
        indicatorPadding: EdgeInsets.only(bottom: 2.h),
        labelPadding: EdgeInsets.only(bottom: 3.h),
        isScrollable: true,
        tabAlignment: TabAlignment.center,
        physics: BouncingScrollPhysics(),
        controller: tabController!,
        labelColor: WpyTheme.of(context).get(WpyColorKey.primaryActionColor),
        labelStyle: TextUtil.base.w400.NotoSansSC.sp(18),
        unselectedLabelColor:
            WpyTheme.of(context).get(WpyColorKey.labelTextColor),
        unselectedLabelStyle: TextUtil.base.w400.NotoSansSC.sp(18),
        indicator: CustomIndicator(
          borderSide: BorderSide(
            color: WpyTheme.of(context).get(WpyColorKey.primaryActionColor),
            width: 2.h,
          ),
        ),
        onTap: (index) {
          // final tabName = tabList[index].name;
          //
          // if (tabName == '校务专区') {
          //   fbKey.currentState?.tap();
          // } else {
          //   fbKey.currentState?.hide();
          // }
        },
        tabs: List.generate(tabList.length, (index) {
          final isSchoolAffairs = tabList[index].name == '校务专区';
          final isSelected = index == tabController!.index;

          return DaTab(
            selected: isSelected,
            text: tabList[index].shortname,
            withDropDownButton: isSchoolAffairs,
            dropdownOpen: _schoolAffairsExpanded,
            onTap: isSchoolAffairs ? () => _fbKey.currentState?.tap() : null,
          );
        }),
      ),
    );
  }

  Widget _buildMessageButton() {
    return Builder(builder: (context) {
      List<MessageType> types = MessageType.values;
      int count = 0;
      for (var type in types) {
        count += context
            .select((MessageProvider messageProvider) =>
                messageProvider.getMessageCount(type: type))
            .toInt();
      }

      final MailIcon = Icon(
        Icons.mail_outline,
        color: WpyTheme.of(context).get(WpyColorKey.infoTextColor),
        size: 25.r,
      );
      return WButton(
        onPressed: () {
          Navigator.pushNamed(context, FeedbackRouter.mailbox);
        },
        // 右侧留出与搜索框左侧相同的边距，未读角标画在图标右上角外侧，不能贴边
        child: Container(
          margin: EdgeInsets.only(top: 8.h, right: 15.w),
          child: count == 0
              ? MailIcon
              : badges.Badge(
                  child: MailIcon,
                  //考古, 红点实现方法!!
                  badgeContent: Text(
                    count.toString(),
                    style: TextUtil.base.reverse(context).sp(8),
                  )),
        ),
      );
    });
  }

  /*
  *
  * 具体的流程是： 首先打开， 加载Tab（使用FutureBuilder）
  * Tab没加载完成之前，显示全屏的Loading
  * 加载完成之后，初始化TabController
  * 构建TabBar SearchBar 和 ForumView (主要的帖子显示区域)
  * */
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final window = MediaQuery.of(context);
    final content = IosWindowControls.contentOf(context, window);
    final bar = _glassBar;
    final theme = WpyTheme.of(context);
    final surface = theme.get(WpyColorKey.primaryBackgroundColor);
    final header = bar == null ? surface : Color.alphaBlend(
        theme.get(WpyColorKey.primaryActionColor).withValues(alpha: .07), surface);
    final action = bar == null ? null : Rect.fromLTWH(bar.center.dx - 24, bar.top - 60, 48, 48);
    final useSideAction = action != null && action.top >= window.padding.top + 8 &&
        !window.displayFeatures.any((f) => f.bounds.inflate(8).overlaps(action));
    // 使用stack 为了让上面的搜索框可以根据下滑来决定是否展开
    // 这样看起来比较Q弹
    return Scaffold(
      backgroundColor:
          WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor),
      body: AnimatedSwitcher(
        // 给状态切换增加动画
        duration: Duration(milliseconds: 200),
        child: FutureBuilder(
            future: _tabListFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return IosWindowContent(child: _buildReloadPage());
              }
              if (snapshot.connectionState != ConnectionState.done) {
                return IosWindowContent(child: _buildLoadingPage());
              }
              // 第一次打开页面，且加载成功, 初始化tabController
              if (tabController == null) {
                _initializeTabController(LakeUtil.tabList.length);
              }
              return Stack(
                children: [
                  // 主要的ListView, 帖子渲染在这个里面
                  Padding(
                    padding: EdgeInsets.only(
                        // 因为上面的空要藏住搜索框
                        top: max(
                            MediaQuery.of(context).padding.top +
                                searchBarHeight,
                            searchBarHeight + tabBarHeight),
                        bottom: _bottomBarInset),
                    child: IosWindowContent(child: _buildForumView(LakeUtil.tabList)),
                  ),

                  // TabBar & SearchBar，根据是否展开搜索框决定顶部Padding
                  ValueListenableBuilder(
                    valueListenable: LakeUtil.showSearch,
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: _buildSearchBar()),
                            _buildMessageButton()
                          ],
                        ),
                        SizedBox(
                          height: tabBarHeight,
                          width: double.infinity,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              SizedBox(width: 4),
                              _buildTabBar(LakeUtil.tabList),
                              SizedBox(width: 4)
                            ],
                          ),
                        )
                      ],
                    ),
                    builder: (context, showSearch, child) {
                      return AnimatedContainer(
                          height: searchBarHeight + tabBarHeight,
                          margin: EdgeInsets.only(
                            top: () {
                              final topPadding =
                                  MediaQuery.of(context).padding.top;

                              if (showSearch) {
                                // If `barExtended` is true
                                if (topPadding < searchBarHeight) {
                                  return searchBarHeight;
                                } else {
                                  return topPadding;
                                }
                              } else {
                                if (topPadding < searchBarHeight) {
                                  return 0;
                                } else {
                                  return topPadding - searchBarHeight;
                                }
                              }
                            }()
                                .toDouble(),
                          ),
                          color: header,
                          duration: Duration(milliseconds: 500),
                          curve: Curves.easeOutCirc,
                          child: IosWindowContent(child: child!));
                    },
                  ),
                  // 用来遮挡隐藏上去的搜索框
                  Container(
                      color: header,
                      height:
                          MediaQuery.of(context).padding.top < searchBarHeight
                              ? searchBarHeight
                              : MediaQuery.of(context).padding.top),
                  ValueListenableBuilder<bool>(
                    valueListenable: LakeUtil.showSearch,
                    builder: (context, showSearch, _) {
                      final topPadding = MediaQuery.of(context).padding.top;
                      final totalHeaderHeight = searchBarHeight + tabBarHeight;

                      double headerMarginTop;
                      if (topPadding < searchBarHeight) {
                        headerMarginTop = showSearch ? searchBarHeight : 0;
                      } else {
                        headerMarginTop = showSearch
                            ? topPadding
                            : topPadding - searchBarHeight;
                      }

                      final calculatedTop = headerMarginTop + totalHeaderHeight;

                      return Positioned(
                        top: calculatedTop,
                        left: 0,
                        right: 0,
                        child: IosWindowContent(child: FbTagsWrap(
                          key: _fbKey,
                          maxHeight: MediaQuery.of(context).size.height -
                              calculatedTop -
                              _bottomBarInset -
                              MediaQuery.of(context).padding.bottom,
                          onExpandedChanged: (value){
                            setState(() {
                              _schoolAffairsExpanded=value;
                            });
                          })),
                      );
                    },
                  ),

                  // 发帖按钮 addPost
                  Positioned(
                    top: useSideAction ? action.top : null,
                    left: useSideAction ? action.left : null,
                    bottom: useSideAction ? null : (IosWindowControls.isDuoOf(context)
                        ? window.padding.bottom + _bottomBarInset + 20.h
                        : ScreenUtil().bottomBarHeight + _bottomBarInset + 38.h),
                    right: useSideAction ? null : window.size.width - content.right + 20.w,
                    child: Hero(
                      tag: "addNewPost",
                      child: InkWell(
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          child: useSideAction
                              ? Tooltip(message: '发布帖子', child: CircleAvatar(
                                  radius: 24, backgroundColor: theme.get(WpyColorKey.primaryActionColor),
                                  child: Icon(Icons.add_rounded, size: 28,
                                      color: theme.get(WpyColorKey.brightTextColor))))
                              : ColoredIcon('assets/images/add_post.png', width: 72.r,
                                  color: theme.primary),
                          onTap: () {
                            initializeRefresh = true;
                            // TODO: 简化这里， 这里太丑陋了
                            context
                                    .read<NewPostProvider>()
                                    .postTypeNotifier
                                    .value =
                                LakeUtil.tabList[tabController!.index].id;
                            Navigator.pushNamed(context, FeedbackRouter.newPost,
                                arguments: NewPostArgs(false, '', 0, ''));
                          }),
                    ),
                  ),

                  // 似乎是活动悬浮球
                  Positioned.fill(child: IosWindowContent(child: Stack(children: [BannerWidget()]))),
                ],
              );
            }),
      ),
    );
  }
}

class BannerWidget extends StatelessWidget {
  const BannerWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<FestivalProvider>(
        builder: (BuildContext context, fp, Widget? child) {
      if (fp.popUpIndex() != -1) {
        int index = fp.popUpIndex();
        final url = fp.festivalList[index].url;
        final picUrl = fp.festivalList[index].image;
        return Positioned(
          bottom: ScreenUtil().bottomBarHeight + 180.h,
          right: 20.w + 6.r,
          child: Material(
            elevation: 5,
            borderRadius: BorderRadius.all(Radius.circular(100.r)),
            child: InkWell(
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                child: Container(
                  height: 60.r,
                  width: 60.r,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(100.r)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(100.r)),
                    child: WpyPic(
                      picUrl,
                      width: 60.r,
                      height: 60.r,
                      fit: BoxFit.cover,
                      withHolder: true,
                    ),
                  ),
                ),
                onTap: () async {
                  if (!url.isEmpty) {
                    if (url.startsWith('browser:')) {
                      final launchUrl = url
                          .replaceAll('browser:', '')
                          .replaceAll(
                              '<token>', '${CommonPreferences.token.value}')
                          .replaceAll('<laketoken>',
                              '${await LakeTokenManager().refreshToken()}');
                      if (await canLaunchUrlString(launchUrl)) {
                        launchUrlString(launchUrl,
                            mode: LaunchMode.externalApplication);
                      } else {
                        ToastProvider.error('好像无法打开活动呢，请联系天外天工作室');
                      }
                    } else
                      Navigator.pushNamed(context, FeedbackRouter.haitang,
                          arguments: FestivalArgs(
                              url,
                              context
                                  .read<FestivalProvider>()
                                  .festivalList[index]
                                  .title));
                  }
                }),
          ),
        );
      } else
        return SizedBox();
    });
  }
}

class FbTagsWrap extends StatefulWidget {
  final ValueChanged<bool> onExpandedChanged;
  final double maxHeight;
  const FbTagsWrap({Key? key, required this.maxHeight, required this.onExpandedChanged}) : super(key: key);
  @override
  FbTagsWrapState createState() => FbTagsWrapState();
}

class FbTagsWrapState extends State<FbTagsWrap>
    with SingleTickerProviderStateMixin {
  bool _tagsContainerCanAnimate = true;
  bool _tagsContainerBackgroundIsShow = false;
  bool _tagsWrapIsShow = false;
  double _tagsContainerBackgroundOpacity = 0;

  _offstageTheBackground() {
    _tagsContainerCanAnimate = true;
    if (_tagsContainerBackgroundOpacity < 1) {
      _tagsContainerBackgroundIsShow = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    var tagsWrap = Consumer<FbDepartmentsProvider>(
      builder: (_, provider, __) {
        // 左右与搜索框对齐，标签横纵间距一致
        return Padding(
          padding: EdgeInsets.fromLTRB(15.w, 4.h, 15.w, 12.h),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(provider.departmentList.length, (index) {
              return InkResponse(
                radius: 30,
                highlightColor: Colors.transparent,
                child: Chip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor:
                      WpyTheme.of(context).get(WpyColorKey.tagLabelColor),
                  label: Text(provider.departmentList[index].name,
                      style: TextUtil.base.normal
                          .label(context)
                          .NotoSansSC
                          .sp(13)),
                ),
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    FeedbackRouter.searchResult,
                    arguments: SearchResultPageArgs(
                        '',
                        '',
                        provider.departmentList[index].id.toString(),
                        '#${provider.departmentList[index].name}',
                        1,
                        0),
                  );
                },
              );
            }),
          ),
        );
      },
    );
    var _departmentSelectionContainer = Container(
      width: double.infinity,
      decoration: BoxDecoration(
          color: WpyTheme.of(context).get(WpyColorKey.secondaryBackgroundColor),
          borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(22.h),
              bottomRight: Radius.circular(22.h))),
      child: AnimatedSize(
        curve: Curves.easeOutCirc,
        duration: Duration(milliseconds: 400),
        child: Offstage(offstage: !_tagsWrapIsShow, child: tagsWrap),
      ),
    );
    return TapRegion(
      groupId: TapGroup.SCHOOL_AFFAIR_EXPANSION,
      onTapOutside: (PointerDownEvent evt){
        hide();
      },
      child:Stack(
        children: [
          Offstage(
              offstage: !_tagsContainerBackgroundIsShow,
              child: AnimatedOpacity(
                opacity: _tagsContainerBackgroundOpacity,
                duration: Duration(milliseconds: 500),
                onEnd: _offstageTheBackground,
                child: Container(
                  color: WpyTheme.of(context)
                      .get(WpyColorKey.reverseBackgroundColor)
                      .withValues(alpha: 0.45),
                ),
              )),
          Offstage(
            offstage: !_tagsContainerBackgroundIsShow,
            child: _departmentSelectionContainer,
          ),
        ],
      )
    );
  }

  void tap() {
    if (_tagsContainerCanAnimate) _tagsContainerCanAnimate = false;
    if (_tagsWrapIsShow == false)
      setState(() {
        _tagsWrapIsShow = true;
        _tagsContainerBackgroundIsShow = true;
        _tagsContainerBackgroundOpacity = 1.0;
        widget.onExpandedChanged(_tagsWrapIsShow);
      });
    else
      setState(() {
        _tagsContainerBackgroundOpacity = 0;
        _tagsWrapIsShow = false;
        widget.onExpandedChanged(_tagsWrapIsShow);
      });
  }

  void hide() {
    if (_tagsWrapIsShow == true) {
      if (_tagsContainerCanAnimate) _tagsContainerCanAnimate = false;
      setState(() {
        _tagsContainerBackgroundOpacity = 0;
        _tagsWrapIsShow = false;
        widget.onExpandedChanged(_tagsWrapIsShow);
      });
    }
  }
}
