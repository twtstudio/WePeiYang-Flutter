import 'dart:async';
import 'dart:convert' show json;
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:we_pei_yang_flutter/commons/platform/ohos.dart';
import 'package:we_pei_yang_flutter/auth/view/info/tju_rebind_dialog.dart';
import 'package:we_pei_yang_flutter/commons/network/classes_service.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/schedule/extension/logic_extension.dart';
import 'package:we_pei_yang_flutter/schedule/model/course.dart';
import 'package:we_pei_yang_flutter/schedule/model/schedule_day_rules.dart';
import 'package:we_pei_yang_flutter/commons/util/log/log.dart';
import 'package:we_pei_yang_flutter/schedule/network/custom_course_service.dart';
import 'package:we_pei_yang_flutter/schedule/network/schdule_service.dart';
import 'schedule_widget.dart';

class CourseProvider with ChangeNotifier {
  ScheduleDayRules get dayRules => ScheduleDayRules.restore(
      CommonPreferences.scheduleDayOverrides.value,
      DateTime.fromMillisecondsSinceEpoch(CommonPreferences.termStart.value * 1000),
      weekCount,
      CommonPreferences.termName.value,
      CommonPreferences.tjuuname.value);

  List<Course> schoolCoursesForWeek(int week) =>
      dayRules.schoolCoursesForWeek(week, _schoolCourses);

  List<Course> coursesForWeek(int week) => [
        ...schoolCoursesForWeek(week),
        ..._customCourses,
      ];

  List<Pair<Course, int>> coursesForDate(DateTime date) {
    final rules = dayRules;
    if (!rules.contains(date)) return [];
    final week = rules.weekOf(date);
    final pairs = <Pair<Course, int>>[];
    for (final course in coursesForWeek(week)) {
      for (var i = 0; i < course.arrangeList.length; i++) {
        final arrange = course.arrangeList[i];
        if (arrange.weekday == date.weekday && arrange.weekList.contains(week)) {
          if (course.type == 1) course.index = _customCourses.indexOf(course);
          pairs.add(Pair(course, i));
        }
      }
    }
    return pairs;
  }

  Future<void> setDayOverride(DateTime date, ScheduleDayOverride? rule) async {
    final rules = dayRules;
    if (!rules.contains(date)) throw ArgumentError('请选择本学期内的日期');
    if (rule?.sourceDate != null &&
        (scheduleDate(rule!.sourceDate!) == scheduleDate(date) ||
            !rules.hasOriginalCourses(rule.sourceDate!, _schoolCourses))) {
      throw ArgumentError('请选择另一个有学校课程的日期');
    }
    final key = scheduleDateKey(date);
    if (rule == null) {
      rules.days.remove(key);
    } else {
      rules.days[key] = rule;
    }
    final saved = await CommonPreferences.sharedPref.setString(
        'scheduleDayOverrides',
        rules.encode(CommonPreferences.termName.value, CommonPreferences.tjuuname.value));
    if (!saved) throw StateError('日期调整保存失败');
    notifyListeners();
    if (Platform.isAndroid || isOhos) {
      try {
        await _refreshScheduleWidget();
      } catch (e, stack) {
        Log.e(e, stack, 'schedule');
      }
    }
  }

  /// 学校课程
  List<Course> _schoolCourses = [];

  List<Course> get schoolCourses => _schoolCourses;

  /// 自定义课程
  List<Course> _customCourses = [];

  List<Course> get customCourses => _customCourses;

  bool get includeCustomCourseHours =>
      CommonPreferences.includeCustomCourseHours.value;

  set includeCustomCourseHours(bool value) {
    CommonPreferences.includeCustomCourseHours.value = value;
    notifyListeners();
  }

  void addCustomCourse(Course course) {
    _customCourses.add(course);
    saveCustomCourseTable();
  }

  void modifyCustomCourse(Course course, int index) {
    if (_customCourses.length >= index + 1) {
      _customCourses[index] = course;
      saveCustomCourseTable();
    }
  }

  void deleteCustomCourse(int index) {
    if (_customCourses.length >= index + 1) {
      _customCourses.removeAt(index);
      saveCustomCourseTable();
    }
  }

  void saveCustomCourseTable() {
    notifyListeners();
    var time = DateTime.now().millisecondsSinceEpoch;
    // local
    CommonPreferences.courseData.value =
        json.encode(CourseTable(_schoolCourses, _customCourses));
    CommonPreferences.customUpdatedAt.value = time;
    unawaited(_refreshScheduleWidget());
    // remote
    CustomCourseService.postCustomTable(_customCourses, time);
  }

  /// 全部课程
  List<Course> get totalCourses => []
    ..addAll(_customCourses)
    ..addAll(_schoolCourses); // 课表相关一般都用这个

  /// 当前显示的星期
  int _selectedWeek = 1;

  set selectedWeek(int newSelected) {
    if (_selectedWeek == newSelected) return;
    _selectedWeek = newSelected;
    notifyListeners();
  }

  /// 仅调试用（--dart-define=MOCK_DATA=true）：只在内存中替换课表，不写入本地缓存
  void debugSetSchoolCourses(List<Course> courses) {
    _schoolCourses = courses;
    notifyListeners();
  }

  // 同步被实验课Merge之后的课表
  void updateSchoolCourses(List<Course> courses) {
    _schoolCourses = courses;
    notifyListeners();
    unawaited(_refreshScheduleWidget());
    CommonPreferences.courseData.value =
        json.encode(CourseTable(_schoolCourses, _customCourses));
  }

  int get selectedWeek => _selectedWeek;

  /// 静默重置选中周
  void quietResetWeek() => _selectedWeek = currentWeek;

  // TODO 一学期一共有多少周，暂时写死，之后手动获取
  final int weekCount = 24;

  /// 手动计算当前周，604800代表一周
  int get currentWeek {
    if (isBeforeTermStart) return 1; // 防止week为负数
    var week = ((DateTime.now().millisecondsSinceEpoch / 1000 -
                CommonPreferences.termStart.value) /
            604800)
        .ceil();
    if (week > weekCount) week = weekCount; // 这里要防止越界
    return week;
  }

  final _widgetChannel = MethodChannel('com.twt.service/widget');

  void refreshWidgetDisplay() => unawaited(syncOhosScheduleWidget(this));

  Future<void> _refreshScheduleWidget() => isOhos
      ? syncOhosScheduleWidget(this)
      : _widgetChannel.invokeMethod<void>('refreshScheduleWidget');

  /// 使用后端爬虫（无需填写图形验证码）
  /// [CommonPreferences.useClassesBackend.value]决定了爬虫方式
  ///   --true: 使用后端的完整爬虫接口，直接获取办公网信息
  ///   --false: 仅使用后端ocr接口识别验证码
  /// 若失败则弹出TjuRebindDialog，用户手动填写图形验证码
  void refreshCourseByBackend(BuildContext context) async {
    try {
      // 後端爬蟲沒了 天天出問題 暫時關閉 一方之後可能要用先這樣臨時處理
      // if (CommonPreferences.useClassesBackend.value && false) {
      //   var data = await ClassesBackendService.getClasses();
      //   if (data == null) throw WpyDioException(error: '云端获取课表失败');
      //   _schoolCourses = data.item1;
      //   notifyListeners();
      //   _widgetChannel.invokeMethod("refreshScheduleWidget");
      await ClassesService.getClasses(context);
    } on DioException catch (_) {
      showDialog(
        context: context,
        barrierDismissible: true,
        builder: (BuildContext context) => TjuRebindDialog(),
      );
    }
  }

  /// 使用前端爬虫
  void refreshCourse({
    void Function()? onSuccess,
    void Function(DioException)? onFailure,
  }) {
    ScheduleService.fetchCourses(onResult: (courses) {
      // 有效空课表覆盖旧学期的数据
      updateSchoolCourses(courses);
      onSuccess?.call();
    }, onFailure: (e) {
      onFailure?.call(e);
    });
  }

  void refreshCustomCourse() {
    try {
      CustomCourseService.getToken().then((success) {
        if (!success) return;
        CustomCourseService.getCustomTable().then((courseList) {
          if (courseList == null) {
            // 本地比较新
            var time = CommonPreferences.customUpdatedAt.value;
            CustomCourseService.postCustomTable(_customCourses, time);
          } else {
            // 远程端比较新，[CommonPreferences.customUpdatedAt]已经在[getCustomTable]中更新过了
            _customCourses = courseList;
            notifyListeners();
            CommonPreferences.courseData.value =
                json.encode(CourseTable(_schoolCourses, _customCourses));
            unawaited(_refreshScheduleWidget());
          }
        });
      });
    } catch (e) {
      // TODO：非校内环境
    }
  }

  /// 从缓存中读课表的数据，进入主页之前调用
  void readPref() {
    if (CommonPreferences.courseData.value == '') {
      unawaited(clearOhosScheduleWidget());
      return;
    }
    CourseTable table =
        CourseTable.fromJson(json.decode(CommonPreferences.courseData.value));
    _schoolCourses = table.schoolCourses;
    _customCourses = table.customCourses;
    refreshWidgetDisplay();
    notifyListeners();
  }

  /// 办公网解绑时清除数据
  void clear() {
    _schoolCourses = [];
    _selectedWeek = 1;
    notifyListeners();
  }
}

class CourseDisplayProvider with ChangeNotifier {
  /// 课表页星期栏是否收缩
  set shrink(bool value) {
    CommonPreferences.courseAppBarShrink.value = value;
    notifyListeners();
  }

  bool get shrink => CommonPreferences.courseAppBarShrink.value;

  /// 夜猫子模式
  set nightMode(bool value) {
    CommonPreferences.nightMode.value = value;
    notifyListeners();
  }

  bool get nightMode => CommonPreferences.nightMode.value;

  set showExperiment(bool value) {
    CommonPreferences.isShowExperiment.value = value;
    notifyListeners();
  }

  bool get showExperiment => CommonPreferences.isShowExperiment.value;
}
