import 'package:flutter_scene/scene.dart';

import '../ecosystem/vr_home_ecosystem_room.dart';
import 'home_lobby_layout.dart';
import 'home_walk_space.dart';
import 'virtual_home_models.dart';
import 'vr_home_plaza_tutorial.dart';

/// Semantic type of an interactive world object continuously detected under
/// the viewer's gaze or immediate proximity.
///
/// The type determines which interactions (`A`, `B`, `X`, `Y`, contextual pill
/// and primary-action dispatch) are offered to the user from one shared model.
enum HomeInteractiveObjectKind {
  /// Benches, lounge sofas, panoramic overlooks and cinema seats (`A · Sentarse`
  /// when standing, `B · Levantarse` when seated).
  seat,

  /// Interactive plaza NPCs and VRilio (`A · Tutorial/Siguiente/Repetir/Saludar`,
  /// `X · Hablar/Callar/Terminar`, `Y · Otra idea`, `L · WordSphere`).
  visitorNpc,

  /// Real remote multiplayer user in the same ecosystem space (`A · Saludar`).
  remoteUser,

  /// The 3D experience Library (`A · Elegir`, `B · Ocultar`, `X · Categoría`).
  library,

  /// Gallery exhibits and demo pedestals (`A · Abrir`).
  exhibit,

  /// Storefront terminals or experience rooms (`A · Entrar`).
  portalRoom,

  /// Scenic teleport waypoints (`A · Ir allí`).
  waypoint,
}

/// Snapshot of the active world interaction resolved for the current frame.
final class HomeInteractiveTarget {
  const HomeInteractiveTarget({
    required this.kind,
    required this.id,
    required this.label,
    required this.distanceMeters,
    required this.primaryActionLabel,
    this.contextualPrompt,
    this.seat,
    this.npcId,
    this.npcDisplayName,
    this.remoteUserPeerId,
    this.remoteUserName,
    this.remoteUserZone,
    this.exhibit,
    this.pedestal,
    this.room,
    this.waypoint,
    this.hitNode,
    this.seated = false,
  });

  final HomeInteractiveObjectKind kind;
  final String id;
  final String label;
  final double distanceMeters;
  final String primaryActionLabel;
  final String? contextualPrompt;
  final HomeInteractiveSeat? seat;
  final String? npcId;
  final String? npcDisplayName;
  final String? remoteUserPeerId;
  final String? remoteUserName;
  final String? remoteUserZone;
  final HomeExhibit? exhibit;
  final PortalPedestal? pedestal;
  final VrHomeEcosystemRoom? room;
  final FloorWaypoint? waypoint;
  final Node? hitNode;
  final bool seated;
}

/// Pure-Dart continuous object-detection and interaction resolver.
///
/// Shared by the 1D/2D/3D controller action bar (`A`/`B`/`X`/`Y`), the bottom
/// contextual pill, and the primary `A` action dispatcher so what the HUD
/// advertises is always identical to what pressing `A` executes.
abstract final class HomeWorldInteractionResolver {
  /// Resolves the highest-priority interactive target under the viewer's gaze
  /// and proximity, comparing real physical distances so close seats or NPCs
  /// are never hijacked by background exhibits, waypoints, or the Library.
  static HomeInteractiveTarget? resolve({
    HomeInteractiveSeat? seatedSeat,
    HomeInteractiveSeat? focusedSeat,
    double? focusedSeatDistance,
    String? focusedNpcId,
    String? focusedNpcName,
    double? focusedNpcDistance,
    List<String> focusedNpcGuideSteps = const [],
    bool npcCurrentlyTalking = false,
    String? npcLiveText,
    String? npcVoiceCaption,
    String? focusedRemoteUserId,
    String? focusedRemoteUserName,
    String? focusedRemoteUserZone,
    double? focusedRemoteUserDistance,
    bool libraryInFront = false,
    bool libraryDpadFocusActive = false,
    double libraryDistanceMeters = 4.5,
    bool remoteLaserOwnsTarget = false,
    String? hoveredLaserAction,
    Node? hitNode,
    double? hitDistance,
    bool hitIsLibrary = false,
    HomeExhibit? hitExhibit,
    PortalPedestal? hitPedestal,
    VrHomeEcosystemRoom? hitRoom,
    FloorWaypoint? hitWaypoint,
    VrHomeEcosystemRoom? insideActionRoom,
  }) {
    // 1. Seated state: keep B · Levantarse primary while still allowing natural
    // conversation with a close NPC the viewer looks at from the bench.
    if (seatedSeat != null) {
      if (focusedNpcId != null &&
          focusedNpcName != null &&
          (focusedNpcDistance ?? double.infinity) <= 4.5) {
        final primary = _npcPrimaryLabel(
          npcId: focusedNpcId,
          talking: npcCurrentlyTalking,
          liveText: npcLiveText,
          guideSteps: focusedNpcGuideSteps,
        );
        final voice = npcVoiceCaption ?? 'Hablar';
        return HomeInteractiveTarget(
          kind: HomeInteractiveObjectKind.visitorNpc,
          id: focusedNpcId,
          label: focusedNpcName,
          distanceMeters: focusedNpcDistance ?? 0.0,
          primaryActionLabel: primary,
          contextualPrompt:
              'B · Levantarse · A · $primary · X · $voice · $focusedNpcName',
          seat: seatedSeat,
          npcId: focusedNpcId,
          npcDisplayName: focusedNpcName,
          seated: true,
        );
      }
      return HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.seat,
        id: seatedSeat.id,
        label: seatedSeat.label,
        distanceMeters: 0.0,
        primaryActionLabel: '—',
        contextualPrompt: 'B · Levantarse · ${seatedSeat.label}',
        seat: seatedSeat,
        seated: true,
      );
    }

    // 2. Explicit Library D-pad navigation or active laser target keeps focus.
    if (libraryInFront && libraryDpadFocusActive) {
      return HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.library,
        id: 'home_library',
        label: 'Biblioteca VR',
        distanceMeters: libraryDistanceMeters,
        primaryActionLabel: 'Elegir',
        contextualPrompt: 'A · Elegir experiencia · B · Ocultar biblioteca',
      );
    }
    if (remoteLaserOwnsTarget && hoveredLaserAction != null) {
      return HomeInteractiveTarget(
        kind: hitRoom != null
            ? HomeInteractiveObjectKind.portalRoom
            : hitExhibit != null || hitPedestal != null
            ? HomeInteractiveObjectKind.exhibit
            : hitWaypoint != null
            ? HomeInteractiveObjectKind.waypoint
            : HomeInteractiveObjectKind.library,
        id: hitNode?.name ?? 'laser_target',
        label:
            hitRoom?.title ??
            hitExhibit?.title ??
            hitPedestal?.title ??
            hitWaypoint?.name ??
            'Objetivo láser',
        distanceMeters: hitDistance ?? 0.0,
        primaryActionLabel: hoveredLaserAction,
        contextualPrompt: 'A · $hoveredLaserAction',
        exhibit: hitExhibit,
        pedestal: hitPedestal,
        room: hitRoom,
        waypoint: hitWaypoint,
        hitNode: hitNode,
      );
    }

    // 3. Build physical-distance candidates for continuous object detection.
    HomeInteractiveTarget? rayTarget;
    final rayDist = hitDistance ?? double.infinity;
    if (hitRoom != null) {
      rayTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.portalRoom,
        id: 'room:${hitRoom.id}',
        label: hitRoom.title,
        distanceMeters: rayDist,
        primaryActionLabel: 'Entrar',
        contextualPrompt: 'A · Entrar a ${hitRoom.title}',
        room: hitRoom,
        hitNode: hitNode,
      );
    } else if (hitExhibit != null) {
      rayTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.exhibit,
        id: 'exhibit:${hitExhibit.id}',
        label: hitExhibit.title,
        distanceMeters: rayDist,
        primaryActionLabel: 'Abrir',
        contextualPrompt: 'A · Abrir · ${hitExhibit.title}',
        exhibit: hitExhibit,
        hitNode: hitNode,
      );
    } else if (hitPedestal != null) {
      rayTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.exhibit,
        id: 'pedestal:${hitPedestal.demoId}',
        label: hitPedestal.title,
        distanceMeters: rayDist,
        primaryActionLabel: 'Abrir',
        contextualPrompt: 'A · Abrir ${hitPedestal.title}',
        pedestal: hitPedestal,
        hitNode: hitNode,
      );
    } else if (hitWaypoint != null) {
      rayTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.waypoint,
        id: 'waypoint:${hitWaypoint.id}',
        label: hitWaypoint.name,
        distanceMeters: rayDist,
        primaryActionLabel: 'Ir allí',
        contextualPrompt: 'A · Ir a ${hitWaypoint.name}',
        waypoint: hitWaypoint,
        hitNode: hitNode,
      );
    } else if (hitIsLibrary && libraryInFront) {
      rayTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.library,
        id: 'home_library',
        label: 'Biblioteca VR',
        distanceMeters: rayDist.isFinite ? rayDist : libraryDistanceMeters,
        primaryActionLabel: 'Elegir',
        hitNode: hitNode,
      );
    }

    HomeInteractiveTarget? npcTarget;
    if (focusedNpcId != null && focusedNpcName != null) {
      final primary = _npcPrimaryLabel(
        npcId: focusedNpcId,
        talking: npcCurrentlyTalking,
        liveText: npcLiveText,
        guideSteps: focusedNpcGuideSteps,
      );
      final voice = npcVoiceCaption ?? 'Hablar';
      npcTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.visitorNpc,
        id: focusedNpcId,
        label: focusedNpcName,
        distanceMeters: focusedNpcDistance ?? 2.5,
        primaryActionLabel: primary,
        contextualPrompt:
            'A · $primary · X · $voice · Y · Otra idea · $focusedNpcName',
        npcId: focusedNpcId,
        npcDisplayName: focusedNpcName,
      );
    }

    HomeInteractiveTarget? remoteUserTarget;
    if (focusedRemoteUserId != null && focusedRemoteUserName != null) {
      final dist = focusedRemoteUserDistance ?? 2.5;
      final distTag = dist < 1.0 ? '< 1 m' : '${dist.toStringAsFixed(1)} m';
      final zoneSuffix =
          (focusedRemoteUserZone != null &&
              focusedRemoteUserZone.trim().isNotEmpty)
          ? ' · $focusedRemoteUserZone'
          : '';
      remoteUserTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.remoteUser,
        id: 'peer:$focusedRemoteUserId',
        label: focusedRemoteUserName,
        distanceMeters: dist,
        primaryActionLabel: 'Saludar',
        contextualPrompt:
            '👤 $focusedRemoteUserName$zoneSuffix ($distTag) · A · Saludar',
        remoteUserPeerId: focusedRemoteUserId,
        remoteUserName: focusedRemoteUserName,
        remoteUserZone: focusedRemoteUserZone,
      );
    }

    HomeInteractiveTarget? seatTarget;
    if (focusedSeat != null) {
      seatTarget = HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.seat,
        id: focusedSeat.id,
        label: focusedSeat.label,
        distanceMeters: focusedSeatDistance ?? 1.5,
        primaryActionLabel: 'Sentarse',
        contextualPrompt: 'A · Sentarse · ${focusedSeat.label}',
        seat: focusedSeat,
      );
    }

    // 4. Resolve nearest physical candidate so benches/sofas/NPCs/users in
    // front of the viewer are NEVER stolen by distant waypoints or rooms.
    HomeInteractiveTarget? best;
    double bestEffectiveDist = double.infinity;

    void consider(HomeInteractiveTarget? candidate, {double bias = 0.0}) {
      if (candidate == null) return;
      final effective = candidate.distanceMeters + bias;
      if (effective < bestEffectiveDist) {
        bestEffectiveDist = effective;
        best = candidate;
      }
    }

    // Give seats (-0.35 m), remote users (-0.32 m), and NPCs (-0.30 m) a slight
    // foreground margin over background raycast hits.
    consider(seatTarget, bias: -0.35);
    consider(remoteUserTarget, bias: -0.32);
    consider(npcTarget, bias: -0.30);
    consider(rayTarget);

    if (best != null) return best;

    // 5. Fallback ambient targets when nothing specific is aimed at directly.
    if (libraryInFront) {
      return HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.library,
        id: 'home_library',
        label: 'Biblioteca VR',
        distanceMeters: libraryDistanceMeters,
        primaryActionLabel: 'Elegir',
      );
    }
    if (insideActionRoom != null) {
      return HomeInteractiveTarget(
        kind: HomeInteractiveObjectKind.portalRoom,
        id: 'inside:${insideActionRoom.id}',
        label: insideActionRoom.title,
        distanceMeters: 0.0,
        primaryActionLabel: 'Entrar',
        contextualPrompt: 'A · Entrar a ${insideActionRoom.title}',
        room: insideActionRoom,
      );
    }
    return null;
  }

  static String _npcPrimaryLabel({
    required String npcId,
    required bool talking,
    required String? liveText,
    List<String> guideSteps = const [],
  }) {
    if (VrHomePlazaTutorial.isGuide(npcId)) {
      return talking
          ? VrHomePlazaTutorial.advanceActionLabel(liveText)
          : 'Tutorial';
    }
    if (VrHomeExperienceGuides.isExperienceGuide(npcId)) {
      return talking
          ? VrHomeExperienceGuides.advanceActionLabel(guideSteps, liveText)
          : 'Guía';
    }
    return talking ? 'Otra idea' : 'Saludar';
  }
}
