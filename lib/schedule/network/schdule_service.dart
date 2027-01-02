import 'dart:convert' show jsonEncode;

import 'package:flutter/foundation.dart';
import 'package:we_pei_yang_flutter/commons/extension/extensions.dart';
import 'package:we_pei_yang_flutter/commons/network/classes_service.dart';
import 'package:we_pei_yang_flutter/commons/network/wpy_dio.dart';
import 'package:we_pei_yang_flutter/schedule/model/course.dart';
import 'package:we_pei_yang_flutter/schedule/model/exam.dart';

void _log(String msg) {
  if (kDebugMode) debugPrint('[Schedule] $msg');
}

class ScheduleService {
  // /// 是否有辅修
  // static bool _hasMinor = false;

  // /// 0 本科生 1 研究生
  // static int _identityType = 0;

  // /// 学期id
  // static String _semesterId = "";

  /// 爬取课程表信息
  static void fetchCourses(
      {required OnResult<List<Course>> onResult,
      required OnFailure onFailure}) async {
    _log('Starting to fetch courses...');

    try {
      final courses = await _getDetailTable(false);
      if (ClassesService.hasMinor && !ClassesService.isMaster) {
        await Future.delayed(const Duration(milliseconds: 500));
        String? minorError;
        try {
          final minorCourses = await _getDetailTable(true);
          mergeMinorCourses(courses, minorCourses);
        } on DioException catch (e) {
          minorError = e.error?.toString();
          rethrow;
        } finally {
          // 考表、实验课共用当前项目。即使辅修请求失败，也要切回主修。
          await _restoreMajor(minorError);
        }
      }
      onResult(courses);
    } on DioException catch (e) {
      _log('Error in fetchCourses: $e');
      onFailure(e);
    }
  }

  static Future<void> _restoreMajor(String? minorError) async {
    await Future.delayed(const Duration(milliseconds: 500));
    try {
      await _getDetailTable(false);
    } on DioException catch (e) {
      _log('Failed to restore major project: $e');
      throw MajorProjectRestoreException(
          minorError: minorError, restoreError: e.error?.toString());
    }
  }

  /// 主修优先，同一教学班在同一时段只保留尚未出现的周次。
  @visibleForTesting
  static void mergeMinorCourses(List<Course> major, List<Course> minor) {
    final weeksBySlot = <(String, String, String, int, int, int), Set<int>>{};
    final seenRows = <String>{};

    major.addAll(minor);
    major.retainWhere((course) {
      // 缺少教学班信息或尚未排课时，只过滤完全相同的记录。
      if (course.courseId.isEmpty ||
          course.classId.isEmpty ||
          course.arrangeList.isEmpty) {
        return seenRows.add(jsonEncode(course));
      }

      final remaining = <Arrange>[];
      for (final arrange in course.arrangeList) {
        final slot = (
          course.courseId,
          course.classId,
          course.name,
          arrange.weekday,
          arrange.unitList.first,
          arrange.unitList.last,
        );
        final seenWeeks = weeksBySlot[slot] ??= <int>{};
        final weeks = arrange.weekList.where(seenWeeks.add).toList();
        if (weeks.length == arrange.weekList.length) {
          remaining.add(arrange);
        } else if (weeks.isNotEmpty) {
          remaining.add(arrange.copyWith(weekList: weeks));
        }
      }
      if (remaining.isEmpty) return false;
      course.arrangeList = remaining;
      return true;
    });
  }

  // static _dataQuery() async {
  //   var res;
  //   // 初始化学期查询
  //   await Future.delayed(Duration(milliseconds: 300));
  //   try {
  //     await ClassesService.fetch(
  //         "http://classes.tju.edu.cn/eams/dataQuery.action");
  //   } catch (_) {}
  //   // 查询学期
  //   await Future.delayed(Duration(milliseconds: 300));
  //   try {
  //     res = await ClassesService.fetch(
  //         "http://classes.tju.edu.cn/eams/dataQuery.action",
  //         isPost: true,
  //         params: {"dataType": "semesterCalendar"});
  //   } catch (_) {}

  //   // 这里最开始两次会跳转错误
  //   // 舍弃掉，重新开始请求
  //   await Future.delayed(Duration(milliseconds: 300));
  //   // 初始化学期查询
  //   await ClassesService.fetch(
  //       "http://classes.tju.edu.cn/eams/dataQuery.action");
  //   // 查询学期
  //   await Future.delayed(Duration(milliseconds: 300));
  //   res = await ClassesService.fetch(
  //       "http://classes.tju.edu.cn/eams/dataQuery.action",
  //       isPost: true,
  //       params: {"dataType": "semesterCalendar"});

  //   final html = res.data.toString();
  //   final allSemester = html.findArrays(
  //       "id:([0-9]+),schoolYear:\"([0-9]+)-([0-9]+)\",name:\"(1|2)\"");

  //   for (var arr in allSemester) {
  //     if ("${arr[1]}-${arr[2]} ${arr[3]}" == _currentSemester) {
  //       _semesterId = arr[0];
  //       break;
  //     }
  //   }

  //   // 查询主辅修
  //   await Future.delayed(Duration(milliseconds: 300));
  //   res = await ClassesService.fetch(
  //       "http://classes.tju.edu.cn/eams/dataQuery.action",
  //       isPost: true,
  //       params: {"entityId": ""});
  //   _hasMinor = res.data.toString().contains("辅修");
  // }

  static void _checkSession(String data) {
    if (data.contains('统一认证系统') || data.contains('本次会话已经被过期')) {
      throw WpyDioException(error: "办公网绑定失效，请重新绑定");
    }
  }

  /// [getMinor] 是否获取辅修课表
  static Future<List<Course>> _getDetailTable(bool getMinor) async {
    final isMaster = ClassesService.isMaster;
    final semesterId = ClassesService.semesterId;
    // 如果是本科生

    Response<dynamic> res;
    _log('Starting _getDetailTable for ${getMinor ? "minor" : "major"}...');

    if (!isMaster) {
      final projectId = getMinor ? 2 : 1;
      _log('STEP 3: GET index.action?projectId=$projectId');

      await ClassesService.spiderDio.get(
          "https://classes.tju.edu.cn/eams/courseTableForStd!index.action?projectId=$projectId");

      await Future.delayed(Duration(milliseconds: 100));
      _log('STEP 4: GET innerIndex.action?projectId=$projectId');

      res = await ClassesService.spiderDio.get(
          "https://classes.tju.edu.cn/eams/courseTableForStd!innerIndex.action?projectId=$projectId");
    }
    // 如果是研究生
    else {
      _log('STEP 3: GET innerIndex.action for master student...');

      res = await ClassesService.spiderDio.get(
          "https://classes.tju.edu.cn/eams/courseTableForStd!innerIndex.action?projectId=22");
    }
    _log('STEP 5: Received response. Checking session...');

    _checkSession(res.data.toString());
    final ids = res.data.toString().find("\"ids\",\"([^\"]+)\"");
    if (ids.isEmpty || semesterId.isEmpty) {
      throw WpyDioException(error: '未获取到课表信息，请重新尝试');
    }
    _log('STEP 6: IDs found. Sending POST request for courseTable.action...');

    // 获取课表
    res = await ClassesService.spiderDio.post(
      'https://classes.tju.edu.cn/eams/courseTableForStd!courseTable.action',
      data: {
        "ignoreHead": "1",
        "setting.kind": "std",
        "startWeek": "",
        "semester.id": semesterId,
        "ids": ids
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    _log('STEP 7: Course table data received. Starting to parse HTML...');
    return parseCourseHTML(res.data.toString());
  }

  static final _tableBody = RegExp(r'<tbody\b[^>]*>([\s\S]*?)</tbody>');

  // 只有所有表体都已闭合且仅含空白或空行时，才允许清空缓存。
  static bool _isEmptyTable(String data) {
    final openingCount = RegExp(r'<tbody\b').allMatches(data).length;
    final bodies = _tableBody.allMatches(data).toList();
    if (openingCount == 0 || bodies.length != openingCount) return false;

    final emptyRows = RegExp(r'^\s*(?:<tr>\s*</tr>\s*)*$');
    return bodies.every((body) => emptyRows.hasMatch(body[1]!));
  }

  /// 解析请求到的html课程数据
  @visibleForTesting
  static List<Course> parseCourseHTML(String data) {
    _log('Parsing HTML data...');

    _checkSession(data);

    try {
      /// 先整理出所有的arrange对象
      List<Arrange> arrangeList = [];
      List<String> arrangeDataList = data
          .match(r'(?<=var teachers)[^]*?(?=fillTable)')
          .split("var teachers");
      arrangeDataList.forEach((item) {
        if (item.isEmpty) return; // 课程可能没有arrangeData，此时match.split后的值为['']
        var day = int.parse(item.match(r'(?<=index =)\w')) + 1;
        var unitData = item.matches(r'(?<=unitCount\+)\w*');
        var unit = [
          int.parse(unitData.first) + 1,
          int.parse(unitData.last) + 1
        ];
        var teacherData = item.match(r'(?<=actTeachers )[^]*?(?=;)');
        var teacherList = teacherData.matches(r'(?<=name:")[^]*?(?=")');

        /// 课程名称、课程星期分布的信息
        List<String> courseInfo =
            item.match(r'(?<=activity )[^]*?(?=;)').split('\"');
        var courseName = courseInfo[3];
        var weekInfo = courseInfo[9];

        var weekList = <int>[];
        for (int i = 0; i < weekInfo.length; i++) {
          if (weekInfo[i] == '1') weekList.add(i);
        }

        /// arrange和下面course的courseName都需要trim(), 因为有 "流体力学（1）\s" 这种课
        var arrange =
            Arrange.spider(courseName.trim(), day, weekList, unit, teacherList);

        /// 这里需要防止arrange重复(什么时候会重复我忘了5555)
        bool notContains = true;
        arrangeList.forEach((e) {
          if (e.toString() == arrange.toString()) notContains = false;
        });
        if (notContains) arrangeList.add(arrange);
      });

      final tbody = _tableBody.firstMatch(data)?.group(1);
      if (tbody == null) throw FormatException('缺少课表');
      List<Course> courseList = [];
      List<String> trList = tbody.split("</tr><tr>");
      trList.forEach((tr) {
        if (tr.isEmpty) return;
        List<String> tdList = tr.matches(r'(?<=<td>)[^]*?(?=</td>)');
        if (tdList.isEmpty) return;
        final classId = tdList[1].find(r'(?:^|>)\s*(\d+)');
        var courseId = tdList[2];

        /// 类似 “体育C 体育舞蹈” 这种有副标题的需要做判断
        List<String> names = tdList[3].matches(r'[^>]+(?=<)');
        var courseName = (names.length == 0)
            ? tdList[3]
            : names[0].replaceAll(RegExp(r'\s'), '') + " (${names[1]})";
        courseName = courseName.trim();

        if (tdList[4] == '') tdList[4] = '0.0';

        /// 整理其余的Course信息，并与Arrange匹配
        var credit = double.parse(tdList[4]).toStringAsFixed(1);
        var teacherList = tdList[5].split(',');
        var campus = '';
        if (tr.contains("北洋园"))
          campus = "北洋园";
        else if (tr.contains("卫津路")) campus = "卫津路";
        var weeks = tdList[6].replaceAll(RegExp(r'\s'), '');
        var roomList = tdList[8].matches(r'[\S]+');
        var roomIndex = 0;

        var course = Course.spider(courseName, classId, courseId, credit,
            campus, weeks, teacherList, []);

        arrangeList.forEach((arrange) {
          /// "体育D\s(体适能)"这门课，course中的名称为"体育D\s(体适能)"，arrange中的名称为"体育D"
          /// 不能用courseName.contains(arrange.courseName)来判断，否则就会把"机器学习"和"机器学习综合实践"这样的课算在一起
          if (courseName != arrange.name &&
              !_judgeSubtitle(courseName, arrange.name!)) return;

          /// 有些个别课没有教室信息，此时roomList.length = 2
          if (roomList.length > roomIndex) {
            arrange.location = roomList[roomIndex].replaceAll("<br/>", '');
            roomIndex += 2; // step为2用来跳过roomList匹配到的 “<br/>”
          }

          /// 补全当前arrange老师的职称
          for (int i = 0; i < arrange.teacherList.length; i++) {
            teacherList.forEach((t) {
              if (t.contains(arrange.teacherList[i])) {
                arrange.teacherList[i] = t;
              }
            });
          }

          course.arrangeList.add(arrange);
        });
        courseList.add(course);
      });
      // 空结果
      if (courseList.isEmpty) {
        if (!_isEmptyTable(data) ||
            !RegExp(r'\bfillTable\s*\(').hasMatch(data) ||
            data.contains('var teachers')) {
          throw FormatException('无法确认空课表');
        }
      }
      _log('HTML parsing finished. Found ${courseList.length} courses.');

      return courseList;
    } catch (e) {
      _log('Error during HTML parsing: $e');
      throw WpyDioException(error: '解析课程数据出错，请重新尝试');
    }
  }

  /// 判断s1的格式是否为 "${s2} ${某subtitle}"
  static bool _judgeSubtitle(String s1, String s2) {
    var titles = s1.split(' ');
    return titles.length > 1 ? titles[0] == s2 : false;
  }

  /// 爬取考表信息
  static void fetchExam(
      {required OnResult<List<Exam>> onResult,
      required OnFailure onFailure}) async {
    _log('Starting to fetch exam...');
    try {
      var response = await ClassesService.spiderDio
          .get("https://classes.tju.edu.cn/eams/stdExamTable!examTable.action");
      _log('Exam data received. Checking session...');

      final data = response.data.toString();
      _checkSession(data);
      var exams = <Exam>[];
      final tbody = _tableBody.firstMatch(data)?.group(1);
      if (tbody == null) throw FormatException('缺少考表');
      List<String> trList = tbody.split("</tr><tr>");
      trList.forEach((tr) {
        List<String> tdList = tr.matches(r'(?<=<td>)[^]*?(?=</td>)');
        tdList = tdList
            .map((e) =>
                e.contains('color') ? e.match(r'(?<=>)[^]*?(?=</font)') : e)
            .toList();
        if (tdList.length < 9) return;
        var date = tdList[3];
        if (date.isNotEmpty &&
            date != '时间未安排' &&
            DateTime.tryParse(date) == null) {
          date = '时间未安排';
        }
        var ext = (tdList.length > 9 && tdList[8] != '正常') ? tdList[9] : '';
        exams.add(Exam(tdList[0], tdList[1], tdList[2], date, tdList[5],
            tdList[6], tdList[7], tdList[8], ext));
      });
      if (exams.isEmpty && !_isEmptyTable(data)) {
        throw FormatException('无法确认空考表');
      }
      onResult(exams);
    } catch (e) {
      onFailure(
          e is DioException ? e : WpyDioException(error: '解析考表数据出错，请重新尝试'));
    }
  }
}
