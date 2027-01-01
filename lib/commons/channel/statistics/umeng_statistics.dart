import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:we_pei_yang_flutter/commons/platform/ohos.dart';
import 'package:we_pei_yang_flutter/commons/util/log/log.dart';

class UmengCommonSdk {
  static const MethodChannel _channel =
      const MethodChannel('com.twt.service/umeng_statistics');

  static Future<void> initCommon() async {
    if (Platform.isAndroid || isOhos)
      await _channel.invokeMethod('initCommon').catchError(printError);
  }

  // iOS 使用独立的协议版本。普通启动只能查询已有授权。
  static Future<bool> initIosIfAccepted() async =>
      await _channel.invokeMethod<bool>('initCommon') ?? false;

  static Future<bool> acceptIosPrivacy() async =>
      await _channel.invokeMethod<bool>('acceptPrivacy') ?? false;

  static void onEvent(String event, Map<String, dynamic> properties) {
    List<dynamic> args = [event, properties];
    _channel.invokeMethod('onEvent', args).catchError(printError);
  }

  static void onPageStart(String viewName) {
    _channel
        .invokeMethod('onPageStart', {"page": viewName}).catchError(printError);
  }

  static void onPageEnd(String viewName) {
    _channel
        .invokeMethod('onPageEnd', {"page": viewName}).catchError(printError);
  }

  static void reportError(String error) {
    _channel
        .invokeMethod('reportError', {"error": error}).catchError(printError);
  }

  static void onProfileSignIn(String userID) {
    _channel.invokeMethod(
        'onProfileSignIn', {"userID": userID}).catchError(printError);
  }

  static void onProfileSignOff() {
    _channel.invokeMethod('onProfileSignOff').catchError(printError);
  }

  static void printError(e, s) => Log.e(e, s, 'umeng');
}
