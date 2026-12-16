import 'package:flutter/material.dart'
    hide RefreshIndicator, RefreshIndicatorState;
import 'package:flutter_svg/svg.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';
import 'package:we_pei_yang_flutter/auth/auth_router.dart';
import 'package:we_pei_yang_flutter/auth/view/user/user_avatar_image.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/util/level_util.dart';
import 'package:we_pei_yang_flutter/commons/util/text_util.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/feedback/network/feedback_service.dart';
import 'package:we_pei_yang_flutter/feedback/network/post.dart';
import 'package:we_pei_yang_flutter/feedback/view/components/widget/refresh_header.dart';
import 'package:we_pei_yang_flutter/message/model/message_provider.dart';

import '../../commons/themes/wpy_theme.dart';
import '../../commons/widgets/w_button.dart';
import '../../commons/widgets/ios_window_viewport.dart';
import '../feedback_router.dart';
import 'components/change_nickname_dialog.dart';
import 'components/feed_card.dart';
import 'components/post_card.dart';

class ProfilePage extends StatefulWidget {
  @override
  _ProfilePageState createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Post> _postList = [];
  var _refreshController = RefreshController(initialRefresh: true);
  bool tap = false;
  int currentPage = 1;

  _getMyPosts(
      {required Function(List<Post>) onSuccess, required Function onFail}) {
    FeedbackService.getMyPosts(
        page: currentPage,
        page_size: 10,
        onResult: (list) {
          if (!mounted) return;
          setState(() {
            onSuccess.call(list);
          });
        },
        onFailure: (e) {
          ToastProvider.error(e.error.toString());
          onFail.call();
        });
  }

  //刷新
  _onRefresh() {
    FeedbackService.getUserInfo(
        onSuccess: () {},
        onFailure: (e) {
          ToastProvider.error(e.error.toString());
        });
    _postList.clear();
    currentPage = 1;
    _refreshController.resetNoData();
    _getMyPosts(onSuccess: (list) {
      _postList.addAll(list);
      _refreshController.refreshCompleted();
    }, onFail: () {
      _refreshController.refreshFailed();
    });
    setState(() {});
  }

//下拉加载
  _onLoading() {
    currentPage++;
    _getMyPosts(onSuccess: (list) {
      if (list.length == 0) {
        _refreshController.loadNoData();
        currentPage--;
      } else {
        _postList.addAll(list);
        _refreshController.loadComplete();
      }
    }, onFail: () {
      currentPage--;
      _refreshController.loadFailed();
    });
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    var postLists = (List.generate(
      _postList.length,
      (index) {
        Widget post = PostCardNormal(
          _postList[index],
        );
        return post;
      },
    ));
    final duo = IosWindowControls.isDuoOf(context);
    var postListShow;
    if (_postList.length.isZero) {
      postListShow = Container(
          height: 430,
          alignment: Alignment.center,
          child: Text("暂无冒泡", style: TextUtil.base.oldThirdAction(context)));
    } else if (duo
        ? IosWindowControls.contentOf(context, MediaQuery.of(context)).width >
            780.w
        : context.paneDesignWidth > 780) {
      // 宽屏放得下两列时按瀑布流排布，每列 390~585，由框架决定列数
      postListShow = MasonryGridView.extent(
        shrinkWrap: true,
        physics: NeverScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 12.w),
        maxCrossAxisExtent: 585.w,
        crossAxisSpacing: 12.w,
        mainAxisSpacing: 12.w,
        itemCount: postLists.length,
        // 与湖底首页一致：多列时每条帖子单独成卡片
        itemBuilder: (context, i) => FeedCard(child: postLists[i]),
      );
    } else {
      postListShow = Column(
        children: postLists,
      );
    }
    Widget body = ListView(
      padding: duo ? EdgeInsets.zero : null,
      children: [
        duo ? _profileHeader(context) : _standardHeader(context),
        AnimatedSwitcher(
          duration: Duration(milliseconds: 300),
          child: Container(
            key: ValueKey(_refreshController.isRefresh),
            color: WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor),
            child: IosWindowContent(child: postListShow),
          ),
        )
      ],
    );

    return DecoratedBox(
      decoration: duo
          ? BoxDecoration(
              color:
                  WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor))
          : BoxDecoration(
              gradient: WpyTheme.of(context)
                  .getGradient(WpyColorSetKey.backgroundGradient)),
      child: SafeArea(
        top: !duo,
        left: !duo,
        right: !duo,
        child: SmartRefresher(
          physics: BouncingScrollPhysics(),
          controller: _refreshController,
          header: RefreshHeader(context),
          footer: ClassicFooter(
            textStyle: TextStyle(
                color:
                    WpyTheme.of(context).get(WpyColorKey.secondaryTextColor)),
            idleText: '没有更多数据了:>',
            idleIcon: Icon(Icons.check,
                color:
                    WpyTheme.of(context).get(WpyColorKey.secondaryTextColor)),
          ),
          enablePullDown: true,
          onRefresh: _onRefresh,
          enablePullUp: true,
          onLoading: _onLoading,
          child: body,
        ),
      ),
    );
  }

  Widget _standardHeader(BuildContext context) {
    final current = CommonPreferences.levelPoint.value;
    final start = CommonPreferences.curLevelPoint.value;
    final next = CommonPreferences.nextLevelPoint.value;
    return Stack(
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            SizedBox(height: 4.h),
            SizedBox(
              height: 144.h - 48.75.w,
              child: Row(
                children: [
                  Spacer(),
                  WButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, AuthRouter.mailbox),
                    child: Icon(
                      Icons.email_outlined,
                      size: 28,
                      color:
                          WpyTheme.of(context).get(WpyColorKey.brightTextColor),
                    ),
                  ),
                  SizedBox(width: 15),
                  WButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, AuthRouter.setting)
                          ..then((_) => _refreshController.requestRefresh()),
                    child: Image.asset(
                      'assets/images/setting.png',
                      width: 24,
                      height: 24,
                      color:
                          WpyTheme.of(context).get(WpyColorKey.brightTextColor),
                    ),
                  ),
                  SizedBox(width: 10),
                ],
              ),
            ),
            SizedBox(
              height: 48.75.w,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(width: 135.w),
                      // 昵称按剩余宽度自适应省略
                      Flexible(
                          child: Text(CommonPreferences.lakeNickname.value,
                              textAlign: TextAlign.start,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: TextUtil.base.ProductSans
                                  .bright(context)
                                  .w700
                                  .sp(20))),
                      SizedBox(width: 10.w),
                      LevelUtil(
                        big: true,
                        style: TextUtil.base.bright(context).w100.sp(12),
                        level: CommonPreferences.level.value.toString(),
                      ),
                      SizedBox(width: 5.w),
                      WButton(
                        onPressed: () {
                          showDialog(
                              context: context,
                              barrierDismissible: true,
                              builder: (BuildContext context) =>
                                  ChangeNicknameDialog());
                        },
                        child: Padding(
                          padding: EdgeInsets.all(4.w),
                          child: SvgPicture.asset(
                            'assets/svg_pics/lake_butt_icons/edit.svg',
                            width: 18.w,
                            colorFilter: ColorFilter.mode(
                                WpyTheme.of(context)
                                    .get(WpyColorKey.brightTextColor),
                                BlendMode.srcIn),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.w),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20.r),
                    topRight: Radius.circular(20.r)),
                color: WpyTheme.of(context)
                    .get(WpyColorKey.primaryBackgroundColor),
              ),
              child: Column(
                children: [
                  SizedBox(height: 8.h),
                  SizedBox(
                    height: 48.75.w + 12.h,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 135.w),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(CommonPreferences.userNumber.value,
                                    textAlign: TextAlign.start,
                                    style: TextUtil.base.ProductSans
                                        .infoText(context)
                                        .w900
                                        .sp(14)),
                                SizedBox(width: 20.w),
                                Text(
                                    "MPID: ${CommonPreferences.lakeUid.value.toString().padLeft(6, '0')}",
                                    textAlign: TextAlign.start,
                                    style: TextUtil.base.ProductSans
                                        .infoText(context)
                                        .w900
                                        .sp(14)),
                              ],
                            ),
                            SizedBox(height: 6.h),
                            LevelProgress(
                              value: next > start
                                  ? ((current - start) / (next - start))
                                      .clamp(0.0, 1.0)
                                  : 0,
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "还需 ${CommonPreferences.nextLevelPoint.value - CommonPreferences.levelPoint.value} 点经验升至下一级",
                                  style: TextUtil.base.ProductSans
                                      .secondary(context)
                                      .sp(9),
                                ),
                                Text(
                                  " (${CommonPreferences.levelPoint.value.toString()}/${CommonPreferences.nextLevelPoint.value.toString()})",
                                  style: TextUtil.base.ProductSans
                                      .secondary(context)
                                      .bold
                                      .sp(9),
                                ),
                              ],
                            )
                          ],
                        )
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Spacer(),
                      CustomCard(
                        image: 'assets/images/mymsg.png',
                        text: '消息中心',
                        onPressed: () {
                          Navigator.pushNamed(context, FeedbackRouter.mailbox);
                        },
                      ),
                      SizedBox(width: 10.w),
                      CustomCard(
                        image: 'assets/images/history.png',
                        text: '历史浏览',
                        onPressed: () {
                          Navigator.pushNamed(context, FeedbackRouter.history);
                        },
                      ),
                      SizedBox(
                        width: 10.w,
                      ),
                      CustomCard(
                        image: 'assets/images/myfav.png',
                        text: '我的收藏',
                        onPressed: () {
                          Navigator.pushNamed(
                              context, FeedbackRouter.collection);
                        },
                      ),
                      Spacer(),
                    ],
                  ),
                  SizedBox(height: 16.h)
                ],
              ),
            ),
          ],
        ),
        Positioned(
          top: 148.h - 58.5.w,
          left: 12.w,
          child: WButton(
            onPressed: () {
              // 进之前request出来之后就可以刷新
              Navigator.pushNamed(context, AuthRouter.avatarCrop)
                  .then((_) => _refreshController.requestRefresh());
            },
            child: Hero(
              tag: 'avatar',
              child: UserAvatarImage(
                size: 117.w,
                iconColor: WpyTheme.of(context)
                    .get(WpyColorKey.primaryBackgroundColor),
                context: context,
              ),
            ),
          ),
        )
      ],
    );
  }

  Widget _profileHeader(BuildContext context) {
    final theme = WpyTheme.of(context);
    final surface = theme.get(WpyColorKey.primaryBackgroundColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    return DecoratedBox(
      decoration: BoxDecoration(
          gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.alphaBlend(accent.withValues(alpha: .30), surface),
          Color.alphaBlend(accent.withValues(alpha: .10), surface),
          surface
        ],
      )),
      child: SafeArea(
        left: false,
        right: false,
        bottom: false,
        child: IosWindowContent(
            child: Padding(
          padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 18.h),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(
                  tooltip: '站内信',
                  icon: const Icon(Icons.mail_outline_rounded),
                  color: theme.get(WpyColorKey.labelTextColor),
                  onPressed: () =>
                      Navigator.pushNamed(context, AuthRouter.mailbox)),
              IconButton(
                  tooltip: '设置',
                  icon: const Icon(Icons.settings_outlined),
                  color: theme.get(WpyColorKey.labelTextColor),
                  onPressed: () =>
                      Navigator.pushNamed(context, AuthRouter.setting)
                          .then((_) {
                        if (mounted) _refreshController.requestRefresh();
                      })),
            ]),
            LayoutBuilder(builder: (context, constraints) {
              if (constraints.maxWidth >= 680.w &&
                  constraints.maxWidth >= 560) {
                return Row(children: [
                  Expanded(flex: 5, child: _identity(context)),
                  SizedBox(width: 24.w),
                  Expanded(flex: 4, child: _shortcuts(context)),
                ]);
              }
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _identity(context),
                    SizedBox(height: 18.h),
                    _shortcuts(context),
                  ]);
            }),
          ]),
        )),
      ),
    );
  }

  Widget _identity(BuildContext context) {
    final theme = WpyTheme.of(context);
    final current = CommonPreferences.levelPoint.value;
    final start = CommonPreferences.curLevelPoint.value;
    final next = CommonPreferences.nextLevelPoint.value;
    final meta = TextUtil.base.ProductSans.infoText(context).w600.sp(13);
    return Row(children: [
      WButton(
        onPressed: () =>
            Navigator.pushNamed(context, AuthRouter.avatarCrop).then((_) {
          if (mounted) _refreshController.requestRefresh();
        }),
        child: Hero(
            tag: 'avatar',
            child: UserAvatarImage(
                size: 86.w,
                iconColor: theme.get(WpyColorKey.primaryBackgroundColor),
                context: context)),
      ),
      SizedBox(width: 12.w),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(
              child: Text(CommonPreferences.lakeNickname.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextUtil.base.ProductSans.label(context).w700.sp(20))),
          SizedBox(width: 6.w),
          LevelUtil(
              big: true,
              style: TextUtil.base.bright(context).w100.sp(12),
              level: CommonPreferences.level.value.toString()),
          IconButton(
              tooltip: '修改昵称',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.edit_outlined, size: 17.w),
              color: theme.get(WpyColorKey.primaryActionColor),
              onPressed: () => showDialog(
                  context: context, builder: (_) => ChangeNicknameDialog())),
        ]),
        Wrap(spacing: 12.w, children: [
          Text(CommonPreferences.userNumber.value, style: meta),
          Text(
              "MPID: ${CommonPreferences.lakeUid.value.toString().padLeft(6, '0')}",
              style: meta),
        ]),
        if (next > start) ...[
          SizedBox(height: 7.h),
          LevelProgress(
              value: ((current - start) / (next - start)).clamp(0.0, 1.0)),
          SizedBox(height: 3.h),
          Text(
              '还需 ${(next - current).clamp(0, next)} 点经验升至下一级 ($current/$next)',
              style: TextUtil.base.ProductSans.secondary(context).sp(10)),
        ],
      ])),
    ]);
  }

  Widget _shortcuts(BuildContext context) {
    return Row(spacing: 10.w, children: [
      for (final item in [
        ('assets/images/mymsg.png', '消息中心', FeedbackRouter.mailbox),
        ('assets/images/history.png', '历史浏览', FeedbackRouter.history),
        ('assets/images/myfav.png', '我的收藏', FeedbackRouter.collection),
      ])
        Expanded(
            child: CustomCard(
                image: item.$1,
                text: item.$2,
                onPressed: () => Navigator.pushNamed(context, item.$3))),
    ]);
  }
}

class CustomCard extends StatelessWidget {
  final String image;
  final String text;
  final Function onPressed;

  const CustomCard(
      {Key? key,
      required this.image,
      required this.text,
      required this.onPressed})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return WButton(
      onPressed: () {
        onPressed.call();
      },
      child: Container(
        width: IosWindowControls.isDuoOf(context) ? double.infinity : 113.w,
        height: IosWindowControls.isDuoOf(context) ? 74.h : 90.h,
        decoration: BoxDecoration(
          color: WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor),
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              offset: Offset(0, 4),
              blurRadius: 8,
              color: WpyTheme.of(context)
                  .get(WpyColorKey.basicTextColor)
                  .withValues(alpha: 0.1),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Stack(
              alignment: Alignment.center,
              children: [
                Image.asset(
                  image,
                  width: 24.w,
                ),
              ],
            ),
            SizedBox(height: 7.h),
            Text(text,
                maxLines: 1,
                style: TextUtil.base.w400.primary(context).sp(12).medium),
          ],
        ),
      ),
    );
  }
}
