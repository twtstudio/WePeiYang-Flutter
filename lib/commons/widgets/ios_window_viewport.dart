import 'dart:math' as math;
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'viewport_media_query.dart';

/// Active UIKit reserved regions, expressed in the Flutter view's logical points.
class _IosWindowGeometry {
  _IosWindowGeometry.fromEvent(Map event)
      : isIPhoneDuo = event['isIPhoneDuo'] == true,
        window = Size(
          (event['width'] as num).toDouble(),
          (event['height'] as num).toDouble(),
        ),
        verticalEdge = switch (event['verticalEdge']) {
          'left' => AxisDirection.left,
          'right' => AxisDirection.right,
          _ => null,
        },
        features = [
          for (final region in (event['regions'] as List).cast<Map>())
            DisplayFeature(
              bounds: Rect.fromLTRB(
                (region['left'] as num).toDouble(),
                (region['top'] as num).toDouble(),
                (region['right'] as num).toDouble(),
                (region['bottom'] as num).toDouble(),
              ),
              type: region['kind'] == 'division'
                  ? DisplayFeatureType.fold
                  : DisplayFeatureType.cutout,
              state: region['kind'] == 'division'
                  ? DisplayFeatureState.postureHalfOpened
                  : DisplayFeatureState.unknown,
            ),
        ];

  final Size window;
  final bool isIPhoneDuo;
  final AxisDirection? verticalEdge;
  final List<DisplayFeature> features;

  // A pose change can reach UIKit and the Flutter engine in different frames.
  bool matches(Size size) =>
      (window.width - size.width).abs() < 0.5 &&
      (window.height - size.height).abs() < 0.5;
}

/// The native bar edge is also useful on compact windows, where width alone
/// cannot distinguish the cover display from an ordinary iPhone.
class IosWindowControls extends InheritedWidget {
  const IosWindowControls({
    required this.window,
    required this.content,
    required this.verticalEdge,
    required this.followSystemRotation,
    this.isIPhoneDuo = false,
    required super.child,
    super.key,
  });

  final Size window;
  final Rect content;
  final bool isIPhoneDuo;

  static bool isDuoOf(BuildContext context) =>
      maybeOf(context)?.isIPhoneDuo ?? false;

  static Rect contentOf(BuildContext context, MediaQueryData data) {
    final controls = maybeOf(context);
    return controls != null &&
            controls.isIPhoneDuo &&
            controls.window == data.size
        ? controls.content
        : Offset.zero & data.size;
  }

  /// The usable part of the system column below the clock/camera and above
  /// the home indicator. Use the regular in-page navigation if it cannot fit.
  Rect? tabBarBounds(MediaQueryData data, int count) {
    if (!isIPhoneDuo || verticalEdge == null || data.size != window)
      return null;
    final right = verticalEdge == AxisDirection.right;
    final strip = Rect.fromLTRB(right ? content.right : 0, 0,
        right ? window.width : content.left, window.height);
    const width = 56.0;
    final height = 12.0 + 48.0 * count;
    if (strip.width < width + 8) return null;
    final bottom = window.height -
        math.max(data.viewPadding.bottom, data.viewInsets.bottom) -
        12;
    final pill = Rect.fromLTWH(
        strip.center.dx - width / 2, bottom - height, width, height);
    if (pill.top < data.padding.top + 8 ||
        data.displayFeatures.any(
          (feature) => feature.bounds.inflate(8).overlaps(pill),
        )) return null;
    return pill;
  }

  final AxisDirection? verticalEdge;
  final bool followSystemRotation;

  static IosWindowControls? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<IosWindowControls>();

  @override
  bool updateShouldNotify(IosWindowControls oldWidget) =>
      isIPhoneDuo != oldWidget.isIPhoneDuo ||
      window != oldWidget.window ||
      content != oldWidget.content ||
      verticalEdge != oldWidget.verticalEdge ||
      followSystemRotation != oldWidget.followSystemRotation;
}

/// Keeps legacy page content in the safe column while its route and overlays
/// retain the entire window for backgrounds, modal barriers and system chrome.
class IosWindowContent extends StatelessWidget {
  const IosWindowContent({required this.child, this.enabled = true, super.key});

  final bool enabled;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    final rect = enabled
        ? IosWindowControls.contentOf(context, data)
        : Offset.zero & data.size;
    return Padding(
      padding:
          EdgeInsets.only(left: rect.left, right: data.size.width - rect.right),
      child: MediaQuery(data: mediaQueryForViewport(data, rect), child: child),
    );
  }
}

/// A subtle continuation of the page surface behind system controls. The
/// transparent end starts inside the content column, so there is no seam.
class IosSideWash extends StatelessWidget {
  const IosSideWash({required this.color, super.key});
  final Color color;

  @override
  Widget build(BuildContext context) {
    final controls = IosWindowControls.maybeOf(context);
    final data = MediaQuery.of(context);
    if (controls == null ||
        !controls.isIPhoneDuo ||
        controls.verticalEdge == null ||
        controls.window != data.size) return const SizedBox.shrink();
    final right = controls.verticalEdge == AxisDirection.right;
    final width = right
        ? data.size.width - controls.content.right
        : controls.content.left;
    if (width <= 0) return const SizedBox.shrink();
    return IgnorePointer(
      child: Align(
        alignment: right ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: width + 32,
          decoration: BoxDecoration(
              gradient: LinearGradient(
            begin: right ? Alignment.centerLeft : Alignment.centerRight,
            end: right ? Alignment.centerRight : Alignment.centerLeft,
            colors: [color.withValues(alpha: 0), color.withValues(alpha: 0.10)],
          )),
        ),
      ),
    );
  }
}

class IosWindowViewport extends StatefulWidget {
  const IosWindowViewport({
    required this.backgroundColor,
    required this.child,
    super.key,
  });

  final Color backgroundColor;
  final Widget child;

  @override
  State<IosWindowViewport> createState() => _IosWindowViewportState();
}

class _IosWindowViewportState extends State<IosWindowViewport> {
  static const _channel = EventChannel('com.twt.service/reserved_regions');
  Stream<_IosWindowGeometry>? _events;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      _events = _channel
          .receiveBroadcastStream()
          .map((event) => _IosWindowGeometry.fromEvent(event as Map));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_events == null) return widget.child;
    return StreamBuilder<_IosWindowGeometry>(
      stream: _events,
      builder: (context, snapshot) {
        final data = MediaQuery.of(context);
        final latest = snapshot.data;
        final isDuo = latest?.isIPhoneDuo == true;
        final geometry = latest != null && isDuo && latest.matches(data.size)
            ? latest
            : null;
        final edge = geometry?.verticalEdge;
        final features = [...data.displayFeatures, ...?geometry?.features];

        // Custom Flutter toolbars don't reserve space for UIKit's side status
        // bar. Protect controls even on pages which only consume the top inset.
        var left = data.padding.left;
        var right = data.padding.right;
        for (final feature in features) {
          if (feature.type != DisplayFeatureType.cutout) continue;
          final bounds = feature.bounds;
          if (edge == AxisDirection.left &&
              bounds.center.dx < data.size.width / 2) {
            left = math.max(left, bounds.right);
          } else if (edge == AxisDirection.right &&
              bounds.center.dx > data.size.width / 2) {
            right = math.max(right, data.size.width - bounds.left);
          }
        }
        if (left + right >= data.size.width) {
          left = 0;
          right = 0;
        }
        final content = Rect.fromLTRB(
          left,
          0,
          data.size.width - right,
          data.size.height,
        );
        final windowData = data.copyWith(
          displayFeatures: features,
          padding: data.padding.copyWith(left: left, right: right),
          viewPadding: data.viewPadding.copyWith(
            left: math.max(left, data.viewPadding.left),
            right: math.max(right, data.viewPadding.right),
          ),
        );
        // Keep the engine's unmodified MediaQuery on all other iPhone models.
        final rootData = isDuo ? windowData : data;
        return ColoredBox(
          color: widget.backgroundColor,
          child: MediaQuery(
            data: rootData,
            child: IosWindowControls(
              isIPhoneDuo: isDuo,
              window: data.size,
              content: isDuo ? content : Offset.zero & data.size,
              verticalEdge: edge,
              followSystemRotation:
                  isDuo || (latest == null && !snapshot.hasError),
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}
