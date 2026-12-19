import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_home/vrlizate_home.dart' show VrHomeThemeData;

List<String> _findCoplanarBoxFaceOverlaps(
  List<HomeLobbyBox> boxes, {
  double planeTolerance = 1e-3,
  double minOverlapArea = 1e-3,
}) {
  final hits = <String>[];
  double spanOverlap(double a0, double a1, double b0, double b1) =>
      math.max(0.0, math.min(a1, b1) - math.max(a0, b0));

  for (var i = 0; i < boxes.length; i++) {
    final a = boxes[i];
    if (a.shape == HomeLobbyShape.ellipsoid) continue;
    final ax0 = a.x - a.width * 0.5;
    final ax1 = a.x + a.width * 0.5;
    final ay0 = a.y - a.height * 0.5;
    final ay1 = a.y + a.height * 0.5;
    final az0 = a.z - a.depth * 0.5;
    final az1 = a.z + a.depth * 0.5;

    for (var j = i + 1; j < boxes.length; j++) {
      final b = boxes[j];
      if (b.shape == HomeLobbyShape.ellipsoid) continue;
      final bx0 = b.x - b.width * 0.5;
      final bx1 = b.x + b.width * 0.5;
      final by0 = b.y - b.height * 0.5;
      final by1 = b.y + b.height * 0.5;
      final bz0 = b.z - b.depth * 0.5;
      final bz1 = b.z + b.depth * 0.5;

      // Same-facing horizontal planes (top/top or bottom/bottom) cause z-fighting.
      final ox = spanOverlap(ax0, ax1, bx0, bx1);
      final oz = spanOverlap(az0, az1, bz0, bz1);
      if (ox * oz > minOverlapArea) {
        if ((ay1 - by1).abs() < planeTolerance) {
          hits.add('${a.name} TOP vs ${b.name} TOP at y=${ay1.toStringAsFixed(4)} (${(ox * oz).toStringAsFixed(3)} m²)');
        }
        if ((ay0 - by0).abs() < planeTolerance) {
          hits.add('${a.name} BOT vs ${b.name} BOT at y=${ay0.toStringAsFixed(4)} (${(ox * oz).toStringAsFixed(3)} m²)');
        }
      }
      // Same-facing X planes.
      final oy = spanOverlap(ay0, ay1, by0, by1);
      if (oy * oz > minOverlapArea) {
        if ((ax0 - bx0).abs() < planeTolerance) {
          hits.add('${a.name} -X vs ${b.name} -X at x=${ax0.toStringAsFixed(4)} (${(oy * oz).toStringAsFixed(3)} m²)');
        }
        if ((ax1 - bx1).abs() < planeTolerance) {
          hits.add('${a.name} +X vs ${b.name} +X at x=${ax1.toStringAsFixed(4)} (${(oy * oz).toStringAsFixed(3)} m²)');
        }
      }
      // Same-facing Z planes.
      if (ox * oy > minOverlapArea) {
        if ((az0 - bz0).abs() < planeTolerance) {
          hits.add('${a.name} -Z vs ${b.name} -Z at z=${az0.toStringAsFixed(4)} (${(ox * oy).toStringAsFixed(3)} m²)');
        }
        if ((az1 - bz1).abs() < planeTolerance) {
          hits.add('${a.name} +Z vs ${b.name} +Z at z=${az1.toStringAsFixed(4)} (${(ox * oy).toStringAsFixed(3)} m²)');
        }
      }
    }
  }
  return hits;
}

void main() {
  test('HomeEcosystemLayout.nexusObservatory builds an open-sky rotunda with walkable portals and calm guide crowd', () {
    final rooms = VrHomeEcosystemRoom.defaults.take(6).toList();
    final layout = HomeEcosystemLayout.nexusObservatory(rooms);

    expect(layout.rooms.first.id, 'nexus_rotunda');
    expect(layout.portals, hasLength(6));
    expect(layout.elevations, hasLength(1));

    // Zero mall storefronts, canopies, or EN RENTA booths.
    expect(
      layout.boxes.where((b) => b.name.contains('canopy') || b.name.contains('display_frame')),
      isEmpty,
    );
    // Reflecting water mirrors are present in all 4 quadrants.
    expect(
      layout.boxes.where((b) => b.name.startsWith('ecosystem_nexus_water_quad_')),
      hasLength(4),
    );
    // Every portal pavilion is architecturally finished with roof & portal fascia.
    expect(
      layout.boxes.where((b) => b.name.endsWith('_shrine_roof')),
      hasLength(6),
    );
    expect(
      layout.boxes.where((b) => b.name.endsWith('_portal_fascia')),
      hasLength(6),
    );
    // Open-sky observatory oculus, vault ribs, perimeter entablature, botanical
    // groves, and scenic interactive benches frame the Grand Rotunda.
    expect(
      layout.boxes.where((b) => b.name.startsWith('ecosystem_nexus_oculus_beam_')),
      hasLength(4),
    );
    expect(layout.seats.length, greaterThanOrEqualTo(4));

    // Zero coplanar z-fighting overlaps across all Nexus architectural boxes.
    final overlaps = _findCoplanarBoxFaceOverlaps(layout.boxes);
    expect(overlaps, isEmpty, reason: overlaps.join('\n'));

    final space = HomeWalkSpace(
      rooms: layout.rooms,
      boxes: layout.boxes,
      elevations: layout.elevations,
    );
    // Spawn on central astrolabe dais and every portal waypoint must be walkable.
    expect(space.canStand(0, 0), isTrue);
    expect(space.groundHeightAt(0, 0), greaterThan(0.10));
    for (final wp in layout.waypoints) {
      expect(
        space.canStand(wp.x, wp.z),
        isTrue,
        reason: 'Waypoint ${wp.id} at (${wp.x}, ${wp.z}) must be walkable',
      );
    }

    // Calm observatory crowd: 1 main guide (VRilio) + 2 gentle explorers, not 30 mall shoppers.
    final crowd = HomePlazaCrowd.plan(
      layout: layout,
      theme: VrHomeThemeData.aurora,
    );
    expect(crowd.visitors, hasLength(3));
    expect(crowd.visitors.any((v) => v.id == 'plaza_social_1_b'), isTrue);
  });

  test('VirtualHomeWorldBuilder dark atmosphere look selects stellar for aurora and midnight', () {
    expect(
      VirtualHomeWorldBuilder.defaultLookNameForTheme(VrHomeThemeData.aurora),
      'Estelar',
    );
    expect(
      VirtualHomeWorldBuilder.defaultLookNameForTheme(VrHomeThemeData.midnight),
      'Estelar',
    );
    expect(
      VirtualHomeWorldBuilder.defaultLookNameForTheme(VrHomeThemeData.daylight),
      'Natural',
    );
  });
}
