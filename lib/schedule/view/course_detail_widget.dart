import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/util/text_util.dart';
import 'package:we_pei_yang_flutter/schedule/extension/logic_extension.dart';
import 'package:we_pei_yang_flutter/schedule/extension/ui_extension.dart';
import 'package:we_pei_yang_flutter/schedule/model/course.dart';
import 'package:we_pei_yang_flutter/schedule/model/course_display_segments.dart';
import 'package:we_pei_yang_flutter/schedule/model/course_provider.dart';
import 'package:we_pei_yang_flutter/schedule/model/schedule_day_rules.dart';
import 'day_override_sheet.dart';

import '../../commons/themes/wpy_theme.dart';

/// 课程表每个item之间的垂直、水平间距
const double verStep = 6;
const double horStep = 6;

int get _dayNumber => CommonPreferences.dayNumber.value;

/// 这个Widget包括日期栏和下方的具体课程
class CourseDetailWidget extends StatefulWidget {
  @override
  State<CourseDetailWidget> createState() => _CourseDetailWidgetState();
}

class _CourseDetailWidgetState extends State<CourseDetailWidget> {
  late int _week = context.read<CourseProvider>().selectedWeek;
  bool _firstPage = true;
  late final _controller =
      PageController(initialPage: _week - 1, keepPage: false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final week = context.watch<CourseProvider>().selectedWeek;
    if (week == _week) return;
    _firstPage = false;
    _week = week;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || _week != week) return;
      if ((_controller.page! - (week - 1)).abs() > 1) {
        _controller.jumpToPage(week - 1);
        return;
      }
      _controller.animateToPage(week - 1,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CourseProvider>();
    final week = provider.selectedWeek;
    final courses = getMergedActiveCourses(provider, _dayNumber, week);
    final periods = courses
        .expand((group) => group)
        .fold<int>(8, (count, pair) => max(count, pair.arrange.unitList.last));

    final topPadding = 5.h;
    final gap = 6.h;
    return AnimatedSize(
      alignment: Alignment.topCenter,
      duration: const Duration(milliseconds: 180),
      child: SizedBox(
        height: topPadding +
            _WeekDisplayWidget.height +
            gap +
            _CourseDisplayWidget.heightFor(periods),
        child: PageView.builder(
          controller: _controller,
          physics: const ClampingScrollPhysics(),
          itemCount: provider.weekCount,
          onPageChanged: (index) {
            _firstPage = false;
            _week = index + 1;
            provider.selectedWeek = _week;
          },
          itemBuilder: (context, index) {
            final pageWeek = index + 1;
            final active = pageWeek == week
                ? courses
                : getMergedActiveCourses(provider, _dayNumber, pageWeek);
            return Padding(
              padding: EdgeInsets.fromLTRB(15.w, topPadding, 15.w, 0),
              child: Column(
                children: [
                  _WeekDisplayWidget(pageWeek),
                  SizedBox(height: gap),
                  Expanded(
                    child: _CourseDisplayWidget(active,
                        animate: _firstPage && pageWeek == week),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WeekDisplayWidget extends StatelessWidget {
  const _WeekDisplayWidget(this.week);

  static double get height => 28.h;
  final int week;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CourseProvider>();
    final rules = provider.dayRules;
    final dates =
        List.generate(_dayNumber, (index) => rules.dateFor(week, index + 1));
    final now = scheduleDate(DateTime.now());
    // 每天一格，等分整行
    return Row(
      children: [
        for (var i = 0; i < dates.length; i++) ...[
          if (i > 0) SizedBox(width: horStep),
          Expanded(
            child: _getCard(dates[i], now == dates[i], rules.ruleFor(dates[i])),
          ),
        ],
      ],
    );
  }

  /// 课表更改显示
  Widget _getCard(DateTime date, bool deep, ScheduleDayOverride? rule) =>
      Builder(builder: (context) {
        final label = scheduleDateKey(date).substring(5).replaceAll('-', '/');
        final marker = rule == null
            ? ''
            : rule.isOff
                ? '休'
                : '调';
        final theme = WpyTheme.of(context);
        final action = theme.get(WpyColorKey.primaryActionColor);
        final bright = theme.get(WpyColorKey.brightTextColor);
        return Semantics(
          label: '${scheduleDateKey(date)}$marker，长按调整课表',
          child: GestureDetector(
            onLongPress: () => showDayOverrideSheet(context, date: date),
            child: Container(
              height: height,
              decoration: BoxDecoration(
                  color: bright.withValues(alpha: deep ? 1 : 0.25),
                  borderRadius: BorderRadius.circular(5.r)),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label,
                          style: TextUtil.base.Swis.bold
                              .sp(10)
                              .customColor(deep ? action : bright)),
                      if (rule != null) ...[
                        SizedBox(width: 3.w),
                        Container(
                          width: 14.r,
                          height: 14.r,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: deep ? action : bright,
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                          child: Text(marker,
                              style: TextUtil.base.PingFangSC.bold
                                  .sp(8)
                                  .customColor(deep ? bright : action)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      });
}

class _CourseDisplayWidget extends StatelessWidget {
  const _CourseDisplayWidget(this.activeList, {required this.animate});

  final bool animate;

  final List<List<Pair<Course, int>>> activeList;

  static double heightFor(int periods) =>
      (_singleCourseHeight + verStep) * periods + _middleStep * 2;

  /// 每一节小课对应的高度（据此，每一节大课的高度应为其两倍再加上step）
  static double get _singleCourseHeight => 65.h;

  /// "午休"提示栏的高度
  static double get _middleStep => 40.h;

  @override
  Widget build(BuildContext context) {
    // 每天一列，列宽由下方的 Row + Expanded 均分；这里只按节次计算纵向位置
    final coursesByDay = List.generate(_dayNumber, (_) => <Widget>[]);
    // 添加本周课程
    for (int i = 0; i < activeList.length; i++) {
      int start = activeList[i][0].arrange.unitList.first;
      int end = activeList[i][0].arrange.unitList.last;
      int day = activeList[i][0].arrange.weekday;
      if (day < 1 || day > _dayNumber) continue;
      // 是否不显示内容
      var hide = (activeList[i][0].arrange.showMode == 2);

      var warning = activeList[i][0].arrange.showMode == 1;
      if (activeList[i].length > 1) {
        List<Pair<Course, int>> copy = []..addAll(activeList[i]);
        // 按照短课程优先、时间晚优先、高学分优先来排序
        copy.sort((a, b) {
          // 短课程优先
          var aFirst = a.arrange.unitList.first;
          var aLast = a.arrange.unitList.last;
          var bFirst = b.arrange.unitList.first;
          var bLast = b.arrange.unitList.last;
          var aLen = aLast - aFirst;
          var bLen = bLast - bFirst;
          if (aLen != bLen) return aLen.compareTo(bLen);

          // 时间晚优先
          return bFirst.compareTo(aFirst);
        });
        if (activeList[i][0].first.name == copy[0].first.name) {
          warning = true;
        }
      }

      for (final segment in courseDisplaySegments(start, end)) {
        double top = (segment.start - 1) * (_singleCourseHeight + verStep);
        final height = (segment.end - segment.start + 1) * _singleCourseHeight +
            (segment.end - segment.start) * verStep;
        if (segment.start > 4) top += _middleStep;
        if (segment.start > 8) top += _middleStep;
        if (activeList[i][0].arrange.showMode == 1) top += 6;

        coursesByDay[day - 1].add(Positioned(
          top: top - verStep / 2,
          left: -horStep / 2,
          right: -horStep / 2,
          height: height + verStep,
          child: AnimatedActiveCourse(activeList[i], hide, warning,
              animate: animate, isSinglePeriod: segment.start == segment.end),
        ));
      }
    }
    return Stack(
      children: [
        _breaks(context),
        Positioned.fill(
          child: Row(
            children: [
              for (var d = 0; d < _dayNumber; d++) ...[
                if (d > 0) SizedBox(width: horStep),
                Expanded(
                  child: Stack(
                    clipBehavior: Clip.none,
                    // 靠后的课需要先加入到stack中，所以需要reverse
                    children: coursesByDay[d].reversed.toList(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _breaks(BuildContext context) => Stack(
        children: [
          Positioned(
            left: 0,
            top: 4 * (_singleCourseHeight + verStep),
            right: 0,
            height: _middleStep,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: WpyTheme.of(context)
                    .get(WpyColorKey.brightTextColor)
                    .withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10.r),
              ),
              margin: EdgeInsets.symmetric(vertical: 5.h),
              child: Text("LUNCH BREAK",
                  style: TextUtil.base.w900.bright(context).sp(10)),
            ),
          ),
          Positioned(
            left: 0,
            top: 8 * (_singleCourseHeight + verStep) + _middleStep,
            right: 0,
            height: _middleStep,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: WpyTheme.of(context)
                    .get(WpyColorKey.brightTextColor)
                    .withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10.r),
              ),
              margin: EdgeInsets.symmetric(vertical: 5.h),
              child: Text("DINNER BREAK",
                  style: TextUtil.base.w900.bright(context).sp(10)),
            ),
          ),
        ],
      );
}
