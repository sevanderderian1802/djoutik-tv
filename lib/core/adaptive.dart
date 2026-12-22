import 'dart:ui';

import 'package:flutter/widgets.dart';

extension Adaptive on BuildContext {
  bool get wide => MediaQuery.sizeOf(this).shortestSide >= 600;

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
