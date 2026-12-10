import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_home/vrlizate_home.dart' show VrHomeThemeData;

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
