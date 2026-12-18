import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_home/src/spatial/virtual_home_scene_controller.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show VrLook, VrQualityPreset;

void main() {
  testWidgets(
    'VirtualHomeSceneController Obx reads observable safely when route is hidden',
    (tester) async {
      final ctrl = VirtualHomeSceneController(
        initialLook: VrLook.standard,
        initialLookName: 'Natural',
        initialQuality: VrQualityPreset.high,
        initialHudHidden: false,
        initialFlatConsole: false,
      );
      addTearDown(ctrl.onClose);

      var routeVisible = false;
      var statusBuilds = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                Obx(() {
                  final isDemoActive = ctrl.isDemoActive.value;
                  if (!routeVisible || isDemoActive || ctrl.hudHidden.value) {
                    return const SizedBox.shrink();
                  }
                  statusBuilds++;
                  return Text(ctrl.statusMessage.value);
                }),
                TextButton(
                  onPressed: () => setState(() => routeVisible = true),
                  child: const Text('Show'),
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(statusBuilds, 0);

      // Mutating status while hidden causes zero Obx rebuilds.
      ctrl.setRx(ctrl.statusMessage, 'Hidden update');
      await tester.pump();
      expect(statusBuilds, 0);

      // Revealing the route renders the latest status cleanly.
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.text('Hidden update'), findsOneWidget);
      expect(statusBuilds, 1);

      // Hiding HUD stops status rebuilds immediately.
      ctrl.setRx(ctrl.hudHidden, true);
      await tester.pump();
      ctrl.setRx(ctrl.statusMessage, 'Headset mode');
      await tester.pump();
      expect(statusBuilds, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
