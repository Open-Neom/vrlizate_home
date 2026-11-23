import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_home/src/spatial/home_room_identity.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HomePlazaCrowd (living plazas & famous malls)', () {
    test('populates Home distributed plaza with strolling & social visitors', () {
      final layout = HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      );
      final crowd = HomePlazaCrowd.plan(layout: layout);
      expect(crowd.visitors.length, greaterThanOrEqualTo(10));

      final strollers = crowd.visitors.where((v) => !v.conversationalist).toList();
      final social = crowd.visitors.where((v) => v.conversationalist).toList();
      expect(strollers, isNotEmpty);
      expect(social.length, 4);

      final startX = strollers.first.x;
      final startZ = strollers.first.z;
      for (var step = 1; step <= 60; step++) {
        crowd.tick(step / 30.0);
      }
      final movedDist = (strollers.first.x - startX).abs() +
          (strollers.first.z - startZ).abs();
      expect(movedDist, greaterThan(0.4));
    });

    test('forwards the authored visitor voice through the actual dialogue descriptor', () {
      final crowd = HomePlazaCrowd.plan(layout: HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      ));
      addTearDown(crowd.dispose);
      final guide = crowd.visitorById('plaza_social_1_b')!;
      final valeria = crowd.visitorById('plaza_stroller_0')!;
      final nexo = crowd.visitorById('plaza_stroller_2')!;
      expect(guide.displayName, 'VRilio');
      expect(valeria.displayName, 'Valeria');
      expect(VrHomeNpcDescriptor.fromVisitor(guide).voiceGender, VrAvatarVoiceGender.male);
      expect(VrHomeNpcDescriptor.fromVisitor(valeria).voiceGender, VrAvatarVoiceGender.female);
      expect(VrHomeNpcDescriptor.fromVisitor(nexo).voiceGender, VrAvatarVoiceGender.system);
      final legacy = VrHomeNpcDescriptor(
        id: 'custom', displayName: 'Emilio', role: 'NPC', speciesName: 'human',
        ambientComment: 'Hola', position: vm.Vector3.zero(),
      );
      expect(legacy.voiceGender, VrAvatarVoiceGender.system);
    });

    test('the visitor facing arrivals is the tutorial guide, even after a walk', () {
      final crowd = HomePlazaCrowd.plan(layout: HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      ));
      addTearDown(crowd.dispose);
      final eye = vm.Vector3(0, 1.6, 0);
      final forward = vm.Vector3(0, 0, -1);
      final guide = crowd.findFocusedVisitor(eye, forward)!;
      expect(guide.id, VrHomePlazaTutorial.visitorId);
      expect(guide.ambientComment, contains('Pulsa A'));
      final origin = (guide.x, guide.z);
      for (var t = 0; t <= 120; t++) {
        crowd.tick(t / 4, eyePosition: vm.Vector3(12, 1.6, 20));
      }
      expect((guide.x, guide.z), origin);
      expect(crowd.findFocusedVisitor(eye, forward)?.id, guide.id);
    });

    test('visitors pause to wave when the player walks within 3.4 m', () {
      final layout = HomeFamousMallLayout.build(
        archetype: FamousMallArchetype.galleriaMilano,
        mallTitle: 'Galleria Milano',
        booths: VrHomeEcosystemRoom.defaults,
      );
      final crowd = HomePlazaCrowd.plan(layout: layout);
      final target = crowd.visitors.first;
      final nearPlayer = vm.Vector3(target.x + 1.2, 1.6, target.z + 1.2);

      crowd.tick(1.0, eyePosition: nearPlayer);
      crowd.tick(1.05, eyePosition: nearPlayer);
      expect(target.greetingPlayer, isTrue);
      expect(target.pose.rightArmAbduction + target.pose.leftArmAbduction, greaterThan(0.5));

      final farPlayer = vm.Vector3(target.x + 20.0, 1.6, target.z + 20.0);
      crowd.tick(1.10, eyePosition: farPlayer);
      expect(target.greetingPlayer, isFalse);

      // Remote multiplayer user avatars share the exact same VrPeerAvatarStage!
      final baseCount = crowd.peerStage.peerCount;
      expect(
        crowd.peerStage.upsertPeer(
          VrPeerAvatarSnapshot(
            peerId: 'remote_user_42',
            appearance: VrAvatarAppearance(species: VrAvatarSpecies.fox),
            x: 1.5,
            z: 2.0,
            yaw: 0.4,
            vx: 1.1,
            sequence: 1,
          ),
        ),
        isTrue,
      );
      expect(crowd.peerStage.peerCount, baseCount + 1);
      crowd.tick(1.15, eyePosition: vm.Vector3(0, 1.6, 6), viewerForward: vm.Vector3(0, 0, -1));
      expect(crowd.peerStage.interpolatedPosition('remote_user_42')!.x, greaterThan(1.5));
      expect(crowd.peerStage.removePeer('remote_user_42'), isTrue);
      crowd.dispose();
    });

    test('assigns personas/comments, finds focused NPC, locks talking pose & rasterizes bark bubble', () async {
      final layout = HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      );
      final crowd = HomePlazaCrowd.plan(
        layout: layout,
        plazaBannerText: 'PLAZA CENTRAL VRLIZATE',
      );
      final npc = crowd.visitors.first;
      expect(npc.displayName, isNotEmpty);
      expect(npc.role, isNotEmpty);
      expect(npc.ambientComment, isNotEmpty);

      // Stand 2.4 m away looking directly at npc
      final eye = vm.Vector3(npc.x, 1.6, npc.z + 2.4);
      final forward = vm.Vector3(0, 0, -1);
      final focused = crowd.findFocusedVisitor(eye, forward);
      expect(focused?.id, npc.id);

      // Looking opposite direction does not select npc behind player
      expect(crowd.findFocusedVisitor(eye, vm.Vector3(0, 0, 1)), isNull);

      // Lock NPC in active conversation even at 3.9 m (outside passive wave radius)
      final talkEye = vm.Vector3(npc.x, 1.6, npc.z + 3.9);
      crowd.setVisitorTalking(npc.id);
      crowd.tick(2.0, eyePosition: talkEye, viewerForward: forward);
      expect(npc.talkingToPlayer, isTrue);
      expect(npc.vx, 0.0);
      expect(npc.vz, 0.0);

      // Update ambient comment from Itzli
      crowd.setVisitorComment(npc.id, '¡Te recomiendo explorar el Cine Gratis 24/7!');
      expect(npc.ambientComment, '¡Te recomiendo explorar el Cine Gratis 24/7!');

      crowd.setVisitorTalking(null);
      expect(npc.talkingToPlayer, isFalse);

      final bitmap = await HomePlazaCrowd.rasterizeBarkBubble(
        '${npc.displayName} · ${npc.role}',
        npc.ambientComment,
        actionHint: 'X · 🔊 Escuchar · Y · 💬 Charlar · L · WordSphere',
        isThought: true,
      );
      expect(bitmap.width, greaterThan(80));
      expect(bitmap.height, greaterThan(40));
      expect(bitmap.pixels.length, bitmap.width * bitmap.height * 4);
      // Rounded corners outside the semi-transparent thought bubble stay clear
      expect(bitmap.pixels[3], equals(0));
      final spokenBitmap = await HomePlazaCrowd.rasterizeBarkBubble(
        '${npc.displayName} · ${npc.role}',
        npc.ambientComment,
        actionHint: 'X · 🔇 Callar voz · Y · 💬 Otra idea',
        isThought: false,
        isSpeakingTts: true,
      );
      expect(spokenBitmap.width, greaterThan(80));
      expect(spokenBitmap.height, greaterThan(40));
      final guideBitmap = await HomePlazaCrowd.rasterizeBarkBubble(
        VrHomePlazaTutorial.name,
        VrHomePlazaTutorial.steps.first,
        highContrast: true,
      );
      // The top padding is clear of glyphs and borders.
      int backgroundAlpha(VrTextBitmap image) =>
          image.pixels[(8 * image.width + image.width ~/ 2) * 4 + 3];
      expect(backgroundAlpha(spokenBitmap), 182);
      expect(backgroundAlpha(guideBitmap), 255);
      crowd.dispose();
    });

    test('createVrHomeNpcDialoguePanel exposes embedded SAIA text + explicit TTS toggle', () async {
      final actionsTriggered = <String>[];
      var closed = 0;
      final npc = VrHomeNpcDescriptor(
        id: 'plaza_stroller_0',
        displayName: 'Valeria',
        role: 'Exploradora VR',
        speciesName: 'human',
        ambientComment: '¡Hola! Bienvenido a la plaza.',
        position: vm.Vector3(0, 0, -2.5),
        nearestRoomTitle: 'Cine VR',
      );
      final pose = VrWorldPose.facingEye(
        center: vm.Vector3(0, 1.55, -1.8),
        eye: vm.Vector3(0, 1.6, 0),
      );

      final idlePanel = await createVrHomeNpcDialoguePanel(
        npc: npc,
        pose: pose,
        text: 'SAIA recomienda visitar la sala de Cine Gratis 24/7.',
        busy: false,
        listening: false,
        speakingTts: false,
        subtitleOverride: '3D · IA EN ESTACIÓN FARO · TTS OPCIONAL',
        onAction: actionsTriggered.add,
        onClose: () => closed++,
        meshBuilder: () => Mesh.primitives(primitives: const []),
        textNodeBuilder: (spec) async => Node(name: spec.nodeName),
      );

      expect(
        idlePanel.actions.map((a) => a.id).toList(),
        equals([
          'npc:recommend',
          'npc:about_place',
          'npc:surprise',
          'npc:listen',
          'npc:tts',
          'close',
        ]),
      );
      final ttsIdle = idlePanel.actions.firstWhere((a) => a.id == 'npc:tts');
      expect(ttsIdle.label, 'Leer en voz (TTS)');
      expect(ttsIdle.enabled, isTrue);
      ttsIdle.onPressed();
      expect(actionsTriggered, ['tts']);

      final speakingPanel = await createVrHomeNpcDialoguePanel(
        npc: npc,
        pose: pose,
        text: 'Itzli recomienda visitar la sala de Cine Gratis 24/7.',
        busy: false,
        listening: false,
        speakingTts: true,
        onAction: actionsTriggered.add,
        onClose: () => closed++,
        meshBuilder: () => Mesh.primitives(primitives: const []),
        textNodeBuilder: (spec) async => Node(name: spec.nodeName),
      );
      final ttsSpeaking = speakingPanel.actions.firstWhere((a) => a.id == 'npc:tts');
      expect(ttsSpeaking.label, 'Callar voz (TTS)');
      expect(ttsSpeaking.enabled, isTrue);

      speakingPanel.actions.last.onPressed();
      expect(closed, 1);

      final writePanel = await createVrHomeNpcDialoguePanel(
        npc: npc,
        pose: pose,
        text: 'Pregunta lo que quieras con WordSphere.',
        busy: false,
        listening: false,
        speakingTts: false,
        enableWriteAction: true,
        onAction: actionsTriggered.add,
        onClose: () => closed++,
        meshBuilder: () => Mesh.primitives(primitives: const []),
        textNodeBuilder: (spec) async => Node(name: spec.nodeName),
      );
      final writeAction = writePanel.actions.firstWhere((a) => a.id == 'npc:write');
      expect(writeAction.label, 'Escribir (WordSphere)');
      writeAction.onPressed();
      expect(actionsTriggered, contains('write'));
    });

    test('reactToEvent turns nearby visitors with social reaction & 18 ambient particles', () {
      expect(HomePlazaCrowd.ambientParticleCount, 18);
      final layout = HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      );
      final crowd = HomePlazaCrowd.plan(layout: layout);
      final first = crowd.visitors.first;
      final reacted = crowd.reactToEvent(
        vm.Vector3(first.x + 2.0, 1.5, first.z + 2.0),
        reactionComment: '¡Qué gran sala acabas de abrir!',
        radiusMeters: 6.0,
      );
      expect(reacted, greaterThanOrEqualTo(1));
      expect(first.socialReactionRemaining, greaterThan(0.0));
      crowd.tick(0.2, eyePosition: vm.Vector3(100, 1.6, 100));
      expect(first.pose.leftArmFlexion + first.pose.rightArmFlexion, greaterThan(0.1));
      crowd.dispose();
    });

    test('NPCs communicate in alternating turns, roam different wings, and trigger spontaneous chats', () {
      final layout = HomeEcosystemLayout(
        VrHomeEcosystemRoom.defaults,
        topology: HomePlazaTopology.distributedCruciform,
      );
      final crowd = HomePlazaCrowd.plan(
        layout: layout,
        plazaBannerText: 'GRAN PLAZA CENTRAL · VRLIZATE',
      );

      // 1) Visitors are distributed across multiple plaza zones (not bunched in 1 spot).
      var minX = double.infinity, maxX = -double.infinity;
      var minZ = double.infinity, maxZ = -double.infinity;
      for (final v in crowd.visitors) {
        if (v.x < minX) minX = v.x;
        if (v.x > maxX) maxX = v.x;
        if (v.z < minZ) minZ = v.z;
        if (v.z > maxZ) maxZ = v.z;
      }
      expect(maxX - minX, greaterThan(10.0));
      expect(maxZ - minZ, greaterThan(15.0));

      // 2) Active NPC-to-NPC conversations run immediately with alternating speakers.
      expect(crowd.activeNpcConversationCount, greaterThanOrEqualTo(2));
      final socialA = crowd.visitorById('plaza_social_0_a')!;
      final socialB = crowd.visitorById('plaza_social_0_b')!;
      final initialA = vm.Vector3(socialA.x, 0, socialA.z);
      expect(socialA.isChattingWithNpc, isTrue);
      expect(socialA.chatPartnerId, socialB.id);
      expect(socialA.isChatSpeaker, isTrue);
      expect(socialA.activeChatLine, isNotNull);

      // Overheard ambient speaker query finds the active speaker in front of viewer.
      final overheard = crowd.findNearbyConversingSpeaker(
        vm.Vector3(socialA.x, 1.6, socialA.z + 5.0),
        vm.Vector3(0, 0, -1),
      );
      expect(overheard?.id, socialA.id);

      // Advance 3.0 s -> speaking turn swaps from socialA to socialB!
      for (var step = 1; step <= 36; step++) {
        crowd.tick(step / 12.0);
      }
      expect(socialB.isChatSpeaker, isTrue);
      expect(socialB.activeChatLine, isNotNull);

      // Advance another 14 s -> socialA & socialB finish chatting, wave goodbye,
      // and walk off to explore other zones of the plaza!
      for (var step = 37; step <= 210; step++) {
        crowd.tick(step / 12.0);
      }
      final movedA =
          (socialA.x - initialA.x).abs() + (socialA.z - initialA.z).abs();
      expect(movedA, greaterThan(0.8));

      // 3) Two strollers crossing within 2.55 m spontaneously start a new chat!
      final strollers = crowd.visitors
          .where((v) => !v.conversationalist && !v.isChattingWithNpc)
          .take(2)
          .toList();
      expect(strollers.length, 2);
      strollers[0]
        ..x = 4.0
        ..z = 22.0
        ..chatCooldownSeconds = 0.0
        ..pauseRemaining = 0.0;
      strollers[1]
        ..x = 5.4
        ..z = 22.0
        ..chatCooldownSeconds = 0.0
        ..pauseRemaining = 0.0;
      crowd.tick(211 / 12.0);
      expect(strollers[0].isChattingWithNpc, isTrue);
      expect(strollers[0].chatPartnerId, strollers[1].id);
      expect(strollers[1].chatPartnerId, strollers[0].id);

      // 4) Strolling visitors walk with real leg swing & subtle torso twist (not rigid).
      final walker = crowd.visitors.firstWhere(
        (v) => !v.isChattingWithNpc && v.pauseRemaining <= 0 && v.walkSpeed > 0,
      );
      var sawLegSwing = false;
      for (var step = 212; step <= 224; step++) {
        crowd.tick(step / 12.0);
        if (walker.pose.leftLegSwing.abs() > 0.1 ||
            walker.pose.rightLegSwing.abs() > 0.1) {
          sawLegSwing = true;
          break;
        }
      }
      expect(sawLegSwing, isTrue);
      crowd.dispose();
    });

    test(
      'VRilio switches button A, bubble footer and panel label to Repetir on the final step',
      () async {
        final steps = VrHomePlazaTutorial.steps;
        for (var i = 0; i < steps.length - 1; i++) {
          expect(VrHomePlazaTutorial.isFinalStepText(steps[i]), isFalse);
          expect(VrHomePlazaTutorial.advanceActionLabel(steps[i]), 'Siguiente');
          expect(
            VrHomePlazaTutorial.advancePanelLabel(steps[i]),
            'Siguiente paso',
          );
          expect(
            HomePlazaCrowd.resolveBarkActionHint(
              targetId: VrHomePlazaTutorial.visitorId,
              liveComment: steps[i],
              canTalkToVisitors: true,
              isOverheardChat: false,
              isActiveConversant: true,
              speakingTts: true,
            ),
            'A · Siguiente   ·   X · Callar',
          );
        }

        final finalTip = steps.last;
        expect(VrHomePlazaTutorial.isFinalStepText(finalTip), isTrue);
        expect(VrHomePlazaTutorial.advanceActionLabel(finalTip), 'Repetir');
        expect(VrHomePlazaTutorial.advancePanelLabel(finalTip), 'Repetir guía');
        expect(
          HomePlazaCrowd.resolveBarkActionHint(
            targetId: VrHomePlazaTutorial.visitorId,
            liveComment: finalTip,
            canTalkToVisitors: true,
            isOverheardChat: false,
            isActiveConversant: true,
            speakingTts: true,
          ),
          'A · Repetir   ·   X · Callar',
        );
        expect(
          HomePlazaCrowd.resolveBarkActionHint(
            targetId: VrHomePlazaTutorial.visitorId,
            liveComment: VrHomePlazaTutorial.invitation,
            canTalkToVisitors: true,
            isOverheardChat: false,
            isActiveConversant: false,
            speakingTts: false,
          ),
          'A · Tutorial   ·   X · Hablar',
        );
        expect(
          HomePlazaCrowd.resolveBarkActionHint(
            targetId: VrHomePlazaTutorial.visitorId,
            liveComment: finalTip,
            canTalkToVisitors: true,
            isOverheardChat: false,
            isActiveConversant: true,
            speakingTts: false,
          ),
          isNull,
        );

        final guideNpc = VrHomeNpcDescriptor(
          id: VrHomePlazaTutorial.visitorId,
          displayName: VrHomePlazaTutorial.name,
          role: 'Guía de VRlizate',
          speciesName: 'human',
          ambientComment: VrHomePlazaTutorial.invitation,
          position: vm.Vector3(0, 0, -2.5),
        );
        final pose = VrWorldPose.facingEye(
          center: vm.Vector3(0, 1.55, -1.8),
          eye: vm.Vector3(0, 1.6, 0),
        );
        final step1Panel = await createVrHomeNpcDialoguePanel(
          npc: guideNpc,
          pose: pose,
          text: steps.first,
          busy: false,
          listening: false,
          speakingTts: true,
          onAction: (_) {},
          onClose: () {},
          meshBuilder: () => Mesh.primitives(primitives: const []),
          textNodeBuilder: (spec) async => Node(name: spec.nodeName),
        );
        final finalPanel = await createVrHomeNpcDialoguePanel(
          npc: guideNpc,
          pose: pose,
          text: finalTip,
          busy: false,
          listening: false,
          speakingTts: true,
          onAction: (_) {},
          onClose: () {},
          meshBuilder: () => Mesh.primitives(primitives: const []),
          textNodeBuilder: (spec) async => Node(name: spec.nodeName),
        );
        expect(
          step1Panel.actions
              .singleWhere((a) => a.id == 'npc:tutorial_next')
              .label,
          'Siguiente paso',
        );
        expect(
          finalPanel.actions
              .singleWhere((a) => a.id == 'npc:tutorial_next')
              .label,
          'Repetir guía',
        );

        final finalBubble = await HomePlazaCrowd.rasterizeBarkBubble(
          '${VrHomePlazaTutorial.name} · Guía de VRlizate',
          finalTip,
          actionHint: VrHomePlazaTutorial.speakingBubbleHint(finalTip),
          isSpeakingTts: true,
          highContrast: true,
        );
        expect(finalBubble.width, greaterThan(80));
        expect(finalBubble.height, greaterThan(40));
      },
    );

    test(
      'Experience Lobbies have official brand identities (EMXI, Gigmeout, Cyberneom) and dedicated contextual guide NPCs',
      () {
        final rooms = <VrHomeEcosystemRoom>[
          ...VrHomeEcosystemRoom.defaults,
          VrHomeEcosystemRoom.pdfReadingRoom,
          VrHomeEcosystemRoom.famousMalls,
          VrHomeEcosystemRoom.openSourceGames,
          VrHomeEcosystemRoom.freeStreamingTv,
        ];
        final layout = HomeEcosystemLayout(
          rooms,
          topology: HomePlazaTopology.distributedCruciform,
        );
        final crowd = HomePlazaCrowd.plan(layout: layout);

        // Brand palettes & distinct facade styles (not uniform grey boxes).
        final emxiRoom = rooms.singleWhere((r) => r.id == 'emxi');
        final gigmeoutRoom = rooms.singleWhere((r) => r.id == 'gigmeout');
        final cyberneomRoom = rooms.singleWhere((r) => r.id == 'cyberneom');
        final emxiId = HomeRoomIdentity.forRoom(emxiRoom);
        final gigmeoutId = HomeRoomIdentity.forRoom(gigmeoutRoom);
        final cyberneomId = HomeRoomIdentity.forRoom(cyberneomRoom);

        expect(emxiRoom.accent, 0xFFC83232);
        expect(emxiId.facade, 0xFF0F1B69);
        expect(emxiId.canopy, 0xFF8C1419);
        expect(emxiId.facadeStyle, HomeLobbyFacadeStyle.classicLibrary);

        expect(gigmeoutRoom.accent, 0xFF4178FF);
        expect(gigmeoutId.canopy, 0xFF2344A5);
        expect(gigmeoutId.facadeStyle, HomeLobbyFacadeStyle.concertStage);

        expect(cyberneomRoom.accent, 0xFF8C3CB4);
        expect(cyberneomId.canopy, 0xFF6E288C);
        expect(
          cyberneomId.facadeStyle,
          HomeLobbyFacadeStyle.meditationSanctuary,
        );

        // Every experience room gets a stationary dedicated Guide NPC!
        final guides = crowd.visitors
            .where((v) => VrHomeExperienceGuides.isExperienceGuide(v.id))
            .toList();
        expect(guides.length, rooms.length);
        for (final room in rooms) {
          final guide = crowd.visitorById(
            VrHomeExperienceGuides.visitorIdForRoom(room.id),
          );
          expect(guide, isNotNull, reason: 'Missing guide for ${room.id}');
          expect(guide!.walkSpeed, 0.0);
          expect(guide.guideSteps, isNotEmpty);
          expect(guide.nearestRoomTitle, room.title);
          expect(
            HomePlazaCrowd.resolveBarkActionHint(
              targetId: guide.id,
              liveComment: guide.ambientComment,
              canTalkToVisitors: true,
              isOverheardChat: false,
              isActiveConversant: false,
              speakingTts: false,
              guideSteps: guide.guideSteps,
            ),
            contains('A · Guía'),
          );
        }

        // Interaction resolver advertises A · Guía -> A · Siguiente -> A · Repetir.
        final emxiGuide = crowd.visitorById('experience_guide_emxi')!;
        final idleTarget = HomeWorldInteractionResolver.resolve(
          focusedNpcId: emxiGuide.id,
          focusedNpcName: emxiGuide.displayName,
          focusedNpcDistance: 2.0,
          focusedNpcGuideSteps: emxiGuide.guideSteps,
          npcCurrentlyTalking: false,
        );
        expect(idleTarget?.primaryActionLabel, 'Guía');

        final step1Target = HomeWorldInteractionResolver.resolve(
          focusedNpcId: emxiGuide.id,
          focusedNpcName: emxiGuide.displayName,
          focusedNpcDistance: 2.0,
          focusedNpcGuideSteps: emxiGuide.guideSteps,
          npcCurrentlyTalking: true,
          npcLiveText: emxiGuide.guideSteps.first,
        );
        expect(step1Target?.primaryActionLabel, 'Siguiente');

        final lastTarget = HomeWorldInteractionResolver.resolve(
          focusedNpcId: emxiGuide.id,
          focusedNpcName: emxiGuide.displayName,
          focusedNpcDistance: 2.0,
          focusedNpcGuideSteps: emxiGuide.guideSteps,
          npcCurrentlyTalking: true,
          npcLiveText: emxiGuide.guideSteps.last,
        );
        expect(lastTarget?.primaryActionLabel, 'Repetir');

        crowd.dispose();
      },
    );

    test(
      'NEON-035: plaza NPCs and remote user avatars never overlap during spawn or sustained ticks',
      () {
        final layout = HomeEcosystemLayout(
          VrHomeEcosystemRoom.defaults,
          topology: HomePlazaTopology.distributedCruciform,
        );
        final crowd = HomePlazaCrowd.plan(layout: layout);
        addTearDown(crowd.dispose);

        // Force two strolling visitors onto the exact same coordinates AND add
        // a remote multiplayer avatar right on top of a visitor.
        final strollers = crowd.visitors.where((v) => v.walkSpeed > 0.01).toList();
        expect(strollers.length, greaterThanOrEqualTo(2));
        strollers[1].x = strollers[0].x;
        strollers[1].z = strollers[0].z;

        crowd.peerStage.upsertPeer(
          VrPeerAvatarSnapshot(
            peerId: 'remote_friend_overlap_test',
            appearance: VrAvatarAppearance(species: VrAvatarSpecies.robot),
            x: strollers[0].x,
            z: strollers[0].z,
            yaw: 0.0,
          ),
        );

        for (var step = 1; step <= 90; step++) {
          crowd.tick(step / 15.0, eyePosition: vm.Vector3(0, 1.6, 12));
          for (var i = 0; i < crowd.visitors.length; i++) {
            final a = crowd.visitors[i];
            for (var j = i + 1; j < crowd.visitors.length; j++) {
              final b = crowd.visitors[j];
              final dx = a.x - b.x;
              final dz = a.z - b.z;
              final dSq = dx * dx + dz * dz;
              expect(
                dSq,
                greaterThanOrEqualTo(1.03 * 1.03),
                reason: 'Visitors ${a.id} and ${b.id} overlapped at step $step',
              );
            }
          }
        }

        // Verify remote multiplayer avatar also stays separated from every NPC.
        final remotePos = crowd.peerStage.interpolatedPosition(
          'remote_friend_overlap_test',
        )!;
        for (final v in crowd.visitors) {
          final p = crowd.peerStage.interpolatedPosition(v.id)!;
          final dx = p.x - remotePos.x;
          final dz = p.z - remotePos.z;
          expect(
            dx * dx + dz * dz,
            greaterThanOrEqualTo(0.94 * 0.94),
            reason: 'Remote user overlapped NPC ${v.id}',
          );
        }
      },
    );
  });
}
