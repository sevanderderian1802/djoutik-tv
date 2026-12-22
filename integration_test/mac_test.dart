import 'package:djoutik_tv/core/platform.dart';
import 'package:djoutik_tv/core/state.dart';
import 'package:djoutik_tv/core/ui.dart';
import 'package:djoutik_tv/features/trailers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('keychain, full screen and trailers work on the Mac', (
    tester,
  ) async {
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    const store = DeviceSecretStore();
    await store.write('integration_check', 'saved');
    expect(await store.read('integration_check'), 'saved');
    await store.write('integration_check', '');

    await tester.pumpWidget(
      Language(
        code: 'en',
        child: MaterialApp(
          theme: buildTheme(),
          home: const TrailerScreen(videoKey: 'aqz-KE-bpKQ', title: 'Trailer'),
        ),
      ),
    );
    final before = tester.view.physicalSize;
    await wait(9);
    expect(find.text('This trailer only plays on YouTube'), findsNothing);

    PlatformBridge.toggleFullScreen();
    await wait(3);
    expect(tester.view.physicalSize.height, greaterThan(before.height));
    expect(await PlatformBridge.leaveFullScreen(), isTrue);
    await wait(3);
    expect(await PlatformBridge.leaveFullScreen(), isFalse);
  });
}
