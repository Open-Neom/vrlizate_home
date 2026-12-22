import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/src/spatial/home_architecture_batch.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart';

VirtualHomeWorldBuilder _nexus({
  VrHomeVisualStyle visualStyle = VrHomeVisualStyle.original,
}) => VirtualHomeWorldBuilder(
  customEcosystemLayout: HomeEcosystemLayout.nexusObservatory(
    VrHomeEcosystemRoom.defaults.take(6),
  ),
  visualStyle: visualStyle,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both public entry points preserve the original by default', () {
    final service = VrRemoteControllerService();
    addTearDown(service.dispose);
    final bindings = VrHomeSpatialBindings(
      catalog: VrDemoCatalog(const []),
      remoteController: service,
      onLaunch: (_, _) async {},
    );
    expect(
      VirtualHomeScene(bindings: bindings).visualStyle,
      VrHomeVisualStyle.original,
    );
    final world = VirtualHomeWorldBuilder();
    expect(world.visualStyle, VrHomeVisualStyle.original);
    final elsewhere = world.ecosystemLayout.boxes.first;
    world.setVisualStyle(VrHomeVisualStyle.blocks);
    expect(world.styledArchitectureBox(elsewhere), same(elsewhere));
    world.dispose();
  });

  test('only the stock daytime look of styled Nexus inherits the sky', () {
    final world = _nexus();
    addTearDown(world.dispose);
    final base = VirtualHomeWorldBuilder.defaultLookForTheme(world.theme);
    world.setLighting(VrHomeLighting.day);
    expect(world.resolveHubLook(base), same(base));
    world.setVisualStyle(VrHomeVisualStyle.realistic);
    expect(world.resolveHubLook(base).inheritFog, isTrue);
    final override = VirtualHomeWorldBuilder.naturalLook;
    expect(world.resolveHubLook(override), same(override));
    world.setLighting(VrHomeLighting.night);
    expect(world.resolveHubLook(base), same(base));
    world.setLighting(null);
    expect(world.resolveHubLook(base), same(base));
  });

  test('distinct Nexus decks and paths restore exactly after switching', () {
    final world = _nexus();
    addTearDown(world.dispose);
    final layout = world.ecosystemLayout;
    final deck = layout.boxes.singleWhere(
      (b) => b.name == 'ecosystem_nexus_floor',
    );
    final path = layout.boxes.singleWhere(
      (b) => b.name == 'ecosystem_nexus_walkway_n',
    );
    final threshold = layout.boxes.firstWhere(
      (b) => b.name.endsWith('_threshold_inlay'),
    );
    final colors = <int?>{};
    for (final style in VrHomeVisualStyle.values) {
      world.setVisualStyle(style);
      final floorColor = world.styledArchitectureBox(deck).color;
      colors.add(floorColor);
      expect(world.styledArchitectureBox(path).color, isNot(floorColor));
      expect(world.styledArchitectureBox(threshold).color, threshold.color);
      expect(world.ecosystemLayout, same(layout));
    }
    expect(colors.length, VrHomeVisualStyle.values.length);
    world.setVisualStyle(VrHomeVisualStyle.original);
    for (final box in layout.boxes) {
      expect(world.styledArchitectureBox(box), same(box));
    }
  });

  test(
    'every finish preserves footprint, identifiers and batch membership',
    () {
      final world = _nexus(visualStyle: VrHomeVisualStyle.neon);
      addTearDown(world.dispose);
      final layout = world.ecosystemLayout;
      final original = HomeArchitectureBatch.group(layout.boxes);
      final space = world.createWalkSpace();
      for (final style in VrHomeVisualStyle.values) {
        world.setVisualStyle(style);
        final boxes = layout.boxes.map(world.styledArchitectureBox).toList();
        final groups = HomeArchitectureBatch.group(boxes);
        expect(
          groups.map((g) => (g.zone, g.finish, g.boxes.length)),
          original.map((g) => (g.zone, g.finish, g.boxes.length)),
        );
        for (var i = 0; i < boxes.length; i++) {
          final a = layout.boxes[i], b = boxes[i];
          expect(
            (b.name, b.x, b.y, b.z, b.width, b.height, b.depth, b.walkable),
            (a.name, a.x, a.y, a.z, a.width, a.height, a.depth, a.walkable),
          );
          if (a.shape != HomeLobbyShape.beveledBox) expect(b.shape, a.shape);
        }
        final next = world.createWalkSpace();
        for (final wp in layout.waypoints) {
          expect(next.canStand(wp.x, wp.z), space.canStand(wp.x, wp.z));
        }
      }
    },
  );

  test('block trim reduces rendered geometry in both PBR and baked modes', () {
    final world = _nexus();
    addTearDown(world.dispose);
    final boxes = world.ecosystemLayout.boxes;
    int indices(bool baked) =>
        HomeArchitectureBatch.group(boxes.map(world.styledArchitectureBox))
            .fold<int>(
              0,
              (sum, batch) =>
                  sum +
                  batch
                      .build(
                        defaultColor: 0xFFFFFFFF,
                        bakedVertexShading: baked,
                        architecturalContactAo: true,
                      )
                      .indices
                      .length,
            );
    for (final baked in [false, true]) {
      world.setVisualStyle(VrHomeVisualStyle.original);
      final baseline = indices(baked);
      world.setVisualStyle(VrHomeVisualStyle.blocks);
      expect(indices(baked), lessThan(baseline));
    }
  });
}
