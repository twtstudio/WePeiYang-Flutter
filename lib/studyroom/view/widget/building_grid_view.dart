import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/util/text_util.dart';
import 'package:we_pei_yang_flutter/commons/widgets/colored_icon.dart';
import 'package:we_pei_yang_flutter/commons/widgets/loading.dart';
import 'package:we_pei_yang_flutter/commons/widgets/scroll_synchronizer.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_models.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_provider.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_router.dart';
import 'package:we_pei_yang_flutter/studyroom/util/studyroom_images.dart';

import '../../../commons/widgets/ios_window_viewport.dart';
import '../../../commons/widgets/w_button.dart';

class BuildingGridViewWidget extends StatelessWidget {
  const BuildingGridViewWidget({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<CampusProvider>(builder: (_, data, __) {
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: Builder(
            key: ValueKey((data.id, data.buildingLoaded)),
            builder: (context) {
              if (!data.buildingLoaded) return Loading();

              if (data.buildings.isEmpty) {
                return Center(
                  child: Text('暂无数据',
                      style: TextUtil.base.PingFangSC.label(context).sp(14)),
                );
              }

              return BuildingGrid(data.buildings);
            }),
        transitionBuilder: (child, animation) {
          return FadeTransition(opacity: animation, child: child);
        },
      );
    });
  }
}

class BuildingGrid extends StatefulWidget {
  final List<Building> list;
  const BuildingGrid(this.list, {super.key});

  @override
  State<BuildingGrid> createState() => _BuildingGridState();
}

class _BuildingGridState extends State<BuildingGrid> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final duo = IosWindowControls.isDuoOf(context);
      final wide = duo && box.maxWidth >= 580.w && box.maxWidth >= 480;
      final gap = wide ? 10.w : 0.0;
      final columns = wide
          ? (box.maxWidth / math.max(158.w, 122)).floor().clamp(2, 6)
          : (box.maxWidth / 80.w).ceil().clamp(1, 6);
      final line = MediaQuery.textScalerOf(context).scale(wide ? 14.sp : 10.sp);
      return SynchronizedScrollArea(
        inner: _scroll,
        builder: (context, physics) => GridView.builder(
          controller: _scroll,
          physics: physics,
          padding: duo ? EdgeInsets.zero : null,
          gridDelegate: duo
              ? SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: wide
                      ? math.max(64.h, 2.8 * line + 12)
                      : math.max(96.h, 54.h + 8.h + 3.4 * line + 2),
                )
              : SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 80.w, childAspectRatio: 0.7),
          itemCount: widget.list.length,
          itemBuilder: (context, index) =>
              _BuildingItem(widget.list[index], wide: wide, duo: duo),
        ),
      );
    });
  }
}

class _BuildingItem extends StatelessWidget {
  const _BuildingItem(this.building, {required this.wide, required this.duo});
  final Building building;
  final bool wide;
  final bool duo;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final label = Text(building.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style:
            TextUtil.base.Swis.primaryAction(context).w400.sp(wide ? 13 : 10),
        textAlign: wide ? TextAlign.start : TextAlign.center);
    final special = building.name == '南开大学';
    final icon = ColoredIcon(
        special ? StudyroomImages.collectedBuilding : StudyroomImages.building,
        key: ValueKey(special),
        color: special ? const Color(0xff7e0c6e) : theme.primary,
        width: wide
            ? 40.w
            : duo
                ? 54.w
                : null);
    return WButton(
      onPressed: () => Navigator.pushNamed(context, StudyRoomRouter.building,
          arguments: building.id),
      child: wide
          ? Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                    theme
                        .get(WpyColorKey.primaryActionColor)
                        .withValues(alpha: .055),
                    theme.get(WpyColorKey.primaryBackgroundColor)),
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Row(children: [
                icon,
                SizedBox(width: 8.w),
                Expanded(child: label)
              ]),
            )
          : Align(
              alignment: Alignment.topCenter,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (duo)
                  SizedBox(height: 54.h, child: icon)
                else
                  Flexible(child: SizedBox(height: 54.h, child: icon)),
                SizedBox(height: 8.h),
                if (duo) Flexible(child: label) else label,
              ])),
    );
  }
}
