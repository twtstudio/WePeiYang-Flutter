import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/channel/push/push_manager.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const push = MethodChannel('com.twt.service/push');
  const events = MethodChannel('com.twt.service/push_client_id');
  late PushManager manager;
  late List<(String?, String)> requests;
  late bool uploadSucceeds;

  Future<void> returnToForeground() async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> notify(Object? cid) async {
    final message =
        events.codec.encodeMethodCall(MethodCall('onClientId', cid));
    final reply =
        await messenger.handlePlatformMessage(events.name, message, null);
    if (reply != null) events.codec.decodeEnvelope(reply);
  }

  setUp(() async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({});
    await CommonPreferences.init();
    CommonPreferences.isLogin.value = true;
    CommonPreferences.userNumber.value = 'A';
    requests = [];
    uploadSucceeds = true;
    manager = PushManager((cid, {iosUser}) async {
      requests.add((iosUser, cid));
      return uploadSucceeds;
    });
    messenger.setMockMethodCallHandler(push, (call) async {
      expect(call.method, 'initGeTuiSdk');
      return null;
    });
  });

  tearDown(() {
    manager.dispose();
    messenger.setMockMethodCallHandler(push, null);
  });

  test('回前台补报失败的绑定，成功后不再重复上报', () async {
    var checks = 0;
    messenger.setMockMethodCallHandler(push, (_) async {
      checks++;
      return 'device';
    });
    await returnToForeground();
    expect(checks, 0);
    uploadSucceeds = false;
    await manager.initIosPush();
    uploadSucceeds = true;
    await returnToForeground();
    await returnToForeground();
    expect(checks, 3);
    expect(requests, [('A', 'device'), ('A', 'device')]);
    expect(CommonPreferences.pushUser.value, 'A');
  });

  test('换号后仅新首页能恢复推送，退出后不再调用原生初始化', () async {
    var checks = 0;
    messenger.setMockMethodCallHandler(push, (_) async {
      checks++;
      return null;
    });
    await manager.initIosPush();
    CommonPreferences.userNumber.value = 'B';
    await returnToForeground();
    expect(checks, 1);
    await manager.initIosPush();
    await returnToForeground();
    expect(checks, 3);
    CommonPreferences.clearAllPrefs();
    await returnToForeground();
    expect(checks, 3);
  });

  test('离线初始化立即结束，迟到和变化的 CID 均可绑定', () async {
    await manager.initIosPush().timeout(const Duration(seconds: 1));
    await notify(null);
    await notify('');
    expect(requests, isEmpty);
    await notify('first');
    await notify('first');
    await notify('second');
    expect(requests, [('A', 'first'), ('A', 'second')]);
    expect(CommonPreferences.pushCid.value, 'second');
  });

  test('初始化命中 SDK 缓存，后续相同回调不重复上报', () async {
    messenger.setMockMethodCallHandler(push, (_) async => 'cached');
    await manager.initIosPush();
    await notify('cached');
    expect(requests, [('A', 'cached')]);
  });

  test('注册回调早于初始化返回，不允许旧查询覆盖新 CID', () async {
    final initial = Completer<String>();
    messenger.setMockMethodCallHandler(push, (_) => initial.future);
    final started = manager.initIosPush();
    await notify('new');
    initial.complete('old');
    await started;
    expect(requests, [('A', 'new')]);
  });

  test('初始化通道报错后，仍能接收迟到的注册回调', () async {
    messenger.setMockMethodCallHandler(push, (_) async {
      throw PlatformException(code: 'offline');
    });
    await manager.initIosPush();
    await notify('recovered');
    expect(requests, [('A', 'recovered')]);
  });

  test('上报失败后重新上线可补报，成功后同一 CID 不再重复', () async {
    await manager.initIosPush();
    uploadSucceeds = false;
    await notify('device');
    expect(CommonPreferences.pushCid.value, isEmpty);
    uploadSucceeds = true;
    await notify('device');
    await notify('device');
    expect(requests, [('A', 'device'), ('A', 'device')]);
    expect(CommonPreferences.pushUser.value, 'A');
  });

  test('换号后仅新首页接收注册结果，退出后不再绑定', () async {
    await manager.initIosPush();
    CommonPreferences.userNumber.value = 'B';
    await notify('late');
    await manager.initIosPush();
    await notify('current');
    CommonPreferences.clearAllPrefs();
    await notify('afterLogout');
    expect(requests, [('B', 'current')]);
  });

  test('首页重建时，旧初始化结果不能覆盖同账号的新缓存', () async {
    final initial = Completer<String>();
    messenger.setMockMethodCallHandler(push, (_) => initial.future);
    final started = manager.initIosPush();
    messenger.setMockMethodCallHandler(push, (_) async => 'current');
    await manager.initIosPush();
    initial.complete('stale');
    await started;
    expect(requests, [('A', 'current')]);
  });
}
