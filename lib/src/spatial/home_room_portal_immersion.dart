import 'dart:math' as math;
import 'dart:ui' show Color;

import '../ecosystem/vr_home_ecosystem_room.dart';
import 'home_ecosystem_layout.dart';
import 'home_room_identity.dart';

/// Progressive spatial immersion stage as the viewer steps deeper into an
/// experience room (`vr_room`, `vr_spot`, `vr_stand`) toward its glowing portal.
enum HomeRoomImmersionPhase {
  /// Just outside the open archway (`<= 1.35 m`), waking up the portal ahead.
  approaching,

  /// Inside the room's entry threshold (`depth < 0.40`): portal alive, `A` enters.
  threshold,

  /// Deep inside the chamber (`0.40 <= depth < 0.86`): atmosphere, portal rings,
  /// and peripheral aura intensify progressively ("entrándose cada vez más").
  enveloping,

  /// Inside the glowing portal core (`depth >= 0.86`): seamless walk-through
  /// transition threshold (or instant entry with `A`).
  portalCore,
}

/// Immutable per-frame snapshot describing how deeply the viewer has stepped
/// into a room's spatial preview portal.
final class HomeRoomPortalImmersionSnapshot {
  const HomeRoomPortalImmersionSnapshot({
    required this.portal,
    required this.depth,
    required this.distanceToPortalMeters,
    required this.insideRoom,
    required this.accentColor,
    required this.phase,
  });

  final HomeEcosystemPortal portal;

  /// Normalized immersion depth: `0.0` outside → `1.0` at the portal membrane.
  final double depth;

  /// Horizontal distance in meters to the room's portal gateway center.
  final double distanceToPortalMeters;

  /// `true` once the viewer has crossed inside `portal.floor`.
  final bool insideRoom;

  /// Brand/theme luminous accent of the destination experience.
  final Color accentColor;

  /// Discrete immersion stage derived from [insideRoom] and [depth].
  final HomeRoomImmersionPhase phase;

  /// Smooth Hermite intensity (`0.0..1.0`) for peripheral visual immersion.
  double get auraIntensity {
    final t = depth.clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  /// Angular speed multiplier for the portal's counter-rotating 3D rings.
  double get ringSpinMultiplier => 1.0 + depth * 3.4;

  /// Subtle volumetric expansion of the portal aperture as the viewer nears it.
  double get portalScale => 1.0 + depth * 0.16;

  /// Atmosphere/fog tint blend factor (`0.0..1.0`) toward [accentColor].
  double get fogBlendStrength => ((depth - 0.12) / 0.88).clamp(0.0, 1.0);
}

/// Pure-Dart evaluator for progressive spatial immersion inside every
/// `HomeEcosystemPortal` (`vr_room`, `vr_spot`, `vr_stand`).
abstract final class HomeRoomPortalImmersion {
  /// Maximum distance outside the doorway where the portal begins awakening.
  static const double doorwayWakeDistanceMeters = 1.35;

  /// Depth threshold inside the room where progressive enveloping begins.
  static const double envelopingDepthThreshold = 0.40;

  /// Depth threshold where walking all the way into the luminous portal arch
  /// reaches the core for seamless walk-through entry.
  static const double portalCoreDepthThreshold = 0.86;

  /// Returns `true` when [actionId] directly enters a destination world or
  /// experience without requiring an extra intermediate confirmation menu.
  static bool isDirectEntryAction(String actionId, {String? roomId}) =>
      actionId == 'enter' ||
      actionId == 'play' ||
      actionId == 'preview_domain' ||
      actionId == 'tour_malls' ||
      actionId == 'import_vrlz' ||
      actionId == 'live_epg' ||
      actionId == 'open_cinema' ||
      actionId.startsWith('enter') ||
      actionId.startsWith('launch_') ||
      actionId.startsWith('open_') ||
      actionId.startsWith('mall_') ||
      roomId == VrHomeEcosystemRoom.famousMalls.id;

  /// Returns `true` when walking all the way into [room]'s glowing portal core
  /// should seamlessly draw the visitor into its destination experience
  /// (excluding in-room utility panels like Avatar, Profile, or Social feed).
  static bool canAutoEnterRoom(VrHomeEcosystemRoom room) {
    if (room.targetRouteId != null && room.targetRouteId!.trim().isNotEmpty) {
      return true;
    }
    return switch (room.purpose) {
      VrHomeRoomPurpose.avatar ||
      VrHomeRoomPurpose.profile ||
      VrHomeRoomPurpose.social => false,
      _ => true,
    };
  }

  /// Evaluates the viewer's current `(eyeX, eyeZ)` against all [portals] and
  /// returns the active immersion snapshot, or `null` when out in open plaza.
  static HomeRoomPortalImmersionSnapshot? evaluate({
    required double eyeX,
    required double eyeZ,
    required Iterable<HomeEcosystemPortal> portals,
  }) {
    if (!eyeX.isFinite || !eyeZ.isFinite) return null;

    // 1. Exact containment inside a room takes absolute priority.
    for (final portal in portals) {
      if (portal.floor.contains(eyeX, eyeZ)) {
        return _snapshotForPortal(
          portal: portal,
          eyeX: eyeX,
          eyeZ: eyeZ,
          insideRoom: true,
        );
      }
    }

    // 2. Otherwise check gentle doorway anticipation right outside an open arch.
    HomeRoomPortalImmersionSnapshot? bestApproach;
    var bestDist = doorwayWakeDistanceMeters;
    for (final portal in portals) {
      final dxDoor = eyeX - portal.doorX;
      final dzDoor = eyeZ - portal.doorZ;
      final lateral = portal.isNorthSouth ? dxDoor.abs() : dzDoor.abs();
      if (lateral > portal.doorHalfWidth + 0.35) continue;
      final distDoor = math.sqrt(dxDoor * dxDoor + dzDoor * dzDoor);
      if (distDoor < bestDist) {
        bestDist = distDoor;
        final wake =
            ((doorwayWakeDistanceMeters - distDoor) / doorwayWakeDistanceMeters)
                .clamp(0.0, 1.0) *
            0.12;
        final identity = HomeRoomIdentity.forRoom(portal.room);
        final dxTerm = eyeX - portal.terminalX;
        final dzTerm = eyeZ - portal.terminalZ;
        bestApproach = HomeRoomPortalImmersionSnapshot(
          portal: portal,
          depth: wake,
          distanceToPortalMeters: math.sqrt(dxTerm * dxTerm + dzTerm * dzTerm),
          insideRoom: false,
          accentColor: Color(identity.glow),
          phase: HomeRoomImmersionPhase.approaching,
        );
      }
    }
    return bestApproach;
  }

  static HomeRoomPortalImmersionSnapshot _snapshotForPortal({
    required HomeEcosystemPortal portal,
    required double eyeX,
    required double eyeZ,
    required bool insideRoom,
  }) {
    final fx = portal.inwardForwardX;
    final fz = portal.inwardForwardZ;
    final totalSpan = math.max(
      1.0,
      (portal.terminalX - portal.doorX) * fx +
          (portal.terminalZ - portal.doorZ) * fz,
    );
    final progress =
        ((eyeX - portal.doorX) * fx + (eyeZ - portal.doorZ) * fz) / totalSpan;
    // Clamp gently so stepping inside starts at a perceptible 0.14 presence
    // and reaches 1.0 right in front of the glowing portal gateway.
    final depth = (0.14 + progress.clamp(0.0, 1.0) * 0.86).clamp(0.14, 1.0);
    final dxTerm = eyeX - portal.terminalX;
    final dzTerm = eyeZ - portal.terminalZ;
    final distTerm = math.sqrt(dxTerm * dxTerm + dzTerm * dzTerm);
    final identity = HomeRoomIdentity.forRoom(portal.room);
    final phase = depth >= portalCoreDepthThreshold
        ? HomeRoomImmersionPhase.portalCore
        : depth >= envelopingDepthThreshold
        ? HomeRoomImmersionPhase.enveloping
        : HomeRoomImmersionPhase.threshold;

    return HomeRoomPortalImmersionSnapshot(
      portal: portal,
      depth: depth,
      distanceToPortalMeters: distTerm,
      insideRoom: insideRoom,
      accentColor: Color(identity.glow),
      phase: phase,
    );
  }
}
