import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  group('All usable benches/sofas/cinema seats & continuous object interaction', () {
    test(
      'Lobby Gallery bench, plaza benches, Social sofas and Cinema seats are all discoverable and walkable',
      () {
        for (final topology in HomePlazaTopology.values) {
          final layout = HomeEcosystemLayout(
            VrHomeEcosystemRoom.defaults,
            topology: topology,
          );
          final space = HomeWalkSpace(
            rooms: layout.rooms,
            boxes: layout.boxes,
            elevations: layout.elevations,
          );

          // 1. The Lobby bench next to VRilio is ALWAYS interactive.
          final lobbyBench = layout.seats.singleWhere(
            (s) => s.id == 'lobby_gallery_bench',
          );
          expect(lobbyBench.label, 'Banca de la Galería');
          expect(lobbyBench.lookAtX, lessThan(lobbyBench.x));
          expect(
            space.canStand(lobbyBench.standUpX, lobbyBench.standUpZ),
            isTrue,
          );

          // Approaching from front center, north end, south end, or direct gaze ray
          // must all detect the Lobby bench effortlessly.
          expect(
            lobbyBench.isFocusedBy(
              vm.Vector3(2.8, 1.6, 3.95),
              vm.Vector3(1, 0, 0),
            ),
            isTrue,
            reason: 'Front-center approach detects Lobby bench',
          );
          expect(
            lobbyBench.isFocusedBy(
              vm.Vector3(2.8, 1.6, 5.2),
              vm.Vector3(0.85, 0, -0.52),
            ),
            isTrue,
            reason: 'Approaching the south end of the 2.1 m Lobby bench works',
          );
          expect(
            lobbyBench.rayIntersects(
              vm.Vector3(1.4, 1.6, 3.95),
              vm.Vector3(0.95, -0.31, 0),
            ),
            isNotNull,
            reason: 'Looking directly down at the bench cushion hits via 3D ray',
          );
          // Facing completely away from the bench must NOT focus it.
          expect(
            lobbyBench.isFocusedBy(
              vm.Vector3(2.8, 1.6, 3.95),
              vm.Vector3(-1, 0, 0),
            ),
            isFalse,
          );

          // 2. Social room sofas and Cinema room seats are auto-discovered.
          final sofas = layout.seats
              .where((s) => s.label.startsWith('Sofá'))
              .toList();
          final cinemaSeats = layout.seats
              .where((s) => s.label.startsWith('Butaca'))
              .toList();
          expect(sofas.length, greaterThanOrEqualTo(2));
          expect(cinemaSeats.length, greaterThanOrEqualTo(4));

          // 3. Every discovered or curated seat has a guaranteed walkable stand-up spot.
          for (final seat in layout.seats) {
            expect(
              space.canStand(seat.standUpX, seat.standUpZ),
              isTrue,
              reason:
                  '${seat.id} (${seat.label}) in $topology must stand up on walkable floor',
            );
          }
        }
      },
    );

    test(
      'empty Lobby layout still registers the main Lobby bench as usable',
      () {
        final emptyLayout = HomeEcosystemLayout(const []);
        expect(
          emptyLayout.seats.any((s) => s.id == 'lobby_gallery_bench'),
          isTrue,
        );
      },
    );

    test(
      'HomeWorldInteractionResolver picks the closest real object type and keeps A/pill consistent',
      () {
        final layout = HomeEcosystemLayout(
          VrHomeEcosystemRoom.defaults,
          topology: HomePlazaTopology.distributedCruciform,
        );
        final lobbyBench = layout.seats.singleWhere(
          (s) => s.id == 'lobby_gallery_bench',
        );
        final cinemaRoom = VrHomeEcosystemRoom.defaults.firstWhere(
          (r) => r.purpose == VrHomeRoomPurpose.cinema,
        );
        const exhibit = HomeExhibit(
          'planet',
          'Planeta Holográfico',
          'earth',
          'science',
          0,
          10,
          0,
          0xFF38BDF8,
        );
        final waypoint = FloorWaypoint(
          id: 'wp_south',
          name: 'Mirador Sur',
          position: vm.Vector3(0, 0, 55),
          color: const Color(0xFF38BDF8),
          node: Node(name: 'wp_south'),
          material: PhysicallyBasedMaterial(),
        );

        // A close bench (1.4 m) MUST win over a distant Library (9.5 m) or
        // a background room terminal / waypoint behind the bench (11.0 m).
        final seatOverLibrary = HomeWorldInteractionResolver.resolve(
          focusedSeat: lobbyBench,
          focusedSeatDistance: 1.4,
          libraryInFront: true,
          libraryDistanceMeters: 9.5,
          hitRoom: cinemaRoom,
          hitDistance: 11.0,
        );
        expect(seatOverLibrary, isNotNull);
        expect(seatOverLibrary!.kind, HomeInteractiveObjectKind.seat);
        expect(seatOverLibrary.primaryActionLabel, 'Sentarse');
        expect(
          seatOverLibrary.contextualPrompt,
          'A · Sentarse · Banca de la Galería',
        );
        expect(seatOverLibrary.seat, same(lobbyBench));

        // Explicit Library D-pad focus still prioritizes Library selection.
        final dpadLibrary = HomeWorldInteractionResolver.resolve(
          focusedSeat: lobbyBench,
          focusedSeatDistance: 1.4,
          libraryInFront: true,
          libraryDpadFocusActive: true,
          libraryDistanceMeters: 3.0,
        );
        expect(dpadLibrary!.kind, HomeInteractiveObjectKind.library);
        expect(dpadLibrary.primaryActionLabel, 'Elegir');

        // A closer NPC (VRilio on final tip) wins over a farther bench.
        final vrilioFinal = HomeWorldInteractionResolver.resolve(
          focusedSeat: lobbyBench,
          focusedSeatDistance: 2.9,
          focusedNpcId: VrHomePlazaTutorial.visitorId,
          focusedNpcName: VrHomePlazaTutorial.name,
          focusedNpcDistance: 1.5,
          npcCurrentlyTalking: true,
          npcLiveText: VrHomePlazaTutorial.steps.last,
          npcVoiceCaption: 'Hablar',
        );
        expect(vrilioFinal!.kind, HomeInteractiveObjectKind.visitorNpc);
        expect(vrilioFinal.primaryActionLabel, 'Repetir');
        expect(vrilioFinal.contextualPrompt, contains('A · Repetir'));

        // Seated state offers B · Levantarse, and still allows chatting with a close NPC.
        final seatedAlone = HomeWorldInteractionResolver.resolve(
          seatedSeat: lobbyBench,
        );
        expect(seatedAlone!.kind, HomeInteractiveObjectKind.seat);
        expect(seatedAlone.seated, isTrue);
        expect(
          seatedAlone.contextualPrompt,
          'B · Levantarse · Banca de la Galería',
        );

        final seatedTalkingNpc = HomeWorldInteractionResolver.resolve(
          seatedSeat: lobbyBench,
          focusedNpcId: 'plaza_social_0_a',
          focusedNpcName: 'Camila',
          focusedNpcDistance: 2.4,
          npcVoiceCaption: 'Hablar',
        );
        expect(seatedTalkingNpc!.kind, HomeInteractiveObjectKind.visitorNpc);
        expect(seatedTalkingNpc.seated, isTrue);
        expect(seatedTalkingNpc.primaryActionLabel, 'Saludar');
        expect(seatedTalkingNpc.contextualPrompt, contains('B · Levantarse'));

        // Raycasted exhibit, portal room, and waypoint resolve their exact object types.
        final exhibitTarget = HomeWorldInteractionResolver.resolve(
          hitExhibit: exhibit,
          hitDistance: 2.2,
        );
        expect(exhibitTarget!.kind, HomeInteractiveObjectKind.exhibit);
        expect(exhibitTarget.primaryActionLabel, 'Abrir');

        final portalTarget = HomeWorldInteractionResolver.resolve(
          hitRoom: cinemaRoom,
          hitDistance: 3.1,
        );
        expect(portalTarget!.kind, HomeInteractiveObjectKind.portalRoom);
        expect(portalTarget.primaryActionLabel, 'Entrar');

        final waypointTarget = HomeWorldInteractionResolver.resolve(
          hitWaypoint: waypoint,
          hitDistance: 8.5,
        );
        expect(waypointTarget!.kind, HomeInteractiveObjectKind.waypoint);
        expect(waypointTarget.primaryActionLabel, 'Ir allí');

        // Standing inside an experience room without direct aim still offers Entrar.
        final insideRoomTarget = HomeWorldInteractionResolver.resolve(
          insideActionRoom: cinemaRoom,
        );
        expect(insideRoomTarget!.kind, HomeInteractiveObjectKind.portalRoom);
        expect(insideRoomTarget.primaryActionLabel, 'Entrar');
        expect(
          insideRoomTarget.contextualPrompt,
          'A · Entrar a ${cinemaRoom.title}',
        );
      },
    );
  });
}
