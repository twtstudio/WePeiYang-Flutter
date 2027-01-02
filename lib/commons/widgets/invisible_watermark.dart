import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

/// 常驻全屏隐形水印层。
///
/// 通过极低透明度的黑/白双色交错平铺，将当前登录用户的湖底 UID 嵌入屏幕渲染帧中：
/// - 日常浏览时肉眼几乎不可见（单通道像素差约 3~4 个灰阶）；
/// - 系统截屏后，通过色阶拉伸或局部直方图均衡（见 `scripts/extract_watermark.py`）可清晰还原 UID；
/// - 双色交错确保纯白浅色页、纯黑深色页及彩色背景均保留有效水印信号；
/// - 使用离屏 Tile 纹理 + [ui.ImageShader] 平铺 + [RepaintBoundary]，滚动时无额外重绘开销；
/// - 外层包裹 [IgnorePointer] 与 [ExcludeSemantics]，不拦截手势且不干扰无障碍读屏。
class InvisibleWatermarkOverlay extends StatelessWidget {
  const InvisibleWatermarkOverlay({
    super.key,
    required this.child,
    this.uidListenable,
    this.enabled = true,
    this.darkInkAlpha = defaultDarkInkAlpha,
    this.lightInkAlpha = defaultLightInkAlpha,
    this.darkModeLightInkAlpha = defaultDarkModeLightInkAlpha,
  });

  /// 浅色/彩色背景上生效的黑色微差透明度（白底 255 -> 251，Δ ≈ 4）。
  static const double defaultDarkInkAlpha = 0.016;

  /// 浅色模式下的白色微差透明度（彩色/深色卡片上保留信号）。
  static const double defaultLightInkAlpha = 0.014;

  /// 深色模式下的白色微差透明度（纯黑 OLED 0 -> 3，Δ ≈ 3，避免泛灰）。
  static const double defaultDarkModeLightInkAlpha = 0.012;

  final Widget child;

  /// 水印 UID 数据源，默认监听 [CommonPreferences.lakeUidNotifier]。
  final ValueListenable<String>? uidListenable;

  /// 是否启用隐形水印。
  final bool enabled;

  final double darkInkAlpha;
  final double lightInkAlpha;
  final double darkModeLightInkAlpha;

  /// 规范化水印展示文本；未登录或 UID 无效时返回 `null`（不绘制）。
  static String? formatWatermarkText(String rawUid) {
    final trimmed = rawUid.trim();
    if (trimmed.isEmpty ||
        trimmed == '0' ||
        trimmed.toLowerCase() == 'null') {
      return null;
    }
    return 'UID $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;

    final listenable = uidListenable ?? CommonPreferences.lakeUidNotifier;
    return ValueListenableBuilder<String>(
      valueListenable: listenable,
      child: child,
      builder: (context, rawUid, stableChild) {
        final text = formatWatermarkText(rawUid);
        if (text == null) return stableChild!;

        final brightness =
            WpyTheme.maybeOf(context)?.brightness ?? Theme.of(context).brightness;
        final effectiveLightAlpha = brightness == Brightness.dark
            ? darkModeLightInkAlpha
            : lightInkAlpha;

        return Stack(
          fit: StackFit.passthrough,
          children: [
            stableChild!,
            Positioned.fill(
              child: IgnorePointer(
                ignoring: true,
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: _TiledWatermarkLayer(
                      text: text,
                      darkInkAlpha: darkInkAlpha,
                      lightInkAlpha: effectiveLightAlpha,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TiledWatermarkLayer extends StatefulWidget {
  const _TiledWatermarkLayer({
    required this.text,
    required this.darkInkAlpha,
    required this.lightInkAlpha,
  });

  final String text;
  final double darkInkAlpha;
  final double lightInkAlpha;

  @override
  State<_TiledWatermarkLayer> createState() => _TiledWatermarkLayerState();
}

class _TiledWatermarkLayerState extends State<_TiledWatermarkLayer> {
  static const double _tileWidth = 180.0;
  static const double _tileHeight = 120.0;
  static const double _rotationRadians = -25.0 * math.pi / 180.0;
  static const double _fontSize = 15.0;

  ui.Image? _tileImage;
  double _tileDpr = 1.0;
  String? _cachedText;
  double? _cachedDarkAlpha;
  double? _cachedLightAlpha;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureTileImage();
  }

  @override
  void didUpdateWidget(covariant _TiledWatermarkLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureTileImage();
  }

  @override
  void dispose() {
    _tileImage?.dispose();
    _tileImage = null;
    super.dispose();
  }

  void _ensureTileImage() {
    final rawDpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final dpr = rawDpr.clamp(1.0, 3.0).toDouble();

    if (_tileImage != null &&
        _cachedText == widget.text &&
        _cachedDarkAlpha == widget.darkInkAlpha &&
        _cachedLightAlpha == widget.lightInkAlpha &&
        _tileDpr == dpr) {
      return;
    }

    final previous = _tileImage;
    _tileImage = _buildTileImage(
      text: widget.text,
      darkAlpha: widget.darkInkAlpha,
      lightAlpha: widget.lightInkAlpha,
      dpr: dpr,
    );
    previous?.dispose();

    _tileDpr = dpr;
    _cachedText = widget.text;
    _cachedDarkAlpha = widget.darkInkAlpha;
    _cachedLightAlpha = widget.lightInkAlpha;
  }

  ui.Image _buildTileImage({
    required String text,
    required double darkAlpha,
    required double lightAlpha,
    required double dpr,
  }) {
    final physW = math.max(1, (_tileWidth * dpr).round());
    final physH = math.max(1, (_tileHeight * dpr).round());

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      Rect.fromLTWH(0, 0, physW.toDouble(), physH.toDouble()),
    );
    canvas.scale(dpr, dpr);
    canvas.clipRect(const Rect.fromLTWH(0, 0, _tileWidth, _tileHeight));

    final darkParagraph = _buildParagraph(
      text,
      Colors.black.withValues(alpha: darkAlpha),
    );
    final lightParagraph = _buildParagraph(
      text,
      Colors.white.withValues(alpha: lightAlpha),
    );

    // 跨相邻 Tile 边缘补绘，确保旋转后的文字在平铺接缝处完全无缝、不截断。
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final offsetX = dx * _tileWidth;
        final offsetY = dy * _tileHeight;
        _drawRotatedParagraph(
          canvas,
          darkParagraph,
          Offset(offsetX + _tileWidth * 0.25, offsetY + _tileHeight * 0.25),
        );
        _drawRotatedParagraph(
          canvas,
          lightParagraph,
          Offset(offsetX + _tileWidth * 0.75, offsetY + _tileHeight * 0.75),
        );
      }
    }

    darkParagraph.dispose();
    lightParagraph.dispose();

    final picture = recorder.endRecording();
    final image = picture.toImageSync(physW, physH);
    picture.dispose();
    return image;
  }

  ui.Paragraph _buildParagraph(String text, Color color) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.left,
        maxLines: 1,
      ),
    )
      ..pushStyle(
        ui.TextStyle(
          color: color,
          fontSize: _fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      )
      ..addText(text);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: _tileWidth));
  }

  void _drawRotatedParagraph(
    ui.Canvas canvas,
    ui.Paragraph paragraph,
    Offset center,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_rotationRadians);
    canvas.drawParagraph(
      paragraph,
      Offset(-paragraph.maxIntrinsicWidth / 2, -paragraph.height / 2),
    );
    canvas.restore();
  }

  @override
  Widget build(BuildContext context) {
    final image = _tileImage;
    if (image == null) return const SizedBox.shrink();

    return CustomPaint(
      isComplex: true,
      willChange: false,
      painter: _TiledWatermarkPainter(tileImage: image, dpr: _tileDpr),
      size: Size.infinite,
    );
  }
}

class _TiledWatermarkPainter extends CustomPainter {
  _TiledWatermarkPainter({
    required this.tileImage,
    required this.dpr,
  });

  final ui.Image tileImage;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final scale = 1.0 / dpr;
    final matrix = Float64List.fromList(<double>[
      scale, 0, 0, 0,
      0, scale, 0, 0,
      0, 0, 1, 0,
      0, 0, 0, 1,
    ]);

    final paint = Paint()
      ..shader = ui.ImageShader(
        tileImage,
        ui.TileMode.repeated,
        ui.TileMode.repeated,
        matrix,
      );

    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _TiledWatermarkPainter oldDelegate) {
    return oldDelegate.tileImage != tileImage || oldDelegate.dpr != dpr;
  }
}
