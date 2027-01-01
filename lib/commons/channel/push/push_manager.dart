import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:we_pei_yang_flutter/auth/network/auth_service.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';

import 'push_intent.dart';
import 'request_push_dialog.dart';

export 'push_intent.dart';

class PushManager extends ChangeNotifier {
  final Future<bool> Function(String cid, {String? iosUser}) _uploadCid;

  PushManager([this._uploadCid = AuthService.updateCid]) {
    _pushChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'refreshPushPermission':
          openPush = false;
          break;
        default:
          break;
      }
      return Future.value(0);
    });
  }

  bool _openPush = Platform.isIOS ? true : false;

  bool get openPush => _openPush;

  set openPush(bool value) {
    _openPush = value;
    notifyListeners();
  }

  static const Tag = 'PushManager_RequestNotification';

  void showRequestNotificationDialog() {
    SmartDialog.show(
      clickMaskDismiss: false,
      backType: SmartBackType.block,
      tag: Tag,
      builder: (BuildContext context) {
        return RequestPushDialog();
      },
    );
  }

  void closeDialogAndRetryTurnOnPush() {
    SmartDialog.dismiss(status: SmartStatus.dialog, tag: Tag);
    if (Platform.isIOS) {
      openAppSettings();
      return;
    }
    turnOnPushService(() {
      openPush = true;
    }, () {
      ToastProvider.success("可以在设置中打开推送");
    }, () {
      //
    });
  }

  void closeDialogAndTurnOffPush() {
    SmartDialog.dismiss(status: SmartStatus.dialog, tag: Tag);
    turnOffPushService(() {
      openPush = false;
    }, () {
      //
    });
  }

  // 在用户同意隐私协议后，开启个推
  Future<void> initGeTuiSdk() async {
    if (Platform.isAndroid) {
      try {
        final result = await _pushChannel.invokeMethod<String>("initGeTuiSdk");
        switch (result) {
          case 'open push service success':
            openPush = true;
            break;
          case 'refuse open push':
            // 1. 在对话框中选择不打开推送
            // 2. 在推送权限页中不允许通知权限
            // 3. 不允许推送（没有权限或手动关闭）
            openPush = false;
            break;
          case 'showRequestNotificationDialog':
            showRequestNotificationDialog();
            break;
        }
      } on PlatformException catch (e) {
        switch (e.code) {
          case "OPEN_PUSH_SERVICE_ERROR":
            break;
          case "OPEN_NOTIFICATION_CONFIG_PAGE_ERROR":
            break;
          case "CHECK_NOTIFICATION_ENABLE_ERROR":
            break;
          case "INIT_GT_SDK_ERROR":
            break;
          case 'OPEN_REQUEST_NOTIFICATION_DIALOG_ERROR':
            break;
          case 'FATAL_ERROR':
            break;
          default:
            break;
        }
      } catch (e) {
        // TODO
      }
    } else if (Platform.isIOS) {
      await initIosPush();
    }
  }

  AppLifecycleListener? _iosPushLifecycle;
  int _iosCidRevision = 0;

  String? _iosHomeUser;
  String? _latestIosCid;

  bool get _activeIosHome =>
      _iosHomeUser != null &&
      CommonPreferences.isLogin.value &&
      (_iosHomeUser!.isEmpty ||
          _iosHomeUser == CommonPreferences.userNumber.value);

  Future<void> initIosPush() async {
    if (!CommonPreferences.isLogin.value) return;
    final user = CommonPreferences.userNumber.value;
    if (!_activeIosHome) _latestIosCid = null;
    _iosHomeUser = user;
    _iosPushLifecycle?.dispose();
    _iosPushLifecycle = AppLifecycleListener(onShow: () {
      if (_activeIosHome) _refreshIosPush();
    });

    // SDK/监听不依赖学号；只有服务端绑定需要学号。
    _iosCidChannel.setMethodCallHandler((call) async {
      final cid = call.arguments;
      if (call.method != 'onClientId' || cid is! String || cid.isEmpty) return;
      _iosCidRevision++;
      await _acceptIosCid(cid);
    });

    await _refreshIosPush();
  }

  Future<void> _acceptIosCid(String cid) async {
    if (!_activeIosHome) return;
    _latestIosCid = cid;
    await resumeIosCidBinding();
  }

  // Startup password recovery can finish after Home has already mounted.
  Future<void> resumeIosCidBinding() async {
    if (!_activeIosHome) return;
    final user = CommonPreferences.userNumber.value;
    if (user.isEmpty) return;
    _iosHomeUser = user;
    final cid = _latestIosCid;
    if (cid != null) await updateCid(cid, iosUser: user);
  }

  Future<void> _refreshIosPush() async {
    final revision = ++_iosCidRevision;
    try {
      final cid = await _pushChannel.invokeMethod<String>('initGeTuiSdk');
      // 期间若已经收到新 CID 或切换了首页，丢弃迟到的查询结果。
      if (revision == _iosCidRevision && cid != null && cid.isNotEmpty) {
        await _acceptIosCid(cid);
      }
    } on PlatformException catch (error) {
      debugPrint('iOS 推送初始化失败：${error.code}');
    } on MissingPluginException {
      debugPrint('iOS 推送通道尚未就绪');
    }
  }

  @override
  void dispose() {
    _iosHomeUser = null;
    _latestIosCid = null;
    if (_iosPushLifecycle != null) {
      _iosPushLifecycle!.dispose();
      _iosCidRevision++;
      _iosCidChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  // 首页会随换号重建。由应用级的 PushManager 保留最新一次待绑定请求。
  ({String user, String cid})? _pendingIosCid;
  bool _bindingIosCid = false;

  Future<void> updateCid(String cid, {String? iosUser}) async {
    if(cid.isEmpty)return;
    if (iosUser == null) return _uploadIfNeeded(cid);
    if (iosUser.isEmpty || !_isCurrentUser(iosUser)) return;

    _pendingIosCid = (user: iosUser, cid: cid);
    if (_bindingIosCid) return;

    _bindingIosCid = true;
    try {
      while (_pendingIosCid != null) {
        final pending = _pendingIosCid!;
        _pendingIosCid = null;
        if (!_isCurrentUser(pending.user)) break;
        await _uploadIfNeeded(pending.cid, iosUser: pending.user);
      }
    } finally {
      _bindingIosCid = false;
    }
  }

  bool _isCurrentUser(String user) =>
      CommonPreferences.isLogin.value && CommonPreferences.userNumber.value == user;

  Future<void> _uploadIfNeeded(String cid, {String? iosUser}) async {
    final user = CommonPreferences.userNumber.value;
    final now = DateTime.now();
    final lastTime = DateTime.tryParse(CommonPreferences.pushTime.value) ??
        now.subtract(Duration(days: 3));
    if (cid == CommonPreferences.pushCid.value &&
        user == CommonPreferences.pushUser.value &&
        now.difference(lastTime).inDays < 3) return;

    // 请求发出后服务端绑定可能已改变，只有当前账号上报成功才能恢复缓存。
    if (iosUser != null) CommonPreferences.pushUser.clear();
    if (!await _uploadCid(cid, iosUser: iosUser)) return;
    if (iosUser != null && !_isCurrentUser(iosUser)) return;
    CommonPreferences.pushCid.value = cid;
    CommonPreferences.pushUser.value = CommonPreferences.userNumber.value;
    CommonPreferences.pushTime.value = DateFormat('yyyy-MM-dd').format(now);
  }

  // 在设置里，可以手动打开推送
  Future<void> turnOnPushService(
      Function success, Function failure, Function error) async {
    try {
      final result = await _pushChannel.invokeMethod("turnOnPushService");
      switch (result) {
        case 'open push service success':
          openPush = true;
          success();
          break;
        case 'refuse open push':
          openPush = false;
          failure();
          break;
      }
    } on PlatformException catch (e) {
      switch (e.code) {
        case "OPEN_PUSH_SERVICE_ERROR":
          break;
        case "OPEN_NOTIFICATION_CONFIG_PAGE_ERROR":
          break;
        case "CHECK_NOTIFICATION_ENABLE_ERROR":
          break;
        case 'OPEN_REQUEST_NOTIFICATION_DIALOG_ERROR':
          break;
        case 'FATAL_ERROR':
          break;
        default:
          break;
      }
      error();
    } catch (e) {
      error();
    }
  }

  Future<void> turnOffPushService(Function success, Function error) async {
    try {
      await _pushChannel.invokeMethod("turnOffPushService");
      openPush = false;
      success();
    } catch (e) {
      error();
    }
  }

  Future<void> getCurrentCanReceivePush(
      Function(bool) success, Function(Object) error, Function noResult) async {
    try {
      final result =
          await _pushChannel.invokeMethod<bool>("getCurrentCanReceivePush");
      if (result != null) {
        success(result);
      } else {
        noResult.call();
      }
    } catch (e) {
      error(e);
    }
  }

  Future<String?> getCid() async {
    try {
      return await _pushChannel.invokeMethod<String>("getCid");
    } catch (e) {
      return null;
    }
  }

  Future<void> cancelNotification(
      int id, Function success, Function error) async {
    try {
      await _pushChannel.invokeMethod("cancelNotification", {"id", id});
      success();
    } catch (e) {
      error();
    }
  }

  Future<void> cancelAllNotification(Function success, Function error) async {
    try {
      await _pushChannel.invokeMethod("cancelAllNotification");
      success();
    } catch (e) {
      error();
    }
  }

  Future<String?> getIntentUri<T extends PushIntent>(T intent) async {
    try {
      return _pushChannel.invokeMethod<String>(
        "getIntentUri",
        // ignore: invalid_use_of_protected_member
        intent.toMap(),
      );
    } catch (e) {
      return null;
    }
  }
}

const _pushChannel = MethodChannel('com.twt.service/push');
const _iosCidChannel = MethodChannel('com.twt.service/push_client_id');
