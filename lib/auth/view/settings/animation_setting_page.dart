import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:we_pei_yang_flutter/commons/local/animation_provider.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/adaptive_viewport.dart';

import 'app_settings_widgets.dart';

class AnimationSettingPage extends StatefulWidget {
  const AnimationSettingPage({super.key});

  @override
  State<AnimationSettingPage> createState() => _AnimationSettingPageState();
}

class _AnimationSettingPageState extends State<AnimationSettingPage> {
  static const _deviceChannel = MethodChannel('com.twt.service/device_info');

  bool _supportsPredictiveBack = false;

  @override
  void initState() {
    super.initState();
    _checkPredictiveBack();
  }

  Future<void> _checkPredictiveBack() async {
    if (!Platform.isAndroid) return;
    try {
      final info = await _deviceChannel.invokeMethod<Map>('getDeviceInfo');
      final sdkInt = int.tryParse('${info?['sdkInt']}') ?? 0;
      if (mounted && sdkInt >= 34) {
        setState(() => _supportsPredictiveBack = true);
      }
    } catch (_) {
      // 获取不到系统版本时不显示该选项。
    }
  }

  @override
  Widget build(BuildContext context) {
    final animation = context.watch<AnimationProvider>();
    final speedIndex = animation.speedIndex;
    const speeds = AnimationProvider.speeds;
    final speedLabel = speeds[speedIndex].label;
    return AppSettingsPage(
      title: '动画',
      children: [
        AppSettingsSection(
          children: [
            AppSettingsRow(
              title: '动画速度',
              subtitle: speedLabel,
              trailing: SizedBox(
                width: 152.w,
                child: MediaQuery(
                  // Slider 气泡按全局坐标判断是否越界，分栏时也需要完整窗口尺寸
                  data: MediaQuery.of(context).copyWith(
                    size: AdaptiveViewport.of(context).window,
                  ),
                  child: Slider(
                    value: speedIndex.toDouble(),
                    max: (speeds.length - 1).toDouble(),
                    divisions: speeds.length - 1,
                    label: speedLabel,
                    semanticFormatterCallback: (value) =>
                        speeds[value.round()].label,
                    activeColor: WpyTheme.of(context).primary,
                    onChanged: (value) => animation.speedIndex = value.round(),
                  ),
                ),
              ),
            ),
            if (_supportsPredictiveBack)
              AppSettingsToggle(
                title: '预见性返回动画',
                subtitle: '实验性功能，仅在 Android 14 及以上生效',
                value: CommonPreferences.predictiveBack.value,
                onChanged: (value) {
                  setState(() {
                    CommonPreferences.predictiveBack.value = value;
                    CommonPreferences.predictiveBackNotifier.value = value;
                  });
                },
              ),
          ],
        ),
      ],
    );
  }
}
