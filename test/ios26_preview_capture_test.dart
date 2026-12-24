import 'dart:ui' as ui;

import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('short taps, drags and cancellations skip menu snapshots', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    final messenger = tester.binding.defaultBinaryMessenger;
    int? id;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') id = call.arguments['id'] as int;
      return null;
    });
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 117,
            height: 53,
            child: IOS26ContextMenu(
              actions: [
                AdaptiveContextMenuAction(title: 'Copy', onPressed: () {}),
              ],
              child: const Text('Preview'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(id, isNotNull);
    var previews = 0;
    messenger.setMockMethodCallHandler(
      MethodChannel('adaptive_platform_ui/ios26_context_menu_$id'),
      (call) async {
        if (call.method == 'setPreview') previews++;
        return null;
      },
    );
    final menu = find.byType(IOS26ContextMenu);
    final center = tester.getCenter(menu);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.descendant(of: menu, matching: find.byType(RepaintBoundary)).first,
    );
    final old = ui.Image.onCreate;
    var images = 0;
    ui.Image.onCreate = (image) {
      old?.call(image);
      if (image.width == 117 && image.height == 53) images++;
    };
    addTearDown(() => ui.Image.onCreate = old);
    // A raster job queued after prior snapshots acts as a fence.
    Future<void> flush() async {
      await tester.runAsync(() async {
        final fence = await boundary.toImage(pixelRatio: 0.5);
        await fence.toByteData(format: ui.ImageByteFormat.png);
        fence.dispose();
      });
      await tester.pump();
    }

    for (var i = 0; i < 10; i++) {
      await tester.tapAt(center);
      await tester.pump();
    }
    final drag = await tester.startGesture(center);
    await drag.moveBy(const Offset(0, 40));
    await tester.pump(kPressTimeout);
    await drag.up();
    final cancelled = await tester.startGesture(center);
    await cancelled.cancel();
    await tester.pump(kPressTimeout);
    await flush();
    expect(images, 0);
    expect(previews, 0);
    final hold = await tester.startGesture(center);
    await tester.pump(kPressTimeout);
    await flush();
    await flush();
    expect(images, 1);
    expect(previews, 1);
    await hold.up();
    await tester.startGesture(center);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(kPressTimeout);
    expect(images, 1);
  });
}
