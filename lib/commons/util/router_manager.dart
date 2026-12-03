import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/auth/auth_router.dart';
import 'package:we_pei_yang_flutter/auth/view/message/message_router.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/test/test_router.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';
import 'package:we_pei_yang_flutter/feedback/feedback_router.dart';
import 'package:we_pei_yang_flutter/gpa/gpa_router.dart';
import 'package:we_pei_yang_flutter/home/home_router.dart';
import 'package:we_pei_yang_flutter/lost_and_found/lost_and_found_router.dart';
import 'package:we_pei_yang_flutter/schedule/schedule_router.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_router.dart';

export 'package:we_pei_yang_flutter/auth/auth_router.dart';
export 'package:we_pei_yang_flutter/feedback/feedback_router.dart';
export 'package:we_pei_yang_flutter/gpa/gpa_router.dart';
export 'package:we_pei_yang_flutter/home/home_router.dart';
export 'package:we_pei_yang_flutter/schedule/schedule_router.dart';

/// WePeiYangApp Route统一管理
class RouterManager {
  static final Map<String, Widget Function(dynamic arguments)> _routers = {};

  static Route<dynamic> create(RouteSettings settings) {
    // 平行视界：宽屏时从首页打开的页面在右栏显示，首页收缩到左栏
    PaneNavigatorObserver.anchorRouteName = HomeRouter.home;

    /// 这里添加其他模块的routers
    if (_routers.isEmpty) {
      _routers.addAll(AuthRouter.routers);
      _routers.addAll(FeedbackRouter.routers);
      _routers.addAll(GPARouter.routers);
      _routers.addAll(HomeRouter.routers);
      _routers.addAll(StudyRoomRouter.routers);
      _routers.addAll(ScheduleRouter.routers);
      _routers.addAll(MessageRouter.routers);
      _routers.addAll(TestRouter.routers);
      _routers.addAll(LAFRouter.routers);
    }
    final routeName = settings.name;
    final builder = routeName == null ? null : _routers[routeName];
    if (builder != null) {
      return PaneRoute(
          edgeToEdge: routeName == HomeRouter.home || routeName!.startsWith('login/'),
          builder: (ctx) => builder(settings.arguments), settings: settings);
    }

    if (!_isExternalEntryRoute(routeName)) {
      debugPrint('Unknown route: $routeName');
      return PaneRoute(
          builder: (_) => _UnknownRoutePage(routeName: routeName),
          settings: settings);
    }

    final fallbackName =
        CommonPreferences.isLogin.value ? HomeRouter.home : AuthRouter.login;
    debugPrint('Unknown external route: $routeName, fallback to $fallbackName');
    return PaneRoute(
        edgeToEdge: true,
        builder: (ctx) => _routers[fallbackName]!(null),
        settings: RouteSettings(name: fallbackName));
  }

  static bool _isExternalEntryRoute(String? routeName) {
    if (routeName == null) return false;
    final uri = Uri.tryParse(routeName);
    if (uri?.scheme == 'wpy' &&
        (uri?.host == 'wpy.app' || uri?.host == 'school_project')) {
      return true;
    }
    return routeName.startsWith('/open') ||
        routeName.startsWith('/post') ||
        routeName.startsWith('/entryQr') ||
        routeName.startsWith('/schedule');
  }
}

class _UnknownRoutePage extends StatelessWidget {
  const _UnknownRoutePage({required this.routeName});

  final String? routeName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Text('Unknown route: ${routeName ?? 'null'}'),
      ),
    );
  }
}
