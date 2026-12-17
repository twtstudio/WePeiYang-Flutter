import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

class AnimationProvider extends ChangeNotifier {
  bool _animation = false;

  bool get animation => _animation;

  set animation(bool value) {
    _animation = value;
    notifyListeners();
  }

  static const speeds = [
    (label: '极快', dilation: 0.1),
    (label: '较快', dilation: 0.5),
    (label: '正常', dilation: 1.0),
    (label: '较慢', dilation: 1.5),
    (label: '极慢', dilation: 2.0),
  ];

  AnimationProvider() {
    timeDilation = speeds[speedIndex].dilation;
  }

  int get speedIndex =>
      CommonPreferences.animationSpeedIndex.value.clamp(0, speeds.length - 1);

  set speedIndex(int value) {
    timeDilation = speeds[value].dilation;
    CommonPreferences.animationSpeedIndex.value = value;
    notifyListeners();
  }
}
