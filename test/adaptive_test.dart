import 'dart:ui';

import 'package:djoutik_tv/core/adaptive.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<BuildContext> screen(
    WidgetTester tester,
    Size size, [
    List<DisplayFeature> features = const [],
  ]) async {
    late BuildContext found;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: size, displayFeatures: features),
        child: Builder(
          builder: (context) {
            found = context;
            return const SizedBox();
          },
        ),
      ),
    );
    return found;
  }

  DisplayFeature fold(Rect bounds, DisplayFeatureState state) => DisplayFeature(
    bounds: bounds,
    type: DisplayFeatureType.fold,
    state: state,
  );

  testWidgets('only the open fold counts as wide', (tester) async {
    expect((await screen(tester, const Size(750, 832))).wide, isTrue);
    expect((await screen(tester, const Size(832, 750))).wide, isTrue);
    expect((await screen(tester, const Size(870, 597))).wide, isTrue);
    expect((await screen(tester, const Size(444, 701))).wide, isFalse);
    expect((await screen(tester, const Size(701, 444))).wide, isFalse);
    expect((await screen(tester, const Size(411, 960))).wide, isFalse);
    expect((await screen(tester, const Size(960, 411))).wide, isFalse);
    expect((await screen(tester, const Size(370, 832))).wide, isFalse);
  });

  testWidgets('tabletop needs a half-folded, horizontal crease', (
    tester,
  ) async {
    const across = Rect.fromLTWH(0, 375, 832, 0);
    const down = Rect.fromLTWH(375, 0, 0, 832);
    const half = DisplayFeatureState.postureHalfOpened;
    const flat = DisplayFeatureState.postureFlat;
    const size = Size(832, 750);
    expect(
      (await screen(tester, size, [fold(across, half)])).tabletopFold,
      across,
    );
    expect(
      (await screen(tester, size, [fold(across, flat)])).tabletopFold,
      isNull,
    );
    expect(
      (await screen(tester, size, [fold(down, half)])).tabletopFold,
      isNull,
    );
    expect((await screen(tester, size)).tabletopFold, isNull);
  });
}
