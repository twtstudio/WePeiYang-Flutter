import 'dart:math' as math;
import 'dart:ui' show DisplayFeature;

import 'package:flutter/widgets.dart';

/// Express the window metrics in the child's coordinate space. Flutter's
/// removeDisplayFeatures already trims padding and keyboard insets, but keeps
/// feature coordinates and the window size in their original space.
MediaQueryData mediaQueryForViewport(MediaQueryData data, Rect viewport) {
  if (viewport == (Offset.zero & data.size)) return data;
  return data.removeDisplayFeatures(viewport).copyWith(
        size: viewport.size,
        displayFeatures: [
          for (final feature in data.displayFeatures)
            // A zero-width folding line inside the viewport is still meaningful.
            if (feature.bounds.right > viewport.left &&
                feature.bounds.left < viewport.right &&
                feature.bounds.bottom > viewport.top &&
                feature.bounds.top < viewport.bottom)
              DisplayFeature(
                bounds:
                    feature.bounds.intersect(viewport).shift(-viewport.topLeft),
                type: feature.type,
                state: feature.state,
              ),
        ],
        systemGestureInsets: EdgeInsets.fromLTRB(
          math.max(0, data.systemGestureInsets.left - viewport.left),
          math.max(0, data.systemGestureInsets.top - viewport.top),
          math.max(
              0,
              data.systemGestureInsets.right -
                  (data.size.width - viewport.right)),
          math.max(
              0,
              data.systemGestureInsets.bottom -
                  (data.size.height - viewport.bottom)),
        ),
      );
}
