import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NEON-036 · HomePlazaInteractiveProps (Macetas & Objetos 3D)', () {
    test('plans 6 interactive plaza props including grounded planters & floating relics', () {
      final props = HomePlazaInteractiveProps.plan(
        groundYAt: (x, z) => 0.0,
      );
      addTearDown(props.dispose);

      expect(props.items.length, 6);
      expect(
        props.items.map((p) => p.id),
        containsAll([
          'maceta_terracota',
          'maceta_jade',
          'maceta_bonsai',
          'vasija_artesanal',
          'orbe_luminico',
          'cubo_espacial',
        ]),
      );

      final terracotta = props.items.firstWhere(
        (p) => p.id == 'maceta_terracota',
      );
      expect(terracotta.floating, isFalse);
      expect(terracotta.position.y, closeTo(0.0, 1e-6));

      final orb = props.items.firstWhere((p) => p.id == 'orbe_luminico');
      expect(orb.floating, isTrue);
      expect(orb.position.y, greaterThan(0.9));
    });

    test('picks props via direct 3D hand reach and distant VisionOS ray', () {
      final props = HomePlazaInteractiveProps.plan(
        groundYAt: (x, z) => 0.0,
      );
      addTearDown(props.dispose);

      final jade = props.items.firstWhere((p) => p.id == 'maceta_jade');
      // 1. Direct physical reach right near the planter.
      final reached = props.pick(
        ray: vm.Ray.originDirection(vm.Vector3.zero(), vm.Vector3(0, 0, 1)),
        handWorldPosition: jade.pickCenterWorld + vm.Vector3(0.08, 0.0, 0.0),
      );
      expect(reached?.id, 'maceta_jade');

      // 2. Distant pinch-ray pointing from user eye toward the terracotta planter.
      final terracotta = props.items.firstWhere(
        (p) => p.id == 'maceta_terracota',
      );
      final eye = vm.Vector3(0, 1.6, 0);
      final dir = (terracotta.pickCenterWorld - eye)..normalize();
      final rayPicked = props.pick(ray: vm.Ray.originDirection(eye, dir));
      expect(rayPicked?.id, 'maceta_terracota');
    });

    test('lifts, moves in 3D, settles grounded planter smoothly, and spins on Double Pinch', () {
      final props = HomePlazaInteractiveProps.plan(
        groundYAt: (x, z) => 0.0,
      );
      addTearDown(props.dispose);

      final planter = props.items.firstWhere((p) => p.id == 'maceta_bonsai');
      planter.setGrabbed(true);
      expect(planter.isGrabbed, isTrue);

      // Lift 1.25 m into the air and move laterally.
      planter.moveTo(vm.Vector3(0.45, 1.25, -1.80));
      expect(planter.position.x, closeTo(0.45, 1e-6));
      expect(planter.position.y, closeTo(1.25, 1e-6));

      // Release above floor -> gravity settles gently back down to y = 0.0.
      planter.release(floorY: 0.0);
      expect(planter.isGrabbed, isFalse);
      for (var i = 0; i < 120; i++) {
        props.tick(1 / 60, i / 60);
      }
      expect(planter.position.y, closeTo(0.0, 0.01));
      expect(planter.position.x, closeTo(0.45, 1e-6));

      // Floating orb stays levitating where released.
      final orb = props.items.firstWhere((p) => p.id == 'orbe_luminico');
      orb.setGrabbed(true);
      orb.moveTo(vm.Vector3(0.80, 1.85, -1.50));
      orb.release(floorY: 0.0);
      for (var i = 0; i < 60; i++) {
        props.tick(1 / 60, 2.0 + i / 60);
      }
      expect(orb.position.y, closeTo(1.85, 0.01));

      // Double-Pinch secondary click triggers joyful spin & glow pulse.
      final beforeTransform = planter.root.localTransform.clone();
      planter.triggerSecondaryAction();
      props.tick(0.08, 4.0);
      expect(
        planter.root.localTransform.storage,
        isNot(equals(beforeTransform.storage)),
      );
    });
  });

  group('NEON-036 · Playful NPC Touch & Ear-Pull Reactions', () {
    test('distinguishes NPC ear hits vs body hits and plays species-aware ear-pull reaction', () {
      final layout = HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      );
      final crowd = HomePlazaCrowd.plan(layout: layout);
      addTearDown(crowd.dispose);

      // Find the fox visitor (Kitsune Sol) and a human visitor (Valeria).
      final fox = crowd.visitors.firstWhere(
        (v) => v.appearance.species == VrAvatarSpecies.fox,
      );
      final foxGroundY = crowd.groundYAt(fox.x, fox.z);
      final foxHeadY = foxGroundY + fox.appearance.heightMeters * 0.85;
      final foxBodyY = foxGroundY + fox.appearance.heightMeters * 0.48;

      // 1. Touching near the head/ears reports HomeNpcBodyPart.ears.
      final earHandPos = vm.Vector3(fox.x + 0.14, foxHeadY, fox.z);
      final earHit = crowd.pickVisitorPart(
        ray: vm.Ray.originDirection(earHandPos, vm.Vector3.zero()),
        handWorldPosition: earHandPos,
      );
      expect(earHit, isNotNull);
      expect(earHit!.visitor.id, fox.id);
      expect(earHit.part, HomeNpcBodyPart.ears);

      // 2. Pulling the fox's ear yields a species-personalized exclamation and
      //    activates the surprise/tilted pose on the next step.
      final earLine = crowd.reactToEarPull(
        fox.id,
        handWorldPosition: earHandPos,
        pullStrength: 1.2,
      );
      expect(earLine, isNotNull);
      expect(earLine!.toLowerCase(), contains('oreja'));
      expect(fox.hasPlayfulReaction, isTrue);
      expect(fox.earPullRemaining, greaterThan(2.0));

      fox.step(1.0, 0.05, earHandPos);
      // Both arms lift in playful protest/surprise and head tilts during an ear pull!
      expect(fox.pose.leftArmFlexion.abs(), greaterThan(0.5));
      expect(fox.pose.rightArmFlexion.abs(), greaterThan(0.5));
      expect(fox.pose.tilt.abs(), greaterThan(0.1));

      // 3. Touching the torso of another visitor reports HomeNpcBodyPart.body
      //    and triggers a lively spoken touch reaction.
      final human = crowd.visitors.firstWhere(
        (v) => v.appearance.species == VrAvatarSpecies.human,
      );
      final humanGroundY = crowd.groundYAt(human.x, human.z);
      final bodyHandPos = vm.Vector3(
        human.x,
        humanGroundY + human.appearance.heightMeters * 0.48,
        human.z + 0.15,
      );
      final bodyHit = crowd.pickVisitorPart(
        ray: vm.Ray.originDirection(bodyHandPos, vm.Vector3.zero()),
        handWorldPosition: bodyHandPos,
      );
      expect(bodyHit, isNotNull);
      expect(bodyHit!.visitor.id, human.id);
      expect(bodyHit.part, HomeNpcBodyPart.body);

      final touchLine = crowd.reactToTouch(
        human.id,
        viewerPosition: bodyHandPos,
      );
      expect(touchLine, isNotNull);
      expect(touchLine!.trim(), isNotEmpty);
      expect(human.hasPlayfulReaction, isTrue);
      expect(foxBodyY, lessThan(foxHeadY));
    });
  });
}
