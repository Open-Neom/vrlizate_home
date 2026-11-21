import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:vrlizate_avatar/vrlizate_avatar.dart' show VrAvatarAppearance;
import 'package:vrlizate_scene/vrlizate_scene.dart' show VrPeerAvatarSnapshot;

/// Outbound pose and ecosystem-zone sample emitted adaptively by
/// `VirtualHomeView` so a host presence service can broadcast the local user's
/// live location to other users over LAN or Cloud.
@immutable
class VrHomeLocalPoseSample {
  const VrHomeLocalPoseSample({
    required this.x,
    required this.y,
    required this.z,
    required this.yaw,
    required this.vx,
    required this.vz,
    required this.zoneName,
    this.roomId,
    this.roomTitle,
    this.seated = false,
    required this.timestampMs,
  });

  final double x;
  final double y;
  final double z;
  final double yaw;
  final double vx;
  final double vz;
  final String zoneName;
  final String? roomId;
  final String? roomTitle;
  final bool seated;
  final int timestampMs;
}

/// Live presence record for another real user currently active anywhere in the
/// VRlizate ecosystem (same plaza, another Famous Mall, Cinema, EMXI, etc.).
@immutable
class VrHomeRemoteUserPresence {
  VrHomeRemoteUserPresence({
    required this.peerId,
    required this.displayName,
    required this.ecosystemId,
    required this.ecosystemLabel,
    required this.zoneName,
    required this.x,
    this.y = 0.0,
    required this.z,
    this.yaw = 0.0,
    this.vx = 0.0,
    this.vz = 0.0,
    VrAvatarAppearance? appearance,
    required this.updatedAtMs,
    this.transportLabel = 'Wi-Fi local',
  }) : appearance = appearance ?? VrAvatarAppearance();

  final String peerId;
  final String displayName;
  final String ecosystemId;
  final String ecosystemLabel;
  final String zoneName;
  final double x;
  final double y;
  final double z;
  final double yaw;
  final double vx;
  final double vz;
  final VrAvatarAppearance appearance;
  final int updatedAtMs;
  final String transportLabel;

  double distanceTo(double ox, double oz) {
    final dx = x - ox;
    final dz = z - oz;
    return math.sqrt(dx * dx + dz * dz);
  }

  String formattedDistance(double ox, double oz) {
    final d = distanceTo(ox, oz);
    if (!d.isFinite) return '';
    if (d < 1.0) return '< 1 m';
    return '${d.toStringAsFixed(1)} m';
  }

  VrPeerAvatarSnapshot toAvatarSnapshot({int? sequence}) =>
      VrPeerAvatarSnapshot(
        peerId: peerId,
        appearance: appearance,
        x: x,
        y: y,
        z: z,
        yaw: yaw,
        vx: vx,
        vz: vz,
        sequence: sequence,
        timestampSeconds: updatedAtMs / 1000.0,
      );
}

/// Request from host UI (e.g. Ecosystem Users Map) to smoothly jump near
/// another user's current walkable position in the active plaza.
@immutable
class VrHomePeerTeleportRequest {
  const VrHomePeerTeleportRequest({
    required this.x,
    required this.z,
    required this.label,
    this.peerId,
  });

  final double x;
  final double z;
  final String label;
  final String? peerId;
}
