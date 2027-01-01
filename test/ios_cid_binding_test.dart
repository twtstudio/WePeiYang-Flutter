import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:we_pei_yang_flutter/commons/channel/push/push_manager.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PushManager manager;
  late Completer<bool> firstResponse;
  late bool secondUploadSucceeds;
  late List<(String?, String)> requests;

  void login(String user) {
    CommonPreferences.userNumber.value = user;
    CommonPreferences.isLogin.value = true;
  }

  Future<void> bindIosCid(String cid) =>
      manager.updateCid(cid, iosUser: CommonPreferences.userNumber.value);

  void cacheBindingForB() {
    CommonPreferences.pushUser.value = 'B';
    CommonPreferences.pushCid.value = 'device';
    CommonPreferences.pushTime.value = DateTime.now().toIso8601String();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CommonPreferences.init();
    login('A');
    firstResponse = Completer<bool>();
    secondUploadSucceeds = true;
    requests = [];
    manager = PushManager((cid, {iosUser}) async {
      requests.add((iosUser, cid));
      if (requests.length == 1) return firstResponse.future;
      if (requests.length == 2) return secondUploadSucceeds;
      return true;
    });
  });

  tearDown(() => manager.dispose());

  for (final success in [true, false]) {
    test('A 上报${success ? "成功" : "失败"}后，仍为 B 绑定相同 CID', () async {
      final finished = bindIosCid('device');
      login('B');
      await bindIosCid('device');
      expect(requests, [('A', 'device')]);

      firstResponse.complete(success);
      await finished;
      expect(requests, [('A', 'device'), ('B', 'device')]);
      expect(CommonPreferences.pushUser.value, 'B');
      expect(CommonPreferences.pushCid.value, 'device');
    });
  }

  test('连续换号只保留最后的账号和 CID', () async {
    final finished = bindIosCid('old');
    login('B');
    await bindIosCid('old');
    login('C');
    await bindIosCid('new');
    firstResponse.complete(true);
    await finished;
    expect(requests, [('A', 'old'), ('C', 'new')]);
    expect(CommonPreferences.pushUser.value, 'C');
    expect(CommonPreferences.pushCid.value, 'new');
  });

  test('切回有近期缓存的账号时，仍要覆盖刚完成的旧账号绑定', () async {
    cacheBindingForB();
    final finished = bindIosCid('device');
    login('B');
    await bindIosCid('device');
    firstResponse.complete(true);
    await finished;
    expect(requests, [('A', 'device'), ('B', 'device')]);
  });

  test('A 的请求先于 B 的首页回调完成时，B 的旧缓存不能阻止重新绑定', () async {
    cacheBindingForB();
    final finished = bindIosCid('device');
    login('B');
    firstResponse.complete(true);
    await finished;

    await bindIosCid('device');
    expect(requests, [('A', 'device'), ('B', 'device')]);
    expect(CommonPreferences.pushUser.value, 'B');
  });

  test('切回 B 后首次覆盖绑定失败，下次仍可重试', () async {
    cacheBindingForB();
    secondUploadSucceeds = false;
    final finished = bindIosCid('device');
    login('B');
    await bindIosCid('device');
    firstResponse.complete(true);
    await finished;

    await bindIosCid('device');
    expect(requests, [('A', 'device'), ('B', 'device'), ('B', 'device')]);
    expect(CommonPreferences.pushUser.value, 'B');
  });

  test('旧首页迟到的 CID 不能替换新账号的待发请求', () async {
    final finished = bindIosCid('old');
    login('B');
    await bindIosCid('new');
    await manager.updateCid('stale', iosUser: 'A');
    firstResponse.complete(true);
    await finished;
    expect(requests, [('A', 'old'), ('B', 'new')]);
  });

  test('退出登录后取消待发请求，旧响应不写入缓存', () async {
    final finished = bindIosCid('old');
    login('B');
    await bindIosCid('new');
    CommonPreferences.clearAllPrefs();
    firstResponse.complete(true);
    await finished;
    expect(requests, [('A', 'old')]);
    expect(CommonPreferences.pushUser.value, isEmpty);
    expect(CommonPreferences.pushCid.value, isEmpty);
  });

  test('账号已切换但新首页尚未收到 CID 时，旧响应不写入缓存', () async {
    final finished = bindIosCid('old');
    login('B');
    firstResponse.complete(true);
    await finished;
    expect(CommonPreferences.pushUser.value, isEmpty);
    expect(CommonPreferences.pushCid.value, isEmpty);
  });

  test('重复回调不重复上报，三天后或 CID 变化时重新上报', () async {
    final finished = bindIosCid('device');
    await bindIosCid('device');
    firstResponse.complete(true);
    await finished;
    await bindIosCid('device');
    expect(requests, [('A', 'device')]);

    CommonPreferences.pushTime.value =
        DateTime.now().subtract(const Duration(days: 3)).toIso8601String();
    await bindIosCid('device');
    await bindIosCid('changed');
    expect(requests, [('A', 'device'), ('A', 'device'), ('A', 'changed')]);
  });

  test('空 CID 和退出登录后的回调不发送请求', () async {
    await bindIosCid('');
    CommonPreferences.clearAllPrefs();
    await bindIosCid('device');
    expect(requests, isEmpty);
  });

  test('上报失败不写成功缓存，下次仍可上报', () async {
    firstResponse.complete(false);
    await bindIosCid('device');
    expect(CommonPreferences.pushCid.value, isEmpty);
    await bindIosCid('device');
    expect(requests, [('A', 'device'), ('A', 'device')]);
    expect(CommonPreferences.pushCid.value, 'device');
  });

  test('非 iOS 路径不传 iOS 账号标记，保留原有缓存规则', () async {
    firstResponse.complete(true);
    await manager.updateCid('device');
    await manager.updateCid('device');
    login('B');
    await manager.updateCid('device');
    expect(requests, [(null, 'device'), (null, 'device')]);
    expect(CommonPreferences.pushUser.value, 'B');
  });
}
