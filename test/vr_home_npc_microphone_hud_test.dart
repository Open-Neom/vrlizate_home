import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/src/spatial/vr_demo_library_model.dart';
import 'package:vrlizate_home/src/spatial/vr_home_npc_microphone_hud.dart';
import 'package:vrlizate_home/src/spatial/vr_home_spatial_bindings.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart';

void main() {
  const opening = 'Preparando micrófono…';
  const listening = 'Escuchando · X para terminar';
  for (final handheld in [true, false]) {
    testWidgets(
      'NPC microphone opens, listens and finishes in ${handheld ? 'handheld' : 'stereo'}',
      (tester) async {
        final previousMode = vrHandheldConsoleMode.value;
        vrHandheldConsoleMode.value = handheld;
        addTearDown(() => vrHandheldConsoleMode.value = previousMode);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(880, 396);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final phase = ValueNotifier(VrHomeNpcMicrophoneState.idle);
        addTearDown(phase.dispose);
        var finished = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(1.6)),
                child: Scaffold(
                  body: VrHomeNpcMicrophoneHud(
                    state: phase,
                    idleChild: const Text('X · Hablar'),
                    onFinish: () {
                      finished++;
                      phase.value = VrHomeNpcMicrophoneState.idle;
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('X · Hablar'), findsOneWidget);

        phase.value = VrHomeNpcMicrophoneState.opening;
        await tester.pump();
        final copies = handheld ? 1 : 2;
        expect(find.text(opening), findsNWidgets(copies));
        expect(find.text(listening), findsNothing);
        expect(find.text('X · Hablar'), findsNothing);
        await tester.tap(find.text(opening).first);
        expect(finished, 0);

        phase.value = VrHomeNpcMicrophoneState.listening;
        await tester.pump();
        final instructions = find.text(listening);
        expect(instructions, findsNWidgets(copies));
        expect(find.text(opening), findsNothing);
        expect(find.bySemanticsLabel(listening), findsOneWidget);
        for (var eye = 0; eye < copies; eye++) {
          final text = instructions.at(eye);
          final bounds = tester.getRect(text);
          expect(bounds.left, greaterThanOrEqualTo(eye * 880 / copies));
          expect(bounds.right, lessThanOrEqualTo((eye + 1) * 880 / copies));
          expect(bounds.bottom, lessThan(396));
          expect(
            tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
          );
        }
        await tester.tap(instructions.last);
        await tester.pump();
        expect(finished, 1);
        expect(find.text(listening), findsNothing);
        expect(find.text('X · Hablar'), findsOneWidget);

        // A failed start returns directly to idle without claiming to listen.
        phase.value = VrHomeNpcMicrophoneState.opening;
        await tester.pump();
        phase.value = VrHomeNpcMicrophoneState.idle;
        await tester.pump();
        expect(find.text(listening), findsNothing);
        expect(find.text('X · Hablar'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'confirmed listening takes precedence while host initialization completes',
    () {
      var opening = false;
      var listening = false;
      final remote = VrRemoteControllerService();
      addTearDown(remote.dispose);
      final host = VrHomeSpatialBindings(
        catalog: VrDemoCatalog(const []),
        remoteController: remote,
        onLaunch: (_, _) async {},
        npcOpeningMicrophone: () => opening,
        npcListening: () => listening,
      );
      expect(host.npcMicrophoneState, VrHomeNpcMicrophoneState.idle);
      opening = true;
      expect(host.npcMicrophoneState, VrHomeNpcMicrophoneState.opening);
      listening = true;
      expect(host.npcMicrophoneState, VrHomeNpcMicrophoneState.listening);
      opening = false;
      expect(host.npcMicrophoneState, VrHomeNpcMicrophoneState.listening);
      listening = false;
      expect(host.npcMicrophoneState, VrHomeNpcMicrophoneState.idle);
    },
  );
}
