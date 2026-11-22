import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  group('HomeRoomPortalImmersion progressive room entry', () {
    test(
      'progresses smoothly from approaching -> threshold -> enveloping -> portalCore across all cardinal room orientations',
      () {
        final rooms = <VrHomeEcosystemRoom>[
          ...VrHomeEcosystemRoom.defaults.take(4),
          const VrHomeEcosystemRoom(
            id: 'ecosystems_world',
            title: 'Ecosistemas de Open Neom',
            description: 'Veintiocho lugares originales unidos por portales.',
            icon: VrHomeRoomIcon.world,
            accent: 0xFF28B5C0,
            purpose: VrHomeRoomPurpose.portableWorld,
            targetRouteId: 'ecosystems_vrlw',
          ),
        ];
        final layout = HomeEcosystemLayout(
          rooms,
          topology: HomePlazaTopology.distributedCruciform,
        );

        // Far out in open lobby -> no immersion active.
        expect(
          HomeRoomPortalImmersion.evaluate(
            eyeX: 0.0,
            eyeZ: 0.0,
            portals: layout.portals,
          ),
          isNull,
        );

        for (final portal in layout.portals) {
          final fx = portal.inwardForwardX;
          final fz = portal.inwardForwardZ;

          // 1. Just outside the open archway (0.8 m before doorway) -> approaching.
          final outside = HomeRoomPortalImmersion.evaluate(
            eyeX: portal.doorX - fx * 0.80,
            eyeZ: portal.doorZ - fz * 0.80,
            portals: layout.portals,
          );
          expect(outside, isNotNull, reason: portal.room.id);
          expect(outside!.portal.room.id, portal.room.id);
          expect(outside.insideRoom, isFalse);
          expect(outside.phase, HomeRoomImmersionPhase.approaching);
          expect(outside.depth, inInclusiveRange(0.01, 0.12));

          // 2. Just inside doorway -> threshold.
          final threshold = HomeRoomPortalImmersion.evaluate(
            eyeX: portal.doorX + fx * 0.6,
            eyeZ: portal.doorZ + fz * 0.6,
            portals: layout.portals,
          );
          expect(threshold, isNotNull, reason: portal.room.id);
          expect(threshold!.insideRoom, isTrue);
          expect(threshold.phase, HomeRoomImmersionPhase.threshold);
          expect(threshold.depth, greaterThan(outside.depth));

          // 3. Mid-room -> enveloping.
          final mid = HomeRoomPortalImmersion.evaluate(
            eyeX: (portal.doorX + portal.terminalX) * 0.5,
            eyeZ: (portal.doorZ + portal.terminalZ) * 0.5,
            portals: layout.portals,
          );
          expect(mid, isNotNull, reason: portal.room.id);
          expect(mid!.insideRoom, isTrue);
          expect(mid.phase, HomeRoomImmersionPhase.enveloping);
          expect(mid.depth, greaterThan(threshold.depth));
          expect(mid.auraIntensity, greaterThan(threshold.auraIntensity));
          expect(
            mid.ringSpinMultiplier,
            greaterThan(threshold.ringSpinMultiplier),
          );
          expect(mid.portalScale, greaterThan(threshold.portalScale));
          expect(mid.fogBlendStrength, greaterThan(threshold.fogBlendStrength));

          // 4. Right in front of back glowing portal gateway -> portalCore.
          final core = HomeRoomPortalImmersion.evaluate(
            eyeX: portal.terminalX - fx * 0.45,
            eyeZ: portal.terminalZ - fz * 0.45,
            portals: layout.portals,
          );
          expect(core, isNotNull, reason: portal.room.id);
          expect(core!.insideRoom, isTrue);
          expect(core.phase, HomeRoomImmersionPhase.portalCore);
          expect(core.depth, greaterThanOrEqualTo(0.86));
          expect(core.auraIntensity, greaterThan(mid.auraIntensity));
        }
      },
    );
  });

  group(
    'Direct-entry action policy & sculpted 3D portal gateways (no interior TV text boards)',
    () {
      test(
        'recognizes direct-entry actions across Neom rooms, Malls, Arcade, and portable worlds while keeping Avatar/Profile/Social in-room',
        () {
          for (final id in const [
            'enter',
            'play',
            'enterCinema',
            'enterPdfReadingRoom',
            'enterMusicStage',
            'enterMeditationSpace',
            'enterCreatorStudio',
            'enter_pdf_3d',
            'preview_domain',
            'live_epg',
            'launch_sample',
          ]) {
            expect(
              HomeRoomPortalImmersion.isDirectEntryAction(id),
              isTrue,
              reason: id,
            );
          }
          expect(
            HomeRoomPortalImmersion.isDirectEntryAction(
              'galleria_milano',
              roomId: VrHomeEcosystemRoom.famousMalls.id,
            ),
            isTrue,
          );
          expect(
            HomeRoomPortalImmersion.isDirectEntryAction('signOut'),
            isFalse,
          );

          for (final room in VrHomeEcosystemRoom.defaults) {
            final expectedAuto = switch (room.purpose) {
              VrHomeRoomPurpose.avatar ||
              VrHomeRoomPurpose.profile ||
              VrHomeRoomPurpose.social => false,
              _ => true,
            };
            expect(
              HomeRoomPortalImmersion.canAutoEnterRoom(room),
              expectedAuto,
              reason: room.id,
            );
          }
        },
      );

      test(
        'HomeWorldInteractionResolver resolves direct portalRoom entry both when looking at portal node and when standing anywhere inside the room',
        () {
          const ecosystemsRoom = VrHomeEcosystemRoom(
            id: 'ecosystems_world',
            title: 'Ecosistemas de Open Neom',
            description: 'Veintiocho lugares originales unidos por portales.',
            icon: VrHomeRoomIcon.world,
            accent: 0xFF28B5C0,
            purpose: VrHomeRoomPurpose.portableWorld,
            targetRouteId: 'ecosystems_vrlw',
          );
          final portalNode = Node(name: 'ecosystem_ecosystems_world_terminal');

          // 1. Looking directly at the sculpted 3D portal gateway -> direct portalRoom target.
          final aimed = HomeWorldInteractionResolver.resolve(
            hitNode: portalNode,
            hitDistance: 3.1,
            hitRoom: ecosystemsRoom,
            insideActionRoom: ecosystemsRoom,
          );
          expect(aimed, isNotNull);
          expect(aimed!.kind, HomeInteractiveObjectKind.portalRoom);
          expect(aimed.room?.id, ecosystemsRoom.id);
          expect(aimed.primaryActionLabel, 'Entrar');

          // 2. Standing inside the room looking anywhere -> direct portalRoom target.
          final standingInside = HomeWorldInteractionResolver.resolve(
            insideActionRoom: ecosystemsRoom,
          );
          expect(standingInside, isNotNull);
          expect(standingInside!.kind, HomeInteractiveObjectKind.portalRoom);
          expect(standingInside.room?.id, ecosystemsRoom.id);
          expect(standingInside.primaryActionLabel, 'Entrar');
        },
      );
    },
  );
}
