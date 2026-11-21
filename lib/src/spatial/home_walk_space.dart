import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_physics/vrlizate_physics.dart';

import 'home_lobby_layout.dart';

class HomePanelPlacement {
  const HomePanelPlacement(this.forward, this.distance);
  final vm.Vector3 forward;
  final double distance;
}

/// Primary travel axis along which a [HomeWalkableElevation.ramp] interpolates
/// from `startElevationMeters` to `endElevationMeters`.
enum HomeElevationAxis { posX, negX, posZ, negZ }

/// Geometric topology of a [HomeWalkableElevation] surface.
enum HomeWalkableElevationKind { terrace, ramp, radialBowl }

/// Walkable elevation zone enabling multi-level architectural worlds (terraces,
/// smooth ramps, arched Venetian/Japanese bridges, and sunken amphitheaters)
/// without breaking flat `y = 0` legacy rooms.
class HomeWalkableElevation {
  const HomeWalkableElevation.terrace({
    required this.minX,
    required this.maxX,
    required this.minZ,
    required this.maxZ,
    required double elevationMeters,
    this.id,
  }) : kind = HomeWalkableElevationKind.terrace,
       startElevationMeters = elevationMeters,
       endElevationMeters = elevationMeters,
       axis = HomeElevationAxis.posZ,
       archHeightMeters = 0.0,
       markLandings = false,
       centerX = 0.0,
       centerZ = 0.0,
       innerRadius = 0.0,
       outerRadius = 0.0;

  /// Smooth `C¹` Hermite ramp or arched bridge (`archHeightMeters > 0`).
  const HomeWalkableElevation.ramp({
    required this.minX,
    required this.maxX,
    required this.minZ,
    required this.maxZ,
    required this.startElevationMeters,
    required this.endElevationMeters,
    required this.axis,
    this.archHeightMeters = 0.0,
    this.markLandings = false,
    this.id,
  }) : kind = HomeWalkableElevationKind.ramp,
       centerX = 0.0,
       centerZ = 0.0,
       innerRadius = 0.0,
       outerRadius = 0.0;

  /// Circular sunken social amphitheater or raised pavilion mound.
  const HomeWalkableElevation.radialBowl({
    required this.centerX,
    required this.centerZ,
    required this.innerRadius,
    required this.outerRadius,
    required double centerElevationMeters,
    double rimElevationMeters = 0.0,
    this.id,
  }) : kind = HomeWalkableElevationKind.radialBowl,
       minX = centerX - outerRadius,
       maxX = centerX + outerRadius,
       minZ = centerZ - outerRadius,
       maxZ = centerZ + outerRadius,
       startElevationMeters = centerElevationMeters,
       endElevationMeters = rimElevationMeters,
       axis = HomeElevationAxis.posZ,
       archHeightMeters = 0.0,
       markLandings = false;

  final String? id;
  final HomeWalkableElevationKind kind;
  final double minX, maxX, minZ, maxZ;
  final double startElevationMeters;
  final double endElevationMeters;
  final HomeElevationAxis axis;

  /// Inlay the first and last walking strips in a contrasting stone.
  final bool markLandings;
  final double archHeightMeters;
  final double centerX, centerZ, innerRadius, outerRadius;

  /// Returns ground elevation in meters if `(x, z)` lies within this zone, or
  /// `null` otherwise.
  double? sampleAt(double x, double z) {
    if (x < minX || x > maxX || z < minZ || z > maxZ) return null;
    switch (kind) {
      case HomeWalkableElevationKind.terrace:
        return startElevationMeters;
      case HomeWalkableElevationKind.ramp:
        final double rawT;
        switch (axis) {
          case HomeElevationAxis.posX:
            rawT = maxX > minX ? (x - minX) / (maxX - minX) : 0.0;
          case HomeElevationAxis.negX:
            rawT = maxX > minX ? (maxX - x) / (maxX - minX) : 0.0;
          case HomeElevationAxis.posZ:
            rawT = maxZ > minZ ? (z - minZ) / (maxZ - minZ) : 0.0;
          case HomeElevationAxis.negZ:
            rawT = maxZ > minZ ? (maxZ - z) / (maxZ - minZ) : 0.0;
        }
        final t = rawT.clamp(0.0, 1.0);
        // Smoothstep avoids sudden VR camera slope jolts at ramp entry/exit.
        final smooth = t * t * (3.0 - 2.0 * t);
        final slopeY =
            startElevationMeters +
            (endElevationMeters - startElevationMeters) * smooth;
        final archY = archHeightMeters != 0.0
            ? math.sin(t * math.pi) * archHeightMeters
            : 0.0;
        return slopeY + archY;
      case HomeWalkableElevationKind.radialBowl:
        final dx = x - centerX;
        final dz = z - centerZ;
        final dist = math.sqrt(dx * dx + dz * dz);
        if (dist > outerRadius) return null;
        if (dist <= innerRadius || outerRadius <= innerRadius) {
          return startElevationMeters;
        }
        final t = ((dist - innerRadius) / (outerRadius - innerRadius)).clamp(
          0.0,
          1.0,
        );
        final smooth = t * t * (3.0 - 2.0 * t);
        return startElevationMeters +
            (endElevationMeters - startElevationMeters) * smooth;
    }
  }
}

/// An interactive usable bench or panoramic viewpoint seat inside a Home world.
///
/// Players can gaze near a seat and press `A` to sit down at a natural seated
/// eye height facing the scenic view (`lookAtX`, `lookAtZ`), and press `B` (or
/// push the walk stick) to stand up smoothly at `(standUpX, standUpZ)`.
class HomeInteractiveSeat {
  const HomeInteractiveSeat({
    required this.id,
    required this.label,
    required this.x,
    required this.z,
    required this.lookAtX,
    required this.lookAtZ,
    required this.standUpX,
    required this.standUpZ,
    this.groundY = 0.0,
    this.seatedEyeOffset = 1.14,
    this.width = 1.0,
    this.depth = 2.0,
    this.seatHeight = 0.90,
  });

  final String id;
  final String label;
  final double x;
  final double z;
  final double lookAtX;
  final double lookAtZ;
  final double standUpX;
  final double standUpZ;
  final double groundY;
  final double seatedEyeOffset;
  final double width;
  final double depth;
  final double seatHeight;

  double get seatedEyeY => groundY + seatedEyeOffset;

  /// Horizontal distance squared from [eye] to the bench center.
  double horizontalDistanceSquared(vm.Vector3 eye) {
    final dx = x - eye.x;
    final dz = z - eye.z;
    return dx * dx + dz * dz;
  }

  /// Closest horizontal distance from [eye] to this seat's XZ footprint so
  /// approaching either end of a long bench or sofa detects it reliably.
  double horizontalDistanceToEdge(vm.Vector3 eye) {
    final halfW = math.max(0.25, width * 0.5);
    final halfD = math.max(0.25, depth * 0.5);
    final clampedX = eye.x.clamp(x - halfW, x + halfW);
    final clampedZ = eye.z.clamp(z - halfD, z + halfD);
    final dx = clampedX - eye.x;
    final dz = clampedZ - eye.z;
    return math.sqrt(dx * dx + dz * dz);
  }

  /// 3D ray-AABB intersection against this seat's cushion and backrest envelope.
  /// Returns the entry distance along [direction] (`>= 0`) when hit within
  /// [maxDistance], or `null` on miss.
  double? rayIntersects(
    vm.Vector3 origin,
    vm.Vector3 direction, {
    double maxDistance = 4.2,
  }) {
    final dirLenSq =
        direction.x * direction.x +
        direction.y * direction.y +
        direction.z * direction.z;
    if (!dirLenSq.isFinite || dirLenSq < 1e-8) return null;
    final invLen = 1.0 / math.sqrt(dirLenSq);
    final dx = direction.x * invLen;
    final dy = direction.y * invLen;
    final dz = direction.z * invLen;

    const pad = 0.14;
    final halfW = math.max(0.25, width * 0.5) + pad;
    final halfD = math.max(0.25, depth * 0.5) + pad;
    final minX = x - halfW;
    final maxX = x + halfW;
    final minY = groundY;
    final maxY = groundY + math.max(0.65, seatHeight) + 0.25;
    final minZ = z - halfD;
    final maxZ = z + halfD;

    var tMin = 0.0;
    var tMax = maxDistance;

    bool slab(double o, double d, double lo, double hi) {
      if (d.abs() < 1e-7) {
        return o >= lo && o <= hi;
      }
      final inv = 1.0 / d;
      var t0 = (lo - o) * inv;
      var t1 = (hi - o) * inv;
      if (t0 > t1) {
        final tmp = t0;
        t0 = t1;
        t1 = tmp;
      }
      if (t0 > tMin) tMin = t0;
      if (t1 < tMax) tMax = t1;
      return tMin <= tMax;
    }

    if (!slab(origin.x, dx, minX, maxX)) return null;
    if (!slab(origin.y, dy, minY, maxY)) return null;
    if (!slab(origin.z, dz, minZ, maxZ)) return null;
    return tMin <= maxDistance ? tMin : null;
  }

  /// Returns the effective focus distance when the viewer is either looking
  /// directly at this seat's 3D volume (ray hit within [maxDistance] + 0.8 m)
  /// or standing close to any part of its footprint while facing toward it.
  double? focusDistanceFrom(
    vm.Vector3 eye,
    vm.Vector3 forward, {
    double maxDistance = 3.4,
    double minForwardDot = 0.44,
  }) {
    final edgeDist = horizontalDistanceToEdge(eye);
    if (!edgeDist.isFinite) return null;
    final verticalDelta = (eye.y - (groundY + 1.6)).abs();
    if (verticalDelta > 1.8) return null;

    final rayHit = rayIntersects(eye, forward, maxDistance: maxDistance + 0.8);
    if (rayHit != null && edgeDist <= maxDistance + 0.6) {
      return edgeDist;
    }
    if (edgeDist > maxDistance) return null;
    if (edgeDist < 0.22) return edgeDist;

    final fLen = math.sqrt(forward.x * forward.x + forward.z * forward.z);
    if (!fLen.isFinite || fLen < 1e-4) return null;
    final fx = forward.x / fLen;
    final fz = forward.z / fLen;

    // Accept gazing toward either the nearest edge point on the bench or its center.
    final halfW = math.max(0.25, width * 0.5);
    final halfD = math.max(0.25, depth * 0.5);
    final nearestX = eye.x.clamp(x - halfW, x + halfW);
    final nearestZ = eye.z.clamp(z - halfD, z + halfD);
    final ndx = nearestX - eye.x;
    final ndz = nearestZ - eye.z;
    final nLen = math.sqrt(ndx * ndx + ndz * ndz);
    final edgeDot = nLen > 1e-4 ? (ndx / nLen) * fx + (ndz / nLen) * fz : 1.0;

    final cdx = x - eye.x;
    final cdz = z - eye.z;
    final cLen = math.sqrt(cdx * cdx + cdz * cdz);
    final centerDot = cLen > 1e-4 ? (cdx / cLen) * fx + (cdz / cLen) * fz : 1.0;

    return math.max(edgeDot, centerDot) >= minForwardDot ? edgeDist : null;
  }

  /// True when the viewer is close enough and looking toward this bench.
  bool isFocusedBy(
    vm.Vector3 eye,
    vm.Vector3 forward, {
    double maxDistance = 3.4,
    double minForwardDot = 0.44,
  }) =>
      focusDistanceFrom(
        eye,
        forward,
        maxDistance: maxDistance,
        minForwardDot: minForwardDot,
      ) !=
      null;
}

/// Lightweight XZ body collision + optional smooth multi-elevation surface
/// queries against the same geometry the GPU draws.
/// This is bounded, seated-controller locomotion, not physical room tracking.
class HomeWalkSpace {
  HomeWalkSpace({
    this.bodyRadius = 0.25,
    Iterable<HomeRoom> rooms = HomeLobbyLayout.rooms,
    Iterable<HomeLobbyBox> boxes = HomeLobbyLayout.boxes,
    Iterable<HomeWalkableElevation> elevations = const [],
  }) : rooms = List.unmodifiable(rooms),
       elevations = List.unmodifiable(elevations),
       _physics = PhysicsCharacterSpace(
         bodyRadius: bodyRadius,
         regions: rooms.map(
           (room) =>
               PhysicsWalkRegion(room.minX, room.maxX, room.minZ, room.maxZ),
         ),
         obstacles: boxes
             .where((box) => !box.walkable)
             .map(
               (box) => PhysicsObstacleBox(
                 x: box.x,
                 y: box.y,
                 z: box.z,
                 width: box.width,
                 height: box.height,
                 depth: box.depth,
               ),
             ),
       );

  static const double defaultStandingEyeHeight = 1.60;

  final double bodyRadius;
  final List<HomeRoom> rooms;
  final List<HomeWalkableElevation> elevations;
  final PhysicsCharacterSpace _physics;

  /// Samples the continuous ground height across any [elevations] list.
  static double sampleElevations(
    Iterable<HomeWalkableElevation> elevations,
    double x,
    double z,
  ) {
    if (!x.isFinite || !z.isFinite) return 0.0;
    double? best;
    for (final zone in elevations) {
      final sampled = zone.sampleAt(x, z);
      if (sampled == null) continue;
      if (best == null || sampled > best) {
        best = sampled;
      }
    }
    return best ?? 0.0;
  }

  /// Continuous ground floor elevation (in meters) at world `(x, z)`.
  /// Returns `0.0` everywhere when no [elevations] are authored.
  double groundHeightAt(double x, double z) =>
      elevations.isEmpty ? 0.0 : sampleElevations(elevations, x, z);

  /// Target VR camera eye height at world `(x, z)`.
  double eyeHeightAt(
    double x,
    double z, {
    double standingEyeHeight = defaultStandingEyeHeight,
  }) => groundHeightAt(x, z) + standingEyeHeight;

  HomeRoom? roomAt(double x, double z) {
    for (final room in rooms) {
      if (room.contains(x, z)) return room;
    }
    return null;
  }

  bool canStand(double x, double z) => _physics.canStand(x, z);

  /// Settle an interrupted arc without trapping the viewer inside a wall.
  /// Prefer the current XZ, then the last legal point seen along the route,
  /// then the jump's own start. Never substitute the plaza's global origin.
  vm.Vector3? settleCancelledJump({
    required vm.Vector3 current,
    required vm.Vector3 jumpStart,
    vm.Vector3? lastSafe,
  }) {
    for (final candidate in [current, lastSafe, jumpStart]) {
      if (candidate != null && canStand(candidate.x, candidate.z)) {
        return vm.Vector3(
          candidate.x,
          eyeHeightAt(candidate.x, candidate.z),
          candidate.z,
        );
      }
    }
    return null;
  }

  /// Choose once when opening: keep a real panel inside the room, never track
  /// the head. Near a wall it may open to the side, requiring a natural turn.
  /// A minimum 1.8 m fallback is preferable to clipping UI through architecture.
  HomePanelPlacement? placePanel({
    required vm.Vector3 eye,
    required vm.Vector3 forward,
    required double distance,
    double width = 1.78,
  }) {
    if (!canStand(eye.x, eye.z) || !distance.isFinite || distance < 1.8) {
      return null;
    }
    final flat = vm.Vector3(forward.x, 0, forward.z);
    if (!flat.length2.isFinite || flat.length2 < 1e-6) flat.setValues(0, 0, -1);
    flat.normalize();
    for (final requested in [distance, 2.6, 2.2, 1.8]) {
      if (requested > distance) continue;
      for (var step = 0; step <= 12; step++) {
        for (final sign in const [1, -1]) {
          if (step == 0 && sign < 0) continue;
          final angle = step * sign * math.pi / 12;
          final dir = vm.Vector3(
            flat.x * math.cos(angle) - flat.z * math.sin(angle),
            0,
            flat.x * math.sin(angle) + flat.z * math.cos(angle),
          );
          final center = eye + dir * requested;
          var clear = true;
          // Sample the full panel width and rays leading to each point, not
          // just the center (which could be visible through a narrow doorway).
          for (var i = -4; i <= 4 && clear; i++) {
            final offset = width / 2 * i / 4;
            final px = center.x + dir.z * offset;
            final pz = center.z - dir.x * offset;
            final segments = (requested / 0.12).ceil();
            for (var j = 1; j <= segments; j++) {
              final t = j / segments;
              if (!canStand(
                eye.x + (px - eye.x) * t,
                eye.z + (pz - eye.z) * t,
              )) {
                clear = false;
                break;
              }
            }
          }
          if (clear) return HomePanelPlacement(dir, requested);
        }
      }
    }
    return null;
  }

  /// Small substeps prevent crossing a thin wall, even at diagonal approaches.
  /// Axis sliding keeps walking parallel to a wall comfortable and predictable,
  /// and threshold bevel-funneling gently guides shoulders past doorway jambs
  /// (within 0.45 m of an open portal) so passages never snag the viewer.
  vm.Vector3 move(vm.Vector3 from, double dx, double dz) {
    if (!dx.isFinite || !dz.isFinite) return from;
    var clampedDx = dx;
    var clampedDz = dz;
    final largest = math.max(clampedDx.abs(), clampedDz.abs());
    if (largest > 0) {
      final nx = clampedDx / largest;
      final nz = clampedDz / largest;
      final normLen = math.sqrt(nx * nx + nz * nz);
      if (largest > _physics.maxMoveMeters / normLen) {
        clampedDx = nx * _physics.maxMoveMeters / normLen;
        clampedDz = nz * _physics.maxMoveMeters / normLen;
      }
    }
    final requestedLen = math.sqrt(
      clampedDx * clampedDx + clampedDz * clampedDz,
    );
    var moved = _physics.move(from, clampedDx, clampedDz);
    if (identical(moved, from)) return from;

    final actualDx = moved.x - from.x;
    final actualDz = moved.z - from.z;
    final actualLen = math.sqrt(actualDx * actualDx + actualDz * actualDz);
    if (requestedLen > 1e-4 && actualLen < requestedLen * 0.35) {
      if (clampedDz.abs() >= clampedDx.abs() && clampedDz.abs() > 1e-4) {
        final side = _findOpenPassageLateral(
          moved.x,
          moved.z,
          alongZ: true,
          forwardSign: clampedDz.sign,
        );
        if (side != 0) {
          final nudge = side * math.min(requestedLen, 0.14);
          moved = _physics.move(from, clampedDx + nudge, clampedDz);
        }
      } else if (clampedDx.abs() > 1e-4) {
        final side = _findOpenPassageLateral(
          moved.x,
          moved.z,
          alongZ: false,
          forwardSign: clampedDx.sign,
        );
        if (side != 0) {
          final nudge = side * math.min(requestedLen, 0.14);
          moved = _physics.move(from, clampedDx, clampedDz + nudge);
        }
      }
    }

    // Follow multi-level terraces/ramps/bridges smoothly (1.60 m on flat y=0).
    return moved..y = eyeHeightAt(moved.x, moved.z);
  }

  double _findOpenPassageLateral(
    double x,
    double z, {
    required bool alongZ,
    required double forwardSign,
  }) {
    const forwardProbe = 0.36;
    for (final offset in const [0.15, 0.30, 0.45]) {
      final negOpen = alongZ
          ? canStand(x - offset, z) &&
                canStand(x - offset, z + forwardSign * forwardProbe)
          : canStand(x, z - offset) &&
                canStand(x + forwardSign * forwardProbe, z - offset);
      final posOpen = alongZ
          ? canStand(x + offset, z) &&
                canStand(x + offset, z + forwardSign * forwardProbe)
          : canStand(x, z + offset) &&
                canStand(x + forwardSign * forwardProbe, z + offset);
      if (negOpen && !posOpen) return -1.0;
      if (posOpen && !negOpen) return 1.0;
    }
    return 0.0;
  }
}
