import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/widgets.dart';

extension Adaptive on BuildContext {
  bool get wide => MediaQuery.sizeOf(this).shortestSide >= 520;

  double get textGrowth =>
      math.max(1, MediaQuery.textScalerOf(this).scale(14) / 14);

  bool get largeText => textGrowth > 1.3;

  Rect? get tabletopFold {
    for (final f in MediaQuery.displayFeaturesOf(this)) {
      if (f.state == DisplayFeatureState.postureHalfOpened &&
          f.bounds.width > f.bounds.height) {
        return f.bounds;
      }
    }
    return null;
  }
}
