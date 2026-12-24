import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:adaptive_platform_ui/src/widgets/ios26/ios26_native_toolbar.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<bool> dispatch(WidgetTester tester, String name, MethodCall call) async {
  var handled = false;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    name,
    const StandardMethodCodec().encodeMethodCall(call),
    (response) {
      handled = response != null;
    },
  );
  return handled;
}

void main() {
  testWidgets('hidden and disposed toolbars release their channels', (
    tester,
  ) async {
    final ids = <int>[];
    var taps = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async {
        if (call.method == 'create') ids.add(call.arguments['id'] as int);
        return null;
      },
    );
    Future<void> show(bool visible) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: Center(
              child: IOS26NativeToolbar(
                showNativeView: visible,
                onLeadingTap: () => taps++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<bool> tap(int id) => dispatch(
      tester,
      'adaptive_platform_ui/ios26_toolbar_$id',
      const MethodCall('onLeadingTapped'),
    );
    for (var i = 0; i < 50; i++) {
      await show(true);
      expect(await tap(ids.last), isTrue);
      await show(false);
      expect(await tap(ids.last), isFalse);
    }
    await show(true);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(ids, hasLength(51));
    for (final id in ids) {
      expect(await tap(id), isFalse);
    }
    expect(taps, 50);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  const channel = MethodChannel('adaptive_platform_ui/native_tab_bar');
  const tabs = [NativeTabConfig(title: 'Search', isSearchTab: true)];
  Future<bool> cancel(WidgetTester tester) =>
      dispatch(tester, channel.name, const MethodCall('onSearchCancelled'));
  testWidgets(
    'disable removes search callbacks and re-enable installs fresh ones',
    (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => null,
      );
      final events = <int>[];
      for (var i = 0; i < 50; i++) {
        await IOS26NativeSearchTabBar.enable(
          tabs: tabs,
          onSearchCancelled: () => events.add(i),
        );
        expect(await cancel(tester), isTrue);
        await IOS26NativeSearchTabBar.disable();
        expect(await cancel(tester), isFalse);
      }
      expect(events, List.generate(50, (i) => i));
    },
  );
  testWidgets('failed activation releases the search callback', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'unavailable'),
    );
    await expectLater(
      IOS26NativeSearchTabBar.enable(tabs: tabs),
      throwsA(isA<PlatformException>()),
    );
    expect(await cancel(tester), isFalse);
  });
}
