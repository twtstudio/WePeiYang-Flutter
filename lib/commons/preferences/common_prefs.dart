import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/home/view/wpy_page.dart';

import '../../gpa/gpa_router.dart';
import '../../home/home_router.dart';
import '../../schedule/schedule_router.dart';

class CommonPreferences {
  CommonPreferences._();

  static late SharedPreferences sharedPref;

  /// 初始化sharedPrefs，在运行app前被调用
  static Future<void> init() async {
    // 使用 legacy SharedPreferences（写旧 XML），
    // 以便原生侧 getSharedPreferences("FlutterSharedPreferences") 能读到。
    sharedPref = await SharedPreferences.getInstance();
    showXiaotianTabNotifier.value = showXiaotianTab.value;
    predictiveBackNotifier.value = predictiveBack.value;
    parallelViewNotifier.value = parallelView.value;
    allowRotationNotifier.value = allowRotation.value;
    _lakeSession = isLogin.value && token.value.isNotEmpty ? Object() : null;
    lakeUidNotifier.value = _lakeSession != null &&
            userNumber.value.isNotEmpty &&
            _lakeUidOwner.value == userNumber.value
        ? lakeUid.value
        : '';
  }

  /// 天外天账号系统
  static final isLogin = PrefsBean<bool>('login');
  static final token = PrefsBean<String>('token');
  static final nickname = PrefsBean<String>('nickname', '未登录');
  static final lakeNickname = PrefsBean<String>('lakeNickname');
  static final userNumber = PrefsBean<String>('userNumber'); // sid 学号
  static final phone = PrefsBean<String>('phone');
  static final email = PrefsBean<String>('email');
  static final account = PrefsBean<String>('account');
  static final password = PrefsBean<String>('password');
  static final realName = PrefsBean<String>('realName');
  static final department = PrefsBean<String>('department');
  static final major = PrefsBean<String>('major');
  static final stuType = PrefsBean<String>('stuType');
  static final avatar = PrefsBean<String>('avatar');
  static final area = PrefsBean<String>('area');
  static final building = PrefsBean<String>('building');
  static final floor = PrefsBean<String>('floor');
  static final room = PrefsBean<String>('room');
  static final bed = PrefsBean<String>('bed');
  static final accountUpgrade = PrefsBean<List>('accountUpgrade');

  /// 求实论坛相关
  static final lakeToken = PrefsBean<String>('lakeToken', '');
  static final lakeUidNotifier = ValueNotifier<String>('');
  static final lakeUid = PrefsBean<String>('feedbackUid', null, lakeUidNotifier);
  static final _lakeUidOwner = PrefsBean<String>('lakeUidOwner');

  // 会话随登录、退出而变，不随同一账号的常规 token 续期而变。
  static Object? _lakeSession;
  static Object? get lakeSession => _lakeSession;

  static void startLakeSession(String user) {
    if (_lakeSession == null || user.isEmpty || user != userNumber.value) {
      endLakeSession();
    }
    _lakeSession = Object();
  }

  static void endLakeSession() {
    _lakeSession = null;
    lakeToken.clear();
    lakeUid.clear();
    _lakeUidOwner.clear();
  }

  static void setLakeUid(String uid) {
    if (_lakeSession == null || !isLogin.value) return;
    lakeUid.value = uid;
    _lakeUidOwner.value = userNumber.value;
  }

  static final isSuper = PrefsBean<bool>('isSuper', false);
  static final isSchAdmin = PrefsBean<bool>('isSchAdmin', false);
  static final isStuAdmin = PrefsBean<bool>('isStuAdmin', false);
  static final isUser = PrefsBean<bool>('isUser', true);
  static final feedbackFloorSortType =
      PrefsBean<int>('feedbackFloorSortType', 0);
  static final feedbackLastWeCo = PrefsBean<String>('feedbackLastWeKo');
  static final feedbackLastLostAndFoundWeCo =
      PrefsBean<String>('feedbackLastWeKo');
  static final avatarBoxMyUrl = PrefsBean<String>('avatarBoxMyUrl');

  /// 已折叠置顶帖的分区 id 集合（跨会话记忆）
  static final collapsedTopTabs =
      PrefsBean<List<String>>('collapsedTopTabs', []);

  /// 求实论坛分区的自定义顺序，仅保存后端分区 id；空列表表示跟随后端默认顺序。
  /// 客户端生成的“精华”分区固定在首位.
  static final feedbackTabOrder =
      PrefsBean<List<String>>('feedbackTabOrder', []);

  /// 求实论坛--等级系统
  static final levelPoint = PrefsBean<int>('levelPoint');
  static final levelName = PrefsBean<String>('levelName');
  static final level = PrefsBean<int>('level');
  static final nextLevelPoint = PrefsBean<int>('nextLevelPoint');
  static final curLevelPoint = PrefsBean<int>('curLevelPoint');

  /// 办公网
  static final gpaData = PrefsBean<String>('gpaData');
  static final courseData = PrefsBean<String>('courseData');
  static final scheduleDayOverrides =
      PrefsBean<String>('scheduleDayOverrides', '{}');
  static final examData = PrefsBean<String>('examData');
  static final customUpdatedAt =
      PrefsBean<int>('customUpdatedAt'); // 上次修改自定义课程的时间
  static final isBindTju = PrefsBean<bool>('bindtju');
  static final tjuuname = PrefsBean<String>('tjuuname');
  static final tjupasswd = PrefsBean<String>('tjupasswd');

  /// 自定义课表
  static final customCourseToken = PrefsBean<String>('customCourseToken');
  static final courseAppBarShrink = PrefsBean<bool>('courseAppBarShrink');
  static final isShowExperiment = PrefsBean<bool>('isShowExperiment', true);
  static final includeCustomCourseHours =
      PrefsBean<bool>('includeCustomCourseHours', false);

  /// 失物招领
  static final lafToken = PrefsBean<String>('lafToken');
  static final lafGetNum = PrefsBean<List>('lafGetNum', []); //记录联系方式
  static final lafGetNumId = PrefsBean<List>('lafGetNumId', []); //已记录联系方式帖子id
  static final lafGetDate = PrefsBean<String>('lafGetDate', '');

  /// 学期信息
  /// 修改termStart默认值的时候，记得也修改下kotlin/com.twt.service/widget/SchedulePreferences.kt中的默认值
  static final termStart = PrefsBean<int>('termStart', 1676822400);
  static final termName = PrefsBean<String>('termName', '22232');
  static final termStartDate = PrefsBean<String>('termStartDate', '2023-02-20');

  /// cookies in classes.tju.edu.cn
  static final gSessionId = PrefsBean<String>('gsessionid'); // GSESSIONID
  static final garbled = PrefsBean<String>('garbled'); // UqZBpD3n3iXPAw1X
  static final semesterId = PrefsBean<String>('semester'); // semester.id
  static final ids = PrefsBean<String>('ids'); // ids

  static List<String> get cookies {
    var jSessionId = 'J' +
        ((gSessionId.value.length > 0) ? gSessionId.value.substring(1) : '');
    return [gSessionId.value, jSessionId, garbled.value, semesterId.value];
  }

  /// 设置页面
  static final language = PrefsBean<int>('language', 0); // 系统语言
  static final dayNumber = PrefsBean<int>('dayNumber', 7); // 每周显示天数
  static final hideGPA = PrefsBean<bool>('hideGPA', true); // 首页不显示GPA
  static final hideExam = PrefsBean<bool>('hideExam'); // 首页不显示考表
  static final showMap = PrefsBean<bool>('showMap', false); // 首页不显示考表
  static final showXiaotianTab = PrefsBean<bool>('showXiaotianTab', true);
  static final showXiaotianTabNotifier = ValueNotifier<bool>(true);
  static final animationSpeedIndex = PrefsBean<int>('animationSpeedIndex', 2);
  static final predictiveBack = PrefsBean<bool>('predictiveBack', false);
  static final predictiveBackNotifier = ValueNotifier<bool>(false);

  /// 平行视界：折叠屏/平板/电脑等宽屏下，帖子等详情页在右侧分栏打开；关闭则全屏打开
  static final parallelView = PrefsBean<bool>('parallelView', true);
  static final parallelViewNotifier = ValueNotifier<bool>(true);

  /// 强制允许旋转：默认按屏幕自动判断（手机竖屏、大屏可旋转），开启后手机也可以横屏。
  /// 原生 MainActivity 启动时也会读取（flutter.allowRotation），避免启动画面横屏闪一下
  static final allowRotation = PrefsBean<bool>('allowRotation', false);
  static final allowRotationNotifier = ValueNotifier<bool>(false);
  static final nightMode = PrefsBean<bool>('nightMode', true); // 开启夜猫子模式
  static final useClassesBackend =
      PrefsBean<bool>('useClassesBackend', false); // 用后端爬虫代替前端爬虫（课表、考表、GPA）
  static final appThemeId = PrefsBean<String>('appThemeId', 'builtin_light');
  static final appDarkThemeId =
      PrefsBean<String>('appDarkThemeId', 'builtin_dark');

  /// 0 light 1 dark 2 auto
  static final usingDarkTheme = PrefsBean<int>('usingDarkTheme', 0);

  /// 深色模式跟随系统
  static final autoDarkTheme = PrefsBean<bool>('notFollowSys', true);

  /// Android 应用图标
  static final appIconAlias =
      PrefsBean<String>('appIconAlias', 'com.twt.service.ICONBlue');

  static final happenSpring = PrefsBean<bool>('happenSpring', false);

  /// 首页工具栏的东西
  static const defaultDisplayOrder = "0,1,2,3,4,5,6";

  /// 课评网加入前的旧默认顺序。旧用户未自定义过时本地存的是这个值，
  /// 首次识别到后一次性迁移到新的默认顺序（补上新增索引）。
  static const _legacyDefaultDisplayOrder = "0,1,2,3,4,5";

  static final displayOrder =
      PrefsBean<String>('displayOrder', defaultDisplayOrder);

  /// 是否已完成课评网加入后的工具栏默认顺序迁移。
  /// 置位后即使 displayOrder 被用户改回旧默认值也不会再次迁移。
  static final toolbarOrderMigrated =
      PrefsBean<bool>('toolbarOrderMigrated', false);

  static final displayedTool = CardBeanListPrefs('displayedTool', [
    CardBean("assets/svg_pics/lake_butt_icons/daily.png", 21.w, '课程表',
        'Schedule', ScheduleRouter.course),
    CardBean('assets/svg_pics/lake_butt_icons/QR.png', 24.w, '入校码', 'Entry QR',
        HomeRouter.casQR),
    CardBean('assets/svg_pics/lake_butt_icons/kpw.png', 24.w, '课评网', 'Course\nReview',
        HomeRouter.courseReview),
    CardBean("assets/svg_pics/lake_butt_icons/news.png", 24.w, '新闻网', 'News',
        HomeRouter.news),
    CardBean('assets/images/schedule/add.png', 24.w, '地图·校历', 'Map-\nCalendar',
        HomeRouter.mapCalenderPage),
    CardBean('assets/svg_pics/lake_butt_icons/wiki.png', 24.w, '北洋维基', 'Wiki',
        'https://wiki.tjubot.cn/'),
    CardBean('assets/svg_pics/lake_butt_icons/gpa.png', 24.w, '成绩', 'GPA',
        GPARouter.gpa),
    CardBean('assets/svg_pics/lake_butt_icons/gpa.png', 24.w, '失物招领', 'laf',
        HomeRouter.laf),
    // CardBean('assets/svg_pics/lake_butt_icons/game.png', 33.w, '小游戏', 'Game',
    //     HomeRouter.game)
  ]);
  static final userTool = CardBeanListPrefs('userTool', [
    CardBean('assets/images/account/building.png', 24.w, '图书馆',
        'Library', 'https://ic.lib.tju.edu.cn/'),
    CardBean('assets/svg_pics/lake_butt_icons/sample2.png', 24.w, '教务系统',
        'EAMS', 'https://classes.tju.edu.cn/'),
  ]);

  static List<int> sanitizedDisplayOrder({int minCount = 2}) {
    final toolsLength = displayedTool.value.length;
    final rawOrder = displayOrder.value;

    // 旧用户未自定义时本地存的是旧默认顺序（不含新增索引），
    // 首次识别到后一次性迁移到新的默认顺序并置位标记，
    // 避免之后用户主动改回旧默认顺序时被再次迁移。
    final effectiveOrder =
        (!toolbarOrderMigrated.value && rawOrder == _legacyDefaultDisplayOrder)
            ? defaultDisplayOrder
            : rawOrder;

    final order = <int>[];

    for (final item in effectiveOrder.split(',')) {
      final index = int.tryParse(item.trim());
      if (index == null || index < 0 || index >= toolsLength) continue;
      if (!order.contains(index)) order.add(index);
    }

    if (order.length < minCount) {
      order
        ..clear()
        ..addAll(defaultDisplayOrder
            .split(',')
            .map((item) => int.tryParse(item))
            .whereType<int>()
            .where((index) => index >= 0 && index < toolsLength));
    }

    if (order.isEmpty && toolsLength > 0) order.add(0);

    final sanitizedOrder = order.join(',');
    if (sanitizedOrder != rawOrder) displayOrder.value = sanitizedOrder;
    if (effectiveOrder != rawOrder) toolbarOrderMigrated.value = true;
    return order;
  }

  /// 自习室
  static final loungeUpdateTime = PrefsBean<String>('loungeUpdateTime');
  static final lastChoseCampus = PrefsBean<int>('lastChoseCampus', 0);

  /// 新闻网提示框
  static final showNewsNetwork = PrefsBean<bool>('showNewsNetwork', true);

  /// 健康信息提交时间
  static final reportTime = PrefsBean<String>('reportTime');

  /// ----------下方是一些应用相关的杂项----------
  /// 上次修改数据逻辑的时间（当课表、gpa的逻辑修改时，判断这个来强制清除缓存）
  static final updateTime = PrefsBean<String>('updateTime');
  static final lastActivityDialogShownDate =
      PrefsBean<String>('lastActivityDialogShownDate', '');

  /// 是否为初次使用此app（重新登录也算）
  static final firstPrivacy = PrefsBean<bool>('firstPrivacy', true);
  static final firstClassesDialog = PrefsBean<bool>('firstClassesDialog', true);

  ///屏蔽词设置
  static final shieldComment = PrefsBean<List<String>>('shieldComment', []);

  //存储Image Expires
  static final mapExpires = PrefsBean<int>('mapExpires');
  static final calendarExpires = PrefsBean<int>('calendarExpires');

  /// 应用更新相关配置，使用beta版还是release版微北洋
  static final apkType = PrefsBean<String>('apkType', 'release');
  static final lastCheckUpdateTime =
      PrefsBean<String>('lastCheckUpdateTime', '');
  static final ignoreUpdateVersion =
      PrefsBean<String>('ignoreUpdateVersion', '');

  // 推送
  static final canPush = PrefsBean<bool>('can_push', false);
  static final pushCid = PrefsBean<String>('pushCid', '');
  static final pushUser = PrefsBean<String>('pushUser', '');
  static final pushTime = PrefsBean<String>('pushTime', '2019-01-01');

  /// 清除所有缓存
  static void clearAllPrefs() {
    _lakeSession = null;
    sharedPref.clear();
    firstPrivacy.value = false; //隐私政策不重复显示了
    lakeUidNotifier.value = '';
  }

  /// 清除办公网缓存
  static void clearTjuPrefs() {
    scheduleDayOverrides.clear();
    gpaData.clear();
    courseData.clear();
    examData.clear();
    customUpdatedAt.clear();
    isBindTju.clear();
    tjuuname.clear();
    tjupasswd.clear();
  }
}

class PrefsBean<T> with PreferencesUtil<T> {
  PrefsBean(this._key, [this._default, this._notifier]) {
    if (_default == null) _default = _getDefaultValue();
  }

  String _key;
  T? _default;
  final ValueNotifier<T>? _notifier;

  T get value => _getValue(_key) ?? _default;

  // 这个判断不能加，因为不存储的话原生那边获取不到，除非原生那边也设置了默认值
  // if (value == newValue) return;
  void set value(T newValue) {
    _setValue(newValue, _key);
    _notifier?.value = newValue;
  }

  void clear() {
    _clearValue(_key);
    final notifier = _notifier;
    if (notifier != null && _default is T) {
      notifier.value = _default as T;
    }
  }
}

/// SharedPreferences不能直接保存List<CardBean>
/// CardBean转成JSON，以String形式存储
class CardBeanListPrefs {
  CardBeanListPrefs(this._key, List<CardBean> defaultValue)
      : _defaultValue = List<CardBean>.unmodifiable(defaultValue);

  final String _key;
  final List<CardBean> _defaultValue;
  List<CardBean>? _cachedValue;

  List<CardBean> get value => _cachedValue ??= _read();

  Future<void> save() async {
    await CommonPreferences.sharedPref.setString(
      _key,
      jsonEncode(value.map((tool) => tool.toJson()).toList()),
    );
  }

  List<CardBean> _read() {
    final rawValue = CommonPreferences.sharedPref.getString(_key);
    if (rawValue == null) return List<CardBean>.from(_defaultValue);

    try {
      final decoded = jsonDecode(rawValue) as List<dynamic>;
      return decoded
          .map((item) => CardBean.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      // 缓存损坏时回退到默认工具，避免启动应用失败。
      return List<CardBean>.from(_defaultValue);
    }
  }
}

mixin PreferencesUtil<T> {
  static SharedPreferences get pref => CommonPreferences.sharedPref;

  dynamic _getValue(String key) {
    if (T == List<String>) {
      return pref.getStringList(key);
    }
    return pref.get(key);
  }

  Future<void> _setValue(T value, String key) async {
    if (value is List<String>) {
      await pref.setStringList(key, value);
      return;
    }
    if (value is String) {
      await pref.setString(key, value);
      return;
    }
    if (value is bool) {
      await pref.setBool(key, value);
      return;
    }
    if (value is int) {
      await pref.setInt(key, value);
      return;
    }
    if (value is double) {
      await pref.setDouble(key, value);
      return;
    }
  }

  Future<void> _clearValue(String key) async => await pref.remove(key);

  dynamic _getDefaultValue() {
    if (T == String) return '';
    if (T == int) return 0;
    if (T == double) return 0.0;
    if (T == bool) return false;
    if (T == List<String>) return <String>[];
    return null;
  }
}
