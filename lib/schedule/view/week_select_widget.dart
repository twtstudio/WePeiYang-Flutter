import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/util/text_util.dart';
import 'package:we_pei_yang_flutter/schedule/extension/logic_extension.dart';
import 'package:we_pei_yang_flutter/schedule/model/course_provider.dart';

import '../../commons/themes/wpy_theme.dart';

/// 用这两个变量绘制点阵图
const double _cubeSideLength = 6;
const double _spacingLength = 2;

/// 点阵图的宽高
double get _canvasWidth {
  var count = CommonPreferences.dayNumber.value;
  return _cubeSideLength * count + _spacingLength * (count - 1);
}

const double _canvasHeight = _cubeSideLength * 5 + _spacingLength * 4;

/// 星期切换栏
class WeekSelectWidget extends StatefulWidget {
  @override
  State<WeekSelectWidget> createState() => _WeekSelectWidgetState();
}

class _WeekSelectWidgetState extends State<WeekSelectWidget> {
  /// 一行完整显示的周数
  static const _visibleWeeks = 4;
  late final PageController _controller = PageController(
    viewportFraction: 1 / _visibleWeeks,
    initialPage: max(0, context.read<CourseProvider>().selectedWeek - 2),
    keepPage: false,
  );
  int? _selectedWeek;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final week = context.watch<CourseProvider>().selectedWeek;
    final hidden = context.watch<CourseDisplayProvider>().shrink;
    if (hidden || _selectedWeek == week) {
      if (hidden) _selectedWeek = null;
      return;
    }
    _selectedWeek = week;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || _selectedWeek != week) return;
      final first = _controller.page!;
      final index = week - 1;
      if (index >= first && index + 1 <= first + _visibleWeeks) return;
      _controller.animateToPage(
        index < first ? index : week - _visibleWeeks,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var listView = Builder(
      builder: (context) {
        var provider = context.watch<CourseProvider>();

        // 一屏均分显示 [_visibleWeeks] 周，每周在自己的格子里居中，可自由横向滚动
        return PageView.builder(
            controller: _controller,
            padEnds: false,
            pageSnapping: false,
            itemCount: provider.weekCount,
            itemBuilder: (context, i) {
              /// 为了让splash起到遮挡的效果,故而把InkWell放在Stack顶层
              return Center(
                child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Stack(
                  children: [
                    _getContent(provider, i),

                    /// 波纹效果蒙版，加上material使inkwell能在list中显示出来
                    SizedBox(
                      height: _canvasHeight + 20.w,
                      width: _canvasWidth + 25.w,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          radius: 5000,
                          borderRadius: BorderRadius.circular(5.r),
                          splashColor: WpyTheme.of(context)
                              .get(WpyColorKey.primaryBackgroundColor)
                              .withValues(alpha: 0.4),
                          highlightColor: Colors.transparent,
                          onTap: () => provider.selectedWeek = i + 1,
                        ),
                      ),
                    )
                  ],
                ),
                ),
              );
            });
      },
    );

    return Theme(
      data: Theme.of(context).copyWith(
          secondaryHeaderColor:
              WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor)),
      child: Builder(
        builder: (context) {
          var shrink =
              context.select<CourseDisplayProvider, bool>((p) => p.shrink);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: shrink ? 0 : 90.h,
            child: shrink ? SizedBox.shrink() : listView,
          );
        },
      ),
    );
  }

  Widget _getContent(CourseProvider provider, int i) {
    return Column(
      children: [
        Container(
          height: _canvasHeight + 20.h,
          width: _canvasWidth + 25.w,
          alignment: Alignment.center,
          child: Builder(builder: (context) {
            return CustomPaint(
              painter: _WeekSelectPainter(
                  getBoolMatrix(
                      i + 1, provider.weekCount, provider.coursesForWeek(i + 1)),
                  i + 1 == provider.selectedWeek,
                  context: context),
              size: Size(_canvasWidth, _canvasHeight),
            );
          }),
        ),
        SizedBox(height: 3.h),
        Builder(builder: (context) {
          return Text(
            'WEEK ${i + 1}',
            style: TextUtil.base.Swis.w900.sp(10).customColor(
                WpyTheme.of(context)
                    .get(WpyColorKey.brightTextColor)
                    .withValues(
                        alpha: (provider.selectedWeek == i + 1) ? 1.0 : 0.4)),
          );
        })
      ],
    );
  }
}

class _WeekSelectPainter extends CustomPainter {
  final List<List<bool>> _list;
  final bool _selected;

  final BuildContext context;

  _WeekSelectPainter(
    this._list,
    this._selected, {
    required this.context,
  }) {
    if (!_selected) {
      _cubePaint.color = _cubePaint.color.withValues(alpha: 0.4);
      _spacePaint.color = _spacePaint.color.withValues(alpha: 0.4);
    }
  }

  /// 深色cube，代表该点有课
  late final Paint _cubePaint = Paint()
    ..color = WpyTheme.of(context).get(WpyColorKey.scheduleOccupiedColor)
    ..style = PaintingStyle.fill;

  /// 白色cube，代表该点没课
  late final Paint _spacePaint = Paint()
    ..color = WpyTheme.of(context).get(WpyColorKey.brightTextColor)
    ..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    for (var j = 0; j < _list.length; j++) {
      for (var k = 0; k < _list[j].length; k++) {
        var centerX =
            k * (_cubeSideLength + _spacingLength) + _cubeSideLength / 2;
        var centerY =
            j * (_cubeSideLength + _spacingLength) + _cubeSideLength / 2;
        Rect rect = Rect.fromCircle(
            center: Offset(centerX, centerY), radius: _cubeSideLength / 2);
        RRect rRect = RRect.fromRectAndRadius(rect, Radius.circular(2));

        if (_list[j][k]) {
          canvas.drawRRect(rRect, _cubePaint);
        } else {
          canvas.drawRRect(rRect, _spacePaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => true;
}
