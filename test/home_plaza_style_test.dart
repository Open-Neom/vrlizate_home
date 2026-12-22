import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart';

void main() {
  test(
    'six looks share one live crowd, visitor interaction and remote avatar',
    () {
      final crowd = HomePlazaCrowd.plan(
        layout: HomeEcosystemLayout(
          VrHomeEcosystemRoom.defaults,
          topology: HomePlazaTopology.distributedCruciform,
        ),
      );
      addTearDown(crowd.dispose);
      final stage = crowd.peerStage;
      final guide = crowd.visitorById(VrHomePlazaTutorial.visitorId)!;
      expect(crowd.visualStyle, VrHomeVisualStyle.original);
      expect(stage.localLookFor(guide.id), isNull);
      expect(
        stage.upsertPeer(
          VrPeerAvatarSnapshot(
            peerId: 'remote',
            appearance: VrAvatarAppearance(species: VrAvatarSpecies.fox),
            x: 6,
            z: 2,
            yaw: 0,
          ),
        ),
        isTrue,
      );
      crowd.setVisitorTalking(guide.id);
      final origin = stage.interpolatedPosition(guide.id)!;
      final pose = guide.pose;
      final authored = guide.appearance;
      final shirts = <int>{};
      final head = vm.Vector3(
        guide.x,
        origin.y + authored.heightMeters * .85,
        guide.z,
      );
      for (final style in VrHomeVisualStyle.values) {
        crowd.setVisualStyle(style);
        final look = stage.localLookFor(guide.id);
        final styled = look?.appearance ?? authored;
        shirts.add(styled.bodyColorArgb);
        expect(look?.blockBody ?? false, style == VrHomeVisualStyle.blocks);
        expect(crowd.peerStage, same(stage));
        expect(stage.interpolatedPosition(guide.id), origin);
        expect(stage.localLookFor('remote'), isNull);
        expect(guide.appearance, same(authored));
        expect(guide.pose, same(pose));
        expect(guide.talkingToPlayer, isTrue);
        expect(
          crowd
              .pickVisitorPart(
                ray: vm.Ray.originDirection(head, vm.Vector3(0, 0, -1)),
                handWorldPosition: head,
              )
              ?.visitor,
          same(guide),
        );
        for (final visitor in crowd.visitors) {
          final base = visitor.appearance;
          final visual = stage.localLookFor(visitor.id)?.appearance ?? base;
          expect(visual.species, base.species);
          expect(visual.cosmeticId, base.cosmeticId);
          expect(visual.voiceGender, base.voiceGender);
          expect(visual.heightMeters, base.heightMeters);
          expect(visual.skinToneArgb, base.skinToneArgb);
          expect(visual.hairColorArgb, base.hairColorArgb);
          final before = VrAvatarPlan.build(base);
          final after = VrAvatarPlan.build(visual);
          for (final detail in VrAvatarDetail.values) {
            expect(
              after.triangleCount(detail),
              lessThanOrEqualTo(before.triangleCount(detail)),
            );
          }
        }
      }
      expect(shirts.length, VrHomeVisualStyle.values.length);
      crowd.setVisualStyle(VrHomeVisualStyle.original);
      expect(stage.localLookFor(guide.id), isNull);
      expect(guide.appearance, same(authored));
    },
  );

  test(
    'Nexus honours initial selection and never accumulates scale on switching',
    () {
      final crowd = HomePlazaCrowd.plan(
        layout: HomeEcosystemLayout.nexusObservatory(
          VrHomeEcosystemRoom.defaults.take(6).toList(),
        ),
        visualStyle: VrHomeVisualStyle.playful,
      );
      addTearDown(crowd.dispose);
      final npc = crowd.visitors.first;
      final first = crowd.peerStage.localLookFor(npc.id)!;
      expect(first.appearance.headScale, greaterThan(npc.appearance.headScale));
      crowd.setVisualStyle(VrHomeVisualStyle.realistic);
      final realistic = crowd.peerStage.localLookFor(npc.id)!;
      expect(
        realistic.appearance.headScale,
        lessThan(npc.appearance.headScale),
      );
      crowd.setVisualStyle(VrHomeVisualStyle.playful);
      expect(crowd.peerStage.localLookFor(npc.id), first);
      crowd.tick(.1);
      expect(crowd.peerStage.localLookFor(npc.id), first);
    },
  );
}
