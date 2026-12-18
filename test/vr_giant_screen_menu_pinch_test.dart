import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show StereoHeadRig, VrRoomPlane;
import 'package:vrlizate/vrlizate.dart' show VrInputSource, VrSpatialInputState;
import 'package:vrlizate_home/src/spatial/vr_home_library_drag.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart'
    show RemoteControllerState;

void main() {
  group('VrDemoLibraryPanel Giant 3D Screen Pinch-Move & Activation', () {
    Future<VrDemoLibraryPanel> buildPanel({
      required List<String> openedIds,
      required List<String> actions,
    }) {
      final catalog = VrDemoCatalog(const [
        VrDemoLibraryEntry(
          id: 'riviera_rush',
          title: 'Riviera Rush',
          subtitle: 'Carreras costeras',
          category: VrDemoLibraryCategory.games,
          status: VrDemoLibraryStatus.playable,
          accent: 0xFF00E5FF,
          icon: 'motorsport',
          featured: true,
        ),
        VrDemoLibraryEntry(
          id: 'solar_city',
          title: 'Ciudad Solar',
          subtitle: 'Metrópolis ecológica',
          category: VrDemoLibraryCategory.lab,
          status: VrDemoLibraryStatus.playable,
          accent: 0xFF38BDF8,
          icon: 'sun',
          featured: true,
        ),
      ]);
      return VrDemoLibraryPanel.create(
        catalog: catalog,
        onOpen: (e) => openedIds.add(e.id),
        onAction: actions.add,
        boxBuilder: (w, h, d, color) => Node(),
        surfaceBuilder: (art, w, h) async => Node(),
      );
    }

    Iterable<Node> walk(Node root) sync* {
      yield root;
      for (final child in root.children) {
        yield* walk(child);
      }
    }

    test(
      'separates VisionOS move handles from clickable category/card/dock tiles',
      () async {
        final opened = <String>[];
        final actions = <String>[];
        final panel = await buildPanel(openedIds: opened, actions: actions);
        addTearDown(panel.dispose);

        final allNodes = walk(panel.root).toList();
        final moveHandle = allNodes.firstWhere(
          (n) => n.name == 'library_move_handle' && n.raycastable,
        );
        final titleHandle = allNodes.firstWhere(
          (n) => n.name == 'library_title' && n.raycastable,
        );
        final frameHandle = allNodes.firstWhere(
          (n) => n.name == 'library_move_frame' && n.raycastable,
        );
        final cardNode = allNodes.firstWhere(
          (n) => n.name == 'library_demo_riviera_rush' && n.raycastable,
        );

        expect(panel.isMoveHandle(moveHandle), isTrue);
        expect(panel.isMoveHandle(titleHandle), isTrue);
        expect(panel.isMoveHandle(frameHandle), isTrue);
        expect(panel.owns(moveHandle), isFalse);

        // Clicking/pinching an experience card opens it, NOT grabbed as a move handle.
        expect(panel.isMoveHandle(cardNode), isFalse);
        expect(panel.owns(cardNode), isTrue);
        panel.select(cardNode);
        expect(opened, ['riviera_rush']);
      },
    );

    for (final phone in [false, true]) {
      test(
        'A moves only a handle and releases at the new pose, phone=$phone',
        () async {
          final opened = <String>[];
          final panel = await buildPanel(openedIds: opened, actions: []);
          addTearDown(panel.dispose);
          final rig = StereoHeadRig()..eyeCenter.setValues(0, 1.60, 0);
          final eye = rig.eyeCenter.clone();
          panel.moveWithViewerOrientation(
            targetPosition: vm.Vector3(0, 1.60, -2.0),
            viewerEye: eye,
          );
          final start = panel.worldPosition;
          final handle = walk(panel.root).firstWhere(panel.isMoveHandle);
          final card = walk(panel.root).firstWhere(panel.owns);
          final drag = VrHomeLibraryDrag();
          final owner = phone
              ? VrInputSource.remotePhone
              : VrInputSource.gamepad;
          expect(drag.begin(panel, card, owner), isFalse);
          panel.setMoving(true); // A hand already owns the library.
          expect(drag.begin(panel, handle, owner), isTrue);
          expect(drag.active, isFalse);
          panel.setMoving(false);
          expect(drag.begin(panel, handle, owner), isTrue);
          expect(panel.isMoving, isTrue);

          void frame(double axis, {bool disconnect = false}) {
            drag.update(
              dt: .05,
              rig: rig,
              gamepad: VrSpatialInputState()
                ..moveY = phone ? 0 : axis
                ..lookX = phone ? 0 : axis
                ..lookY = phone ? 0 : axis,
              phone: RemoteControllerState(
                orientation: vm.Quaternion.identity(),
                stickY: phone ? axis : 0,
                turnRate: phone ? axis : 0,
                pitchRate: phone ? axis : 0,
                isNeutralized: disconnect,
              ),
              planes: null,
            );
          }

          for (var i = 0; i < 4; i++) {
            frame(1);
          }
          final placed = panel.worldPosition;
          expect((placed - start).dot(rig.screenRight), greaterThan(.15));
          expect(placed.y, greaterThan(start.y + .15));
          expect(
            (placed - eye).length,
            greaterThan((start - eye).length + .20),
          );
          expect(rig.eyeCenter, eye);
          drag.release();
          expect(panel.isMoving, isFalse);
          frame(1);
          expect(panel.worldPosition, placed);
          expect(drag.ownsAxes, isTrue);
          frame(0);
          expect(drag.ownsAxes, isFalse);
          expect(opened, isEmpty);
          if (phone) {
            drag.begin(panel, handle, owner);
            frame(-1, disconnect: true);
            expect(drag.ownsAxes, isFalse);
            expect(panel.isMoving, isFalse);
            expect(panel.worldPosition, placed);
          }
        },
      );
    }

    test(
      'moveWithViewerOrientation moves Giant 3D Screen in X/Y/Z within bounds and keeps worldScale',
      () async {
        final panel = await buildPanel(openedIds: [], actions: []);
        addTearDown(panel.dispose);

        panel.setMoving(true);
        expect(panel.isMoving, isTrue);

        // Move left-and-up and try to push too close (0.4 m) -> clamped to >= 1.35 m.
        panel.moveWithViewerOrientation(
          targetPosition: vm.Vector3(-0.30, 2.15, -0.30),
          viewerEye: vm.Vector3(0, 1.60, 0),
        );
        final posClose = panel.worldPosition;
        final distClose =
            vm.Vector2(posClose.x, posClose.z).length;
        expect(distClose, closeTo(1.35, 1e-3));
        expect(posClose.y, closeTo(2.15, 1e-3));
        expect(
          panel.root.localTransform.getMaxScaleOnAxis(),
          closeTo(VrDemoLibraryPanel.worldScale, 1e-4),
        );

        // Move far right (10 m away, height 5 m) -> clamped to <= 5.80 m and y <= 3.40 m.
        panel.moveWithViewerOrientation(
          targetPosition: vm.Vector3(10.0, 5.0, 0.0),
          viewerEye: vm.Vector3(0, 1.60, 0),
        );
        final posFar = panel.worldPosition;
        expect(posFar.x, closeTo(5.80, 1e-3));
        expect(posFar.y, closeTo(3.40, 1e-3));

        panel.setMoving(false);
        expect(panel.isMoving, isFalse);

        // Dragging near a real ARCore vertical wall magnetically snaps flush!
        final realWall = VrRoomPlane(
          id: 'living_room_wall',
          isVertical: true,
          center: vm.Vector3(0, 1.5, -2.6),
          extentX: 3.4,
          extentZ: 2.5,
          normal: vm.Vector3(0, 0, 1),
        );
        final snap = panel.moveWithWallSnap(
          targetPosition: vm.Vector3(0.15, 1.70, -2.35),
          viewerEye: vm.Vector3(0, 1.60, 0),
          planes: [realWall],
        );
        expect(snap.snapped, isTrue);
        expect(snap.planeId, 'living_room_wall');
        expect(panel.worldPosition.z, closeTo(-2.555, 1e-3));
        expect(
          panel.root.localTransform.getMaxScaleOnAxis(),
          closeTo(VrDemoLibraryPanel.worldScale, 1e-4),
        );
      },
    );
  });
}
