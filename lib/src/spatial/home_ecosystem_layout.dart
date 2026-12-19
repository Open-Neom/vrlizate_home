import 'dart:math' as math;

import 'package:vrlizate_world/vrlizate_world.dart';

import '../ecosystem/vr_home_ecosystem_room.dart';
import 'home_lobby_layout.dart';
import 'home_room_identity.dart';
import 'home_walk_space.dart';
import 'home_world_objects.dart';

/// Cardinal wall placement of a storefront room relative to its plaza/wing.
///
/// - [west]: room sits on the West side (`x < wallCoord`), opens `+X`
/// - [east]: room sits on the East side (`x > wallCoord`), opens `-X`
/// - [north]: room sits on the North side (`z < wallCoord`), opens `+Z`
/// - [south]: room sits on the South side (`z > wallCoord`), opens `-Z`
enum HomePortalFacing { west, east, north, south }

/// Spatial organization of the walkable Mall / Plaza.
enum HomePlazaTopology {
  /// Original two-sided boulevard extending along `+Z`.
  boulevard,

  /// Cruciform multi-wing plaza (`Atrio Norte`, `Ala Oeste`, `Ala Este`,
  /// `Atrio Sur` y `Pabellón Sur`) radiating around a central crossroads so
  /// large room inventories stay compact and distributed instead of forming an
  /// endless linear corridor.
  distributedCruciform,
}

/// A real room and its inward-facing, selectable terminal. Dimensions are
/// meters and are shared by rendering, collision and reachability tests.
class HomeEcosystemPortal {
  const HomeEcosystemPortal({
    required this.room,
    required this.floor,
    required this.side,
    required this.z,
    HomePortalFacing? facing,
    double? centerX,
    double? customHalfFrontage,
    double? customDoorHalfWidth,
  }) : _facing = facing,
       _centerX = centerX,
       _customHalfFrontage = customHalfFrontage,
       _customDoorHalfWidth = customDoorHalfWidth;

  final VrHomeEcosystemRoom room;
  final HomeRoom floor;
  final double side, z;
  final HomePortalFacing? _facing;
  final double? _centerX;
  final double? _customHalfFrontage;
  final double? _customDoorHalfWidth;

  HomePortalFacing get facing =>
      _facing ?? (side < 0 ? HomePortalFacing.west : HomePortalFacing.east);
  bool get isNorthSouth =>
      facing == HomePortalFacing.north || facing == HomePortalFacing.south;
  double get zSide => switch (facing) {
    HomePortalFacing.north => -1.0,
    HomePortalFacing.south => 1.0,
    HomePortalFacing.west || HomePortalFacing.east => 0.0,
  };
  double get wallCenterX => _centerX ?? (floor.minX + floor.maxX) / 2;
  double get roomHalfFrontage =>
      _customHalfFrontage ?? HomeEcosystemLayout.roomHalfFrontage;

  double get doorX =>
      isNorthSouth ? wallCenterX : (side < 0 ? floor.maxX : floor.minX);
  double get doorZ =>
      isNorthSouth ? (zSide < 0 ? floor.maxZ : floor.minZ) : z;
  double get outerX =>
      isNorthSouth ? wallCenterX : (side < 0 ? floor.minX : floor.maxX);
  double get outerZ =>
      isNorthSouth ? (zSide < 0 ? floor.minZ : floor.maxZ) : z;
  double get terminalX => isNorthSouth ? wallCenterX : outerX - side * .22;
  double get terminalZ => isNorthSouth ? outerZ - zSide * .22 : z;
  double get standingX => isNorthSouth ? wallCenterX : outerX - side * 2.7;
  double get standingZ => isNorthSouth ? outerZ - zSide * 2.7 : z;
  double get signX => isNorthSouth ? wallCenterX : doorX - side * .45;
  double get signZ => isNorthSouth ? doorZ - zSide * .45 : z;
  double get roomCenterX => (floor.minX + floor.maxX) / 2;
  double get roomCenterZ => isNorthSouth ? (floor.minZ + floor.maxZ) / 2 : z;
  double get terminalWidth => isNorthSouth ? 2.3 : .14;
  double get terminalDepth => isNorthSouth ? .14 : 2.3;
  double get inwardForwardX => isNorthSouth ? 0.0 : side;
  double get inwardForwardZ => isNorthSouth ? zSide : 0.0;
  double get displayOffset => roomHalfFrontage * .8;
  double get doorHalfWidth =>
      _customDoorHalfWidth ?? HomeEcosystemLayout.doorHalfWidth;
  double get yaw => switch (facing) {
    HomePortalFacing.west || HomePortalFacing.east => -side * math.pi / 2,
    HomePortalFacing.north => 0.0,
    HomePortalFacing.south => math.pi,
  };
}

/// A broad public plaza behind the material gallery. Its arrival square, garden
/// islands and side arcades leave several independent walking routes between
/// full-size experience rooms. Rendering and collision share every solid.
/// An empty inventory preserves the original Home exactly.
class HomeEcosystemLayout {
  static const plazaHalfWidth = 15.0;
  static const roomDepth = 14.0;
  static const roomHalfFrontage = 5.5;
  static const rowPitch = 14.0;
  static const firstRowZ = 24.0;
  static const entryZ = 12.5;
  static const entryHalfWidth = 3.4;
  static const doorHalfWidth = 3.3;
  static const arcadeX = 11.5;
  static const cruciformCenterZ = 36.0;
  static const cruciformHalfWidth = 6.5;
  static const cruciformSouthEndZ = 65.5;

  factory HomeEcosystemLayout.custom({
    required Iterable<HomeRoom> rooms,
    required Iterable<HomeLobbyBox> boxes,
    required Iterable<HomeEcosystemPortal> portals,
    Iterable<VrWorldEntity> worldObjects = const [],
    required Iterable<HomeLobbyWaypoint> waypoints,
    Iterable<HomeWalkableElevation> elevations = const [],
    Iterable<HomeInteractiveSeat> seats = const [],
  }) => HomeEcosystemLayout._(
    rooms,
    boxes,
    portals,
    worldObjects,
    waypoints,
    elevations: elevations,
    seats: seats,
  );

  factory HomeEcosystemLayout(
    Iterable<VrHomeEcosystemRoom> rooms, {
    Iterable<VrWorldEntity>? worldObjects,
    HomePlazaTopology topology = HomePlazaTopology.boulevard,
  }) {
    final supplied = List<VrHomeEcosystemRoom>.unmodifiable(rooms);
    final ids = <String>{};
    for (final room in supplied) {
      if (room.id.isEmpty || !ids.add(room.id)) {
        throw ArgumentError('Ecosystem rooms require unique, nonempty IDs.');
      }
    }
    if (supplied.isEmpty) {
      if (worldObjects?.isNotEmpty == true) {
        throw ArgumentError('Home objects require a plaza inventory.');
      }
      return HomeEcosystemLayout._(
        HomeLobbyLayout.rooms,
        HomeLobbyLayout.boxes,
        const [],
        const [],
        HomeLobbyLayout.waypoints,
      );
    }
    if (topology == HomePlazaTopology.distributedCruciform) {
      return _buildDistributedCruciform(supplied, worldObjects: worldObjects);
    }
    final objects = VrWorldRegistry(
      world: HomeWorldObjects.world,
      maxEntities: 128,
    );
    if (worldObjects != null) {
      for (final entity in worldObjects) {
        objects.add(entity);
      }
    }
    final rows = (supplied.length / 2).ceil();
    final endZ = firstRowZ + (rows - 1) * rowPitch + roomHalfFrontage + 3.0;
    final spaces = <HomeRoom>[
      ...HomeLobbyLayout.rooms,
      HomeRoom(
        'ecosystem_corridor',
        'Plaza de experiencias',
        -plazaHalfWidth,
        plazaHalfWidth,
        entryZ,
        endZ,
      ),
    ];
    final boxes = <HomeLobbyBox>[
      for (final box in HomeLobbyLayout.boxes)
        if (box.name != 'gallery_rear_wall') box,
    ];
    var zone = 'promenade';
    HomeRoomIdentity? identity;
    int? accent;
    void box(
      String name,
      double x,
      double y,
      double z,
      double width,
      double height,
      double depth, [
      HomeLobbyFinish finish = HomeLobbyFinish.plaster,
      int? color,
      HomeLobbyShape shape = HomeLobbyShape.cuboid,
    ]) {
      boxes.add(
        HomeLobbyBox(
          'ecosystem_$name',
          x: x,
          y: y,
          z: z,
          width: width,
          height: height,
          depth: depth,
          finish: finish,
          shape: shape,
          color:
              color ??
              (identity == null
                  ? null
                  : switch (finish) {
                      HomeLobbyFinish.stone => identity.floor,
                      HomeLobbyFinish.plaster => identity.wall,
                      HomeLobbyFinish.trim => accent,
                      HomeLobbyFinish.oak ||
                      HomeLobbyFinish.fabric ||
                      HomeLobbyFinish.rug => identity.furniture,
                    }),
          zone: zone,
        ),
      );
    }

    // Beyond the lintel the ceiling rises and the floor opens to a 30 m arrival
    // square. The gallery joins through a wide 6.8 m grand portal.
    const galleryOuterX = 4.9;
    const entryPierWidth = galleryOuterX - entryHalfWidth;
    const entryPierX = (galleryOuterX + entryHalfWidth) / 2;
    box('entry_left', -entryPierX, 2.3, entryZ, entryPierWidth, 4.6, .2);
    box('entry_right', entryPierX, 2.3, entryZ, entryPierWidth, 4.6, .2);
    box(
      'entry_lintel',
      0,
      3.95,
      entryZ,
      entryHalfWidth * 2,
      1.3,
      .2,
      HomeLobbyFinish.oak,
    );
    final plazaCenterZ = (entryZ + endZ) / 2;
    final plazaLength = endZ - entryZ;
    box(
      'corridor_floor',
      0,
      -.12,
      plazaCenterZ,
      plazaHalfWidth * 2,
      .24,
      plazaLength,
      HomeLobbyFinish.stone,
      0xFFD9D3C6,
    );
    // A single opaque sky canopy avoids expensive layered transparency. Its
    // generous headroom and upper clerestories expose the atrium's full volume.
    box(
      'atrium_sky',
      0,
      8.4,
      plazaCenterZ,
      plazaHalfWidth * 2,
      .1,
      plazaLength,
      HomeLobbyFinish.plaster,
      0xFFB8D9E5,
    );
    for (final side in const [-1.0, 1.0]) {
      box(
        'entry_wing_$side',
        side * (plazaHalfWidth + galleryOuterX) / 2,
        2.3,
        entryZ,
        plazaHalfWidth - galleryOuterX,
        4.6,
        .2,
        HomeLobbyFinish.plaster,
        0xFFE6DFD0,
      );
      box(
        'ceiling_gallery_$side',
        side * (plazaHalfWidth - 1.35),
        4.65,
        plazaCenterZ,
        2.7,
        .18,
        plazaLength,
        HomeLobbyFinish.plaster,
        0xFFE6DFD0,
      );
      box(
        'arcade_light_band_$side',
        side * (plazaHalfWidth - 2.65),
        4.53,
        plazaCenterZ,
        .15,
        .06,
        plazaLength,
        HomeLobbyFinish.trim,
        0xFFFFE7BC,
      );
      box(
        'clerestory_$side',
        side * (plazaHalfWidth - .05),
        6.55,
        plazaCenterZ,
        .2,
        3.6,
        plazaLength,
        HomeLobbyFinish.plaster,
        0xFF9EBDC3,
      );
      box(
        'clerestory_rail_$side',
        side * (plazaHalfWidth - .2),
        5.05,
        plazaCenterZ,
        .2,
        .18,
        plazaLength,
        HomeLobbyFinish.oak,
        0xFFAA9270,
      );
      for (final x in const [1.9, plazaHalfWidth - 4.7, plazaHalfWidth - 1.9]) {
        box(
          'paving_border_${side}_$x',
          side * x,
          .009,
          plazaCenterZ,
          .09,
          .018,
          plazaLength,
          HomeLobbyFinish.trim,
          0xFFAA977B,
        );
      }
    }
    box(
      'corridor_end',
      0,
      4.2,
      endZ,
      plazaHalfWidth * 2 + .2,
      8.4,
      .2,
      HomeLobbyFinish.plaster,
      0xFFE6DFD0,
    );
    box(
      'end_inset',
      0,
      3.0,
      endZ - .12,
      13,
      3.4,
      .08,
      HomeLobbyFinish.trim,
      0xFF7C9489,
    );
    for (var row = 0; row <= rows; row++) {
      final z = firstRowZ - rowPitch / 2 + row * rowPitch;
      if (z >= endZ) continue;
      box(
        'atrium_beam_$row',
        0,
        7.8,
        z,
        plazaHalfWidth * 2,
        .28,
        .24,
        HomeLobbyFinish.oak,
        0xFFAA9270,
      );
      for (final side in const [-1.0, 1.0]) {
        box(
          'clerestory_mullion_${row}_$side',
          side * (plazaHalfWidth - .25),
          6.5,
          z,
          .22,
          3.7,
          .22,
          HomeLobbyFinish.oak,
          0xFFAA9270,
        );
      }
    }
    // Broad crosswalks connect opposing shop entrances and both side arcades.
    for (var row = 0; row < rows; row++) {
      final z = firstRowZ + row * rowPitch;
      box(
        'crosswalk_$row',
        0,
        .006,
        z,
        plazaHalfWidth * 2,
        .012,
        doorHalfWidth * 2,
        HomeLobbyFinish.stone,
        0xFFECE4D5,
      );
      for (final direction in const [-1.0, 1.0]) {
        box(
          'crosswalk_edge_${row}_$direction',
          0,
          .015,
          z + direction * (doorHalfWidth + .04),
          plazaHalfWidth * 2,
          .018,
          .08,
          HomeLobbyFinish.trim,
          0xFFAA977B,
        );
      }
    }

    final portals = <HomeEcosystemPortal>[];
    for (var i = 0; i < supplied.length; i++) {
      final room = supplied[i];
      final side = i.isEven ? -1.0 : 1.0;
      final z = firstRowZ + (i ~/ 2) * rowPitch;
      portals.add(
        appendStorefrontRoom(
          room: room,
          facing: side < 0 ? HomePortalFacing.west : HomePortalFacing.east,
          wallCoord: side * plazaHalfWidth,
          alongCoord: z,
          spaces: spaces,
          boxes: boxes,
        ),
      );
    }
    zone = 'promenade';
    identity = null;
    accent = null;
    // Garden islands and benches flank the outer edges of the central plaza so
    // the main promenade stays wide and effortless to walk or sprint through,
    // while both 3 m side arcades and every storefront crosswalk remain clear.
    for (var row = -1; row < rows - 1; row++) {
      final z = firstRowZ + row * rowPitch + rowPitch / 2;
      for (final side in const [-1.0, 1.0]) {
        final x = side * (row < 0 ? 5.2 : 5.4);
        box(
          'planter_${row}_$side',
          x,
          .29,
          z,
          2.0,
          .58,
          2.4,
          HomeLobbyFinish.stone,
          0xFFB5AA96,
          HomeLobbyShape.beveledBox,
        );
        box(
          'planter_rim_${row}_$side',
          x,
          .6,
          z,
          2.12,
          .12,
          2.52,
          HomeLobbyFinish.trim,
          0xFFD6C8AF,
          HomeLobbyShape.beveledBox,
        );
        box(
          'garden_soil_${row}_$side',
          x,
          .661,
          z,
          1.76,
          .008,
          2.16,
          HomeLobbyFinish.plaster, // Fine matte grain; no wood fibers in soil.
          0xFF514438,
        );
        if (worldObjects == null) {
          objects.add(
            HomeWorldObjects.placeTree(
              id: 'tree_${row}_$side',
              x: x,
              z: z,
              mirrored: side < 0,
            ),
          );
        }
        final benchX = x + side * 1.75;
        box(
          'bench_seat_${row}_$side',
          benchX,
          .44,
          z,
          .7,
          .14,
          2.5,
          HomeLobbyFinish.oak,
          0xFFAF8A62,
          HomeLobbyShape.beveledBox,
        );
        box(
          'bench_back_${row}_$side',
          benchX - side * .32,
          .85,
          z,
          .12,
          .72,
          2.5,
          HomeLobbyFinish.oak,
          0xFFAF8A62,
          HomeLobbyShape.beveledBox,
        );
        for (final direction in const [-1.0, 1.0]) {
          box(
            'bench_foot_${row}_${side}_$direction',
            benchX,
            .2,
            z + direction * .92,
            .52,
            .4,
            .14,
            HomeLobbyFinish.trim,
            0xFF756D61,
          );
        }
      }
    }
    // Full-height piers only BETWEEN shops. Each shop owns its open doorway,
    // low display sills and high header; the odd final row stays closed opposite.
    for (final side in const [-1.0, 1.0]) {
      var from = entryZ;
      var segment = 0;
      for (final portal in portals.where((p) => p.side == side)) {
        final to = portal.z - roomHalfFrontage;
        box(
          'corridor_${side}_$segment',
          side * plazaHalfWidth,
          2.3,
          (from + to) / 2,
          .2,
          4.6,
          to - from,
        );
        from = portal.z + roomHalfFrontage;
        segment++;
      }
      box(
        'corridor_${side}_$segment',
        side * plazaHalfWidth,
        2.3,
        (from + endZ) / 2,
        .2,
        4.6,
        endZ - from,
      );
    }
    for (final entity in objects.entities) {
      boxes.addAll(HomeWorldObjects.boxesFor(entity));
    }
    final waypoints = <HomeLobbyWaypoint>[
      ...HomeLobbyLayout.waypoints,
      const HomeLobbyWaypoint(
        'mall_arrival',
        'Plaza de bienvenida del Mall',
        0,
        16.5,
        roomId: 'ecosystem_corridor',
      ),
      for (var row = 0; row < rows; row++)
        HomeLobbyWaypoint(
          'mall_crosswalk_$row',
          'Crucero ${row + 1} del Mall',
          0,
          firstRowZ + row * rowPitch,
          roomId: 'ecosystem_corridor',
        ),
      for (final portal in portals)
        HomeLobbyWaypoint(
          'portal_${portal.room.id}',
          portal.room.title,
          portal.standingX,
          portal.z,
          roomId: portal.floor.id,
        ),
      HomeLobbyWaypoint(
        'mall_rotunda',
        'Rotonda del Horizonte Sur',
        0,
        endZ - 2.2,
        roomId: 'ecosystem_corridor',
      ),
    ];
    final seats = <HomeInteractiveSeat>[
      for (final side in const [-1.0, 1.0])
        HomeInteractiveSeat(
          id: side < 0 ? 'boulevard_bench_west' : 'boulevard_bench_east',
          label: side < 0
              ? 'Banca Jardín del Atrio (Oeste)'
              : 'Banca Jardín del Atrio (Este)',
          x: side * 6.95,
          z: firstRowZ - rowPitch / 2,
          lookAtX: side * arcadeX,
          lookAtZ: firstRowZ - rowPitch / 2,
          standUpX: side * 7.95,
          standUpZ: firstRowZ - rowPitch / 2,
          seatedEyeOffset: 1.18,
          width: 0.90,
          depth: 2.15,
        ),
    ];
    return HomeEcosystemLayout._(
      spaces,
      boxes,
      portals,
      objects.entities,
      waypoints,
      seats: seats,
    );
  }

  /// Appends a full 3D storefront room facing any of the 4 cardinal plaza
  /// directions (`west`, `east`, `north`, `south`).
  ///
  /// When [room.isForLease] is `true`, builds a commercial `"EN RENTA"` window
  /// showcase with amber/emerald beacons, architectural floorplan board, and
  /// holographic `.vrlz` podium while keeping the central modal approach clear.
  static HomeEcosystemPortal appendStorefrontRoom({
    required VrHomeEcosystemRoom room,
    required HomePortalFacing facing,
    required double wallCoord,
    required double alongCoord,
    required List<HomeRoom> spaces,
    required List<HomeLobbyBox> boxes,
    double actualRoomDepth = roomDepth,
    double actualHalfFrontage = roomHalfFrontage,
  }) {
    final roomZone = 'ecosystem_${room.id}';
    final identity = HomeRoomIdentity.forRoom(room);
    final accent = room.accent;
    final isNS =
        facing == HomePortalFacing.north || facing == HomePortalFacing.south;
    final side = switch (facing) {
      HomePortalFacing.west || HomePortalFacing.north => -1.0,
      HomePortalFacing.east || HomePortalFacing.south => 1.0,
    };
    final actualDoorHalfWidth = actualHalfFrontage * (doorHalfWidth / roomHalfFrontage);

    void addBox(
      String name,
      double x,
      double y,
      double z,
      double width,
      double height,
      double depth, [
      HomeLobbyFinish finish = HomeLobbyFinish.plaster,
      int? color,
      HomeLobbyShape shape = HomeLobbyShape.cuboid,
    ]) {
      boxes.add(
        HomeLobbyBox(
          'ecosystem_$name',
          x: x,
          y: y,
          z: z,
          width: width,
          height: height,
          depth: depth,
          finish: finish,
          shape: shape,
          color:
              color ??
              switch (finish) {
                HomeLobbyFinish.stone => identity.floor,
                HomeLobbyFinish.plaster => identity.wall,
                HomeLobbyFinish.trim => accent,
                HomeLobbyFinish.oak ||
                HomeLobbyFinish.fabric ||
                HomeLobbyFinish.rug => identity.furniture,
              },
          zone: roomZone,
        ),
      );
    }

    final HomeRoom floor;
    final HomeEcosystemPortal portal;
    if (!isNS) {
      final minX = side < 0 ? wallCoord - actualRoomDepth : wallCoord;
      final maxX = side < 0 ? wallCoord : wallCoord + actualRoomDepth;
      floor = HomeRoom(
        'ecosystem_${room.id}',
        room.title,
        minX,
        maxX,
        alongCoord - actualHalfFrontage,
        alongCoord + actualHalfFrontage,
      );
      portal = HomeEcosystemPortal(
        room: room,
        floor: floor,
        side: side,
        z: alongCoord,
        facing: facing,
        customHalfFrontage: actualHalfFrontage == roomHalfFrontage
            ? null
            : actualHalfFrontage,
        customDoorHalfWidth: actualDoorHalfWidth == doorHalfWidth
            ? null
            : actualDoorHalfWidth,
      );
      final centerX = wallCoord + side * (actualRoomDepth / 2);
      addBox(
        '${room.id}_floor',
        centerX,
        -.12,
        alongCoord,
        actualRoomDepth,
        .24,
        actualHalfFrontage * 2,
        HomeLobbyFinish.stone,
      );
      addBox(
        '${room.id}_ceiling',
        centerX,
        4.65,
        alongCoord,
        actualRoomDepth,
        .15,
        actualHalfFrontage * 2,
      );
      addBox(
        '${room.id}_outer_wall',
        wallCoord + side * actualRoomDepth,
        2.3,
        alongCoord,
        .2,
        4.6,
        actualHalfFrontage * 2,
      );
      addBox(
        '${room.id}_front_wall',
        centerX,
        2.3,
        alongCoord - actualHalfFrontage,
        actualRoomDepth,
        4.6,
        .2,
      );
      addBox(
        '${room.id}_back_wall',
        centerX,
        2.3,
        alongCoord + actualHalfFrontage,
        actualRoomDepth,
        4.6,
        .2,
      );
      addBox(
        '${room.id}_door_lintel',
        wallCoord,
        3.95,
        alongCoord,
        .2,
        1.3,
        actualDoorHalfWidth * 2,
        HomeLobbyFinish.oak,
        room.isForLease ? 0xFF78350F : identity.facade,
      );
    } else {
      final minZ = side < 0 ? wallCoord - actualRoomDepth : wallCoord;
      final maxZ = side < 0 ? wallCoord : wallCoord + actualRoomDepth;
      floor = HomeRoom(
        'ecosystem_${room.id}',
        room.title,
        alongCoord - actualHalfFrontage,
        alongCoord + actualHalfFrontage,
        minZ,
        maxZ,
      );
      portal = HomeEcosystemPortal(
        room: room,
        floor: floor,
        side: side,
        z: wallCoord,
        facing: facing,
        centerX: alongCoord,
        customHalfFrontage: actualHalfFrontage,
        customDoorHalfWidth: actualDoorHalfWidth,
      );
      final centerZ = wallCoord + side * (actualRoomDepth / 2);
      addBox(
        '${room.id}_floor',
        alongCoord,
        -.12,
        centerZ,
        actualHalfFrontage * 2,
        .24,
        actualRoomDepth,
        HomeLobbyFinish.stone,
      );
      addBox(
        '${room.id}_ceiling',
        alongCoord,
        4.65,
        centerZ,
        actualHalfFrontage * 2,
        .15,
        actualRoomDepth,
      );
      addBox(
        '${room.id}_outer_wall',
        alongCoord,
        2.3,
        wallCoord + side * actualRoomDepth,
        actualHalfFrontage * 2,
        4.6,
        .2,
      );
      addBox(
        '${room.id}_front_wall',
        alongCoord - actualHalfFrontage,
        2.3,
        centerZ,
        .2,
        4.6,
        actualRoomDepth,
      );
      addBox(
        '${room.id}_back_wall',
        alongCoord + actualHalfFrontage,
        2.3,
        centerZ,
        .2,
        4.6,
        actualRoomDepth,
      );
      addBox(
        '${room.id}_door_lintel',
        alongCoord,
        3.95,
        wallCoord,
        actualDoorHalfWidth * 2,
        1.3,
        .2,
        HomeLobbyFinish.oak,
        room.isForLease ? 0xFF78350F : identity.facade,
      );
    }
    spaces.add(floor);

    final depthScale = actualRoomDepth / 7.8;
    final frontageScale = actualHalfFrontage / 3;
    const furnitureDepthScale = 9.8 / 7.8;
    const furnitureFrontageScale = 4.0 / 3;
    void part(
      String name,
      double x,
      double y,
      double offset,
      double width,
      double height,
      double depth, [
      HomeLobbyFinish finish = HomeLobbyFinish.oak,
      int? color,
      HomeLobbyShape shape = HomeLobbyShape.cuboid,
    ]) {
      final architecture =
          name.startsWith('display_sill_') ||
          name.startsWith('display_header_') ||
          name.startsWith('door_pillar_') ||
          name.startsWith('display_frame_') ||
          name.startsWith('window_ledge_') ||
          name.startsWith('marquee_light_') ||
          name.startsWith('for_lease_beacon_') ||
          name.startsWith('lobby_') ||
          name == 'fascia' ||
          name == 'canopy' ||
          name == 'threshold' ||
          name == 'interior_inlay';
      final localInto = architecture
          ? (x - 2.5) * depthScale
          : (x - 2.5) * furnitureDepthScale + (actualRoomDepth - 9.8);
      final localAlong = architecture
          ? offset * frontageScale
          : offset * furnitureFrontageScale +
                (offset.abs() >= 1
                    ? offset.sign * (actualHalfFrontage - 4.0) * .7
                    : 0);
      final scaledInto = width * (architecture ? depthScale : furnitureDepthScale);
      final scaledAlong =
          depth * (architecture ? frontageScale : furnitureFrontageScale);
      if (!isNS) {
        addBox(
          '${room.id}_$name',
          wallCoord + side * localInto,
          y,
          alongCoord + localAlong,
          scaledInto,
          height,
          scaledAlong,
          finish,
          color,
          shape,
        );
      } else {
        addBox(
          '${room.id}_$name',
          alongCoord + localAlong,
          y,
          wallCoord + side * localInto,
          scaledAlong,
          height,
          scaledInto,
          finish,
          color,
          shape,
        );
      }
    }

    for (final direction in const [-1.0, 1.0]) {
      part(
        'display_sill_$direction',
        2.5,
        .5,
        direction * 2.4,
        .2,
        1,
        1.2,
        HomeLobbyFinish.plaster,
        room.isForLease ? null : identity.facade,
      );
      part(
        'display_header_$direction',
        2.5,
        3.95,
        direction * 2.4,
        .2,
        1.3,
        1.2,
        HomeLobbyFinish.plaster,
        room.isForLease ? null : identity.facade,
      );
      part(
        'door_pillar_$direction',
        2.5,
        1.65,
        direction * 1.86,
        .26,
        3.3,
        .16,
        HomeLobbyFinish.trim,
        room.isForLease ? 0xFFF59E0B : identity.glow,
        HomeLobbyShape.cylinder,
      );
      part(
        'display_frame_$direction',
        2.5,
        2,
        direction * 2.94,
        .26,
        2,
        .14,
        HomeLobbyFinish.oak,
        room.isForLease ? 0xFF78350F : identity.canopy,
      );
      part(
        'window_ledge_$direction',
        2.42,
        1.03,
        direction * 2.42,
        .44,
        .09,
        1.08,
        HomeLobbyFinish.oak,
        room.isForLease ? null : identity.canopy,
      );
    }
    part(
      'fascia',
      2.34,
      3.74,
      0,
      .42,
      .82,
      3.9,
      HomeLobbyFinish.oak,
      room.isForLease ? 0xFF78350F : identity.facade,
    );
    part(
      'canopy',
      2.22,
      3.22,
      0,
      .88,
      .16,
      4.1,
      HomeLobbyFinish.trim,
      room.isForLease ? 0xFFF59E0B : identity.canopy,
    );
    part(
      'threshold',
      3.15,
      .008,
      0,
      1.45,
      .028,
      3.5,
      HomeLobbyFinish.trim,
      room.isForLease ? 0xFFF59E0B : identity.glow,
    );
    part(
      'interior_inlay',
      6.75,
      .004,
      0,
      5.4,
      .020,
      3.0,
      HomeLobbyFinish.rug,
      room.isForLease ? null : identity.carpet,
    );

    // Signature Experience Lobby architectural silhouette (eliminates uniform
    // grey boxy storefronts while staying lean inside the <12k triangle budget).
    if (!room.isForLease) {
      switch (identity.facadeStyle) {
        case HomeLobbyFacadeStyle.classicLibrary:
          // EMXI & Biblioteca PDF: stepped pediment cornice, fluted classical
          // entrance pilasters with brass capitals, and luminous crest beam.
          part(
            'lobby_crown_step',
            2.26,
            4.26,
            0,
            .50,
            .24,
            3.35,
            HomeLobbyFinish.trim,
            identity.canopy,
          );
          part(
            'lobby_crown_crest',
            2.18,
            4.46,
            0,
            .38,
            .12,
            2.45,
            HomeLobbyFinish.trim,
            identity.glow,
          );
          for (final dir in const [-1.0, 1.0]) {
            part(
              'lobby_pilaster_$dir',
              2.26,
              1.68,
              dir * 2.86,
              .22,
              3.36,
              .20,
              HomeLobbyFinish.stone,
              identity.facade,
            );
            part(
              'lobby_capital_$dir',
              2.26,
              3.42,
              dir * 2.86,
              .30,
              .16,
              .28,
              HomeLobbyFinish.trim,
              identity.glow,
            );
            part(
              'lobby_sconce_$dir',
              2.22,
              2.45,
              dir * 2.86,
              .14,
              .28,
              .14,
              HomeLobbyFinish.trim,
              0xFFFFD88A,
            );
          }
        case HomeLobbyFacadeStyle.concertStage:
          // Gigmeout: illuminated overhead concert truss + glowing stage spots
          // and twin stepped vertical equalizer light bars at the outer piers.
          part(
            'lobby_truss_bar',
            2.16,
            4.28,
            0,
            .32,
            .18,
            4.25,
            HomeLobbyFinish.trim,
            identity.facade,
          );
          for (var s = 0; s < 3; s++) {
            part(
              'lobby_stage_spot_$s',
              2.08,
              4.16,
              -1.2 + s * 1.2,
              .16,
              .16,
              .22,
              HomeLobbyFinish.trim,
              s == 1 ? 0xFF93C5FD : identity.glow,
            );
          }
          for (final dir in const [-1.0, 1.0]) {
            for (var bar = 0; bar < 2; bar++) {
              part(
                'lobby_eq_${dir}_$bar',
                2.24,
                1.45 + bar * .95,
                dir * 2.86,
                .14,
                .68,
                .14,
                HomeLobbyFinish.trim,
                bar == 1 ? 0xFF93C5FD : identity.glow,
              );
            }
          }
        case HomeLobbyFacadeStyle.meditationSanctuary:
          // Cyberneom: double-tier floating mystic halo crown and chamfered
          // frequency totem columns with warm golden-amber crystal caps.
          part(
            'lobby_halo_lower',
            2.18,
            4.22,
            0,
            .44,
            .12,
            3.75,
            HomeLobbyFinish.trim,
            identity.glow,
          );
          part(
            'lobby_halo_upper',
            2.16,
            4.46,
            0,
            .34,
            .10,
            2.65,
            HomeLobbyFinish.trim,
            0xFFF59E0B,
          );
          for (final dir in const [-1.0, 1.0]) {
            part(
              'lobby_totem_$dir',
              2.26,
              1.60,
              dir * 2.86,
              .20,
              3.20,
              .20,
              HomeLobbyFinish.stone,
              identity.facade,
            );
            part(
              'lobby_totem_orb_$dir',
              2.26,
              3.36,
              dir * 2.86,
              .24,
              .24,
              .24,
              HomeLobbyFinish.trim,
              identity.glow,
            );
          }
        case HomeLobbyFacadeStyle.cinemaMarquee:
          // Cine VR & Multiplex TV 24/7: grand double-stepped projecting
          // Art-Deco marquee crown + glowing vertical entrance accent blades.
          part(
            'lobby_marquee_crown',
            2.14,
            4.34,
            0,
            .58,
            .34,
            3.55,
            HomeLobbyFinish.trim,
            identity.canopy,
          );
          part(
            'lobby_marquee_rim',
            2.06,
            3.34,
            0,
            .16,
            .08,
            4.15,
            HomeLobbyFinish.trim,
            identity.glow,
          );
          for (final dir in const [-1.0, 1.0]) {
            part(
              'lobby_velvet_blade_$dir',
              2.26,
              1.72,
              dir * 2.86,
              .16,
              3.10,
              .16,
              HomeLobbyFinish.trim,
              identity.glow,
            );
          }
        case HomeLobbyFacadeStyle.studioAtelier:
          // Mi Avatar & Mi Perfil: sculptural cantilevered modernist eyebrow
          // with minimalist gallery light rails on the outer frame.
          part(
            'lobby_eyebrow',
            2.14,
            4.26,
            0,
            .66,
            .14,
            4.25,
            HomeLobbyFinish.trim,
            identity.glow,
          );
          for (final dir in const [-1.0, 1.0]) {
            part(
              'lobby_atelier_fin_$dir',
              2.24,
              1.82,
              dir * 2.86,
              .18,
              3.36,
              .12,
              HomeLobbyFinish.trim,
              identity.canopy,
            );
          }
        case HomeLobbyFacadeStyle.communityLounge:
          // Muro Social & Plazas Famosas: warm architectural colonnade with
          // slatted overhead timber pergola ribs and glowing bronze lanterns.
          for (var rib = 0; rib < 3; rib++) {
            part(
              'lobby_pergola_rib_$rib',
              2.16,
              4.28,
              -1.4 + rib * 1.4,
              .70,
              .15,
              .18,
              HomeLobbyFinish.oak,
              identity.canopy,
            );
          }
          for (final dir in const [-1.0, 1.0]) {
            part(
              'lobby_colonnade_$dir',
              2.26,
              1.68,
              dir * 2.86,
              .24,
              3.36,
              .24,
              HomeLobbyFinish.stone,
              identity.facade,
            );
            part(
              'lobby_lantern_$dir',
              2.22,
              3.36,
              dir * 2.86,
              .20,
              .22,
              .20,
              HomeLobbyFinish.trim,
              identity.glow,
            );
          }
        case HomeLobbyFacadeStyle.makerArcade:
          // Juegos Open Source, Estudio Creador & Mundos .vrlw: chamfered
          // cyber-portal bezel with dual luminous visor rails and tech pylons.
          part(
            'lobby_visor_top',
            2.14,
            4.30,
            0,
            .52,
            .14,
            4.15,
            HomeLobbyFinish.trim,
            identity.glow,
          );
          part(
            'lobby_visor_mid',
            2.18,
            3.32,
            0,
            .24,
            .08,
            3.95,
            HomeLobbyFinish.trim,
            identity.glow,
          );
          for (final dir in const [-1.0, 1.0]) {
            part(
              'lobby_tech_pylon_$dir',
              2.24,
              1.74,
              dir * 2.86,
              .20,
              3.28,
              .16,
              HomeLobbyFinish.trim,
              identity.canopy,
            );
            part(
              'lobby_tech_strip_$dir',
              2.16,
              1.74,
              dir * 2.86,
              .06,
              2.65,
              .07,
              HomeLobbyFinish.trim,
              identity.glow,
            );
          }
      }
    }

    if (room.isForLease) {
      for (var p = 0; p < 5; p++) {
        part(
          'for_lease_beacon_$p',
          2.12,
          4.08,
          -1.4 + p * .7,
          .14,
          .14,
          .28,
          HomeLobbyFinish.trim,
          p.isEven ? 0xFFFFB300 : 0xFF34D399,
        );
      }
      part(
        'for_lease_stage',
        6.8,
        .16,
        -1.95,
        2.4,
        .32,
        1.25,
        HomeLobbyFinish.stone,
        0xFF334155,
        HomeLobbyShape.beveledBox,
      );
      part(
        'for_lease_stage_rim',
        6.8,
        .34,
        -1.95,
        2.1,
        .06,
        1.05,
        HomeLobbyFinish.trim,
        0xFFF59E0B,
        HomeLobbyShape.beveledBox,
      );
      part(
        'for_lease_monolith',
        6.8,
        1.35,
        -1.95,
        1.15,
        1.95,
        .32,
        HomeLobbyFinish.trim,
        0xFF0F766E,
        HomeLobbyShape.beveledBox,
      );
      part(
        'for_lease_orb',
        6.8,
        1.42,
        -1.72,
        .62,
        .62,
        .62,
        HomeLobbyFinish.fabric,
        0xFFFBBF24,
        HomeLobbyShape.ellipsoid,
      );
      part(
        'for_lease_blueprint_frame',
        6.6,
        2.2,
        -2.76,
        3.4,
        1.65,
        .12,
        HomeLobbyFinish.oak,
        0xFF92400E,
      );
      part(
        'for_lease_blueprint_sheet',
        6.6,
        2.2,
        -2.68,
        3.1,
        1.38,
        .05,
        HomeLobbyFinish.plaster,
        0xFFFEF3C7,
      );
      part(
        'for_lease_desk',
        6.8,
        .42,
        1.95,
        2.2,
        .84,
        .95,
        HomeLobbyFinish.oak,
        0xFF78350F,
        HomeLobbyShape.beveledBox,
      );
      part(
        'for_lease_desk_top',
        6.8,
        .87,
        1.95,
        2.32,
        .07,
        1.04,
        HomeLobbyFinish.trim,
        0xFFFDE68A,
        HomeLobbyShape.beveledBox,
      );
      part(
        'for_lease_window_placard',
        3.7,
        1.35,
        2.05,
        .22,
        1.25,
        1.15,
        HomeLobbyFinish.trim,
        0xFFF59E0B,
        HomeLobbyShape.beveledBox,
      );
      // Walkable luminous gold-accent entry carpet guiding visitors into the
      // rentable domain showroom (height 0.014 -> zero collision obstruction).
      part(
        'for_lease_carpet',
        4.6,
        .007,
        0,
        4.6,
        .014,
        2.4,
        HomeLobbyFinish.trim,
        0xFFD97706,
      );
      // Luminous commercial gold/emerald vertical accent bands framing the
      // storefront doorway outside the clear passage width.
      for (final side in const [-1.0, 1.0]) {
        part(
          'for_lease_door_stripe_$side',
          2.14,
          1.72,
          side * (actualDoorHalfWidth + .18),
          .08,
          2.96,
          .14,
          HomeLobbyFinish.trim,
          0xFFF59E0B,
        );
      }
      return portal;
    }

    switch (room.purpose) {
      case VrHomeRoomPurpose.openSourceGames:
        final roomAccent = room.accent;
        final stageTint = switch (room.id) {
          'oss_hexgl' => 0xFF0E3A5E,
          'oss_pulse_survivors' => 0xFF4C1D95,
          'oss_xeonjia' => 0xFF1E5D75,
          'oss_ricochlime' => 0xFF165B3A,
          'oss_flutterflip' => 0xFF155744,
          'oss_lichess_mobile' => 0xFF5C3A21,
          'oss_hauberk' => 0xFF4A211E,
          'oss_game_of_fifteen' => 0xFF284688,
          'oss_sanmill' => 0xFF6E472B,
          'oss_setonix' => 0xFF14533C,
          _ => 0xFF7D70AD,
        };
        final cabinetTint = switch (room.id) {
          'oss_hexgl' => 0xFF0F223A,
          'oss_pulse_survivors' => 0xFF2E1065,
          'oss_xeonjia' => 0xFF1A4354,
          'oss_ricochlime' => 0xFF153828,
          'oss_flutterflip' => 0xFF1D4035,
          'oss_lichess_mobile' => 0xFF472916,
          'oss_hauberk' => 0xFF331B1A,
          'oss_game_of_fifteen' => 0xFF1F3260,
          'oss_sanmill' => 0xFF4F3420,
          'oss_setonix' => 0xFF2E1E4A,
          _ => 0xFF413A5C,
        };
        part(
          'community_stage',
          7.4,
          .12,
          -2.0,
          3.4,
          .24,
          1.2,
          HomeLobbyFinish.stone,
          stageTint,
          HomeLobbyShape.beveledBox,
        );
        part(
          'community_display_frame',
          7.1,
          2.65,
          -2.78,
          4.5,
          2.15,
          .18,
          HomeLobbyFinish.oak,
          cabinetTint,
          HomeLobbyShape.beveledBox,
        );
        part(
          'community_display',
          7.1,
          2.65,
          -2.66,
          4.1,
          1.77,
          .05,
          HomeLobbyFinish.plaster,
          roomAccent,
          HomeLobbyShape.beveledBox,
        );
        // Unique 3D centerpiece sculpture per playable game pavilion so every
        // room in the Open Source Gallery feels like its own distinct world.
        switch (room.id) {
          case 'oss_hexgl':
            // Anti-gravity racing ship + twin jet engines on glowing launch pad.
            part('hexgl_hull', 7.4, .78, -2.0, 2.2, .34, .72, HomeLobbyFinish.trim, 0xFF00E5FF, HomeLobbyShape.beveledBox);
            part('hexgl_cockpit', 7.55, 1.02, -2.0, .95, .26, .42, HomeLobbyFinish.plaster, 0xFFE0F7FF, HomeLobbyShape.ellipsoid);
            for (final s in const [-1.0, 1.0]) {
              part('hexgl_wing_$s', 7.15, .72, -2.0 + s * .56, 1.35, .12, .52, HomeLobbyFinish.trim, 0xFFF97316, HomeLobbyShape.beveledBox);
              part('hexgl_thruster_$s', 6.32, .78, -2.0 + s * .24, .34, .22, .22, HomeLobbyFinish.trim, 0xFF38BDF8, HomeLobbyShape.cylinder);
            }
          case 'oss_pulse_survivors':
            // Floating neon synth-crystal core + 4 energy pylons.
            part('pulse_core', 7.4, 1.15, -2.0, .62, 1.18, .62, HomeLobbyFinish.trim, 0xFFE879F9, HomeLobbyShape.ellipsoid);
            for (final dx in const [-1.0, 1.0]) {
              for (final dz in const [-1.0, 1.0]) {
                part('pulse_pylon_${dx}_$dz', 7.4 + dx * 1.05, .68, -2.0 + dz * .38, .22, .88, .22, HomeLobbyFinish.trim, dx < 0 ? 0xFF34D399 : 0xFFC084FC, HomeLobbyShape.cylinder);
              }
            }
          case 'oss_xeonjia':
            // Cluster of sculpted glacial ice crystal spires on snow marble.
            part('ice_spire_main', 7.4, 1.12, -2.0, .54, 1.65, .54, HomeLobbyFinish.trim, 0xFF67E8F9, HomeLobbyShape.cylinder);
            part('ice_spire_l', 6.82, .86, -1.85, .40, 1.12, .40, HomeLobbyFinish.trim, 0xFFA5F3FC, HomeLobbyShape.cylinder);
            part('ice_spire_r', 7.98, .92, -2.12, .44, 1.24, .44, HomeLobbyFinish.trim, 0xFF38BDF8, HomeLobbyShape.cylinder);
            part('ice_cap', 7.4, .32, -2.0, 2.3, .16, .95, HomeLobbyFinish.plaster, 0xFFE0F7FA, HomeLobbyShape.beveledBox);
          case 'oss_ricochlime':
            // Neon lime ricochet bumper arena with glowing orbs.
            part('rico_bumper_l', 6.55, .74, -2.0, .28, .85, .78, HomeLobbyFinish.trim, 0xFF4ADE80, HomeLobbyShape.beveledBox);
            part('rico_bumper_r', 8.25, .74, -2.0, .28, .85, .78, HomeLobbyFinish.trim, 0xFF2DD4BF, HomeLobbyShape.beveledBox);
            part('rico_orb_main', 7.4, .95, -2.0, .66, .66, .66, HomeLobbyFinish.trim, 0xFF86EFAC, HomeLobbyShape.ellipsoid);
            part('rico_orb_mini', 7.85, 1.26, -1.82, .30, .30, .30, HomeLobbyFinish.plaster, 0xFFFDE047, HomeLobbyShape.ellipsoid);
          case 'oss_flutterflip':
            // Reversi green felt table with stacked white & obsidian discs.
            part('reversi_board', 7.4, .58, -2.0, 1.85, .26, .96, HomeLobbyFinish.fabric, 0xFF059669, HomeLobbyShape.beveledBox);
            for (var i = 0; i < 4; i++) {
              part('reversi_disc_$i', 6.75 + i * .44, .78, -2.0 + (i.isEven ? -.14 : .14), .32, .12, .32, HomeLobbyFinish.trim, i.isEven ? 0xFFF8FAFC : 0xFF1E293B, HomeLobbyShape.cylinder);
            }
          case 'oss_lichess_mobile':
            // Giant marble chessboard pedestal with sculpted ivory King & obsidian Queen.
            part('chess_table', 7.4, .56, -2.0, 2.05, .28, 1.0, HomeLobbyFinish.oak, 0xFF6B3E26, HomeLobbyShape.beveledBox);
            part('chess_board', 7.4, .73, -2.0, 1.78, .08, .86, HomeLobbyFinish.plaster, 0xFFF5EFE6, HomeLobbyShape.beveledBox);
            part('chess_king_base', 6.95, 1.12, -2.0, .34, .72, .34, HomeLobbyFinish.plaster, 0xFFFFFBEB, HomeLobbyShape.cylinder);
            part('chess_king_crown', 6.95, 1.56, -2.0, .28, .22, .28, HomeLobbyFinish.trim, 0xFFFBBF24, HomeLobbyShape.ellipsoid);
            part('chess_queen_base', 7.85, 1.08, -2.0, .34, .64, .34, HomeLobbyFinish.stone, 0xFF1F2937, HomeLobbyShape.cylinder);
            part('chess_queen_crown', 7.85, 1.48, -2.0, .26, .20, .26, HomeLobbyFinish.trim, 0xFFE5C158, HomeLobbyShape.ellipsoid);
          case 'oss_hauberk':
            // Twin dungeon stone braziers with glowing ember fire & rune obelisk.
            part('crypt_obelisk', 7.4, 1.05, -2.0, .48, 1.45, .48, HomeLobbyFinish.stone, 0xFF3F2E2C, HomeLobbyShape.beveledBox);
            for (final s in const [-1.0, 1.0]) {
              part('crypt_brazier_$s', 7.4 + s * .95, .64, -2.0, .42, .68, .42, HomeLobbyFinish.stone, 0xFF44403C, HomeLobbyShape.cylinder);
              part('crypt_flame_$s', 7.4 + s * .95, 1.12, -2.0, .34, .44, .34, HomeLobbyFinish.trim, 0xFFFB923C, HomeLobbyShape.ellipsoid);
            }
          case 'oss_game_of_fifteen':
            // Sculptural sliding tile mosaic in 3 stepped rows.
            for (var col = 0; col < 3; col++) {
              for (var row = 0; row < 2; row++) {
                if (col == 2 && row == 0) continue; // Classic open 15-puzzle slot!
                final tileColor = (col + row).isEven ? 0xFFF59E0B : 0xFF60A5FA;
                part('tile_${col}_$row', 6.85 + col * .55, .62 + row * .48, -2.0, .44, .40, .24, HomeLobbyFinish.trim, tileColor, HomeLobbyShape.beveledBox);
              }
            }
          case 'oss_sanmill':
            // Zen Nine Men's Morris concentric wooden board & jade/ivory stones.
            part('mill_pedestal', 7.4, .58, -2.0, 1.95, .26, .95, HomeLobbyFinish.oak, 0xFF8C5A3C, HomeLobbyShape.beveledBox);
            part('mill_ring_inner', 7.4, .76, -2.0, 1.15, .10, .62, HomeLobbyFinish.trim, 0xFF5EEAD4, HomeLobbyShape.beveledBox);
            for (final dx in const [-.72, 0.0, .72]) {
              part('mill_stone_$dx', 7.4 + dx, .92, -2.0, .26, .20, .26, HomeLobbyFinish.plaster, dx == 0.0 ? 0xFF14B8A6 : 0xFFFDF2E9, HomeLobbyShape.ellipsoid);
            }
          case 'oss_setonix':
            // Tabletop gaming velvet podium + sculpted jumbo die & chips.
            part('tabletop_felt', 7.4, .54, -2.0, 2.05, .24, .98, HomeLobbyFinish.fabric, 0xFF065F46, HomeLobbyShape.beveledBox);
            part('tabletop_die', 7.4, 1.02, -2.0, .66, .66, .66, HomeLobbyFinish.plaster, 0xFFFAF5FF, HomeLobbyShape.beveledBox);
            for (final s in const [-1.0, 1.0]) {
              part('tabletop_chip_$s', 7.4 + s * .72, .80, -1.96, .34, .22, .34, HomeLobbyFinish.trim, s < 0 ? 0xFFF59E0B : 0xFFC084FC, HomeLobbyShape.cylinder);
            }
          default:
            part(
              'gamepad_body',
              7.4,
              .82,
              -2.0,
              1.55,
              .56,
              .58,
              HomeLobbyFinish.fabric,
              0xFF60527D,
              HomeLobbyShape.ellipsoid,
            );
            for (final end in const [-1.0, 1.0]) {
              part(
                'gamepad_grip_$end',
                7.4 + end * .53,
                .67,
                -1.96,
                .49,
                .65,
                .58,
                HomeLobbyFinish.fabric,
                0xFF60527D,
                HomeLobbyShape.ellipsoid,
              );
              part(
                'gamepad_button_$end',
                7.4 + end * .42,
                1.09,
                -1.98,
                .16,
                .08,
                .16,
                HomeLobbyFinish.trim,
                end < 0 ? 0xFFCAF3EB : 0xFFB6A0FF,
                HomeLobbyShape.cylinder,
              );
            }
        }
        for (var bay = 0; bay < 3; bay++) {
          final x = 4.8 + bay * 1.85;
          part(
            'arcade_cabinet_$bay',
            x,
            .92,
            2.15,
            1.12,
            1.84,
            .88,
            HomeLobbyFinish.oak,
            cabinetTint,
            HomeLobbyShape.beveledBox,
          );
          part(
            'arcade_screen_$bay',
            x,
            1.37,
            1.685,
            .87,
            .71,
            .055,
            HomeLobbyFinish.plaster,
            bay.isEven ? roomAccent : 0xFFE2E8F0,
            HomeLobbyShape.beveledBox,
          );
          part(
            'arcade_control_deck_$bay',
            x,
            .86,
            1.6,
            1.05,
            .12,
            .38,
            HomeLobbyFinish.trim,
            roomAccent,
            HomeLobbyShape.beveledBox,
          );
          part(
            'creator_marquee_$bay',
            x,
            2.03,
            2.02,
            1.22,
            .24,
            .48,
            HomeLobbyFinish.trim,
            null,
            HomeLobbyShape.beveledBox,
          );
        }
        for (final direction in const [-1.0, 1.0]) {
          part(
            'gallery_light_ribbon_$direction',
            6.8,
            4.35,
            direction * 2.5,
            5.8,
            .07,
            .16,
            HomeLobbyFinish.trim,
            direction < 0 ? roomAccent : 0xFFE2F8F5,
            HomeLobbyShape.beveledBox,
          );
        }
      case VrHomeRoomPurpose.profile:
        part(
          'gallery_console',
          7.4,
          .38,
          1.8,
          2.5,
          .76,
          1.2,
          HomeLobbyFinish.oak,
          null,
          HomeLobbyShape.beveledBox,
        );
        for (var p = 0; p < 3; p++) {
          part(
            'portrait_frame_$p',
            4.8 + p * 1.7,
            2.1,
            -2.82,
            1.25,
            1.65,
            .16,
            HomeLobbyFinish.trim,
          );
          part(
            'portrait_inset_$p',
            4.8 + p * 1.7,
            2.1,
            -2.71,
            1.04,
            1.42,
            .05,
            HomeLobbyFinish.plaster,
          );
          part(
            'portrait_silhouette_$p',
            4.8 + p * 1.7,
            1.96,
            -2.67,
            .43,
            .65,
            .04,
            HomeLobbyFinish.fabric,
          );
        }
      case VrHomeRoomPurpose.avatar:
        part(
          'avatar_platform',
          6.7,
          .16,
          -2.0,
          2.5,
          .32,
          2.4,
          HomeLobbyFinish.stone,
          null,
          HomeLobbyShape.cylinder,
        );
        part(
          'avatar_backdrop',
          6.7,
          1.8,
          -3.15,
          3.4,
          3.3,
          .12,
          HomeLobbyFinish.trim,
        );
        part(
          'avatar_mannequin_body',
          6.7,
          1.15,
          -2.0,
          .55,
          1.1,
          .36,
          HomeLobbyFinish.fabric,
        );
        part(
          'avatar_mannequin_head',
          6.7,
          1.95,
          -2.0,
          .42,
          .42,
          .42,
          HomeLobbyFinish.plaster,
          null,
          HomeLobbyShape.ellipsoid,
        );
        for (final armSide in const [-1.0, 1.0]) {
          part(
            'avatar_mannequin_arm_$armSide',
            6.7 + armSide * .4,
            1.15,
            -2.0,
            .18,
            .82,
            .25,
            HomeLobbyFinish.fabric,
          );
        }
        part(
          'showcase_lounge_clearance',
          6.7,
          1.2,
          1.85,
          2.5,
          2.4,
          1.8,
          HomeLobbyFinish.fabric,
        );
      case VrHomeRoomPurpose.social:
        for (final direction in const [-1.0, 1.0]) {
          part(
            'sofa_seat_$direction',
            7.4,
            .3,
            direction * 1.8,
            2.7,
            .6,
            1.1,
            HomeLobbyFinish.fabric,
            null,
            HomeLobbyShape.beveledBox,
          );
          part(
            'sofa_back_$direction',
            7.4,
            .9,
            direction * 2.25,
            2.7,
            .7,
            .23,
            HomeLobbyFinish.fabric,
            null,
            HomeLobbyShape.beveledBox,
          );
          for (final end in const [-1.0, 1.0]) {
            part(
              'sofa_arm_${direction}_$end',
              7.4 + end * 1.25,
              .7,
              direction * 1.8,
              .2,
              .25,
              1.1,
              HomeLobbyFinish.oak,
              null,
              HomeLobbyShape.beveledBox,
            );
          }
        }
        part(
          'community_board',
          4.8,
          2.05,
          -2.82,
          1.7,
          1.35,
          .1,
          HomeLobbyFinish.trim,
        );
      case VrHomeRoomPurpose.creation:
        part(
          'workbench',
          7.4,
          .4,
          1.8,
          2.5,
          .8,
          1.2,
          HomeLobbyFinish.oak,
          null,
          HomeLobbyShape.beveledBox,
        );
        part(
          'design_wall',
          6.7,
          2.15,
          -2.81,
          4,
          1.8,
          .12,
          HomeLobbyFinish.trim,
        );
        for (var p = 0; p < 3; p++) {
          part(
            'prototype_$p',
            6.7 + p * .65,
            1.0 + p * .15,
            1.8,
            .4,
            .4 + p * .3,
            .4,
            HomeLobbyFinish.trim,
          );
          part(
            'project_tile_$p',
            5.45 + p * 1.25,
            2.15,
            -2.7,
            .85,
            1.2,
            .08,
            HomeLobbyFinish.plaster,
          );
        }
      case VrHomeRoomPurpose.reading:
        part(
          'reading_table',
          7.4,
          .38,
          1.8,
          2.5,
          .76,
          1.2,
          HomeLobbyFinish.oak,
          null,
          HomeLobbyShape.beveledBox,
        );
        for (var bay = 0; bay < 3; bay++) {
          final x = 4.8 + bay * 1.7;
          part('bookcase_back_$bay', x, 1.4, -2.75, 1.5, 2.8, .18);
          for (var shelf = 0; shelf < 3; shelf++) {
            final y = .4 + shelf * .85;
            part('shelf_${bay}_$shelf', x, y, -2.5, 1.5, .09, .65);
            for (var book = 0; book < 3; book++) {
              part(
                'books_${bay}_${shelf}_$book',
                x - .47 + book * .46,
                y + .33,
                -2.52,
                .32,
                .55,
                .37,
                book.isEven ? HomeLobbyFinish.trim : HomeLobbyFinish.fabric,
              );
            }
          }
        }
      case VrHomeRoomPurpose.music:
        part('listening_stage', 7.4, .13, 1.8, 3.5, .26, 1.5);
        for (final direction in const [-1.0, 1.0]) {
          part(
            'speaker_$direction',
            7.4 + direction * 1.25,
            1.05,
            2.02,
            .7,
            1.6,
            .64,
            HomeLobbyFinish.fabric,
          );
          for (var cone = 0; cone < 2; cone++) {
            part(
              'speaker_cone_${direction}_$cone',
              7.4 + direction * 1.25,
              .75 + cone * .64,
              1.68,
              .46,
              .46,
              .05,
              HomeLobbyFinish.trim,
            );
          }
        }
        for (var p = 0; p < 6; p++) {
          part(
            'acoustic_panel_$p',
            4.25 + p * .9,
            2.15,
            -2.78,
            .55,
            1.9 - (p % 3) * .25,
            .18,
            HomeLobbyFinish.fabric,
          );
        }
      case VrHomeRoomPurpose.meditation:
        part(
          'tatami_platform',
          7.4,
          .14,
          1.8,
          2.5,
          .28,
          1.2,
          HomeLobbyFinish.fabric,
        );
        for (var p = 0; p < 9; p++) {
          part(
            'bamboo_screen_$p',
            4.6 + p * .57,
            1.7,
            -2.8,
            .13,
            3.4,
            .15,
            HomeLobbyFinish.oak,
            0xFFAD986D,
            HomeLobbyShape.cylinder,
          );
        }
        for (final x in const [4.7, 9.1]) {
          part(
            'stone_planter_$x',
            x,
            .35,
            2.12,
            .7,
            .7,
            .7,
            HomeLobbyFinish.stone,
            null,
            HomeLobbyShape.cylinder,
          );
          part(
            'plant_crown_$x',
            x,
            1.0,
            2.12,
            .65,
            .8,
            .65,
            HomeLobbyFinish.fabric,
            0xFF64806C,
            HomeLobbyShape.ellipsoid,
          );
        }
      case VrHomeRoomPurpose.cinema:
        part(
          'screen_frame',
          10.03,
          3.5,
          0,
          .12,
          1.5,
          4.1,
          HomeLobbyFinish.oak,
          0xFF322E38,
        );
        part(
          'screen',
          9.94,
          3.5,
          0,
          .06,
          1.25,
          3.8,
          HomeLobbyFinish.plaster,
          0xFFDDDCD9,
        );
        for (var row = 0; row < 2; row++) {
          final x = 5.7 + row * 1.7;
          for (final direction in const [-1.0, 1.0]) {
            part(
              'seat_${row}_$direction',
              x,
              .35,
              direction * 1.8,
              .9,
              .7,
              1.05,
              HomeLobbyFinish.fabric,
              null,
              HomeLobbyShape.beveledBox,
            );
            part(
              'seat_back_${row}_$direction',
              x - .37,
              .94,
              direction * 1.8,
              .18,
              .8,
              1.05,
              HomeLobbyFinish.fabric,
              null,
              HomeLobbyShape.beveledBox,
            );
          }
        }
        for (var p = 0; p < 7; p++) {
          part(
            'marquee_light_$p',
            2.12,
            4.08,
            -1.5 + p * .5,
            .13,
            .12,
            .22,
            HomeLobbyFinish.trim,
            0xFFFFDF9C,
          );
        }
      case VrHomeRoomPurpose.portableWorld:
        part(
          'world_compass_stage',
          7.2,
          .12,
          -2.0,
          2.8,
          .24,
          1.4,
          HomeLobbyFinish.stone,
          0xFF3E7C78,
          HomeLobbyShape.beveledBox,
        );
        for (final pillarSide in const [-1.0, 1.0]) {
          part(
            'world_portal_pillar_$pillarSide',
            7.2 + pillarSide * .95,
            1.45,
            -2.0,
            .26,
            2.4,
            .26,
            HomeLobbyFinish.oak,
            0xFF285956,
            HomeLobbyShape.cylinder,
          );
        }
        part(
          'world_portal_lintel',
          7.2,
          2.75,
          -2.0,
          2.35,
          .24,
          .34,
          HomeLobbyFinish.trim,
          0xFF63E6BE,
          HomeLobbyShape.beveledBox,
        );
        part(
          'world_portal_orb',
          7.2,
          1.45,
          -2.0,
          .75,
          .75,
          .75,
          HomeLobbyFinish.fabric,
          0xFF63E6BE,
          HomeLobbyShape.ellipsoid,
        );
        part(
          'world_horizon_display',
          7.1,
          2.45,
          2.62,
          3.8,
          1.65,
          .12,
          HomeLobbyFinish.plaster,
          0xFF8EE8D8,
          HomeLobbyShape.beveledBox,
        );
    }
    return portal;
  }

  /// Seals solid wall piers along a boundary `[start, end]`, leaving open
  /// `[min, max]` intervals for storefronts and lateral wing archways.
  static void fillWallSegments({
    required List<HomeLobbyBox> boxes,
    required String prefix,
    required bool alongX,
    required double fixedCoord,
    required double start,
    required double end,
    required List<(double, double)> openings,
    double height = 4.6,
    int? color,
    String zone = 'promenade',
  }) {
    final sorted = [...openings]..sort((a, b) => a.$1.compareTo(b.$1));
    var cursor = start;
    var index = 0;
    void emit(double from, double to) {
      final length = to - from;
      if (length <= 0.02) return;
      final mid = (from + to) / 2;
      boxes.add(
        HomeLobbyBox(
          'ecosystem_${prefix}_$index',
          x: alongX ? mid : fixedCoord,
          y: height / 2,
          z: alongX ? fixedCoord : mid,
          width: alongX ? length : .2,
          height: height,
          depth: alongX ? .2 : length,
          finish: HomeLobbyFinish.plaster,
          color: color,
          zone: zone,
        ),
      );
      index++;
    }

    for (final (openStart, openEnd) in sorted) {
      if (openStart > cursor) emit(cursor, openStart);
      if (openEnd > cursor) cursor = openEnd;
    }
    if (end > cursor) emit(cursor, end);
  }

  static HomeEcosystemLayout _buildDistributedCruciform(
    List<VrHomeEcosystemRoom> supplied, {
    Iterable<VrWorldEntity>? worldObjects,
  }) {
    final objects = VrWorldRegistry(
      world: HomeWorldObjects.world,
      maxEntities: 128,
    );
    if (worldObjects != null) {
      for (final entity in worldObjects) {
        objects.add(entity);
      }
    }

    const cruciformRoomDepth = 10.5;
    const firstWingBayX = 31.8;
    const wingBayPitch = 13.0;
    final numBays = math.max(1, ((supplied.length - 8) / 4).ceil());
    final wingEnd = firstWingBayX + (numBays - 1) * wingBayPitch + 6.5;
    const wingMinZ = cruciformCenterZ - cruciformHalfWidth; // 29.5
    const wingMaxZ = cruciformCenterZ + cruciformHalfWidth; // 42.5
    const endZ = cruciformSouthEndZ; // 65.5

    final spaces = <HomeRoom>[
      ...HomeLobbyLayout.rooms,
      const HomeRoom(
        'ecosystem_corridor',
        'Gran Crucero Central VRlizate',
        -plazaHalfWidth,
        plazaHalfWidth,
        entryZ,
        endZ,
      ),
      HomeRoom(
        'ecosystem_west_wing',
        'Ala Oeste del Crucero',
        -wingEnd,
        -plazaHalfWidth,
        wingMinZ,
        wingMaxZ,
      ),
      HomeRoom(
        'ecosystem_east_wing',
        'Ala Este del Crucero',
        plazaHalfWidth,
        wingEnd,
        wingMinZ,
        wingMaxZ,
      ),
    ];

    final boxes = <HomeLobbyBox>[
      for (final b in HomeLobbyLayout.boxes)
        if (b.name != 'gallery_rear_wall') b,
    ];
    void pBox(
      String name,
      double x,
      double y,
      double z,
      double width,
      double height,
      double depth, [
      HomeLobbyFinish finish = HomeLobbyFinish.plaster,
      int? color,
      HomeLobbyShape shape = HomeLobbyShape.cuboid,
      bool walkable = false,
    ]) {
      boxes.add(
        HomeLobbyBox(
          'ecosystem_$name',
          x: x,
          y: y,
          z: z,
          width: width,
          height: height,
          depth: depth,
          finish: finish,
          shape: shape,
          color: color,
          zone: 'promenade',
          walkable: walkable,
        ),
      );
    }

    // Entry archway from the Gallery into the Arrival Square (6.8 m portal).
    const galleryOuterX = 4.9;
    const entryPierWidth = galleryOuterX - entryHalfWidth;
    const entryPierX = (galleryOuterX + entryHalfWidth) / 2;
    pBox('entry_left', -entryPierX, 2.3, entryZ, entryPierWidth, 4.6, .2);
    pBox('entry_right', entryPierX, 2.3, entryZ, entryPierWidth, 4.6, .2);
    pBox(
      'entry_lintel',
      0,
      3.95,
      entryZ,
      entryHalfWidth * 2,
      1.3,
      .2,
      HomeLobbyFinish.oak,
    );
    for (final side in const [-1.0, 1.0]) {
      pBox(
        'entry_wing_$side',
        side * (plazaHalfWidth + galleryOuterX) / 2,
        2.3,
        entryZ,
        plazaHalfWidth - galleryOuterX,
        4.6,
        .2,
        HomeLobbyFinish.plaster,
        0xFFE6DFD0,
      );
    }

    // Central N-S Plaza floor & sky canopy + East/West lateral wing floors & sky.
    const plazaCenterZ = (entryZ + endZ) / 2;
    const plazaLength = endZ - entryZ;
    pBox(
      'corridor_floor',
      0,
      -.12,
      plazaCenterZ,
      plazaHalfWidth * 2,
      .24,
      plazaLength,
      HomeLobbyFinish.stone,
      0xFFD9D3C6,
    );
    pBox(
      'atrium_sky',
      0,
      8.8,
      plazaCenterZ,
      wingEnd * 2,
      .1,
      plazaLength + 4,
      HomeLobbyFinish.plaster,
      0xFFB8D9E5,
    );
    final wingLength = wingEnd - plazaHalfWidth;
    for (final side in const [-1.0, 1.0]) {
      final wingCenterX = side * (plazaHalfWidth + wingLength / 2);
      pBox(
        'wing_floor_$side',
        wingCenterX,
        -.12,
        cruciformCenterZ,
        wingLength,
        .24,
        cruciformHalfWidth * 2,
        HomeLobbyFinish.stone,
        0xFFE2DDD0,
      );
      // Monumental triumphal arch header framing each lateral wing at x = ±15 m.
      pBox(
        'wing_arch_header_$side',
        side * plazaHalfWidth,
        6.2,
        cruciformCenterZ,
        .36,
        3.2,
        cruciformHalfWidth * 2,
        HomeLobbyFinish.oak,
        0xFFAA9270,
      );
      for (var rib = 0; rib <= numBays; rib++) {
        final rx = side * (plazaHalfWidth + 6.0 + rib * 12.5);
        if (rx.abs() < wingEnd) {
          pBox(
            'wing_skylight_beam_${side}_$rib',
            rx,
            7.4,
            cruciformCenterZ,
            .26,
            .28,
            cruciformHalfWidth * 2,
            HomeLobbyFinish.oak,
            0xFFAA9270,
          );
        }
      }
    }

    // Croquis 1 — Rotonda Circular Central (+0.36 m sculpted radial dais) with
    // walkable inlaid bronze compass medallion resting cleanly atop the dais
    // and 4 fluted travertine columns carrying the overhead pergola crown ring.
    const rotundaHeight = 0.36;
    pBox(
      'cruciform_compass_outer',
      0,
      rotundaHeight + .007,
      cruciformCenterZ,
      8.8,
      .014,
      8.8,
      HomeLobbyFinish.trim,
      0xFFB59A72,
      HomeLobbyShape.cylinder,
      true,
    );
    pBox(
      'cruciform_compass_inner',
      0,
      rotundaHeight + .013,
      cruciformCenterZ,
      5.8,
      .014,
      5.8,
      HomeLobbyFinish.stone,
      0xFFF2ECE1,
      HomeLobbyShape.cylinder,
      true,
    );
    pBox(
      'cruciform_compass_star',
      0,
      rotundaHeight + .019,
      cruciformCenterZ,
      2.2,
      .014,
      2.2,
      HomeLobbyFinish.trim,
      0xFF0D9488,
      HomeLobbyShape.cylinder,
      true,
    );
    // Open-sky hollow architectural oculus frame above the Central Crossroads
    // (0, 36.0), resting directly atop the 4 fluted travertine column capitals
    // at (±9.4, 28.2) & (±9.4, 43.8). Leaves a wide 17.6 m × 11.2 m central
    // sky opening so the real physical HDR sky floods the Rotonda cleanly.
    for (final sz in const [-1.0, 1.0]) {
      final bz = cruciformCenterZ + sz * 7.8;
      pBox(
        'cruciform_oculus_beam_ns_$sz',
        0,
        8.15,
        bz,
        19.6,
        .42,
        .72,
        HomeLobbyFinish.oak,
        0xFFC9A66B,
        HomeLobbyShape.beveledBox,
      );
      pBox(
        'cruciform_oculus_trim_ns_$sz',
        0,
        7.92,
        bz,
        19.7,
        .08,
        .80,
        HomeLobbyFinish.trim,
        0xFFB8996B,
      );
      // Outer marginal pergola rafter framing the wide-open central sky oculus.
      pBox(
        'cruciform_oculus_rafter_$sz',
        0,
        8.08,
        cruciformCenterZ + sz * 5.8,
        18.2,
        .22,
        .26,
        HomeLobbyFinish.oak,
        0xFFB89062,
      );
    }
    for (final sx in const [-1.0, 1.0]) {
      final bx = sx * 9.4;
      pBox(
        'cruciform_oculus_beam_ew_$sx',
        bx,
        8.15,
        cruciformCenterZ,
        .72,
        .42,
        16.4,
        HomeLobbyFinish.oak,
        0xFFC9A66B,
        HomeLobbyShape.beveledBox,
      );
      pBox(
        'cruciform_oculus_trim_ew_$sx',
        bx,
        7.92,
        cruciformCenterZ,
        .80,
        .08,
        16.5,
        HomeLobbyFinish.trim,
        0xFFB8996B,
      );
    }
    for (final sx in const [-1.0, 1.0]) {
      for (final sz in const [-1.0, 1.0]) {
        final cx = sx * 9.4;
        final cz = cruciformCenterZ + sz * 7.8;
        pBox(
          'rotunda_col_plinth_${sx}_$sz',
          cx,
          .12,
          cz,
          .82,
          .24,
          .82,
          HomeLobbyFinish.trim,
          0xFF9F8866,
          HomeLobbyShape.beveledBox,
        );
        pBox(
          'rotunda_col_shaft_${sx}_$sz',
          cx,
          4.04,
          cz,
          .54,
          7.60,
          .54,
          HomeLobbyFinish.stone,
          0xFFE8E0D1,
          HomeLobbyShape.cylinder,
        );
        pBox(
          'rotunda_col_capital_${sx}_$sz',
          cx,
          7.86,
          cz,
          .88,
          .26,
          .88,
          HomeLobbyFinish.trim,
          0xFFB8996B,
          HomeLobbyShape.beveledBox,
        );
      }
    }

    // Croquis 1 — Arrival Courtyard Reflecting-Pool Benches nestled at x = ±5.55
    // (1.3+ m clear of both x = ±3.5 and x = ±7.5 grand N-S sprint avenues),
    // facing inward toward the reflecting water mirror at z = 17.5.
    for (final side in const [-1.0, 1.0]) {
      final bx = side * 5.55;
      pBox(
        'water_court_bench_seat_$side',
        bx,
        .44,
        17.5,
        .70,
        .14,
        2.60,
        HomeLobbyFinish.oak,
        0xFFAF8A62,
        HomeLobbyShape.beveledBox,
      );
      pBox(
        'water_court_bench_back_$side',
        bx + side * .31,
        .68,
        17.5,
        .12,
        .40,
        2.60,
        HomeLobbyFinish.oak,
        0xFFAF8A62,
        HomeLobbyShape.beveledBox,
      );
      for (final dir in const [-1.0, 1.0]) {
        pBox(
          'water_court_bench_foot_${side}_$dir',
          bx,
          .20,
          17.5 + dir * .96,
          .52,
          .40,
          .14,
          HomeLobbyFinish.trim,
          0xFF756D61,
        );
      }
    }

    // Croquis 1 — Sweeping Full-Width Mirador Belvedere Sur (+0.95 m elevated
    // panoramic terrace at x in [-8.4, 8.4], z in [53.2, 60.4]) with sunlit oak
    // pergola canopy supported at x = ±8.85 (clear of all sprint avenues) and
    // twin panoramic lounge benches facing the Grand Crucero & open HDR sky.
    const belvedereY = 0.95;
    for (final sx in const [-1.0, 1.0]) {
      for (final cz in const [53.60, 60.00]) {
        pBox(
          'belvedere_post_${sx}_$cz',
          sx * 8.85,
          belvedereY + 1.85,
          cz,
          .24,
          3.70,
          .24,
          HomeLobbyFinish.trim,
          0xFF8A7559,
          HomeLobbyShape.cylinder,
        );
      }
    }
    for (var i = 0; i < 5; i++) {
      pBox(
        'belvedere_pergola_beam_$i',
        0,
        belvedereY + 3.74,
        53.6 + i * 1.60,
        18.2,
        .18,
        .20,
        HomeLobbyFinish.oak,
        0xFFB58E60,
      );
    }
    // Twin Panoramic Belvedere Overlook Benches placed cleanly at x = ±5.60
    // (1.3+ m clear of both x = ±3.5 and x = ±7.5 sprint lanes) atop +0.95 m.
    for (final side in const [-1.0, 1.0]) {
      final bx = side * 5.60;
      pBox(
        'belvedere_bench_seat_$side',
        bx,
        belvedereY + .42,
        56.8,
        .70,
        .14,
        3.0,
        HomeLobbyFinish.oak,
        0xFFB58E60,
        HomeLobbyShape.beveledBox,
      );
      pBox(
        'belvedere_bench_back_$side',
        bx + side * .31,
        belvedereY + .68,
        56.8,
        .12,
        .40,
        3.0,
        HomeLobbyFinish.oak,
        0xFFB58E60,
        HomeLobbyShape.beveledBox,
      );
      for (final dir in const [-1.0, 1.0]) {
        pBox(
          'belvedere_bench_foot_${side}_$dir',
          bx,
          belvedereY + .19,
          56.8 + dir * 1.12,
          .52,
          .38,
          .14,
          HomeLobbyFinish.trim,
          0xFF756D61,
        );
      }
    }
    for (final z in const [18.0, 27.5, 45.0, 56.5]) {
      pBox(
        'atrium_beam_$z',
        0,
        7.8,
        z,
        plazaHalfWidth * 2,
        .28,
        .24,
        HomeLobbyFinish.oak,
        0xFFAA9270,
      );
    }

    // Build distributed slot table around all 4 wings (Norte, Oeste, Este, Sur)
    // in concentric proximity rings:
    //   Ring 1 (~14–16 m from Rotonda): North Arrival (z=22), Wing Bay 0
    //     (x=±31.8), and South Promenade (z=51) — all flagship lobbies stay
    //     within a short pleasant stroll with >=2 m breathing piers between them.
    //   Ring 2 (outer wing bays & south pavilion): remaining rooms.
    final slots = <(HomePortalFacing, double, double)>[
      (HomePortalFacing.west, -plazaHalfWidth, 22.0),
      (HomePortalFacing.east, plazaHalfWidth, 22.0),
      (HomePortalFacing.north, wingMinZ, -firstWingBayX),
      (HomePortalFacing.north, wingMinZ, firstWingBayX),
      (HomePortalFacing.south, wingMaxZ, -firstWingBayX),
      (HomePortalFacing.south, wingMaxZ, firstWingBayX),
      (HomePortalFacing.west, -plazaHalfWidth, 51.0),
      (HomePortalFacing.east, plazaHalfWidth, 51.0),
      for (var b = 1; b < numBays; b++) ...[
        (HomePortalFacing.north, wingMinZ, -(firstWingBayX + b * wingBayPitch)),
        (HomePortalFacing.north, wingMinZ, firstWingBayX + b * wingBayPitch),
        (HomePortalFacing.south, wingMaxZ, -(firstWingBayX + b * wingBayPitch)),
        (HomePortalFacing.south, wingMaxZ, firstWingBayX + b * wingBayPitch),
      ],
      (HomePortalFacing.west, -wingEnd, cruciformCenterZ),
      (HomePortalFacing.east, wingEnd, cruciformCenterZ),
      (HomePortalFacing.south, endZ, -9.2),
      (HomePortalFacing.south, endZ, 9.2),
    ];

    // Ensure any avatar showcase room lands on an East/West slot so HomeShowcase
    // keeps its exact orientation invariants.
    final orderedRooms = [...supplied];
    final assignedSlots = <(HomePortalFacing, double, double)>[];
    final availableSlots = [...slots];
    for (final room in orderedRooms) {
      if (room.purpose == VrHomeRoomPurpose.avatar) {
        final ewIndex = availableSlots.indexWhere(
          (s) => s.$1 == HomePortalFacing.east || s.$1 == HomePortalFacing.west,
        );
        assignedSlots.add(
          availableSlots.removeAt(ewIndex >= 0 ? ewIndex : 0),
        );
      } else {
        assignedSlots.add(availableSlots.removeAt(0));
      }
    }

    final portals = <HomeEcosystemPortal>[];
    for (var i = 0; i < orderedRooms.length; i++) {
      final (facing, wallCoord, alongCoord) = assignedSlots[i];
      portals.add(
        appendStorefrontRoom(
          room: orderedRooms[i],
          facing: facing,
          wallCoord: wallCoord,
          alongCoord: alongCoord,
          spaces: spaces,
          boxes: boxes,
          actualRoomDepth: cruciformRoomDepth,
        ),
      );
    }

    // Seal all 10 perimeter segments around the Cruciform Plaza & Lateral Wings.
    List<(double, double)> portalSpansWhere(
      bool Function(HomeEcosystemPortal) predicate,
    ) => [
      for (final p in portals.where(predicate))
        p.isNorthSouth
            ? (p.wallCenterX - p.roomHalfFrontage, p.wallCenterX + p.roomHalfFrontage)
            : (p.z - p.roomHalfFrontage, p.z + p.roomHalfFrontage),
    ];

    fillWallSegments(
      boxes: boxes,
      prefix: 'corridor_west',
      alongX: false,
      fixedCoord: -plazaHalfWidth,
      start: entryZ,
      end: endZ,
      openings: [
        (wingMinZ, wingMaxZ),
        ...portalSpansWhere(
          (p) =>
              p.facing == HomePortalFacing.west &&
              (p.doorX + plazaHalfWidth).abs() < 0.05,
        ),
      ],
      color: 0xFFE6DFD0,
    );
    fillWallSegments(
      boxes: boxes,
      prefix: 'corridor_east',
      alongX: false,
      fixedCoord: plazaHalfWidth,
      start: entryZ,
      end: endZ,
      openings: [
        (wingMinZ, wingMaxZ),
        ...portalSpansWhere(
          (p) =>
              p.facing == HomePortalFacing.east &&
              (p.doorX - plazaHalfWidth).abs() < 0.05,
        ),
      ],
      color: 0xFFE6DFD0,
    );
    fillWallSegments(
      boxes: boxes,
      prefix: 'corridor_south',
      alongX: true,
      fixedCoord: endZ,
      start: -plazaHalfWidth,
      end: plazaHalfWidth,
      openings: portalSpansWhere(
        (p) =>
            p.facing == HomePortalFacing.south && (p.doorZ - endZ).abs() < 0.05,
      ),
      height: 8.4,
      color: 0xFFE6DFD0,
    );
    pBox(
      'end_inset',
      0,
      3.4,
      endZ - .12,
      6.4,
      3.2,
      .08,
      HomeLobbyFinish.trim,
      0xFF7C9489,
    );

    fillWallSegments(
      boxes: boxes,
      prefix: 'west_wing_north',
      alongX: true,
      fixedCoord: wingMinZ,
      start: -wingEnd,
      end: -plazaHalfWidth,
      openings: portalSpansWhere(
        (p) => p.facing == HomePortalFacing.north && p.wallCenterX < 0,
      ),
      color: 0xFFE6DFD0,
    );
    fillWallSegments(
      boxes: boxes,
      prefix: 'west_wing_south',
      alongX: true,
      fixedCoord: wingMaxZ,
      start: -wingEnd,
      end: -plazaHalfWidth,
      openings: portalSpansWhere(
        (p) => p.facing == HomePortalFacing.south && (p.doorZ - wingMaxZ).abs() < 0.05 && p.wallCenterX < 0,
      ),
      color: 0xFFE6DFD0,
    );
    fillWallSegments(
      boxes: boxes,
      prefix: 'west_wing_end',
      alongX: false,
      fixedCoord: -wingEnd,
      start: wingMinZ,
      end: wingMaxZ,
      openings: portalSpansWhere(
        (p) =>
            p.facing == HomePortalFacing.west &&
            (p.doorX + wingEnd).abs() < 0.05,
      ),
      color: 0xFFE6DFD0,
    );

    fillWallSegments(
      boxes: boxes,
      prefix: 'east_wing_north',
      alongX: true,
      fixedCoord: wingMinZ,
      start: plazaHalfWidth,
      end: wingEnd,
      openings: portalSpansWhere(
        (p) => p.facing == HomePortalFacing.north && p.wallCenterX > 0,
      ),
      color: 0xFFE6DFD0,
    );
    fillWallSegments(
      boxes: boxes,
      prefix: 'east_wing_south',
      alongX: true,
      fixedCoord: wingMaxZ,
      start: plazaHalfWidth,
      end: wingEnd,
      openings: portalSpansWhere(
        (p) => p.facing == HomePortalFacing.south && (p.doorZ - wingMaxZ).abs() < 0.05 && p.wallCenterX > 0,
      ),
      color: 0xFFE6DFD0,
    );
    fillWallSegments(
      boxes: boxes,
      prefix: 'east_wing_end',
      alongX: false,
      fixedCoord: wingEnd,
      start: wingMinZ,
      end: wingMaxZ,
      openings: portalSpansWhere(
        (p) =>
            p.facing == HomePortalFacing.east &&
            (p.doorX - wingEnd).abs() < 0.05,
      ),
      color: 0xFFE6DFD0,
    );

    // Sculpted perimeter garden planters tucked into the 4 outer corners of
    // the Grand Plaza so the central N-S promenade (19 m clear) and the full
    // E-W cruciform avenue (12.5 m clear) have zero central walking obstacles.
    final gardenCoords = <(String, double, double)>[
      ('north_w', -12.6, 15.2),
      ('north_e', 12.6, 15.2),
      ('south_w', -12.6, 60.2),
      ('south_e', 12.6, 60.2),
    ];
    for (final (id, gx, gz) in gardenCoords) {
      pBox(
        'planter_$id',
        gx,
        .29,
        gz,
        2.0,
        .58,
        2.2,
        HomeLobbyFinish.stone,
        0xFFB5AA96,
        HomeLobbyShape.beveledBox,
      );
      pBox(
        'planter_rim_$id',
        gx,
        .6,
        gz,
        2.12,
        .12,
        2.32,
        HomeLobbyFinish.trim,
        0xFFD6C8AF,
        HomeLobbyShape.beveledBox,
      );
      if (worldObjects == null) {
        objects.add(
          HomeWorldObjects.placeTree(
            id: 'tree_$id',
            x: gx,
            z: gz,
            mirrored: gx < 0,
          ),
        );
      }
    }
    for (final entity in objects.entities) {
      boxes.addAll(HomeWorldObjects.boxesFor(entity));
    }

    final waypoints = <HomeLobbyWaypoint>[
      ...HomeLobbyLayout.waypoints,
      const HomeLobbyWaypoint(
        'mall_arrival',
        'Plaza Norte de Bienvenida',
        0,
        18.0,
        roomId: 'ecosystem_corridor',
      ),
      const HomeLobbyWaypoint(
        'mall_crucero_central',
        'Gran Crucero Central (4 Alas)',
        0,
        cruciformCenterZ,
        roomId: 'ecosystem_corridor',
      ),
      const HomeLobbyWaypoint(
        'mall_west_wing',
        'Ala Oeste (EMXI · Cyberneom)',
        -25.5,
        cruciformCenterZ,
        roomId: 'ecosystem_west_wing',
      ),
      const HomeLobbyWaypoint(
        'mall_east_wing',
        'Ala Este (Gigmeout · Plazas)',
        25.5,
        cruciformCenterZ,
        roomId: 'ecosystem_east_wing',
      ),
      const HomeLobbyWaypoint(
        'mall_south_promenade',
        'Paseo Sur (Avatar · Arcade)',
        0,
        48.5,
        roomId: 'ecosystem_corridor',
      ),
      for (final portal in portals)
        HomeLobbyWaypoint(
          'portal_${portal.room.id}',
          portal.room.title,
          portal.standingX,
          portal.standingZ,
          roomId: portal.floor.id,
        ),
      const HomeLobbyWaypoint(
        'mall_rotunda',
        'Mirador Belvedere Sur (+0.95 m)',
        0,
        56.5,
        roomId: 'ecosystem_corridor',
      ),
    ];

    const elevations = <HomeWalkableElevation>[
      HomeWalkableElevation.radialBowl(
        id: 'cruciform_rotunda_dais',
        centerX: 0,
        centerZ: cruciformCenterZ,
        innerRadius: 4.8,
        outerRadius: 8.2,
        centerElevationMeters: rotundaHeight,
        rimElevationMeters: 0.0,
      ),
      HomeWalkableElevation.terrace(
        id: 'belvedere_south_terrace',
        minX: -8.4,
        maxX: 8.4,
        minZ: 53.2,
        maxZ: 60.4,
        elevationMeters: belvedereY,
      ),
      HomeWalkableElevation.ramp(
        id: 'belvedere_ramp_north',
        markLandings: true,
        minX: -8.4,
        maxX: 8.4,
        minZ: 47.2,
        maxZ: 53.2,
        startElevationMeters: 0.0,
        endElevationMeters: belvedereY,
        axis: HomeElevationAxis.posZ,
      ),
      HomeWalkableElevation.ramp(
        id: 'belvedere_ramp_south',
        markLandings: true,
        minX: -8.4,
        maxX: 8.4,
        minZ: 60.4,
        maxZ: 63.4,
        startElevationMeters: belvedereY,
        endElevationMeters: 0.0,
        axis: HomeElevationAxis.posZ,
      ),
      HomeWalkableElevation.ramp(
        id: 'belvedere_ramp_west',
        markLandings: true,
        minX: -11.4,
        maxX: -8.4,
        minZ: 54.4,
        maxZ: 59.2,
        startElevationMeters: 0.0,
        endElevationMeters: belvedereY,
        axis: HomeElevationAxis.posX,
      ),
      HomeWalkableElevation.ramp(
        id: 'belvedere_ramp_east',
        markLandings: true,
        minX: 8.4,
        maxX: 11.4,
        minZ: 54.4,
        maxZ: 59.2,
        startElevationMeters: belvedereY,
        endElevationMeters: 0.0,
        axis: HomeElevationAxis.posX,
      ),
    ];

    const seats = <HomeInteractiveSeat>[
      HomeInteractiveSeat(
        id: 'arrival_water_west',
        label: 'Banca del Espejo de Agua (Oeste)',
        x: -5.39,
        z: 17.5,
        lookAtX: 0.0,
        lookAtZ: 17.5,
        standUpX: -4.50,
        standUpZ: 17.5,
        seatedEyeOffset: 1.18,
        width: 0.90,
        depth: 2.60,
      ),
      HomeInteractiveSeat(
        id: 'arrival_water_east',
        label: 'Banca del Espejo de Agua (Este)',
        x: 5.39,
        z: 17.5,
        lookAtX: 0.0,
        lookAtZ: 17.5,
        standUpX: 4.50,
        standUpZ: 17.5,
        seatedEyeOffset: 1.18,
        width: 0.90,
        depth: 2.60,
      ),
      HomeInteractiveSeat(
        id: 'belvedere_overlook_west',
        label: 'Mirador Belvedere Oeste (+0.95 m)',
        x: -5.44,
        z: 56.8,
        lookAtX: 0.0,
        lookAtZ: 36.0,
        standUpX: -4.55,
        standUpZ: 56.8,
        groundY: belvedereY,
        seatedEyeOffset: 1.18,
        width: 0.90,
        depth: 3.00,
      ),
      HomeInteractiveSeat(
        id: 'belvedere_overlook_east',
        label: 'Mirador Belvedere Este (+0.95 m)',
        x: 5.44,
        z: 56.8,
        lookAtX: 0.0,
        lookAtZ: 36.0,
        standUpX: 4.55,
        standUpZ: 56.8,
        groundY: belvedereY,
        seatedEyeOffset: 1.18,
        width: 0.90,
        depth: 3.00,
      ),
    ];

    return HomeEcosystemLayout._(
      spaces,
      boxes,
      portals,
      objects.entities,
      waypoints,
      elevations: elevations,
      seats: seats,
    );
  }

  HomeEcosystemLayout._(
    Iterable<HomeRoom> rooms,
    Iterable<HomeLobbyBox> boxes,
    Iterable<HomeEcosystemPortal> portals,
    Iterable<VrWorldEntity> worldObjects,
    Iterable<HomeLobbyWaypoint> waypoints, {
    Iterable<HomeWalkableElevation> elevations = const [],
    Iterable<HomeInteractiveSeat> seats = const [],
  }) : rooms = List.unmodifiable(rooms),
       boxes = List.unmodifiable(boxes),
       portals = List.unmodifiable(portals),
       worldObjects = List.unmodifiable(worldObjects),
       waypoints = List.unmodifiable(waypoints),
       elevations = List.unmodifiable(elevations),
       seats = List.unmodifiable(
         _mergeDiscoveredSeats(
           rooms: rooms,
           boxes: boxes,
           portals: portals,
           elevations: elevations,
           curated: seats,
         ),
       );

  /// Enriches [curated] panoramic benches with every authored bench, lounge
  /// sofa and cinema seat present in [boxes] (including the main arrival Lobby
  /// bench `bench_seat`, boulevard garden benches, Social room sofas and Cinema
  /// seats), validating a walkable stand-up coordinate for each one.
  static List<HomeInteractiveSeat> _mergeDiscoveredSeats({
    required Iterable<HomeRoom> rooms,
    required Iterable<HomeLobbyBox> boxes,
    required Iterable<HomeEcosystemPortal> portals,
    required Iterable<HomeWalkableElevation> elevations,
    required Iterable<HomeInteractiveSeat> curated,
  }) {
    final result = <HomeInteractiveSeat>[...curated];
    final boxList = boxes is List<HomeLobbyBox>
        ? boxes
        : boxes.toList(growable: false);
    final elevationList = elevations is List<HomeWalkableElevation>
        ? elevations
        : elevations.toList(growable: false);
    final portalList = portals is List<HomeEcosystemPortal>
        ? portals
        : portals.toList(growable: false);
    final boxByName = <String, HomeLobbyBox>{
      for (final b in boxList) b.name: b,
    };

    HomeWalkSpace? walkSpace;
    HomeWalkSpace space() => walkSpace ??= HomeWalkSpace(
      rooms: rooms,
      boxes: boxList,
      elevations: elevationList,
    );

    bool alreadyCovered(double x, double z) {
      for (final existing in result) {
        final dx = existing.x - x;
        final dz = existing.z - z;
        if (dx * dx + dz * dz < 0.85 * 0.85) return true;
      }
      return false;
    }

    HomeEcosystemPortal? portalForBox(String name) {
      for (final p in portalList) {
        if (name.startsWith('ecosystem_${p.room.id}_')) return p;
      }
      return null;
    }

    for (final b in boxList) {
      final name = b.name;
      final isLobbyBench = name == 'bench_seat';
      final isSofa = name.contains('_sofa_seat_');
      final isBench = name.contains('_bench_seat_');
      final isCinemaSeat =
          !isSofa &&
          !isBench &&
          !isLobbyBench &&
          name.contains('_seat_') &&
          !name.contains('_seat_back_');
      if (!isLobbyBench && !isSofa && !isBench && !isCinemaSeat) continue;
      if (alreadyCovered(b.x, b.z)) continue;

      final backName = isLobbyBench
          ? 'bench_back'
          : isSofa
          ? name.replaceFirst('_sofa_seat_', '_sofa_back_')
          : isBench
          ? name.replaceFirst('_bench_seat_', '_bench_back_')
          : name.replaceFirst('_seat_', '_seat_back_');
      final back = boxByName[backName];
      final portal = portalForBox(name);

      // Compute horizontal facing unit vector pointing away from the backrest.
      double dirX = 0.0;
      double dirZ = 0.0;
      if (back != null) {
        dirX = b.x - back.x;
        dirZ = b.z - back.z;
      } else if (portal != null) {
        dirX = portal.standingX - b.x;
        dirZ = portal.z - b.z;
      } else {
        dirX = -b.x;
        dirZ = -b.z;
      }
      final dirLen = math.sqrt(dirX * dirX + dirZ * dirZ);
      if (dirLen > 1e-4) {
        dirX /= dirLen;
        dirZ /= dirLen;
      } else {
        dirX = -1.0;
        dirZ = 0.0;
      }

      final groundY = HomeWalkSpace.sampleElevations(elevationList, b.x, b.z);
      final seatX = b.x + dirX * 0.14;
      final seatZ = b.z + dirZ * 0.14;
      final lookAtX = seatX + dirX * 4.5;
      final lookAtZ = seatZ + dirZ * 4.5;

      // Resolve a guaranteed walkable stand-up position right in front (or
      // alongside for tight cinema rows) of the seat.
      final frontHalf = (dirX.abs() * b.width + dirZ.abs() * b.depth) * 0.5;
      final sideHalf = (dirZ.abs() * b.width + dirX.abs() * b.depth) * 0.5;
      final sideX = -dirZ;
      final sideZ = dirX;
      final candidates = <(double, double)>[
        (b.x + dirX * (frontHalf + 0.55), b.z + dirZ * (frontHalf + 0.55)),
        (b.x + dirX * (frontHalf + 0.85), b.z + dirZ * (frontHalf + 0.85)),
        (b.x + sideX * (sideHalf + 0.55), b.z + sideZ * (sideHalf + 0.55)),
        (b.x - sideX * (sideHalf + 0.55), b.z - sideZ * (sideHalf + 0.55)),
        if (portal != null) (portal.standingX, portal.z),
        (0.0, 0.0),
      ];
      final ws = space();
      var standX = candidates.last.$1;
      var standZ = candidates.last.$2;
      for (final (cx, cz) in candidates) {
        if (ws.canStand(cx, cz)) {
          standX = cx;
          standZ = cz;
          break;
        }
      }

      final roomTitle = portal?.room.title;
      final id = isLobbyBench ? 'lobby_gallery_bench' : 'auto_seat_$name';
      final label = isLobbyBench
          ? 'Banca de la Galería'
          : isSofa
          ? (roomTitle != null ? 'Sofá · $roomTitle' : 'Sofá de la Sala')
          : isCinemaSeat
          ? (roomTitle != null ? 'Butaca · $roomTitle' : 'Butaca de Cine')
          : 'Banca de la Plaza';

      result.add(
        HomeInteractiveSeat(
          id: id,
          label: label,
          x: seatX,
          z: seatZ,
          lookAtX: lookAtX,
          lookAtZ: lookAtZ,
          standUpX: standX,
          standUpZ: standZ,
          groundY: groundY,
          seatedEyeOffset: 1.18,
          width: b.width,
          depth: b.depth,
          seatHeight: math.max(0.75, (b.y - groundY) + b.height * 0.5 + 0.35),
        ),
      );
    }

    return result;
  }

  /// Open-sky **Nexus Dimensional** observatory centered on `(0, 0)`.
  ///
  /// Places the viewer directly atop a low astrolabe dais under the star dome,
  /// surrounded by a 4-quadrant reflecting water mirror, radial walkways, and
  /// pure dimensional portal shrines (zero mall corridors, canopies, or
  /// storefront windows). Pass the resulting layout to
  /// `VrHomeSpatialBindings.customEcosystemLayout` with
  /// `includeLobbyBackdrop: false`.
  factory HomeEcosystemLayout.nexusObservatory(
    Iterable<VrHomeEcosystemRoom> rooms, {
    Iterable<VrWorldEntity>? worldObjects,
  }) => _buildNexusObservatory(
    List<VrHomeEcosystemRoom>.unmodifiable(rooms),
    worldObjects: worldObjects,
  );

  static HomeEcosystemLayout _buildNexusObservatory(
    List<VrHomeEcosystemRoom> supplied, {
    Iterable<VrWorldEntity>? worldObjects,
  }) {
    final objects = VrWorldRegistry(
      world: HomeWorldObjects.world,
      maxEntities: 128,
    );
    if (worldObjects != null) {
      for (final entity in worldObjects) {
        objects.add(entity);
      }
    }

    const halfSpan = 16.5;
    const shrineDepth = 6.2;
    const shrineHalfWidth = 3.2;
    const doorHalfW = 2.6;
    const daisH = 0.16;

    // Warm sunlit travertine + midnight sapphire + champagne-bronze architectural
    // palette that stays monumental and luminous under day, golden-hour dusk,
    // and starry night skies.
    const travertineFloor = 0xFFD4CCBE;
    const alabasterStone = 0xFFEAE3D5;
    const limestoneWall = 0xFFDDD5C7;
    const slatePromenade = 0xFF334B62;
    const bronzeTrim = 0xFFC8A45D;
    const antiqueBronze = 0xFF8C734B;
    const warmOak = 0xFFB68B5A;
    const cyanInlay = 0xFF14B8C8;

    final spaces = <HomeRoom>[
      const HomeRoom(
        'nexus_rotunda',
        'Nexus Dimensional VRlizate',
        -halfSpan,
        halfSpan,
        -halfSpan,
        halfSpan,
      ),
    ];

    final boxes = <HomeLobbyBox>[];
    void nBox(
      String name,
      double x,
      double y,
      double z,
      double width,
      double height,
      double depth, [
      HomeLobbyFinish finish = HomeLobbyFinish.stone,
      int? color,
      HomeLobbyShape shape = HomeLobbyShape.cuboid,
      bool walkable = false,
      String zone = 'nexus',
    ]) {
      boxes.add(
        HomeLobbyBox(
          'ecosystem_$name',
          x: x,
          y: y,
          z: z,
          width: width,
          height: height,
          depth: depth,
          finish: finish,
          shape: shape,
          color: color,
          zone: zone,
          walkable: walkable,
        ),
      );
    }

    // 1. Main honed travertine observatory deck (top at y = 0.000).
    nBox(
      'nexus_floor',
      0,
      -0.12,
      0,
      halfSpan * 2,
      0.24,
      halfSpan * 2,
      HomeLobbyFinish.stone,
      travertineFloor,
      HomeLobbyShape.cuboid,
      true,
    );

    // 2. Central astrolabe dais inlays — all diameters (<= 5.1 m) stay cleanly
    // inside the flat radial-bowl crown (diameter 5.6 m) with embedded bottoms
    // and stepped tops for zero overhang and zero coplanar z-fighting.
    nBox(
      'nexus_astrolabe_outer',
      0,
      daisH + 0.002,
      0,
      5.1,
      0.016,
      5.1,
      HomeLobbyFinish.trim,
      bronzeTrim,
      HomeLobbyShape.cylinder,
      true,
    );
    nBox(
      'nexus_astrolabe_mid',
      0,
      daisH + 0.006,
      0,
      3.8,
      0.020,
      3.8,
      HomeLobbyFinish.stone,
      slatePromenade,
      HomeLobbyShape.cylinder,
      true,
    );
    nBox(
      'nexus_astrolabe_core',
      0,
      daisH + 0.010,
      0,
      1.55,
      0.024,
      1.55,
      HomeLobbyFinish.trim,
      cyanInlay,
      HomeLobbyShape.cylinder,
      true,
    );

    // 3. Four non-overlapping cardinal promenade runners starting outside the
    // central dais ramp (r = 4.18 m -> 16.05 m), bordered by champagne-bronze
    // inlays (embedded bottoms, distinct heights -> zero z-fighting).
    const armStart = 4.18;
    const armEnd = 16.05;
    const armMid = (armStart + armEnd) * 0.5;
    const armLen = armEnd - armStart;
    for (final dir in const [-1.0, 1.0]) {
      final tag = dir < 0 ? 'n' : 's';
      nBox(
        'nexus_walkway_$tag',
        0,
        0.003,
        dir * armMid,
        3.56,
        0.018,
        armLen,
        HomeLobbyFinish.stone,
        slatePromenade,
        HomeLobbyShape.cuboid,
        true,
      );
      for (final edge in const [-1.0, 1.0]) {
        nBox(
          'nexus_walkway_${tag}_border_${edge.toInt()}',
          edge * 1.85,
          0.005,
          dir * armMid,
          0.10,
          0.022,
          armLen,
          HomeLobbyFinish.trim,
          bronzeTrim,
          HomeLobbyShape.cuboid,
          true,
        );
      }
      final ewTag = dir < 0 ? 'w' : 'e';
      nBox(
        'nexus_walkway_$ewTag',
        dir * armMid,
        0.003,
        0,
        armLen,
        0.018,
        3.56,
        HomeLobbyFinish.stone,
        slatePromenade,
        HomeLobbyShape.cuboid,
        true,
      );
      for (final edge in const [-1.0, 1.0]) {
        nBox(
          'nexus_walkway_${ewTag}_border_${edge.toInt()}',
          dir * armMid,
          0.005,
          edge * 1.85,
          armLen,
          0.022,
          0.10,
          HomeLobbyFinish.trim,
          bronzeTrim,
          HomeLobbyShape.cuboid,
          true,
        );
      }
    }

    // 4. Four sculpted reflecting water-mirror courts (`ecosystem_nexus_water_quad_*`
    // is upgraded to animated SSR mirror water by VirtualHomeWorldBuilder).
    // Hollow 4-rail beveled travertine coping frames each pool cleanly without
    // overlapping the water slab underneath.
    for (final sx in const [-1.0, 1.0]) {
      for (final sz in const [-1.0, 1.0]) {
        final wx = sx * 6.4;
        final wz = sz * 6.4;
        final xi = sx.toInt();
        final zi = sz.toInt();
        const poolSize = 4.16;
        const rimThick = 0.24;
        const rimOffset = poolSize * 0.5 + rimThick * 0.5;
        // North & South rim rails (span full outer width).
        for (final rDir in const [-1.0, 1.0]) {
          nBox(
            'nexus_pool_curb_ns_${xi}_${zi}_${rDir.toInt()}',
            wx,
            0.064,
            wz + rDir * rimOffset,
            poolSize + rimThick * 2,
            0.14,
            rimThick,
            HomeLobbyFinish.stone,
            alabasterStone,
            HomeLobbyShape.beveledBox,
            true,
          );
          // East & West inner rails stop cleanly between N/S rails.
          nBox(
            'nexus_pool_curb_ew_${xi}_${zi}_${rDir.toInt()}',
            wx + rDir * rimOffset,
            0.064,
            wz,
            rimThick,
            0.14,
            poolSize - 0.02,
            HomeLobbyFinish.stone,
            alabasterStone,
            HomeLobbyShape.beveledBox,
            true,
          );
        }
        // Subtle bronze corner water-lantern bollard at each pool's outer corner.
        final lx = wx + sx * (poolSize * 0.5 + rimThick + 0.14);
        final lz = wz + sz * (poolSize * 0.5 + rimThick + 0.14);
        nBox(
          'nexus_pool_lantern_base_${xi}_$zi',
          lx,
          0.22,
          lz,
          0.30,
          0.44,
          0.30,
          HomeLobbyFinish.stone,
          limestoneWall,
          HomeLobbyShape.beveledBox,
        );
        nBox(
          'nexus_pool_lantern_cap_${xi}_$zi',
          lx,
          0.51,
          lz,
          0.24,
          0.12,
          0.24,
          HomeLobbyFinish.trim,
          cyanInlay,
          HomeLobbyShape.beveledBox,
        );
        // Reflecting water bed (strictly inside the coping basin).
        nBox(
          'nexus_water_quad_${xi}_$zi',
          wx,
          0.022,
          wz,
          poolSize - 0.04,
          0.056,
          poolSize - 0.04,
          HomeLobbyFinish.stone,
          0xFF0B2A3C,
          HomeLobbyShape.cuboid,
          true,
        );
      }
    }

    // 5. Place up to 8 finished, roofed, bespoke-branded Dimensional Portal
    // Pavilions symmetrically around the observatory perimeter (North first so
    // the visitor faces two grand luminous gateways on Frame 1).
    const slotDefs = <(HomePortalFacing facing, double cx, double cz)>[
      (HomePortalFacing.north, -5.6, -halfSpan),
      (HomePortalFacing.north, 5.6, -halfSpan),
      (HomePortalFacing.west, -halfSpan, 0.0),
      (HomePortalFacing.east, halfSpan, 0.0),
      (HomePortalFacing.south, -5.6, halfSpan),
      (HomePortalFacing.south, 5.6, halfSpan),
      (HomePortalFacing.west, -halfSpan, -9.4),
      (HomePortalFacing.east, halfSpan, -9.4),
    ];

    final portals = <HomeEcosystemPortal>[];
    final waypoints = <HomeLobbyWaypoint>[
      const HomeLobbyWaypoint(
        'center',
        'Centro del Nexus',
        0,
        0,
        roomId: 'nexus_rotunda',
      ),
      const HomeLobbyWaypoint(
        'nexus_north',
        'Portales Norte',
        0,
        -10.5,
        roomId: 'nexus_rotunda',
      ),
      const HomeLobbyWaypoint(
        'nexus_west',
        'Portal Oeste',
        -10.5,
        0,
        roomId: 'nexus_rotunda',
      ),
      const HomeLobbyWaypoint(
        'nexus_east',
        'Portal Este',
        10.5,
        0,
        roomId: 'nexus_rotunda',
      ),
      const HomeLobbyWaypoint(
        'nexus_south',
        'Portales Sur',
        0,
        10.5,
        roomId: 'nexus_rotunda',
      ),
    ];

    final placedCount = math.min(supplied.length, slotDefs.length);
    for (var i = 0; i < placedCount; i++) {
      final room = supplied[i];
      final (facing, cx, cz) = slotDefs[i];
      final identity = HomeRoomIdentity.forRoom(room);
      final isNs =
          facing == HomePortalFacing.north || facing == HomePortalFacing.south;
      final side = facing == HomePortalFacing.west
          ? -1.0
          : facing == HomePortalFacing.east
          ? 1.0
          : 0.0;
      final zSide = facing == HomePortalFacing.north
          ? -1.0
          : facing == HomePortalFacing.south
          ? 1.0
          : 0.0;

      final minX = isNs
          ? cx - shrineHalfWidth
          : (side < 0 ? cx - shrineDepth : cx);
      final maxX = isNs
          ? cx + shrineHalfWidth
          : (side < 0 ? cx : cx + shrineDepth);
      final minZ = isNs
          ? (zSide < 0 ? cz - shrineDepth : cz)
          : cz - shrineHalfWidth;
      final maxZ = isNs
          ? (zSide < 0 ? cz : cz + shrineDepth)
          : cz + shrineHalfWidth;

      final floor = HomeRoom(
        'ecosystem_${room.id}',
        room.title,
        minX,
        maxX,
        minZ,
        maxZ,
      );
      spaces.add(floor);

      final portal = HomeEcosystemPortal(
        room: room,
        floor: floor,
        side: isNs ? 0.0 : side,
        z: cz,
        facing: facing,
        centerX: isNs ? cx : null,
        customHalfFrontage: shrineHalfWidth,
        customDoorHalfWidth: doorHalfW,
      );
      portals.add(portal);

      final midX = (minX + maxX) * 0.5;
      final midZ = (minZ + maxZ) * 0.5;
      final w = maxX - minX;
      final d = maxZ - minZ;
      final roomZone = 'room_${room.id}';

      // Shrine floor cleanly inset 0.02 m outside rotunda edge (zero seam z-fight).
      nBox(
        '${room.id}_floor',
        isNs ? midX : midX + side * 0.01,
        -0.12,
        isNs ? midZ + zSide * 0.01 : midZ,
        w - 0.02,
        0.24,
        d - 0.02,
        HomeLobbyFinish.stone,
        identity.floor,
        HomeLobbyShape.cuboid,
        true,
        roomZone,
      );

      // Glowing threshold bar at the pavilion entrance (embedded bottom).
      nBox(
        '${room.id}_threshold_inlay',
        portal.doorX,
        0.008,
        portal.doorZ,
        isNs ? doorHalfW * 1.9 : 0.36,
        0.028,
        isNs ? 0.36 : doorHalfW * 1.9,
        HomeLobbyFinish.trim,
        identity.glow,
        HomeLobbyShape.cuboid,
        true,
        roomZone,
      );

      // Branded interior runner rug separated cleanly behind the threshold.
      final rugDepth = shrineDepth - 1.35;
      final rugCenterOffset = 0.55 + rugDepth * 0.5;
      nBox(
        '${room.id}_runner_rug',
        isNs ? cx : portal.doorX + side * rugCenterOffset,
        0.004,
        isNs ? portal.doorZ + zSide * rugCenterOffset : cz,
        isNs ? doorHalfW * 1.45 : rugDepth,
        0.020,
        isNs ? rugDepth : doorHalfW * 1.45,
        HomeLobbyFinish.rug,
        identity.carpet,
        HomeLobbyShape.cuboid,
        true,
        roomZone,
      );

      // Uniform 4.28 m pavilion side walls stopping 0.30 m short of back wall
      // and 0.34 m behind front entrance pilasters (zero wall intersections).
      const wallH = 4.28;
      final sideSpan = shrineDepth - 0.66;
      final sideCenterOffset = 0.36 + sideSpan * 0.5;
      for (final wing in const [-1.0, 1.0]) {
        if (isNs) {
          nBox(
            '${room.id}_wing_${wing.toInt()}',
            cx + wing * (shrineHalfWidth - 0.14),
            wallH * 0.5,
            portal.doorZ + zSide * sideCenterOffset,
            0.26,
            wallH,
            sideSpan,
            HomeLobbyFinish.plaster,
            alabasterStone,
            HomeLobbyShape.beveledBox,
            false,
            roomZone,
          );
          // Front sculpted entrance pilaster + glowing vertical identity blade.
          nBox(
            '${room.id}_pilaster_${wing.toInt()}',
            cx + wing * (doorHalfW + 0.24),
            wallH * 0.5,
            portal.doorZ - zSide * 0.10,
            0.40,
            wallH,
            0.40,
            HomeLobbyFinish.stone,
            identity.facade,
            HomeLobbyShape.beveledBox,
            false,
            roomZone,
          );
          nBox(
            '${room.id}_glow_blade_${wing.toInt()}',
            cx + wing * (doorHalfW + 0.24),
            2.05,
            portal.doorZ - zSide * 0.33,
            0.10,
            3.30,
            0.05,
            HomeLobbyFinish.trim,
            identity.glow,
            HomeLobbyShape.cuboid,
            true,
            roomZone,
          );
        } else {
          nBox(
            '${room.id}_wing_${wing.toInt()}',
            portal.doorX + side * sideCenterOffset,
            wallH * 0.5,
            cz + wing * (shrineHalfWidth - 0.14),
            sideSpan,
            wallH,
            0.26,
            HomeLobbyFinish.plaster,
            alabasterStone,
            HomeLobbyShape.beveledBox,
            false,
            roomZone,
          );
          nBox(
            '${room.id}_pilaster_${wing.toInt()}',
            portal.doorX - side * 0.10,
            wallH * 0.5,
            cz + wing * (doorHalfW + 0.24),
            0.40,
            wallH,
            0.40,
            HomeLobbyFinish.stone,
            identity.facade,
            HomeLobbyShape.beveledBox,
            false,
            roomZone,
          );
          nBox(
            '${room.id}_glow_blade_${wing.toInt()}',
            portal.doorX - side * 0.33,
            2.05,
            cz + wing * (doorHalfW + 0.24),
            0.05,
            3.30,
            0.10,
            HomeLobbyFinish.trim,
            identity.glow,
            HomeLobbyShape.cuboid,
            true,
            roomZone,
          );
        }
      }

      // Richly anchored pavilion back wall (same 4.28 m height — no jagged tops!).
      if (isNs) {
        nBox(
          '${room.id}_back',
          cx,
          wallH * 0.5,
          portal.outerZ,
          w,
          wallH,
          0.26,
          HomeLobbyFinish.plaster,
          identity.facade,
          HomeLobbyShape.cuboid,
          false,
          roomZone,
        );
      } else {
        nBox(
          '${room.id}_back',
          portal.outerX,
          wallH * 0.5,
          cz,
          0.26,
          wallH,
          d,
          HomeLobbyFinish.plaster,
          identity.facade,
          HomeLobbyShape.cuboid,
          false,
          roomZone,
        );
      }

      // Finished pavilion architectural roof deck (1 cm shadow reveal above walls).
      nBox(
        '${room.id}_shrine_roof',
        midX,
        wallH + 0.16,
        midZ,
        isNs ? w + 0.24 : shrineDepth + 0.36,
        0.30,
        isNs ? shrineDepth + 0.36 : d + 0.24,
        HomeLobbyFinish.stone,
        alabasterStone,
        HomeLobbyShape.beveledBox,
        true,
        roomZone,
      );

      // Front architectural portal arch fascia sitting cleanly between the
      // twin pilasters behind doorSign (`y = 3.96`) + glowing branded crown bar!
      final fasciaW = doorHalfW * 2 - 0.04;
      if (isNs) {
        nBox(
          '${room.id}_portal_fascia',
          cx,
          3.94,
          portal.doorZ - zSide * 0.14,
          fasciaW,
          0.76,
          0.22,
          HomeLobbyFinish.oak,
          identity.facade,
          HomeLobbyShape.beveledBox,
          true,
          roomZone,
        );
        nBox(
          '${room.id}_portal_crown',
          cx,
          4.44,
          portal.doorZ - zSide * 0.30,
          w + 0.16,
          0.14,
          0.18,
          HomeLobbyFinish.trim,
          identity.glow,
          HomeLobbyShape.beveledBox,
          true,
          roomZone,
        );
      } else {
        nBox(
          '${room.id}_portal_fascia',
          portal.doorX - side * 0.14,
          3.94,
          cz,
          0.22,
          0.76,
          fasciaW,
          HomeLobbyFinish.oak,
          identity.facade,
          HomeLobbyShape.beveledBox,
          true,
          roomZone,
        );
        nBox(
          '${room.id}_portal_crown',
          portal.doorX - side * 0.30,
          4.44,
          cz,
          0.18,
          0.14,
          d + 0.16,
          HomeLobbyFinish.trim,
          identity.glow,
          HomeLobbyShape.beveledBox,
          true,
          roomZone,
        );
      }

      // Waypoint standing comfortably in front of the portal pavilion.
      final standFrontX = isNs ? cx : cx - side * 2.6;
      final standFrontZ = isNs ? cz - zSide * 2.6 : cz;
      waypoints.add(
        HomeLobbyWaypoint(
          'portal_${room.id}',
          room.title,
          standFrontX,
          standFrontZ,
          roomId: 'nexus_rotunda',
        ),
      );
    }

    // 6. Continuous perimeter stone balustrade terrace wall + bronze handrail
    // along every non-portal span so the rotunda feels like a sculpted sky
    // observatory overlooking the horizon instead of a raw slab edge.
    void addBalustradeEdge({
      required String prefix,
      required bool alongX,
      required double fixedCoord,
      required List<(double, double)> openings,
    }) {
      final sorted = [...openings]..sort((a, b) => a.$1.compareTo(b.$1));
      var cursor = -halfSpan + 1.25;
      const limit = halfSpan - 1.25;
      var seg = 0;
      void emitSegment(double a, double b) {
        final span = b - a;
        if (span < 0.45) return;
        final center = (a + b) * 0.5;
        nBox(
          '${prefix}_wall_$seg',
          alongX ? center : fixedCoord,
          0.52,
          alongX ? fixedCoord : center,
          alongX ? span : 0.22,
          1.04,
          alongX ? 0.22 : span,
          HomeLobbyFinish.stone,
          limestoneWall,
          HomeLobbyShape.beveledBox,
        );
        nBox(
          '${prefix}_rail_$seg',
          alongX ? center : fixedCoord,
          1.10,
          alongX ? fixedCoord : center,
          alongX ? span + 0.04 : 0.30,
          0.10,
          alongX ? 0.30 : span + 0.04,
          HomeLobbyFinish.oak,
          warmOak,
          HomeLobbyShape.beveledBox,
          true,
        );
        seg++;
      }

      for (final (openStart, openEnd) in sorted) {
        emitSegment(cursor, math.min(limit, openStart - 0.10));
        cursor = math.max(cursor, openEnd + 0.10);
      }
      emitSegment(cursor, limit);
    }

    List<(double, double)> portalSpans(HomePortalFacing facing) => [
      for (final p in portals.where((p) => p.facing == facing))
        p.isNorthSouth
            ? (
                p.wallCenterX - p.roomHalfFrontage,
                p.wallCenterX + p.roomHalfFrontage,
              )
            : (p.z - p.roomHalfFrontage, p.z + p.roomHalfFrontage),
    ];

    addBalustradeEdge(
      prefix: 'nexus_balustrade_n',
      alongX: true,
      fixedCoord: -halfSpan + 0.04,
      openings: portalSpans(HomePortalFacing.north),
    );
    addBalustradeEdge(
      prefix: 'nexus_balustrade_s',
      alongX: true,
      fixedCoord: halfSpan - 0.04,
      openings: portalSpans(HomePortalFacing.south),
    );
    addBalustradeEdge(
      prefix: 'nexus_balustrade_w',
      alongX: false,
      fixedCoord: -halfSpan + 0.04,
      openings: portalSpans(HomePortalFacing.west),
    );
    addBalustradeEdge(
      prefix: 'nexus_balustrade_e',
      alongX: false,
      fixedCoord: halfSpan - 0.04,
      openings: portalSpans(HomePortalFacing.east),
    );

    // 7. Sixteen monumental perimeter observatory columns (4 grand corner piers
    // + 12 rhythmic alabaster colonnade shafts) supporting a continuous upper
    // ring entablature and champagne-gold luminous frieze at y = 5.10..5.72 m.
    const cornerPiers = <(double, double)>[
      (-15.85, -15.85),
      (15.85, -15.85),
      (-15.85, 15.85),
      (15.85, 15.85),
    ];
    for (var i = 0; i < cornerPiers.length; i++) {
      final (px, pz) = cornerPiers[i];
      nBox(
        'nexus_corner_plinth_$i',
        px,
        0.18,
        pz,
        1.04,
        0.36,
        1.04,
        HomeLobbyFinish.trim,
        antiqueBronze,
        HomeLobbyShape.beveledBox,
      );
      nBox(
        'nexus_corner_pier_$i',
        px,
        2.70,
        pz,
        0.82,
        4.60,
        0.82,
        HomeLobbyFinish.stone,
        alabasterStone,
        HomeLobbyShape.beveledBox,
      );
      nBox(
        'nexus_corner_cap_$i',
        px,
        5.12,
        pz,
        1.08,
        0.20,
        1.08,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.beveledBox,
        true,
      );
    }

    const colonnadeCoords = <(double, double)>[
      // North & South cardinal bays framing portals and triumphal arches.
      (-11.2, -15.95),
      (-2.05, -15.95),
      (2.05, -15.95),
      (11.2, -15.95),
      (-11.2, 15.95),
      (-2.05, 15.95),
      (2.05, 15.95),
      (11.2, 15.95),
      // West & East bays flanking the central portals.
      (-15.95, -4.15),
      (-15.95, 4.15),
      (15.95, -4.15),
      (15.95, 4.15),
    ];
    for (var i = 0; i < colonnadeCoords.length; i++) {
      final (px, pz) = colonnadeCoords[i];
      nBox(
        'nexus_pillar_base_$i',
        px,
        0.17,
        pz,
        0.74,
        0.34,
        0.74,
        HomeLobbyFinish.trim,
        antiqueBronze,
        HomeLobbyShape.beveledBox,
      );
      nBox(
        'nexus_pillar_shaft_$i',
        px,
        2.64,
        pz,
        0.44,
        4.52,
        0.44,
        HomeLobbyFinish.stone,
        alabasterStone,
        HomeLobbyShape.cylinder,
      );
      nBox(
        'nexus_pillar_crown_$i',
        px,
        5.02,
        pz,
        0.72,
        0.20,
        0.72,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.beveledBox,
        true,
      );
    }

    // Continuous perimeter upper entablature tying every column & pavilion
    // together (inward face at ±15.64 so North banner at z = -15.40 sits
    // cleanly in front; E/W beams stop short of N/S beams -> zero z-fighting).
    for (final sign in const [-1.0, 1.0]) {
      final tag = sign < 0 ? 'n' : 's';
      nBox(
        'nexus_entablature_ns_$tag',
        0,
        5.46,
        sign * 15.95,
        32.5,
        0.44,
        0.62,
        HomeLobbyFinish.stone,
        alabasterStone,
        HomeLobbyShape.beveledBox,
        true,
      );
      nBox(
        'nexus_frieze_ns_$tag',
        0,
        5.76,
        sign * 15.95,
        32.6,
        0.10,
        0.68,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.cuboid,
        true,
      );
      final ewTag = sign < 0 ? 'w' : 'e';
      nBox(
        'nexus_entablature_ew_$ewTag',
        sign * 15.95,
        5.46,
        0,
        0.62,
        0.44,
        31.20,
        HomeLobbyFinish.stone,
        alabasterStone,
        HomeLobbyShape.beveledBox,
        true,
      );
      nBox(
        'nexus_frieze_ew_$ewTag',
        sign * 15.95,
        5.76,
        0,
        0.68,
        0.10,
        31.14,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.cuboid,
        true,
      );
    }

    // North Triumphal Nexus Monument Arch cleanly backing the `NEXUS VRLIZATE`
    // emblem sign (`y = 5.15, z = -15.40`, front face at `-15.47` -> 7 cm crisp
    // relief!) so the emblem is anchored on real monumental architecture.
    nBox(
      'nexus_triumphal_arch_backing',
      0,
      5.18,
      -15.55,
      5.4,
      1.14,
      0.16,
      HomeLobbyFinish.oak,
      0xFF1E3246,
      HomeLobbyShape.beveledBox,
      true,
    );
    nBox(
      'nexus_triumphal_arch_crest',
      0,
      5.98,
      -15.72,
      4.6,
      0.26,
      0.40,
      HomeLobbyFinish.trim,
      bronzeTrim,
      HomeLobbyShape.beveledBox,
      true,
    );
    nBox(
      'nexus_triumphal_arch_beacon',
      0,
      6.22,
      -15.72,
      2.6,
      0.12,
      0.24,
      HomeLobbyFinish.trim,
      cyanInlay,
      HomeLobbyShape.cuboid,
      true,
    );

    // 8. Continuous Cross-Lapped Observatory Timber Beams & Raised Open-Sky
    // Skylight Oculus (`y = 5.9..7.9 m`) — every beam connects solidly from
    // the perimeter entablature to the central open-sky Oculus crown (zero
    // disconnected floating pieces) while letting the vivid sky pour inside.
    const oculusHalf = 7.4;
    // Lower N-S continuous tie beams resting solidly over North/South entablature.
    for (final sx in const [-1.0, 1.0]) {
      final tag = sx < 0 ? 'w' : 'e';
      nBox(
        'nexus_pergola_tie_ns_$tag',
        sx * oculusHalf,
        6.04,
        0,
        0.42,
        0.34,
        32.4,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
        true,
      );
      nBox(
        'nexus_pergola_soffit_ns_$tag',
        sx * oculusHalf,
        5.84,
        0,
        0.46,
        0.04,
        31.2,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.cuboid,
        true,
      );
    }
    // Cross-lapped E-W continuous beams resting cleanly atop the N-S beams.
    for (final sz in const [-1.0, 1.0]) {
      final tag = sz < 0 ? 'n' : 's';
      nBox(
        'nexus_pergola_tie_ew_$tag',
        0,
        6.42,
        sz * oculusHalf,
        32.4,
        0.34,
        0.42,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
        true,
      );
      // Flanking sunlit pergola louver rafters spanning cleanly between the
      // two N-S tie beams over the North & South arrival bays.
      nBox(
        'nexus_pergola_louver_$tag',
        0,
        6.40,
        sz * 11.6,
        oculusHalf * 2 + 0.60,
        0.26,
        0.28,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
        true,
      );
    }
    // Four sculptural alabaster-and-bronze corner posts rising solidly from the
    // 4 beam intersections up to support the raised open-sky Oculus crown.
    for (final sx in const [-1.0, 1.0]) {
      for (final sz in const [-1.0, 1.0]) {
        nBox(
          'nexus_oculus_post_${sx.toInt()}_${sz.toInt()}',
          sx * oculusHalf,
          7.04,
          sz * oculusHalf,
          0.48,
          0.84,
          0.48,
          HomeLobbyFinish.stone,
          alabasterStone,
          HomeLobbyShape.beveledBox,
          true,
        );
      }
    }
    // Raised Open-Sky Oculus Skylight Crown (14.1 m × 14.1 m open sky aperture).
    for (final sign in const [-1.0, 1.0]) {
      final tag = sign < 0 ? 'n' : 's';
      nBox(
        'nexus_oculus_beam_ns_$tag',
        0,
        7.68,
        sign * oculusHalf,
        oculusHalf * 2 + 0.68,
        0.38,
        0.58,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
        true,
      );
      nBox(
        'nexus_oculus_trim_ns_$tag',
        0,
        7.92,
        sign * oculusHalf,
        oculusHalf * 2 + 0.74,
        0.08,
        0.66,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.cuboid,
        true,
      );
      final ewTag = sign < 0 ? 'w' : 'e';
      nBox(
        'nexus_oculus_beam_ew_$ewTag',
        sign * oculusHalf,
        7.68,
        0,
        0.58,
        0.38,
        oculusHalf * 2 - 0.62,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
        true,
      );
      nBox(
        'nexus_oculus_trim_ew_$ewTag',
        sign * oculusHalf,
        7.92,
        0,
        0.66,
        0.08,
        oculusHalf * 2 - 0.68,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.cuboid,
        true,
      );
    }

    // 9. Four sculpted corner botanical groves (travertine planters + carved
    // botanical trees) tucked cleanly into the 4 outer diagonal alcoves.
    const gardenCoords = <(String, double, double)>[
      ('nw', -12.4, -12.4),
      ('ne', 12.4, -12.4),
      ('sw', -12.4, 12.4),
      ('se', 12.4, 12.4),
    ];
    for (final (tag, gx, gz) in gardenCoords) {
      nBox(
        'nexus_planter_$tag',
        gx,
        0.28,
        gz,
        1.92,
        0.56,
        1.92,
        HomeLobbyFinish.stone,
        limestoneWall,
        HomeLobbyShape.beveledBox,
      );
      nBox(
        'nexus_planter_rim_$tag',
        gx,
        0.61,
        gz,
        2.06,
        0.10,
        2.06,
        HomeLobbyFinish.trim,
        bronzeTrim,
        HomeLobbyShape.beveledBox,
      );
      nBox(
        'nexus_planter_soil_$tag',
        gx,
        0.665,
        gz,
        1.70,
        0.012,
        1.70,
        HomeLobbyFinish.plaster,
        0xFF4F4236,
      );
      if (worldObjects == null) {
        objects.add(
          HomeWorldObjects.placeTree(
            id: 'nexus_tree_$tag',
            x: gx,
            z: gz,
            y: 0.67,
            mirrored: gx < 0,
            scale: 0.92,
          ),
        );
      }
    }
    for (final entity in objects.entities) {
      boxes.addAll(HomeWorldObjects.boxesFor(entity));
    }

    // 10. Four sculpted oak-and-bronze interactive scenic benches beside the
    // outer water mirror promenades (100% clear of walkways, portals & exhibits).
    final seats = <HomeInteractiveSeat>[];
    const benchSpecs = <(String, String, double, double, double)>[
      ('nexus_bench_nw', 'Banca del Espejo Norte-Oeste', -9.85, -6.4, 1.0),
      ('nexus_bench_ne', 'Banca del Espejo Norte-Este', 9.85, -6.4, -1.0),
      ('nexus_bench_sw', 'Banca del Espejo Sur-Oeste', -9.85, 6.4, 1.0),
      ('nexus_bench_se', 'Banca del Espejo Sur-Este', 9.85, 6.4, -1.0),
    ];
    for (final (id, label, bx, bz, faceX) in benchSpecs) {
      nBox(
        '${id}_seat',
        bx,
        0.44,
        bz,
        0.68,
        0.14,
        2.40,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
      );
      nBox(
        '${id}_back',
        bx - faceX * 0.30,
        0.82,
        bz,
        0.12,
        0.60,
        2.40,
        HomeLobbyFinish.oak,
        warmOak,
        HomeLobbyShape.beveledBox,
      );
      for (final fz in const [-0.88, 0.88]) {
        nBox(
          '${id}_foot_${fz.sign.toInt()}',
          bx,
          0.18,
          bz + fz,
          0.48,
          0.36,
          0.14,
          HomeLobbyFinish.trim,
          antiqueBronze,
        );
      }
      seats.add(
        HomeInteractiveSeat(
          id: id,
          label: label,
          x: bx + faceX * 0.14,
          z: bz,
          lookAtX: 0.0,
          lookAtZ: 0.0,
          standUpX: bx + faceX * 0.92,
          standUpZ: bz,
          width: 0.88,
          depth: 2.50,
        ),
      );
    }

    // Gentle raised circular astrolabe dais centered on (0, 0).
    final elevations = <HomeWalkableElevation>[
      const HomeWalkableElevation.radialBowl(
        id: 'nexus_central_dais',
        centerX: 0,
        centerZ: 0,
        innerRadius: 2.8,
        outerRadius: 4.1,
        centerElevationMeters: daisH,
      ),
    ];

    return HomeEcosystemLayout._(
      spaces,
      boxes,
      portals,
      objects.entities,
      waypoints,
      elevations: elevations,
      seats: seats,
    );
  }

  final List<HomeRoom> rooms;
  final List<HomeLobbyBox> boxes;
  final List<HomeEcosystemPortal> portals;
  final List<VrWorldEntity> worldObjects;
  final List<HomeLobbyWaypoint> waypoints;
  final List<HomeWalkableElevation> elevations;
  final List<HomeInteractiveSeat> seats;
}
