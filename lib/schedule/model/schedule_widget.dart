import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:we_pei_yang_flutter/commons/platform/ohos.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/util/log/log.dart';

import '../extension/logic_extension.dart';
import 'course_provider.dart';
import 'schedule_day_rules.dart';

const _channel = MethodChannel('com.twt.service/widget');

Future<void> syncOhosScheduleWidget(CourseProvider provider) async {
  if (!isOhos) return;
  if (!CommonPreferences.isLogin.value || !CommonPreferences.isBindTju.value) {
    await clearOhosScheduleWidget();
    return;
  }
  // 由 Dart 统一应用调课规则，桌面卡片可在应用退出后按日期读取快照。
  final rules = provider.dayRules;
  final days = <String, List<Map<String, String>>>{};
  final showExperiment = CommonPreferences.isShowExperiment.value;
  for (var week = 1; week <= rules.weekCount; week++) {
    // 学校课程已应用调课规则，自定义课程仍需按周次过滤。
    for (final course in provider.coursesForWeek(week)) {
      for (final arrange in course.arrangeList) {
        if (arrange.weekday < 1 ||
            arrange.weekday > 7 ||
            !arrange.weekList.contains(week)) continue;
        final units = arrange.unitList;
        if (units.isEmpty ||
            units.first < 1 ||
            units.last < units.first ||
            units.last > 12) continue;
        final key = scheduleDateKey(rules.dateFor(week, arrange.weekday));
        (days[key] ??= []).add({
          'name': arrange.isExperiment && showExperiment
              ? '[实验] ${arrange.name ?? course.name}'
              : course.name,
          'location': arrange.location,
          'time': getCourseTime(units),
        });
      }
    }
  }
  for (final courses in days.values) {
    courses.sort((a, b) => a['time']!.compareTo(b['time']!));
  }
  await _publishSnapshot(jsonEncode({
    'nightMode': CommonPreferences.nightMode.value,
    'days': days,
  }));
}

Future<void> clearOhosScheduleWidget() async {
  if (isOhos) await _publishSnapshot('');
}

Future<void> _publishSnapshot(String snapshot) async {
  try {
    await _channel.invokeMethod<void>('refreshScheduleWidget', {
      'snapshot': snapshot,
    });
  } catch (error, stack) {
    Log.e(error, stack, 'schedule');
  }
}
