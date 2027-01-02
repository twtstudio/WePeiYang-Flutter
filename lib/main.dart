import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:provider/provider.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';
import 'package:we_pei_yang_flutter/commons/platform/ohos.dart';
import 'package:we_pei_yang_flutter/commons/font/font_loader.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/token/lake_token_manager.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';
import 'package:we_pei_yang_flutter/commons/widgets/invisible_watermark.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';
import 'package:we_pei_yang_flutter/commons/widgets/colored_icon.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';
import 'package:we_pei_yang_flutter/studyroom/model/studyroom_provider.dart';
import 'package:we_pei_yang_flutter/xiaotian/model/xiaotian_state.dart';
import 'package:window_manager/window_manager.dart';

import 'auth/network/auth_service.dart';
import 'auth/network/message_service.dart';
import 'auth/network/splash_service.dart';
import 'auth/view/message/message_router.dart';
import 'auth/view/privacy/privacy_dialog.dart';
import 'commons/channel/local_setting/local_setting.dart';
import 'commons/channel/push/push_manager.dart';
import 'commons/channel/remote_config/remote_config_manager.dart';
import 'commons/channel/statistics/umeng_statistics.dart';
import 'commons/environment/config.dart';
import 'commons/local/animation_provider.dart';
import 'commons/network/wpy_dio.dart';
import 'commons/preferences/common_prefs.dart';
import 'commons/themes/wpy_theme.dart';
import 'commons/update/update_manager.dart';
import 'commons/util/log/log.dart';
import 'commons/util/navigator_observers.dart';
import 'commons/util/router_manager.dart';
import 'commons/util/storage_util.dart';
import 'commons/util/text_util.dart';
import 'commons/util/toast_provider.dart';
import 'commons/widgets/wpy_pic.dart';
import 'feedback/model/feedback_providers.dart';
import 'feedback/network/post.dart';
import 'gpa/model/gpa_notifier.dart';
import 'lost_and_found/module/lost_and_found_providers.dart';
import 'message/model/message_provider.dart';
import 'schedule/model/course_provider.dart';
import 'schedule/model/exam_provider.dart';
import 'schedule/schedule_providers.dart';

/// 应用入口
final _entry = WePeiYangApp();

void main() async {
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // 在应用首次读取偏好和目录前，先注册鸿蒙平台实现。
    await initializeOhosPlatform(WePeiYangApp.navigatorState);

    /// 初始化环境变量
    EnvConfig.init();
    await StorageUtil.init();

    /// 初始化日志文件持久化（重启不丢、可导出）
    await initAppLogger();

    /// 高刷
    if (Platform.isAndroid) {
      unawaited(FlutterDisplayMode.setHighRefreshRate().catchError((_) {
        Log.i('设备不支持高刷新率', tag: 'app');
      }));
    }

    /// 设置桌面端窗口适配, 依赖为 window_manager
    if (Platform.isWindows) {
      await windowManager.ensureInitialized();

      WindowOptions windowOptions = WindowOptions(
        // 页面按竖屏手机设计，高度太小会放不下
        minimumSize: Size(360, 640),
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        titleBarStyle: TitleBarStyle.normal,
      );
      windowManager.waitUntilReadyToShow(windowOptions, () async {
        await windowManager.show();
        await windowManager.focus();
      });
    } else if (Platform.isLinux) {
      // Linux runner 在首帧渲染后自行显示窗口，这里只限制最小尺寸
      await windowManager.ensureInitialized();
      await windowManager.setMinimumSize(const Size(360, 640));
    }

    /// 临时缓存超过1GB时，打开应用自动清理缓存
    const maxCacheSize = 1024 * 1024 * 1024;
    try {
      final cacheSize = await StorageUtil.getTemporaryCacheSize();
      if (cacheSize > maxCacheSize) {
        await StorageUtil.clearTemporaryCache();
      }
    } catch (e, stack) {
      Log.e(e, stack, 'cache');
    }

    /// 初始化sharedPreference
    await CommonPreferences.init();
    if (isOhos && !CommonPreferences.firstPrivacy.value) {
      await UmengCommonSdk.initCommon();
    }

    /// 初始化Connectivity
    NetStatusListener.init();

    /// 初始化高德API 暂时干掉 之后重新启用
    // await AmapLocation.instance.updatePrivacyAgree(true);
    // await AmapLocation.instance.updatePrivacyShow(true);
    // await AmapLocation.instance
    //     .init(iosKey: '02b9aee6190b4afe20b0ddd7ec0eb374');

    WpyTheme.init();

    /// 设置哪天微北洋全部变灰
    var now = DateTime.now().toLocal();
    var importantDates = [
      DateTime(now.year, 5, 12),
      DateTime(now.year, 12, 13),
    ];
    bool isSpecialDate = importantDates.any((date) =>
        date.year == now.year &&
        date.month == now.month &&
        date.day == now.day);

    if (isSpecialDate) {
      runApp(
        ColorFiltered(
          colorFilter: ColorFilter.mode(Colors.white, BlendMode.color),
          child: _entry,
        ),
      );
    } else {
      runApp(_entry);
    }

    /// 设置沉浸式状态栏
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark.copyWith(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.light,
    ));

    /// Flutter framework 的同步错误 → 统一汇入 talker
    FlutterError.onError = (FlutterErrorDetails details) {
      appTalker.handle(
          details.exception, details.stack, details.summary.toString());
    };

    /// engine / 平台层的异步错误（zone 兜不住的那部分）
    PlatformDispatcher.instance.onError = (error, stack) {
      appTalker.handle(error, stack);
      return true;
    };
  }, (Object error, StackTrace stack) {
    /// 所有未捕获的 sync & async 错误都到这里
    appTalker.handle(error, stack);
  });
}

String _shortcutActionType = "";
String _shortcutResumeActionType = "";
bool _iosPrivacyConfirmed = false;

String? _routeForShortcutAction(String actionType) {
  return switch (actionType) {
    "com.twt.service.courses" => ScheduleRouter.course,
    "com.twt.service.qr" => HomeRouter.casQR,
    _ => null,
  };
}

// iOS 快捷操作；Android 桌面长按入口走原生 Intent -> eventList。
Future<void> _listenForIosShortcutActions() async {
  if (!Platform.isIOS) return;
  const methodChannel = MethodChannel('com.twt.service/shortcutItem');
  // Dart端的方法监听
  methodChannel.setMethodCallHandler((MethodCall call) async {
    switch (call.method) {
      case 'onShortcutAction':
        _shortcutActionType = call.arguments;
        _shortcutResumeActionType = call.arguments;
        break;
      default:
        Log.w('未处理的 shortcut 方法: ${call.method}', tag: 'app');
    }
  });
}

final _messageChannel = MethodChannel('com.twt.service/message');
final _pushChannel = MethodChannel('com.twt.service/push');

void _listenForNativeEvents(BuildContext context) {
  if (!Platform.isAndroid && !isOhos) return;
  _messageChannel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'eventChanged':
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          checkEventList(context);
        });
        if (isOhos) WidgetsBinding.instance.ensureVisualUpdate();
        break;
      default:
        print('No action for ${call.method}');
    }
  });
}

class IntentEvent {
  static const FeedbackPostPage = 1;
  static const FeedbackSummaryPage = 2;
  static const WBYMailBox = 3;
  static const SchedulePage = 4;
  static const UpdateDialog = 5;
  static const EntryQrPage = 6;
  static const MailboxPage = 7;
  static const NoSuchEvent = -1;
}

Future<void> checkEventList(BuildContext context) async {
  if (Platform.isIOS) return;
  final navigator = WePeiYangApp.navigatorState.currentState;
  if (navigator == null) return;
  // 首页就绪后再取走原生事件，避免冷启动时丢失卡片或通知跳转。
  if (isOhos &&
      (!CommonPreferences.isLogin.value ||
          !PageStackObserver.pageStack.contains(HomeRouter.home))) {
    return;
  }

  try {
    final eventMap =
        await _messageChannel.invokeMapMethod<String, dynamic>("getLastEvent");
    if (eventMap == null) {
      return;
    }
    switch (eventMap['event']) {
      case IntentEvent.FeedbackPostPage:
        navigator.pushNamed(
          FeedbackRouter.detail,
          arguments: Post.nullExceptId(eventMap['data']),
        );
        break;
      case IntentEvent.FeedbackSummaryPage:
        navigator.pushNamed(FeedbackRouter.summary);
        break;
      case IntentEvent.WBYMailBox:
        final data = eventMap['data'];
        if (data is! Map) return;
        navigator.pushNamed(
          MessageRouter.mailPage,
          arguments: UserMail.fromJson(data),
        );
        break;
      case IntentEvent.SchedulePage:
        if (!PageStackObserver.pageStack.contains(ScheduleRouter.course)) {
          navigator.pushNamed(ScheduleRouter.course);
        }
        break;
      case IntentEvent.UpdateDialog:
        // final data = eventMap['data'] as Map;
        // final versionCode = data['versionCode'] ?? 0;
        // final fixCode = data['fixCode'] ?? 0;
        // final url = data['url'] ?? "";
        // TODO
        break;
      case IntentEvent.EntryQrPage:
        if (!PageStackObserver.pageStack.contains(HomeRouter.casQR)) {
          navigator.pushNamed(HomeRouter.casQR);
        }
        break;
      case IntentEvent.MailboxPage:
        if (!PageStackObserver.pageStack.contains(AuthRouter.mailbox)) {
          navigator.pushNamed(AuthRouter.mailbox);
        }
        break;
      default:
    }
  } catch (error, stack) {
    appTalker.handle(error, stack, 'checkEventList failed');
  }
}

class WePeiYangApp extends StatefulWidget {

  /// 用于全局获取当前context
  static final GlobalKey<NavigatorState> navigatorState = GlobalKey();

  @override
  WePeiYangAppState createState() => WePeiYangAppState();
}

class WePeiYangAppState extends State<WePeiYangApp>
    with WidgetsBindingObserver {
  @override
  void dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      var baseContext =
          WePeiYangApp.navigatorState.currentState?.overlay?.context ?? context;

      WbyFontLoader.initFonts();
      ToastProvider.init(baseContext);
      TextUtil.init(baseContext);
      // iOS 要等本次隐私授权完成；其他平台仍在首帧刷新。
      if (!Platform.isIOS && CommonPreferences.token.value != '') {
        LakeTokenManager().refreshToken();
      }
    });
    SchedulerBinding.instance.platformDispatcher.onPlatformBrightnessChanged =
        _onBrightnessChanged;
    _listenForIosShortcutActions();
    _listenForNativeEvents(context);
  }

  void _onBrightnessChanged() async {
    await Future.delayed(Duration(milliseconds: 400));
    if (!mounted) return;
    WpyTheme.updateAutoDarkTheme(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (Platform.isIOS && _iosPrivacyConfirmed) {
        final shortcutRoute =
            _routeForShortcutAction(_shortcutResumeActionType);
        if (shortcutRoute != null) {
          WePeiYangApp.navigatorState.currentState?.pushNamed(shortcutRoute);
          _shortcutResumeActionType = "";
        }
      }
      checkEventList(context);
      WpyTheme.updateAutoDarkTheme(context);
    }
  }

  showDialog(String content) {
    if (content.isNotEmpty) {
      showMessageDialog(
        WePeiYangApp.navigatorState.currentState?.overlay?.context ?? context,
        content,
      );
    } else {
      throw PlatformException(
          code: 'error', message: '失败', details: 'content is null');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) => RemoteConfig()..getRemoteConfig()),
        ChangeNotifierProvider(create: (_) => GPANotifier()),
        ChangeNotifierProvider(create: (_) => PushManager()),
        ChangeNotifierProvider(create: (_) => UpdateManager()),
        ChangeNotifierProvider(lazy: false, create: (_) => AnimationProvider()),
        ChangeNotifierProvider(create: (_) => xiaotianChatState()),
        ...scheduleProviders,
        ...studyroomProviders,
        ...feedbackProviders,
        ...lostAndFoundProviders,
        ChangeNotifierProvider(
          create: (context) {
            var messageProvider = MessageProvider()..refreshFeedbackCount();
            _pushChannel
              ..setMethodCallHandler((call) async {
                switch (call.method) {
                  case 'refreshFeedbackMessageCount':
                    await messageProvider.refreshFeedbackCount();
                    return "success";
                  case 'showMessageDialogOnlyText':
                    String content = call.arguments['data'];
                    showDialog(content);
                    break;
                }
              });
            return messageProvider;
          },
        ),
      ],
      child: Builder(builder: (context) {
        // 获取友盟在线参数
        if (CommonPreferences.firstPrivacy.value == false) {
          context.read<RemoteConfig>().getRemoteConfig();
        }

        //TODO:每年春节都判断一次
        // if(!CommonPreferences.happenSpring.value) {
        //   globalTheme.value = RedScheme();
        //   CommonPreferences.happenSpring.value = true;
        // }

        return ListenableBuilder(
            listenable: Listenable.merge(
                [
                  globalTheme,
                  CommonPreferences.predictiveBackNotifier,
                  CommonPreferences.parallelViewNotifier,
                  CommonPreferences.allowRotationNotifier,
                ]),
            builder: (context, _) {
              return WpyTheme(
                themeData: globalTheme.value,
                // 手机竖屏保持原 390x844 设计稿；平板/折叠屏/桌面按 Material 3 大屏规范等比缩放，
                // 宽屏时开启平行视界（左栏首页、右栏二级页面），见 AdaptiveViewport / PaneRoute
                child: AdaptiveViewport(
                    allowSplit: CommonPreferences.parallelViewNotifier.value,
                    forceAllowRotation:
                        CommonPreferences.allowRotationNotifier.value,
                    child: Builder(builder: (context) {
                      const child = SplashScreen();
                      return RefreshConfiguration(
                        // https://docs.fluttercn.cn/release/breaking-changes/spring-description-underdamped
                        // Flutter 3.32 修复了欠阻尼弹簧公式(issue#163858/PR#165017)，
                        // 使 pull_to_refresh 默认弹簧(mass2.2/stiff150/damping16)松手后出现
                        // 明显过冲回弹（3.19 无此效果）。用官方迁移公式恢复 3.19 手感：
                        //   new_m=1, new_c=c*m=35.2, new_k=(4(k/m)-(c/m)^2+(c*m)^2)/4=364.72
                        springDescription: const SpringDescription(
                            mass: 1.0, stiffness: 364.72, damping: 35.2),
                        child: MaterialApp(
                        debugShowCheckedModeBanner: false,
                        color: WpyTheme.of(context).primary,
                        theme: ThemeData(
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            brightness: WpyTheme.of(context).brightness,
                            primaryColor: WpyTheme.of(context).primary,
                            pageTransitionsTheme: PageTransitionsTheme(
                              builders: {
                                TargetPlatform.android:
                                    CommonPreferences.predictiveBack.value
                                        ? const PredictiveBackPageTransitionsBuilder()
                                        : const ZoomPageTransitionsBuilder(),
                                TargetPlatform.iOS:
                                    const CupertinoPageTransitionsBuilder(),
                                TargetPlatform.macOS:
                                    const CupertinoPageTransitionsBuilder(),
                                TargetPlatform.windows:
                                    const ZoomPageTransitionsBuilder(),
                                TargetPlatform.linux:
                                    const ZoomPageTransitionsBuilder(),
                              },
                            ),
                            switchTheme: SwitchThemeData(
                              thumbColor: WidgetStateProperty.all(
                                  WpyTheme.of(context).primary),
                              trackColor: WidgetStateProperty.all(
                                  WpyTheme.of(context).primary),
                              trackOutlineWidth: WidgetStateProperty.all(1),
                              trackOutlineColor: WidgetStateProperty.all(
                                  WpyTheme.of(context)
                                      .get(WpyColorKey.oldHintColor)),
                            )),
                        title: '微北洋',
                        navigatorKey: WePeiYangApp.navigatorState,
                        onGenerateRoute: RouterManager.create,
                        navigatorObservers: [
                          PaneNavigatorObserver.instance,
                          AppRouteAnalysis(),
                          PageStackObserver(),
                          FlutterSmartDialog.observer
                        ],
                        home: child,
                        // builder: (context, child) => Overlay(
                        //   initialEntries: [
                        //     if (child != null) ...[
                        //       OverlayEntry(
                        //         builder: (context) => child,
                        //       ),
                        //     ],
                        //   ],
                        // ),
                        builder: _appBuilder,
                        // builder: FToastBuilder(),
                        ),
                      );
                    })),
              );
            });
      }),
    );
  }

  late final TransitionBuilder _smartDialogBuilder =
      FlutterSmartDialog.init(builder: _builder);

  Widget _appBuilder(BuildContext context, Widget? child) {
    return InvisibleWatermarkOverlay(
      child: _smartDialogBuilder(context, child),
    );
  }

  Widget _builder(BuildContext context, Widget? child) {
    // 点击空白区域取消TextField焦点
    return GestureDetector(
      child: child,
      onTapUp: (_) {
        FocusScopeNode currentFocus = FocusScope.of(context);
        if (!currentFocus.hasPrimaryFocus &&
            currentFocus.focusedChild != null) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
      },
    );
  }
}

/// 启动页Widget
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  /// 远程开屏图地址；为空时显示本地默认 logo。
  String? _remoteUrl;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _appInitProcess();
      _loadSplashIcon();
    });
  }

  Future<void> _loadSplashIcon() async {
    try {
      final url = await SplashService.getSplashUrl(
        isDarkMode: WpyTheme.of(context).brightness == Brightness.dark,
      );
      if (!mounted || _hasNavigated || url == null || url.isEmpty) return;

      // precacheImage失败时也会完成，只有图片加载成功才切换
      var failed = false;
      await precacheImage(
        CachedNetworkImageProvider(url),
        context,
        onError: (_, __) => failed = true,
      );
      if (!mounted || _hasNavigated || failed) return;
      setState(() => _remoteUrl = url);
    } catch (_) {
      // 忽略：保持本地默认开屏图。
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = WpyTheme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDarkMode ? Colors.black : Colors.white;

    final Widget content;
    if (_remoteUrl != null) {
      // 远程开屏图：整屏铺满，保留原图配色（不做主题着色）。
      content = WpyPic(
        _remoteUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        withHolder: false,
      );
    } else {
      // 本地默认 logo：居中、随主题色着色。
      final asset = isDarkMode
          ? 'assets/images/splash_screen_dark.png'
          : 'assets/images/splash_screen.png';
      content = Padding(
        padding: const EdgeInsets.all(30),
        child: Center(
          child: ColoredIcon(asset, color: WpyTheme.of(context).primary),
        ),
      );
    }

    // 本地图 → 远程图之间用淡入过渡，配合上面的预缓存，切换不闪。
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: Container(
        key: ValueKey(_remoteUrl ?? 'local'),
        color: backgroundColor,
        constraints: const BoxConstraints.expand(),
        child: content,
      ),
    );
  }

  void _handleLaunchShortcut() {
    final route = _routeForShortcutAction(_shortcutActionType);
    if (route == null) return;
    _shortcutActionType = "";
    _shortcutResumeActionType = "";
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WePeiYangApp.navigatorState.currentState?.pushNamed(route);
    });
  }

  void _navigateHome() {
    final didNavigate = _navigateOnce(
      (navigator) =>
          navigator.pushNamedAndRemoveUntil(HomeRouter.home, (route) => false),
    );
    if (!didNavigate) return;
    if (Platform.isIOS) {
      _handleLaunchShortcut();
    }
  }

  void _navigateLogin() {
    _navigateOnce(
        (navigator) => navigator.pushReplacementNamed(AuthRouter.login));
  }

  bool _navigateOnce(void Function(NavigatorState navigator) navigate) {
    if (!mounted || _hasNavigated) return false;
    final navigator = WePeiYangApp.navigatorState.currentState;
    if (navigator == null) return false;
    _hasNavigated = true;
    navigate(navigator);
    return true;
  }

  Future<void> _confirmIosPrivacy() async {
    while (mounted) {
      try {
        if (await UmengCommonSdk.initIosIfAccepted()) return;
        final policy = await rootBundle.loadString('privacy/privacy_content.md');
        if (!mounted) return;
        final accepted = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => PrivacyDialog(policy, confirmStartup: true),
        );
        if (accepted == false) exit(0);
        if (accepted == true && await UmengCommonSdk.acceptIosPrivacy()) return;
      } on Exception catch (error, stack) {
        Log.e(error, stack, 'iOS privacy');
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          content: const Text('无法确认隐私授权，请重试。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _appInitProcess() async {
    if (Platform.isIOS) {
      await _confirmIosPrivacy();
      if (!mounted) return;
      _iosPrivacyConfirmed = true;
      // 避免登录页再次展示历史弹窗。此字段不作为 iOS 授权依据。
      CommonPreferences.firstPrivacy.value = false;
      if (CommonPreferences.token.value != '') {
        LakeTokenManager().refreshToken();
      }
    }
    // 检查更新
    context.read<UpdateManager>().checkUpdate();

    // 恢复截屏和亮度默认值，这两句代码不能放在更早的地方
    LocalSetting.changeSecurity(false);

    /// 这里是为了在修改课程表和gpa的逻辑之后，旧的缓存不会影响新版本逻辑
    if (CommonPreferences.updateTime.value == "") {
      CommonPreferences.updateTime.value = "20221019";
    } else if (CommonPreferences.updateTime.value != "20221019") {
      CommonPreferences.clearAllPrefs();
      _navigateLogin();
      return;
    }

    /// 读取gpa、考表、课程表的缓存
    context.read<GPANotifier>().readPref();
    context.read<ExamProvider>().readPref();
    context.read<CourseProvider>().readPref();

    /// 如果登录过，尝试刷新token
    if (CommonPreferences.isLogin.value &&
        CommonPreferences.token.value != '') {
      await Future.delayed(Duration.zero);
      if (!mounted || _hasNavigated) return;
      AuthService.getInfo(
        onSuccess: _navigateHome,
        onFailure: (_) {
          if (CommonPreferences.account.value != '' &&
              CommonPreferences.password.value != '') {
            /// 如果存过账密，尝试用账密刷新token，无论成功与否均进入主页
            // 自动登录回调可能晚于启动页销毁，先保留应用级的 iOS 推送管理器。
            final iosPush =
                Platform.isIOS && mounted ? context.read<PushManager>() : null;
            AuthService.pwLogin(CommonPreferences.account.value,
                CommonPreferences.password.value,
                onResult: (_) {
                  if (iosPush == null) return;
                  unawaited(iosPush.resumeIosCidBinding().catchError((Object e) {
                    debugPrint('iOS 推送补绑失败：${e.runtimeType}');
                  }));
                },
                onFailure: (_) {});
          }
          _navigateHome();
        },
      );
    } else {
      /// 没登录过的话，多看一会的启动页再跳转到登录页
      await Future.delayed(const Duration(seconds: 1));
      _navigateLogin();
    }
  }
}
