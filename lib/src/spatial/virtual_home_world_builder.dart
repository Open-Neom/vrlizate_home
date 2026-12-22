import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_world/vrlizate_world.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show
        VrAnimatedWaterController,
        VrAtmosphericFogProfile,
        VrLook,
        VrParticleBudget,
        VrParticles,
        VrPeerAvatarStage,
        VrQualityPreset,
        VrQualityTier,
        VrSculptedArrays,
        VrSculptedGeometry,
        VrSky,
        VrStarfieldRequest,
        VrTextBitmap,
        VrTextLabel,
        VrTextRaster;

import '../theme/vr_home_theme.dart';
import '../theme/vr_home_lighting.dart';
import '../ecosystem/vr_home_ecosystem_room.dart';
import 'home_architecture_batch.dart';
import 'home_ecosystem_layout.dart';
import 'home_lobby_layout.dart';
import 'home_retro_museum.dart';
import 'home_room_identity.dart';
import 'home_room_portal_immersion.dart';
import 'home_plaza_crowd.dart';
import 'home_visual_style.dart';
import 'home_plaza_interactive_props.dart';
import 'home_surface_textures.dart';
import 'home_showcase.dart';
import 'home_walk_space.dart';
import 'home_wall_mural.dart';
import 'virtual_home_models.dart';

/// Static living-room architecture behind Home's world-locked app library.
///
/// The front volume reserved by HomeLobbyLayout belongs to the library, not to floating
/// demo objects. Low/medium bake static face lighting into vertex colors;
/// high/ultra use rasterized PBR. Neither path performs ray tracing.
class VirtualHomeWorldBuilder {
  static const roomSignForeground = Color(0xFFF9FCFF);
  static const roomSignBackground = Color(0xFF111C26);

  /// Contact detail is enabled only by VrLook's high/ultra quality gate.
  /// Low/medium retain the same natural palette without an extra AO pass.
  static const naturalLook = VrLook(
    bloomIntensity: .14,
    bloomThreshold: 1.45,
    ambientOcclusion: true,
  );

  /// Default post-processing look paired with [theme]: dark themes (`aurora`,
  /// `midnight`) use [VrLook.stellar] for crisp portal bloom under the star
  /// dome; `daylight` uses [naturalLook].
  static VrLook defaultLookForTheme(VrHomeThemeData theme) =>
      theme.id == 'daylight' ? naturalLook : VrLook.stellar;

  static String defaultLookNameForTheme(VrHomeThemeData theme) =>
      theme.id == 'daylight' ? 'Natural' : 'Estelar';

  bool get _isDarkAtmosphere => theme.id != 'daylight';

  VirtualHomeWorldBuilder({
    Iterable<HomeExhibit> exhibits = const [],
    Iterable<HomeWallMural> wallMurals = const [],
    Iterable<VrHomeEcosystemRoom> ecosystemRooms = const [],
    this.theme = VrHomeThemeData.aurora,
    this._visualStyle = VrHomeVisualStyle.original,
    VrHomeLighting? lighting,
    Iterable<VrWorldEntity>? worldObjects,
    HomePlazaTopology plazaTopology = HomePlazaTopology.boulevard,
    HomeEcosystemLayout? customEcosystemLayout,
    this.includeLobbyBackdrop = true,
    this.plazaBannerText,
  }) : _lighting = lighting?.at(DateTime.now()),
       exhibits = List<HomeExhibit>.unmodifiable(exhibits),
       _wallMurals = List<HomeWallMural>.unmodifiable(wallMurals),
       ecosystemLayout =
           customEcosystemLayout ??
           HomeEcosystemLayout(
             ecosystemRooms,
             worldObjects: worldObjects,
             topology: plazaTopology,
           );
  final List<HomeExhibit> exhibits;
  List<HomeWallMural> _wallMurals;
  List<HomeWallMural> get wallMurals => _wallMurals;

  /// Keep freestanding displays solid without drawing the collision boxes.
  HomeWalkSpace createWalkSpace() => HomeWalkSpace(
    rooms: ecosystemLayout.rooms,
    elevations: ecosystemLayout.elevations,
    boxes: [
      ...ecosystemLayout.boxes,
      for (final exhibit in exhibits)
        if (exhibit.retroDisplay != null) ...HomeRetroMuseum.footprint(exhibit),
    ],
  );

  final HomeEcosystemLayout ecosystemLayout;
  final bool includeLobbyBackdrop;
  final String? plazaBannerText;
  VrHomeThemeData theme;
  final List<FloorWaypoint> waypoints = [];

  VrHomeVisualStyle _visualStyle;
  VrHomeVisualStyle get visualStyle => _visualStyle;
  late final bool _isNexus = ecosystemLayout.rooms.any(
    (room) => room.id == 'nexus_rotunda',
  );

  /// Restyle the host's own hub. Keep the live camera, seats, portal and
  /// picking nodes, visitor state, library, lights, sky and water in place.
  void setVisualStyle(VrHomeVisualStyle value) {
    if (value == _visualStyle) return;
    _visualStyle = value;
    _crowd?.setVisualStyle(value);
    final root = _environmentRoot;
    if (_isNexus && root != null) {
      _setupArchitecture(root, restyle: true);
      final scene = _scene;
      final phase = _lighting;
      if (scene != null && phase != null) {
        scene.environmentIntensity = _hubLight(_clockIntensity);
      }
    }
  }

  _NexusPalette? get _palette => _isNexus ? _nexusPalettes[_visualStyle] : null;

  /// Visual copy for rendering and preview. Collision and interaction always
  /// read the original layout. Preserve room badges, wayfinding and signage.
  HomeLobbyBox styledArchitectureBox(HomeLobbyBox box) {
    final palette = _palette;
    final name = box.name;
    if (palette == null || !name.startsWith('ecosystem_')) return box;
    final plaza = box.zone == 'nexus' && name.startsWith('ecosystem_nexus_');
    final pavilion = box.zone.startsWith('room_');
    if (!plaza && !pavilion) return box;
    final color = switch (box.finish) {
      HomeLobbyFinish.stone when name == 'ecosystem_nexus_floor' =>
        palette.deck,
      HomeLobbyFinish.stone
          when name.contains('_walkway_') || name.endsWith('_astrolabe_mid') =>
        palette.path,
      HomeLobbyFinish.stone when plaza || name.endsWith('_shrine_roof') =>
        palette.pillar,
      HomeLobbyFinish.plaster when name.contains('_wing_') => palette.pillar,
      HomeLobbyFinish.trim
          when plaza &&
              !name.endsWith('_astrolabe_core') &&
              !name.endsWith('_beacon') =>
        palette.trim,
      HomeLobbyFinish.oak when plaza && !name.endsWith('_backing') =>
        palette.wood,
      _ => box.color,
    };
    // Square the decorative bevels only. Keep the curved, walkable astrolabe
    // and the real radial ramp matched to their original collision surface.
    final shape =
        _visualStyle == VrHomeVisualStyle.blocks &&
            box.shape == HomeLobbyShape.beveledBox
        ? HomeLobbyShape.cuboid
        : box.shape;
    if (color == box.color && shape == box.shape) return box;
    return HomeLobbyBox(
      name,
      x: box.x,
      y: box.y,
      z: box.z,
      width: box.width,
      height: box.height,
      depth: box.depth,
      finish: box.finish,
      shape: shape,
      color: color,
      zone: box.zone,
      walkable: box.walkable,
    );
  }

  /// Compatibility with older Home callers. Apps now live in the library.
  final List<PortalPedestal> pedestals = [];

  Scene? _scene;
  Node? _environmentRoot;
  Node? _ambientMotesNode;
  DirectionalLight? _sunLight;
  Node? _sunNode;
  VrHomeLighting? _lighting;
  bool get _usesStars =>
      _lighting == null ? _isDarkAtmosphere : _lighting == VrHomeLighting.night;

  /// Updates the existing sky, fog and light while keeping scene objects alive.
  void setLighting(VrHomeLighting? lighting) {
    final next = lighting?.at(DateTime.now());
    if (next == _lighting) return;
    _lighting = next;
    final scene = _scene;
    if (scene == null) return;
    if (next == null) {
      _setupSkyAndIbl(scene);
      _installThemeSkyEnvironment(scene);
      _sunNode?.localTransform = vm.Matrix4.translationValues(3, 7, -8);
      _sunLight?.intensity = _isDarkAtmosphere ? 2.25 : 3.1;
      _sunLight?.color = !_isDarkAtmosphere
          ? vm.Vector3(1, .94, .84)
          : theme.id == 'midnight'
          ? vm.Vector3(.84, .86, 1)
          : vm.Vector3(.78, .94, 1);
    } else {
      _applyClockLighting(scene, next);
    }
  }

  // The physical daylight sky is much brighter than the old studio dome.
  // Restore the exact authored intensity whenever the user returns to Original.
  double _clockIntensity = 1;
  double _hubLight(double base) {
    if (_palette == null || _lighting == VrHomeLighting.night) return base;
    return base * (_lighting == VrHomeLighting.day ? .24 : .6);
  }

  void _applyClockLighting(Scene scene, VrHomeLighting phase) {
    final (sky, ibl, strength, color) = switch (phase) {
      VrHomeLighting.day => (VrSky.day(), 1.38, 3.25, vm.Vector3(1, .95, .86)),
      VrHomeLighting.dawn => (
        VrSky.dusk(sunDirection: vm.Vector3(.65, .28, -.45)),
        1.15,
        2.70,
        vm.Vector3(1, .84, .70),
      ),
      VrHomeLighting.dusk => (VrSky.dusk(), 1.10, 2.50, vm.Vector3(1, .76, .60)),
      VrHomeLighting.night => (
        VrSky.night(),
        .95,
        2.05,
        vm.Vector3(.74, .85, 1),
      ),
      VrHomeLighting.automatic => throw StateError(
        'Expected a resolved Home light',
      ),
    };
    final ShaderSkySource activeSky = switch (phase) {
      VrHomeLighting.day => VrSky.physicalDay(sunDirection: sky.sunDirection),
      VrHomeLighting.dawn => VrSky.physicalGoldenHour(
        sunDirection: sky.sunDirection,
      ),
      VrHomeLighting.dusk => VrSky.physicalGoldenHour(
        sunDirection: sky.sunDirection,
      ),
      _ => sky,
    };
    _clockIntensity = ibl;
    VrSky.applySky(scene, activeSky, intensity: _hubLight(ibl));
    _sunLight?.intensity = strength;
    _sunLight?.color = color;
    final rotation = vm.Quaternion.fromTwoVectors(
      vm.Vector3(-.3, -.8, .55),
      -sky.sunDirection,
    );
    _sunNode?.localTransform = vm.Matrix4.compose(
      vm.Vector3(3, 7, -8),
      rotation,
      vm.Vector3.all(1),
    );
    _baseFogColor = sky.horizonColor.clone();
    _applyClockFog(scene, phase, sky.horizonColor);
    if (phase == VrHomeLighting.night) {
      unawaited(_applyStellarSky(scene, _generation));
    } else if (_ambientMotesNode != null) {
      _ambientMotesNode!.parent?.remove(_ambientMotesNode!);
      _ambientMotesNode = null;
    }
  }

  void _applyClockFog(Scene scene, VrHomeLighting phase, vm.Vector3 horizon) {
    final (fogDensity, fogMaxOpacity) = switch (phase) {
      VrHomeLighting.day => (0.0012, 0.18),
      VrHomeLighting.dawn || VrHomeLighting.dusk => (0.0018, 0.26),
      VrHomeLighting.night => (0.0024, 0.32),
      VrHomeLighting.automatic => (0.0018, 0.24),
    };
    _baseFogDensity = fogDensity;
    _lastImmersionRoomId = null;
    _lastImmersionStrength = -1;
    _immersionFogDirty = false;
    VrAtmosphericFogProfile(
      enabled: true,
      color: horizon,
      density: _baseFogDensity,
      maxOpacity: fogMaxOpacity,
      heightFalloff: .052,
      cutoffDistance: 240,
      skyColorInfluence: phase == VrHomeLighting.day ? .30 : .24,
      sunInScatter: .1,
    ).applyTo(scene);
  }

  // The default stellar preset would replace the physical sky's daylight
  // haze. Only the hub's stock look follows the clock. Creative looks win.
  static const _daytimeLook = VrLook(
    inheritFog: true,
    ambientOcclusion: true,
    bloomIntensity: .08,
    bloomThreshold: 1.45,
    exposure: .9,
  );

  VrLook resolveHubLook(VrLook selected) {
    if (_palette == null || _lighting == null || _usesStars ||
        selected != defaultLookForTheme(theme)) {
      return selected;
    }
    return _daytimeLook;
  }

  /// Restore the sky profile on a switch from a look that owned the fog.
  void restoreClockFog() {
    final scene = _scene;
    final phase = _lighting;
    final horizon = _baseFogColor;
    if (scene != null && phase != null && horizon != null) {
      _applyClockFog(scene, phase, horizon);
    }
  }

  FloorWaypoint? _hoveredWaypoint;
  static const int maxPooledPointLights = 4;
  final List<_RoomPointLightSpec> _pointLightSpecs = [];
  final List<_PooledPointLight> _pooledPointLights = [];
  final vm.Vector3 _lastLightPoolEye = vm.Vector3(
    double.infinity,
    double.infinity,
    double.infinity,
  );
  final Map<Node, HomeExhibit> _exhibits = Map.identity();
  final Map<Node, HomeWallMural> _murals = Map.identity();
  final Map<String, Node> _muralGroups = {};
  final Map<String, Node> _muralScreenNodes = {};
  int _muralGeneration = 0;
  final Map<Node, VrHomeEcosystemRoom> _rooms = Map.identity();
  final Set<Node> _occluders = Set.identity();
  final List<_HomeArchitectureVariant> _architecture = [];
  _HomeElevationVariant? _elevationVariant;
  Future<void> _materialsReady = Future<void>.value();
  final List<HomeShowcase> _showcases = [];
  final List<_RoomPortalRig> _roomPortals = [];
  HomePlazaCrowd? _crowd;
  HomePlazaInteractiveProps? _interactiveProps;
  double? _lastPropTickTime;
  VrAvatarAppearance? _avatarAppearance;
  final VrAnimatedWaterController _waterController = VrAnimatedWaterController(
    defaultTileScale: 3.2,
  );
  double? _lastWaterTickTime;
  vm.Vector3? _baseFogColor;
  double _baseFogDensity = 0.0030;
  bool _immersionFogDirty = false;
  String? _lastImmersionRoomId;
  double _lastImmersionStrength = -1.0;

  /// Number of reflecting water surfaces driven by zero-allocation GPU normal
  /// cycling across Home Plaza & Famous Malls.
  int get animatedWaterMaterialCount => _waterController.materialCount;

  /// Number of 3D sculpted spatial portal shrines built for ecosystem rooms.
  int get portalShrineCount => _roomPortals.length;

  /// Shared zero-GC instanced stage for NPCs and remote multiplayer user avatars.
  VrPeerAvatarStage? get peerStage => _crowd?.peerStage;

  /// Grabbable 3D planters, ceramics, and luminous relics placed in the plaza.
  HomePlazaInteractiveProps? get interactiveProps => _interactiveProps;

  double groundYAt(double x, double z) => _crowd?.groundYAt(x, z) ?? 0.0;

  HomePlazaVisitorState? visitorById(String id) => _crowd?.visitorById(id);

  HomeNpcTouchHit? pickVisitorPart({
    required vm.Ray ray,
    vm.Vector3? handWorldPosition,
    double maxRayDistance = 5.6,
  }) => _crowd?.pickVisitorPart(
    ray: ray,
    handWorldPosition: handWorldPosition,
    maxRayDistance: maxRayDistance,
  );

  String? reactToVisitorEarPull(
    String visitorId, {
    required vm.Vector3 handWorldPosition,
    double pullStrength = 1.0,
    double? sideOverride,
    double durationSeconds = 3.2,
  }) => _crowd?.reactToEarPull(
    visitorId,
    handWorldPosition: handWorldPosition,
    pullStrength: pullStrength,
    sideOverride: sideOverride,
    durationSeconds: durationSeconds,
  );

  String? reactToVisitorTouch(
    String visitorId, {
    required vm.Vector3 viewerPosition,
  }) => _crowd?.reactToTouch(
    visitorId,
    viewerPosition: viewerPosition,
  );

  HomePlazaVisitorState? findFocusedVisitor(
    vm.Vector3 eyePosition,
    vm.Vector3 viewerForward, {
    double maxDistance = 3.8,
    double minForwardDot = 0.68,
  }) => _crowd?.findFocusedVisitor(
    eyePosition,
    viewerForward,
    maxDistance: maxDistance,
    minForwardDot: minForwardDot,
  );

  void setVisitorTalking(String? visitorId) =>
      _crowd?.setVisitorTalking(visitorId);

  void setVisitorComment(String visitorId, String comment) =>
      _crowd?.setVisitorComment(visitorId, comment);

  int reactCrowdToEvent(
    vm.Vector3 focusPoint, {
    String? reactionComment,
    double radiusMeters = 7.5,
  }) =>
      _crowd?.reactToEvent(
        focusPoint,
        reactionComment: reactionComment,
        radiusMeters: radiusMeters,
      ) ??
      0;

  void setAvatarAppearance(VrAvatarAppearance? appearance) {
    _avatarAppearance = appearance;
    for (final showcase in _showcases) {
      showcase.setAppearance(appearance);
    }
  }

  List<HomeShowcase> get showcases => List.unmodifiable(_showcases);
  Future<void> get showcaseReady =>
      Future.wait(_showcases.map((showcase) => showcase.ready)).then((_) {});

  /// Active GPU point lights mounted in the scene graph (strictly capped at
  /// [maxPooledPointLights] via dynamic proximity pooling to cut forward-pass
  /// fragment & froxel lighting overhead by ~80% in large plazas).
  int get activePointLightCount => _pooledPointLights.length;

  /// Total authored room/lobby fill light descriptors managed by the pool.
  int get authoredPointLightCount => _pointLightSpecs.length;

  void observe(vm.Vector3 eye) {
    for (final showcase in _showcases) {
      showcase.observe(eye);
    }
    _updatePointLightPool(eye);
  }

  void _updatePointLightPool(vm.Vector3 eye, {bool force = false}) {
    if (_pooledPointLights.isEmpty || _pointLightSpecs.isEmpty) return;
    if (!force) {
      final dx = eye.x - _lastLightPoolEye.x;
      final dz = eye.z - _lastLightPoolEye.z;
      if (dx * dx + dz * dz < 1.25 * 1.25) return;
    }
    _lastLightPoolEye.setFrom(eye);

    final poolCount = _pooledPointLights.length;
    // Zero-GC top-K nearest selection (poolCount <= 4).
    final bestIdx = List<int>.filled(poolCount, -1);
    final bestDistSq = List<double>.filled(poolCount, double.infinity);

    for (var i = 0; i < _pointLightSpecs.length; i++) {
      final spec = _pointLightSpecs[i];
      final dx = spec.x - eye.x;
      final dz = spec.z - eye.z;
      final dSq = dx * dx + dz * dz;
      // Insert into sorted top-K slots if closer than current worst slot.
      var slot = poolCount - 1;
      if (dSq >= bestDistSq[slot]) continue;
      while (slot > 0 && dSq < bestDistSq[slot - 1]) {
        bestDistSq[slot] = bestDistSq[slot - 1];
        bestIdx[slot] = bestIdx[slot - 1];
        slot--;
      }
      bestDistSq[slot] = dSq;
      bestIdx[slot] = i;
    }

    for (var s = 0; s < poolCount; s++) {
      final idx = bestIdx[s];
      if (idx < 0) continue;
      final spec = _pointLightSpecs[idx];
      final pooled = _pooledPointLights[s];
      pooled.light
        ..color.setValues(spec.r, spec.g, spec.b)
        ..intensity = spec.intensity
        ..range = spec.range;
      pooled.node.localTransform = vm.Matrix4.translationValues(
        spec.x,
        spec.y,
        spec.z,
      );
      pooled.node.markTransformDirty();
    }
  }

  /// Diagnostic/authoring hosts can wait for finishes before capturing a view.
  Future<void> get materialsReady => _materialsReady;
  bool _bakedArchitecture = true;
  VrQualityTier? _textureTier;
  int _generation = 0;

  HomeExhibit? exhibitFor(Node? node) => _exhibits[node];
  bool ownsExhibitNode(Node node) => _exhibits.containsKey(node);
  HomeWallMural? muralFor(Node? node) => _murals[node];
  bool ownsMuralNode(Node node) => _murals.containsKey(node);
  bool blocksPointer(Node node) => _occluders.contains(node);
  VrHomeEcosystemRoom? roomFor(Node? node) => _rooms[node];
  bool ownsRoomNode(Node node) => _rooms.containsKey(node);

  /// Builds only the environment; the caller owns the library and Home bar.
  /// Rebuilding removes this builder's previous subtree, not the caller's UI.
  void build(
    Scene scene, {
    bool enableShadows = false,
    int shadowMapResolution = 1024,
    bool? bakedArchitecture,
  }) {
    for (final showcase in _showcases) {
      showcase.dispose();
    }
    _showcases.clear();
    _crowd?.dispose();
    _crowd = HomePlazaCrowd.plan(
      layout: ecosystemLayout,
      theme: theme,
      plazaBannerText: plazaBannerText,
      visualStyle: visualStyle,
    );
    _interactiveProps?.dispose();
    _interactiveProps = HomePlazaInteractiveProps.plan(
      groundYAt: (x, z) => _crowd?.groundYAt(x, z) ?? 0.0,
    );
    _lastPropTickTime = null;
    final previousRoot = _environmentRoot;
    if (previousRoot != null) previousRoot.parent?.remove(previousRoot);
    waypoints.clear();
    pedestals.clear();
    _hoveredWaypoint = null;
    _exhibits.clear();
    _murals.clear();
    _muralGroups.clear();
    _muralScreenNodes.clear();
    _muralGeneration++;
    _rooms.clear();
    _roomPortals.clear();
    _immersionFogDirty = false;
    _lastImmersionRoomId = null;
    _lastImmersionStrength = -1.0;
    _occluders.clear();
    _ambientMotesNode = null;
    _architecture.clear();
    _elevationVariant = null;
    _bakedArchitecture = bakedArchitecture ?? !enableShadows;
    _scene = scene;
    final generation = ++_generation;

    final root = Node(name: 'home_lobby_environment');
    _environmentRoot = root;
    if (_lighting == null) _setupSkyAndIbl(scene);
    _applyScenePolish(scene, highEnd: enableShadows);
    _crowd?.peerStage.setShadowsEnabled(enableShadows);
    _setupLighting(
      root,
      enableShadows: enableShadows,
      shadowMapResolution: shadowMapResolution,
    );
    if (_lighting case final phase?) _applyClockLighting(scene, phase);
    _setupArchitecture(root);
    if (includeLobbyBackdrop) {
      _setupPanorama(root);
    }
    _setupWaypoints(root);
    _setupExhibits(root);
    _setupWallMurals(root);
    _setupEcosystem(root);
    _setupShowcases(scene, root);
    scene.add(root);
    _setupLabels(scene, root, generation);
    _refreshWallMuralScreens(generation, _muralGeneration);
    _attachPortalAndAmbientParticles(scene, root, generation);
  }

  /// Attaches a real physical sky dome + HDR image-based lighting (IBL).
  /// Dark themes (`aurora`, `midnight`) immediately install a deep cosmic
  /// gradient for frame 0 and upgrade asynchronously to [VrSky.applyStars]
  /// with a procedural starfield + nebula haze so the Nexus never flashes
  /// beige/daylight.
  void _setupSkyAndIbl(Scene scene) {
    final isDark = _isDarkAtmosphere;
    final isMidnight = theme.id == 'midnight';
    final sky = isDark
        ? GradientSkySource(
            zenithColor: isMidnight
                ? vm.Vector3(0.03, 0.04, 0.14)
                : vm.Vector3(0.02, 0.08, 0.16),
            horizonColor: isMidnight
                ? vm.Vector3(0.16, 0.16, 0.34)
                : vm.Vector3(0.07, 0.22, 0.32),
            groundColor: vm.Vector3(0.04, 0.06, 0.09),
            sunDirection: vm.Vector3(0.30, 0.80, -0.55),
            sunColor: isMidnight
                ? vm.Vector3(1.6, 1.5, 2.2)
                : vm.Vector3(1.4, 2.0, 2.2),
            sunSharpness: 320,
          )
        : GradientSkySource(
            zenithColor: vm.Vector3(0.09, 0.29, 0.62),
            horizonColor: vm.Vector3(0.76, 0.83, 0.90),
            groundColor: vm.Vector3(0.30, 0.26, 0.21),
            sunDirection: vm.Vector3(0.30, 0.80, -0.55),
            sunColor: vm.Vector3(3.5, 3.05, 2.38),
            sunSharpness: 260,
          );
    VrSky.applyGradient(
      scene,
      sky,
      intensity: isDark ? 1.02 : 1.18,
      faceResolution: 64,
      equirectWidth: 256,
    );
    if (isDark) {
      unawaited(_applyStellarSky(scene, _generation));
    }
  }

  Future<void> _applyStellarSky(Scene scene, int generation) async {
    if (!_usesStars || generation != _generation) return;
    final isMidnight = theme.id == 'midnight';
    await VrSky.applyStars(
      scene,
      isCurrent: () => generation == _generation && _usesStars,
      request: VrStarfieldRequest(
        width: 1024,
        height: 512,
        seed: isMidnight ? 77 : 19,
        starDensity: 1.15,
        nebula: 0.62,
        nebulaTint: isMidnight ? 0xFF3A2C6E : 0xFF14566B,
        milkyWay: 0.68,
        horizonGlow: 0.16,
        // Keep the observatory floor and ramp edges visible at night without
        // brightening the stars or adding another light/shadow pass per eye.
        ambientRadiance: _lighting == VrHomeLighting.night
            ? (r: .24, g: .32, b: .46)
            : null,
      ),
      intensity: 0.78,
    );
  }

  void _attachPortalAndAmbientParticles(
    Scene scene,
    Node root,
    int generation,
  ) {
    final spawnMotes = _usesStars;
    final hasPortals = _roomPortals.isNotEmpty;
    if (!spawnMotes && !hasPortals) return;
    final preset = switch (_textureTier) {
      VrQualityTier.low => VrQualityPreset.low,
      VrQualityTier.high => VrQualityPreset.high,
      VrQualityTier.ultra => VrQualityPreset.ultra,
      _ => VrQualityPreset.medium,
    };
    final budget = VrParticleBudget.forPreset(preset);
    unawaited(() async {
      await Scene.initializeStaticResources();
      if (generation != _generation || !Scene.isReadyToRender) return;
      if (spawnMotes && _usesStars) {
        final motes = VrParticles.dustMotes(
          budget,
          seed: 21,
          halfExtents: vm.Vector3(10.0, 2.6, 10.0),
        )..localTransform = vm.Matrix4.translationValues(0, 2.2, 0);
        _ambientMotesNode?.parent?.remove(_ambientMotesNode!);
        _ambientMotesNode = motes;
        root.add(motes);
      }
      final maxSwirls = math.min(_roomPortals.length, 8);
      for (var i = 0; i < maxSwirls; i++) {
        final rig = _roomPortals[i];
        final swirl = VrParticles.portalSwirl(
          budget,
          seed: 40 + i,
          color: vm.Vector3(rig.glowR, rig.glowG, rig.glowB),
          radius: 0.92,
        )..localTransform = vm.Matrix4.translationValues(
            rig.portalX,
            1.54,
            rig.portalZ,
          );
        root.add(swirl);
      }
    }());
  }

  /// Applies tier-gated architectural realism polish (subtle Screen-Space
  /// Reflections on honed travertine & bronze trims + sunlit crevice AO +
  /// cached static contact shadows + lightweight idle-only GI for Realistic).
  void _applyScenePolish(Scene? scene, {required bool highEnd}) {
    if (scene == null) return;
    scene.screenSpaceReflections
      ..enabled = highEnd
      ..intensity = 0.40
      ..maxDistance = 14.0
      ..thickness = 0.35;
    if (highEnd) {
      scene.ambientOcclusion
        ..radius = 0.44
        ..directLightAffect = 0.28;
    }
    final useRealisticGi = highEnd && _visualStyle == VrHomeVisualStyle.realistic;
    scene.globalIllumination
      ..enabled = useRealisticGi
      ..volumeMode = IrradianceVolumeMode.fitScene
      ..resolution = vm.Vector3(12, 6, 12)
      ..intensity = 0.55
      ..visibility = 0.0
      ..injectionResolution = IrradianceInjectionResolution.eighth
      ..updateWhenIdleOnly = true;
    final sun = _sunLight;
    if (sun != null) {
      sun
        ..cacheStaticShadows = true
        ..contactShadows =
            highEnd && sun.castsShadow && scene.ambientOcclusion.enabled
        ..contactShadowDistance = 0.28;
    }
  }

  void setShadowsEnabled(
    bool enabled, {
    int? shadowMapResolution,
    bool? bakedArchitecture,
    VrQualityTier? qualityTier,
  }) {
    final sun = _sunLight;
    if (sun == null) return;
    sun.castsShadow = enabled;
    if (shadowMapResolution != null) {
      sun.shadowMapResolution = shadowMapResolution;
    }
    _crowd?.peerStage.setShadowsEnabled(enabled);
    _applyScenePolish(_scene, highEnd: enabled);
    final baked = bakedArchitecture ?? !enabled;
    final prevRes = _textureTier != null
        ? HomeSurfaceTextures.resolutionForTier(_textureTier!)
        : null;
    final nextRes = qualityTier != null
        ? HomeSurfaceTextures.resolutionForTier(qualityTier)
        : prevRes;
    final resChanged = qualityTier != null && nextRes != prevRes;
    if (qualityTier != null) _textureTier = qualityTier;
    if (_bakedArchitecture != baked || resChanged) {
      _bakedArchitecture = baked;
      for (final architecture in _architecture) {
        architecture.apply(baked: baked);
      }
      _elevationVariant?.apply(baked: baked);
      _materialsReady = _dressArchitecture(_generation);
    }
  }

  void _setupLighting(
    Node root, {
    required bool enableShadows,
    required int shadowMapResolution,
  }) {
    final isDark = _isDarkAtmosphere;
    final isMidnight = theme.id == 'midnight';
    _sunLight = DirectionalLight(
      color: isDark
          ? (isMidnight
                ? vm.Vector3(0.84, 0.86, 1.0)
                : vm.Vector3(0.78, 0.94, 1.0))
          : vm.Vector3(1.0, 0.94, 0.84),
      intensity: isDark ? 2.25 : 3.1,
      castsShadow: enableShadows,
      cacheStaticShadows: true,
      // Keep the shadow budget local to the plaza instead of the renderer's
      // four cascades extending 150 m. These are rasterized shadow maps.
      shadowCascadeCount: 2,
      shadowMaxDistance: 55,
      shadowMapResolution: shadowMapResolution,
      shadowFadeRange: 6,
      shadowSoftness: .18,
    );
    root.add(
      _sunNode = Node(name: 'lobby_daylight')
        ..addComponent(
          DirectionalLightComponent.aimed(
            _sunLight!,
            vm.Vector3(-0.3, -0.8, 0.55),
          ),
        )
        ..localTransform = vm.Matrix4.translation(vm.Vector3(3, 7, -8)),
    );
    _pointLightSpecs.clear();
    _pooledPointLights.clear();
    _lastLightPoolEye.setValues(
      double.infinity,
      double.infinity,
      double.infinity,
    );
    if (includeLobbyBackdrop) {
      for (final room in HomeLobbyLayout.rooms.skip(1)) {
        _pointLightSpecs.add(
          _RoomPointLightSpec(
            x: (room.minX + room.maxX) / 2,
            y: 3.8,
            z: (room.minZ + room.maxZ) / 2,
            r: 1.0,
            g: 0.92,
            b: 0.80,
            intensity: 2.8,
            range: 9.5,
          ),
        );
      }
    }
    for (final portal in ecosystemLayout.portals) {
      final warmBase = const Color(0xFFFFF1DC);
      final fill = Color.lerp(warmBase, Color(portal.room.accent), .24)!;
      _pointLightSpecs.add(
        _RoomPointLightSpec(
          x: portal.roomCenterX,
          y: 3.8,
          z: portal.roomCenterZ,
          r: fill.r,
          g: fill.g,
          b: fill.b,
          intensity: 2.7,
          range: 8.8,
        ),
      );
    }
    _pointLightSpecs.add(
      const _RoomPointLightSpec(
        x: 0,
        y: 3.9,
        z: 0,
        r: 1.0,
        g: 0.94,
        b: 0.85,
        intensity: 3.2,
        range: 15.0,
      ),
    );

    final poolSize = math.min(maxPooledPointLights, _pointLightSpecs.length);
    for (var i = 0; i < poolSize; i++) {
      final light = PointLight(
        color: vm.Vector3(1.0, 0.94, 0.85),
        intensity: 2.8,
        range: 10.5,
      );
      final node = Node(name: 'room_light_pool_$i')
        ..addComponent(PointLightComponent(light));
      root.add(node);
      _pooledPointLights.add(_PooledPointLight(node: node, light: light));
    }
    _updatePointLightPool(vm.Vector3(0, 1.6, 0), force: true);
  }

  void _setupArchitecture(Node root, {bool restyle = false}) {
    final previous = {
      for (final item in _architecture)
        (item.batch.zone, item.batch.finish): item.node,
    };
    _architecture.clear();
    final style = _palette;
    // Vertex colors keep authored room palettes in six shared architectural
    // materials: sunlit warm travertine, alabaster limewash, natural European
    // oak, satin anodized champagne-bronze trim, and warm wool bouclé textiles.
    final isDark = _isDarkAtmosphere;
    final isMidnight = theme.id == 'midnight';
    final palette = <HomeLobbyFinish, int>{
      HomeLobbyFinish.stone: isDark
          ? (isMidnight
                ? const Color(0xFF525870).toARGB32()
                : const Color(0xFF3E566B).toARGB32())
          : Color.lerp(
              const Color(0xFFDCD4C7),
              theme.surface,
              .10,
            )!.toARGB32(),
      HomeLobbyFinish.plaster: isDark
          ? (isMidnight
                ? const Color(0xFF5E637C).toARGB32()
                : const Color(0xFF476074).toARGB32())
          : Color.lerp(
              const Color(0xFFEBE6DD),
              theme.surface,
              .06,
            )!.toARGB32(),
      HomeLobbyFinish.oak: isDark
          ? (isMidnight
                ? const Color(0xFF876E5D).toARGB32()
                : const Color(0xFF6A7B86).toARGB32())
          : const Color(0xFFC29B70).toARGB32(),
      HomeLobbyFinish.trim: isDark
          ? (isMidnight
                ? const Color(0xFF9387B5).toARGB32()
                : const Color(0xFF5CA4B8).toARGB32())
          : const Color(0xFF6A5E52).toARGB32(),
      HomeLobbyFinish.fabric: isDark
          ? Color.lerp(const Color(0xFF425B72), theme.accent, .32)!.toARGB32()
          : Color.lerp(const Color(0xFF6E7D7B), theme.accent, .20)!.toARGB32(),
      HomeLobbyFinish.rug: isDark
          ? (isMidnight
                ? const Color(0xFF4B4A68).toARGB32()
                : const Color(0xFF344B60).toARGB32())
          : const Color(0xFFCEC6B9).toARGB32(),
    };
    const roughness = <HomeLobbyFinish, double>{
      HomeLobbyFinish.stone: .54,
      HomeLobbyFinish.plaster: .85,
      HomeLobbyFinish.oak: .56,
      HomeLobbyFinish.trim: .28,
      HomeLobbyFinish.fabric: .92,
      HomeLobbyFinish.rug: .94,
    };
    final materials = {
      for (final finish in HomeLobbyFinish.values)
        finish: _matte(
          0xFFFFFFFF,
          roughness: style?.roughness ?? roughness[finish]!,
          metallic: finish == HomeLobbyFinish.trim ? style?.metallic ?? .76 : 0,
        )..vertexColorWeight = 1,
    };
    if (style != null && _visualStyle == VrHomeVisualStyle.neon) {
      materials[HomeLobbyFinish.trim]!.emissiveFactor = vm.Vector4(
        .01,
        .35,
        .52,
        1,
      );
    }
    final bakedMaterials = {
      for (final finish in HomeLobbyFinish.values)
        finish: UnlitMaterial()
          ..baseColorFactor = vm.Vector4(1, 1, 1, 1)
          ..vertexColorWeight = 1,
    };
    const skyName = 'ecosystem_atrium_sky';
    final solidBoxes = ecosystemLayout.boxes.where(
      (box) =>
          box.name != skyName &&
          !box.name.contains('_avatar_mannequin_') &&
          !box.name.endsWith('_showcase_lounge_clearance'),
    );
    final boxes = style == null
        ? solidBoxes
        : solidBoxes.map(styledArchitectureBox);
    for (final batch in HomeArchitectureBatch.group(boxes)) {
      final node = restyle
          ? previous[(batch.zone, batch.finish)]!
          : (Node(name: 'lobby_${batch.zone}_${batch.finish.name}')
              ..shadowStatic = true);
      final architecture = _HomeArchitectureVariant(
        node: node,
        batch: batch,
        defaultColor: palette[batch.finish]!,
        pbrMaterial: materials[batch.finish]!,
        bakedMaterial: bakedMaterials[batch.finish]!,
      )..apply(baked: _bakedArchitecture);
      _architecture.add(architecture);
      if (!restyle) {
        root.add(node);
        _occluders.add(node);
      }
    }
    if (ecosystemLayout.elevations.isNotEmpty) {
      final elevationNode = restyle
          ? _elevationVariant!.node
          : (Node(name: 'lobby_elevation_surfaces')..shadowStatic = true);
      final variant = _HomeElevationVariant(
        node: elevationNode,
        elevations: ecosystemLayout.elevations,
        color: _isNexus
            ? style?.deck ?? 0xFFD0C8BA
            : isDark
            ? (isMidnight ? 0xFF3B384C : 0xFF1C2D3C)
            : 0xFFE5DDD0,
        pbrMaterial: materials[HomeLobbyFinish.stone]!,
        bakedMaterial: bakedMaterials[HomeLobbyFinish.stone]!,
      )..apply(baked: _bakedArchitecture);
      _elevationVariant = variant;
      if (!restyle) {
        root.add(elevationNode);
        _occluders.add(elevationNode);
      }
    }
    _materialsReady = _dressArchitecture(_generation);
    if (restyle) return;
    // Keep the open atrium clear overhead so the real physical HDR sky dome
    // (`Scene.skybox` driven by `VrSky.applyGradient`) shines directly into
    // the plaza instead of being blocked by a flat opaque ceiling card.
    if (ecosystemLayout.portals.isNotEmpty) {
      _setupAtriumArchitecturalFeatures(root);
    }
  }

  /// Adds organic architectural focal features to the open central arrival
  /// plaza (Croquis 1: Sunlit Oak Pergola Louvers + Flush Reflecting Water
  /// Mirror catching real Sky IBL & Screen-Space Reflections) without altering
  /// walking collision or portal sightlines.
  void _setupAtriumArchitecturalFeatures(Node root) {
    final isDark = _isDarkAtmosphere;
    final isMidnight = theme.id == 'midnight';
    final isHomeArrivalPlaza = ecosystemLayout.rooms.any(
      (r) => r.id == 'ecosystem_corridor' && r.minZ >= 10.0,
    );
    final skyBoxes = ecosystemLayout.boxes
        .where((box) => box.name == 'ecosystem_atrium_sky')
        .toList(growable: false);
    if (isHomeArrivalPlaza && skyBoxes.isNotEmpty) {
      final sky = skyBoxes.first;
      // Rhythmic architectural European-oak pergola ribs overhead casting
      // sunlit bands across the travertine plaza floor — batched into 1 GPU
      // draw call (saving 9 main-pass and 9 shadow-pass draws per eye).
      final ribColor = isDark
          ? (isMidnight ? 0xFF534866 : 0xFF284252)
          : 0xFFB89062;
      final ribMat = _matte(
        ribColor,
        roughness: 0.56,
        metallic: 0.04,
      );
      final minZ = sky.z - sky.depth * 0.44;
      final maxZ = sky.z + sky.depth * 0.44;
      const ribSpacing = 3.2;
      final ribSpan = math.min(sky.width - 2.0, 22.0);
      final ribBoxes = <HomeLobbyBox>[];
      var ribIndex = 0;
      for (var z = minZ; z <= maxZ && ribIndex < 10; z += ribSpacing) {
        ribBoxes.add(
          HomeLobbyBox(
            'lobby_pergola_rib_${ribIndex++}',
            x: sky.x,
            y: 7.85,
            z: z,
            width: ribSpan,
            height: 0.22,
            depth: 0.24,
            finish: HomeLobbyFinish.oak,
            color: ribColor,
            walkable: true,
          ),
        );
      }
      if (ribBoxes.isNotEmpty) {
        final ribData = HomeArchitectureBatch.group(ribBoxes).first.build(
          defaultColor: ribColor,
          bakedVertexShading: false,
          architecturalContactAo: false,
        );
        root.add(
          Node(
              name: 'lobby_pergola_ribs',
              mesh: Mesh(
                MeshGeometry.fromArrays(
                  positions: ribData.positions,
                  normals: ribData.normals,
                  texCoords: ribData.textureCoordinates,
                  tangents: ribData.tangents,
                  colors: ribData.colors,
                  indices: ribData.indices,
                ),
                ribMat,
              ),
            )
            ..raycastable = false
            ..shadowStatic = true,
        );
      }
    }

    // Flush architectural Reflecting Water Mirror surfaces (low roughness 0.05
    // catching real HDR Sky IBL and Screen-Space Reflections):
    // - Home Gallery arrival plaza (`minZ >= 10.0`): courtyard water mirror at
    //   z = 17.5 with travertine stepping stones.
    // - Famous Malls (`marina_canal_water_*` / `artz_water_mirror_*`): upgrade
    //   authored canal and reflecting-pool strips with physical mirror water!
    final waterMat = PhysicallyBasedMaterial()
      ..baseColorFactor = isDark
          ? vm.Vector4(0.012, 0.048, 0.078, 1.0)
          : vm.Vector4(0.025, 0.095, 0.125, 1.0)
      ..roughnessFactor = 0.04
      ..metallicFactor = 0.22
      ..vertexColorWeight = 0;

    final waterBoxes = ecosystemLayout.boxes
        .where(
          (b) =>
              b.name.startsWith('ecosystem_nexus_water_quad_') ||
              b.name.startsWith('ecosystem_marina_canal_water_') ||
              b.name.startsWith('ecosystem_artz_water_mirror_') ||
              b.name == 'ecosystem_marina_oculus_water' ||
              b.name == 'ecosystem_dubai_fountain_water',
        )
        .toList(growable: false);
    if (waterBoxes.isNotEmpty) {
      _waterController.register(
        waterMat,
        normalTileScale: vm.Vector2(3.2, 3.2),
      );
      for (final wb in waterBoxes) {
        final geo = wb.shape == HomeLobbyShape.cylinder
            ? CylinderGeometry(
                topRadius: wb.width * 0.5,
                bottomRadius: wb.width * 0.5,
                height: 0.012,
              )
            : CuboidGeometry(vm.Vector3(wb.width, 0.012, wb.depth));
        root.add(
          Node(
              name: '${wb.name}_ssr_mirror',
              mesh: Mesh(geo, waterMat),
            )
            ..localTransform = vm.Matrix4.translationValues(
              wb.x,
              wb.y + wb.height * 0.5 + 0.008,
              wb.z,
            )
            ..raycastable = false
            ..shadowCastingMode = ShadowCastingMode.off,
        );
      }
      return;
    }

    if (!isHomeArrivalPlaza) return;

    _waterController.register(
      waterMat,
      normalTileScale: vm.Vector2(3.2, 3.2),
    );

    final curbMat = _matte(
      isDark ? (isMidnight ? 0xFF555164 : 0xFF284654) : 0xFF6B5F52,
      roughness: 0.28,
      metallic: 0.78,
    );
    const poolZ = 17.5;
    const poolW = 5.4;
    const poolD = 2.8;
    root.add(
      Node(
          name: 'lobby_courtyard_water_mirror_curb',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(poolW + 0.24, 0.014, poolD + 0.24)),
            curbMat,
          ),
        )
        ..localTransform = vm.Matrix4.translationValues(0, 0.007, poolZ)
        ..raycastable = false
        ..shadowCastingMode = ShadowCastingMode.off,
    );
    root.add(
      Node(
          name: 'lobby_courtyard_water_mirror',
          mesh: Mesh(
            CuboidGeometry(vm.Vector3(poolW, 0.018, poolD)),
            waterMat,
          ),
        )
        ..localTransform = vm.Matrix4.translationValues(0, 0.009, poolZ)
        ..raycastable = false
        ..shadowCastingMode = ShadowCastingMode.off,
    );
    // Flush travertine stepping-stone pavers spanning the central axis across
    // the water mirror — batched into 1 GPU draw call.
    final paverColor = isDark
        ? (isMidnight ? 0xFF565265 : 0xFF243847)
        : 0xFFEAE2D4;
    final paverMat = _matte(
      paverColor,
      roughness: 0.52,
      metallic: 0.02,
    );
    final paverBoxes = <HomeLobbyBox>[
      for (var i = 0; i < 4; i++)
        HomeLobbyBox(
          'lobby_water_stepping_stone_$i',
          x: 0,
          y: 0.012,
          z: (poolZ - poolD * 0.38) + i * (poolD * 0.255),
          width: 1.56,
          height: 0.024,
          depth: 0.48,
          finish: HomeLobbyFinish.stone,
          color: paverColor,
          walkable: true,
        ),
    ];
    final paverData = HomeArchitectureBatch.group(paverBoxes).first.build(
      defaultColor: paverColor,
      bakedVertexShading: false,
      architecturalContactAo: false,
    );
    root.add(
      Node(
          name: 'lobby_water_stepping_stones',
          mesh: Mesh(
            MeshGeometry.fromArrays(
              positions: paverData.positions,
              normals: paverData.normals,
              texCoords: paverData.textureCoordinates,
              tangents: paverData.tangents,
              colors: paverData.colors,
              indices: paverData.indices,
            ),
            paverMat,
          ),
        )
        ..raycastable = false
        ..shadowCastingMode = ShadowCastingMode.off,
    );
  }

  void _setupShowcases(Scene scene, Node root) {
    for (final portal in ecosystemLayout.portals.where(
      (portal) => portal.room.purpose == VrHomeRoomPurpose.avatar,
    )) {
      final prefix = 'ecosystem_${portal.room.id}_';
      final platform = ecosystemLayout.boxes
          .where((box) => box.name == '${prefix}avatar_platform')
          .firstOrNull;
      final lounge = ecosystemLayout.boxes
          .where((box) => box.name == '${prefix}showcase_lounge_clearance')
          .firstOrNull;
      if (platform == null || lounge == null) continue;
      final fallback = Node(name: '${prefix}mannequin_fallback');
      final boxes = ecosystemLayout.boxes.where(
        (box) => box.name.startsWith('${prefix}avatar_mannequin_'),
      );
      for (final batch in HomeArchitectureBatch.group(boxes)) {
        final node = Node(name: '${prefix}fallback_${batch.finish.name}');
        _HomeArchitectureVariant(
          node: node,
          batch: batch,
          defaultColor: 0xFF76B6AA,
          pbrMaterial: _matte(0xFF76B6AA, roughness: .75),
          bakedMaterial: UnlitMaterial()..vertexColorWeight = 1,
        ).apply(baked: false);
        fallback.add(node);
      }
      final showcase = HomeShowcase(
        scene: scene,
        parent: root,
        portal: portal,
        platform: platform,
        lounge: lounge,
        actorFallback: fallback,
      );
      _showcases.add(showcase);
      showcase.setAppearance(_avatarAppearance);
    }
  }

  int _finishRequest = 0;
  Future<void> _dressArchitecture(int generation) async {
    final request = ++_finishRequest;
    bool current() => generation == _generation && request == _finishRequest;
    // Stylized finishes use the baked vertex palette directly. Never upload
    // full PBR maps for a mode that won't sample them.
    if (_palette != null && _visualStyle != VrHomeVisualStyle.realistic) return;
    final seen = <HomeLobbyFinish>{};
    for (final architecture in _architecture.toList()) {
      if (!current()) return;
      if (!seen.add(architecture.batch.finish)) continue;
      try {
        await HomeSurfaceTextures.apply(
          finish: architecture.batch.finish,
          pbr: architecture.pbrMaterial,
          baked: architecture.bakedMaterial,
          details: !_bakedArchitecture,
          qualityTier: _textureTier,
          isCurrent: current,
        );
        if (current() &&
            _isNexus &&
            _visualStyle == VrHomeVisualStyle.realistic &&
            !_bakedArchitecture) {
          architecture.pbrMaterial
            ..normalScale = 1
            ..occlusionStrength = .96;
        }
      } catch (error) {
        debugPrint('Home finish ${architecture.batch.finish.name}: $error');
      }
    }
  }

  void _setupEcosystem(Node root) {
    if (ecosystemLayout.portals.isEmpty) return;

    // Share lightweight portal geometries across every room shrine to keep GPU
    // memory tiny while replacing flat wall TV-boards with true 3D gateways.
    final jambGeo = CuboidGeometry(vm.Vector3(0.22, 2.94, 0.28));
    final lintelGeo = CuboidGeometry(vm.Vector3(2.60, 0.24, 0.34));
    final stepGeo = CuboidGeometry(vm.Vector3(2.08, 0.10, 0.72));
    final stripGeo = CuboidGeometry(vm.Vector3(0.045, 2.72, 0.05));
    final membraneGeo = CuboidGeometry(vm.Vector3(2.06, 2.76, 0.08));
    final outerRingGeo = RingGeometry(
      innerRadius: 0.78,
      outerRadius: 0.88,
      segments: 32,
    );
    final innerRingGeo = RingGeometry(
      innerRadius: 0.48,
      outerRadius: 0.56,
      segments: 28,
    );
    final sphereCoreGeo = SphereGeometry(radius: 0.26, segments: 20, rings: 14);
    final crystalCoreGeo = CuboidGeometry(vm.Vector3(0.32, 0.32, 0.32));
    final barCenterGeo = CuboidGeometry(vm.Vector3(0.11, 0.52, 0.11));
    final barSideGeo = CuboidGeometry(vm.Vector3(0.10, 0.34, 0.10));

    for (final portal in ecosystemLayout.portals) {
      final room = portal.room;
      final identity = HomeRoomIdentity.forRoom(room);
      final glowColor = Color(identity.glow);
      final glowR = _linearChannel(glowColor.r);
      final glowG = _linearChannel(glowColor.g);
      final glowB = _linearChannel(glowColor.b);

      final gateway = Node(name: 'ecosystem_${room.id}_portal_gateway')
        ..localTransform = (vm.Matrix4.translationValues(
          portal.terminalX,
          0,
          portal.terminalZ,
        )..rotateY(portal.yaw));
      root.add(gateway);

      final frameMat = _matte(
        Color.lerp(Color(identity.facade), const Color(0xFF1A2232), 0.32)!
            .toARGB32(),
        roughness: 0.34,
        metallic: 0.52,
      );
      final stepMat = _matte(
        Color.lerp(Color(identity.canopy), const Color(0xFF141B29), 0.45)!
            .toARGB32(),
        roughness: 0.24,
        metallic: 0.38,
      );
      final stripMat = _matte(
        identity.glow,
        roughness: 0.20,
        metallic: 0.25,
        emissiveBoost: 0.42,
      );
      final membraneMat = _matte(
        Color.lerp(Color(identity.glow), const Color(0xFF060B16), 0.78)!
            .toARGB32(),
        roughness: 0.08,
        metallic: 0.32,
        emissiveBoost: 0.24,
      );
      final ringMat = _matte(
        identity.glow,
        roughness: 0.18,
        metallic: 0.45,
        emissiveBoost: 0.48,
      );
      final coreMat = _matte(
        Color.lerp(Color(identity.glow), Colors.white, 0.18)!.toARGB32(),
        roughness: 0.16,
        metallic: 0.28,
        emissiveBoost: 0.55,
      );

      Node addPart(
        String suffix,
        Geometry geo,
        PhysicallyBasedMaterial mat,
        vm.Matrix4 transform, {
        bool selectable = false,
      }) {
        final node = Node(
          name: 'ecosystem_${room.id}_$suffix',
          mesh: Mesh(geo, mat),
        )
          ..localTransform = transform
          ..shadowCastingMode = ShadowCastingMode.off
          ..raycastable = selectable;
        gateway.add(node);
        if (selectable) _rooms[node] = room;
        return node;
      }

      // 1. Recessed architectural portal surround (left/right jambs + crown + step)
      for (final side in const [-1.0, 1.0]) {
        addPart(
          'portal_jamb_${side < 0 ? 'l' : 'r'}',
          jambGeo,
          frameMat,
          vm.Matrix4.translationValues(side * 1.16, 1.47, 0.08),
          selectable: true,
        );
        addPart(
          'portal_glow_strip_${side < 0 ? 'l' : 'r'}',
          stripGeo,
          stripMat,
          vm.Matrix4.translationValues(side * 1.03, 1.47, 0.18),
        );
      }
      addPart(
        'portal_lintel',
        lintelGeo,
        frameMat,
        vm.Matrix4.translationValues(0, 3.04, 0.10),
        selectable: true,
      );
      addPart(
        'portal_threshold_step',
        stepGeo,
        stepMat,
        vm.Matrix4.translationValues(0, 0.05, 0.34),
      );

      // 2. Interactive recessed luminous portal membrane (preserves canonical
      // `ecosystem_<id>_terminal` name for gaze/laser/touch selection).
      addPart(
        'terminal',
        membraneGeo,
        membraneMat,
        vm.Matrix4.translationValues(0, 1.48, 0.02),
        selectable: true,
      );

      // 3. Dual counter-rotating vertical portal aperture rings facing `+Z`.
      final outerRing = addPart(
        'portal_ring_outer',
        outerRingGeo,
        ringMat,
        vm.Matrix4.translationValues(0, 1.54, 0.14)..rotateX(math.pi / 2),
      );
      final innerRing = addPart(
        'portal_ring_inner',
        innerRingGeo,
        ringMat,
        vm.Matrix4.translationValues(0, 1.54, 0.21)..rotateX(math.pi / 2),
      );

      // 4. Sculpted floating thematic emblem core (responds as user walks in).
      final coreRoot = Node(name: 'ecosystem_${room.id}_portal_core')
        ..localTransform = vm.Matrix4.translationValues(0, 1.54, 0.30);
      gateway.add(coreRoot);

      void addCoreMesh(String suffix, Geometry geo, vm.Matrix4 transform) {
        final meshNode = Node(
          name: 'ecosystem_${room.id}_core_$suffix',
          mesh: Mesh(geo, coreMat),
        )
          ..localTransform = transform
          ..shadowCastingMode = ShadowCastingMode.off
          ..raycastable = true;
        coreRoot.add(meshNode);
        _rooms[meshNode] = room;
      }

      switch (identity.facadeStyle) {
        case HomeLobbyFacadeStyle.concertStage:
          addCoreMesh('eq_center', barCenterGeo, vm.Matrix4.identity());
          addCoreMesh(
            'eq_left',
            barSideGeo,
            vm.Matrix4.translationValues(-0.18, -0.04, 0),
          );
          addCoreMesh(
            'eq_right',
            barSideGeo,
            vm.Matrix4.translationValues(0.18, -0.04, 0),
          );
        case HomeLobbyFacadeStyle.cinemaMarquee:
        case HomeLobbyFacadeStyle.makerArcade:
          addCoreMesh(
            'diamond',
            crystalCoreGeo,
            vm.Matrix4.identity()
              ..rotateX(math.pi / 4)
              ..rotateZ(math.pi / 4),
          );
        case HomeLobbyFacadeStyle.classicLibrary:
        case HomeLobbyFacadeStyle.meditationSanctuary:
        case HomeLobbyFacadeStyle.communityLounge:
        case HomeLobbyFacadeStyle.studioAtelier:
          addCoreMesh('orb', sphereCoreGeo, vm.Matrix4.identity());
      }

      _roomPortals.add(
        _RoomPortalRig(
          roomId: room.id,
          glowR: glowR,
          glowG: glowG,
          glowB: glowB,
          membraneMaterial: membraneMat,
          ringMaterial: ringMat,
          coreMaterial: coreMat,
          stripMaterial: stripMat,
          outerRing: outerRing,
          innerRing: innerRing,
          coreRoot: coreRoot,
          portalX: portal.terminalX,
          portalZ: portal.terminalZ,
        ),
      );
    }
  }

  /// CPU counterpart of the cached gallery meshes, for bounds and cost checks.
  @visibleForTesting
  static Map<String, VrSculptedArrays> galleryStoneSamples() => {
    for (final stone in _GalleryStone.values)
      stone.name: stone.build(VrSculptedGeometry.beveledBoxArrays),
  };

  void _setupExhibits(Node root) {
    for (final exhibit in exhibits) {
      final group = Node(name: 'exhibit_${exhibit.id}')
        ..localTransform = vm.Matrix4.translationValues(
          exhibit.x,
          0,
          exhibit.z,
        ).multiplied(vm.Matrix4.rotationY(exhibit.yaw));
      root.add(group);
      if (exhibit.retroDisplay != null) {
        final cabinet = Node(name: '${exhibit.id}_cabinet')..shadowStatic = true;
        _HomeArchitectureVariant(
          node: cabinet,
          batch: HomeRetroMuseum.cabinet(exhibit.accent),
          defaultColor: 0xFFFFFFFF,
          pbrMaterial: _matte(0xFFFFFFFF, roughness: .52)..vertexColorWeight = 1,
          bakedMaterial: UnlitMaterial()..vertexColorWeight = 1,
        ).apply(baked: _bakedArchitecture);
        group.add(cabinet);
        _exhibits[cabinet] = exhibit;
        continue;
      }
      final material = _matte(
        exhibit.accent,
        roughness: 0.34,
        metallic: 0.28,
        emissiveBoost: 0.08,
      );
      final pedestalMaterial = _matte(
        Color.lerp(Color(exhibit.accent), const Color(0xFF1A2430), .74)!
            .toARGB32(),
        roughness: 0.42,
        metallic: 0.36,
      );
      final glowMaterial = _matte(
        exhibit.accent,
        roughness: 0.22,
        metallic: 0.18,
        emissiveBoost: 0.24,
      );
      void part(
        String name,
        Geometry geometry,
        double x,
        double y,
        double z, {
        PhysicallyBasedMaterial? overrideMaterial,
        double rotX = 0,
        double rotY = 0,
        double rotZ = 0,
      }) {
        final transform = vm.Matrix4.translationValues(x, y, z);
        if (rotY != 0) transform.rotateY(rotY);
        if (rotX != 0) transform.rotateX(rotX);
        if (rotZ != 0) transform.rotateZ(rotZ);
        final node = Node(
          name: '${exhibit.id}_$name',
          mesh: Mesh(geometry, overrideMaterial ?? material),
        )..localTransform = transform;
        group.add(node);
        _exhibits[node] = exhibit;
      }

      final isNexusMonolith = exhibit.id.startsWith('nexus_');
      if (isNexusMonolith) {
        final plinthStoneMat = _matte(
          0xFFE2DACB,
          roughness: 0.48,
          metallic: 0.08,
        );
        final bronzeFrameMat = _matte(
          0xFFC8A45D,
          roughness: 0.26,
          metallic: 0.78,
        );
        // Grounded stepped architectural plinth + beveled pedestal + twin
        // bronze support columns anchoring the placard cleanly (zero floating).
        part(
          'plinth_step',
          CuboidGeometry(vm.Vector3(1.62, 0.14, 0.62)),
          0,
          0.07,
          0,
          overrideMaterial: plinthStoneMat,
        );
        part(
          'pedestal',
          _GalleryStone.pedestal.mesh,
          0,
          0.56,
          0,
          overrideMaterial: pedestalMaterial,
        );
        part(
          'collar_glow',
          CuboidGeometry(vm.Vector3(0.64, 0.055, 0.52)),
          0,
          1.06,
          0,
          overrideMaterial: glowMaterial,
        );
        for (final side in const [-1.0, 1.0]) {
          part(
            'frame_strut_${side < 0 ? 'l' : 'r'}',
            CylinderGeometry(topRadius: 0.036, bottomRadius: 0.044, height: 1.82),
            side * 0.74,
            1.05,
            0.04,
            overrideMaterial: bronzeFrameMat,
          );
          part(
            'strut_cap_${side < 0 ? 'l' : 'r'}',
            SphereGeometry(radius: 0.055, segments: 12, rings: 8),
            side * 0.74,
            2.32,
            0.04,
            overrideMaterial: glowMaterial,
          );
        }
        part(
          'crest_bar',
          CuboidGeometry(vm.Vector3(1.56, 0.055, 0.10)),
          0,
          2.33,
          0.04,
          overrideMaterial: glowMaterial,
        );
        // Bespoke sculpted 3D floating emblem sculpture inside the totem arch.
        switch (exhibit.id) {
          case 'nexus_youtube_360':
            part(
              'dome_360',
              SphereGeometry(radius: 0.25, segments: 24, rings: 16),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
            );
            part(
              'equator_ring',
              RingGeometry(innerRadius: 0.33, outerRadius: 0.40, segments: 32),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: 0.42,
              rotZ: 0.22,
            );
            part(
              'cinema_lens',
              CylinderGeometry(topRadius: 0.09, bottomRadius: 0.11, height: 0.13),
              0,
              1.46,
              0.22,
              overrideMaterial: pedestalMaterial,
              rotX: math.pi / 2,
            );
          case 'nexus_free_tv':
            part(
              'broadcast_screen',
              CuboidGeometry(vm.Vector3(0.68, 0.38, 0.08)),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
            );
            part(
              'broadcast_bezel',
              CuboidGeometry(vm.Vector3(0.74, 0.44, 0.05)),
              0,
              1.46,
              -0.02,
              overrideMaterial: pedestalMaterial,
            );
            part(
              'signal_ring',
              RingGeometry(innerRadius: 0.36, outerRadius: 0.42, segments: 32),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: math.pi / 2 - 0.35,
            );
          case 'nexus_selma':
            part(
              'sanctuary_crystal',
              CuboidGeometry(vm.Vector3(0.30, 0.30, 0.30)),
              0,
              1.48,
              0,
              overrideMaterial: glowMaterial,
              rotX: math.pi / 4,
              rotZ: math.pi / 4,
            );
            part(
              'sanctuary_halo',
              RingGeometry(innerRadius: 0.34, outerRadius: 0.41, segments: 32),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: 0.32,
            );
          case 'nexus_riviera':
            part(
              'gt_chassis',
              CuboidGeometry(vm.Vector3(0.62, 0.13, 0.32)),
              0,
              1.38,
              0,
              overrideMaterial: material,
            );
            part(
              'gt_cockpit',
              SphereGeometry(radius: 0.15, segments: 18, rings: 12),
              0,
              1.48,
              -0.02,
              overrideMaterial: glowMaterial,
            );
            part(
              'speed_ring',
              RingGeometry(innerRadius: 0.32, outerRadius: 0.40, segments: 32),
              0,
              1.48,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: math.pi / 2,
            );
          case 'nexus_underrun':
            part(
              'cyber_core',
              CuboidGeometry(vm.Vector3(0.28, 0.28, 0.28)),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
              rotX: 0.55,
              rotY: 0.78,
            );
            part(
              'reticle_outer',
              RingGeometry(innerRadius: 0.33, outerRadius: 0.40, segments: 28),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: math.pi / 2 + 0.25,
            );
            part(
              'reticle_inner',
              RingGeometry(innerRadius: 0.23, outerRadius: 0.28, segments: 24),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
              rotX: 0.35,
            );
          case 'nexus_vmudras':
            part(
              'lotus_orb',
              SphereGeometry(radius: 0.22, segments: 22, rings: 14),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
            );
            part(
              'mudra_ring_a',
              RingGeometry(innerRadius: 0.30, outerRadius: 0.36, segments: 32),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: 0.50,
              rotZ: 0.35,
            );
            part(
              'mudra_ring_b',
              RingGeometry(innerRadius: 0.34, outerRadius: 0.40, segments: 32),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
              rotX: -0.45,
              rotZ: -0.35,
            );
          case 'nexus_photos':
            part(
              'stereo_frame_l',
              CuboidGeometry(vm.Vector3(0.34, 0.24, 0.05)),
              -0.15,
              1.46,
              0.04,
              overrideMaterial: glowMaterial,
              rotY: 0.20,
            );
            part(
              'stereo_frame_r',
              CuboidGeometry(vm.Vector3(0.34, 0.24, 0.05)),
              0.15,
              1.46,
              -0.04,
              overrideMaterial: material,
              rotY: -0.20,
            );
            part(
              'aperture_ring',
              RingGeometry(innerRadius: 0.34, outerRadius: 0.41, segments: 32),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: math.pi / 2,
            );
          default:
            part(
              'monolith_orb',
              SphereGeometry(radius: 0.24, segments: 20, rings: 14),
              0,
              1.46,
              0,
              overrideMaterial: glowMaterial,
            );
            part(
              'monolith_ring',
              RingGeometry(innerRadius: 0.32, outerRadius: 0.40, segments: 28),
              0,
              1.46,
              0,
              overrideMaterial: bronzeFrameMat,
              rotX: 0.40,
            );
        }
        part(
          'placard',
          CuboidGeometry(vm.Vector3(1.66, 0.42, 0.08)),
          0,
          2.08,
          0.04,
          overrideMaterial: pedestalMaterial,
        );
        continue;
      }

      switch (exhibit.id) {
        case 'planet':
          part(
            'planet',
            SphereGeometry(radius: 0.47, segments: 24, rings: 16),
            0,
            1.4,
            0,
            overrideMaterial: glowMaterial,
          );
          part(
            'ring',
            RingGeometry(innerRadius: 0.62, outerRadius: 0.78, segments: 32),
            0,
            1.4,
            0,
          );
        case 'ideas':
          for (var i = 0; i < 3; i++) {
            final height = 0.5 + i * 0.3;
            part(
              'column_$i',
              CuboidGeometry(vm.Vector3(0.35, height, 0.4)),
              (i - 1) * 0.48,
              0.78 + height / 2,
              0,
              overrideMaterial: i == 2 ? glowMaterial : material,
            );
          }
        case 'materials':
          for (var i = 0; i < 3; i++) {
            part(
              'gem_$i',
              SphereGeometry(
                radius: 0.28,
                segments: 12 + i * 6,
                rings: 8 + i * 4,
              ),
              (i - 1) * 0.55,
              1.15 + (i == 1 ? 0.3 : 0),
              0,
              overrideMaterial: i == 1 ? glowMaterial : material,
            );
          }
        case 'kiosk_visor':
          part(
            'pedestal',
            _GalleryStone.pedestal.mesh,
            0,
            0.475,
            0,
            overrideMaterial: pedestalMaterial,
          );
          part(
            'visor_shell',
            CuboidGeometry(vm.Vector3(0.46, 0.24, 0.28)),
            0,
            1.38,
            0,
          );
          for (final side in const [-1.0, 1.0]) {
            part(
              'lens_$side',
              SphereGeometry(radius: 0.075, segments: 18, rings: 12),
              side * 0.11,
              1.38,
              0.14,
              overrideMaterial: glowMaterial,
            );
          }
          part(
            'controller_twin',
            CuboidGeometry(vm.Vector3(0.36, 0.04, 0.18)),
            0,
            1.08,
            0.08,
          );
        case 'kiosk_motor':
          part(
            'pedestal',
            _GalleryStone.pedestal.mesh,
            0,
            0.475,
            0,
            overrideMaterial: pedestalMaterial,
          );
          part(
            'wheel_ring',
            RingGeometry(innerRadius: 0.22, outerRadius: 0.32, segments: 28),
            0,
            1.42,
            0,
            overrideMaterial: glowMaterial,
          );
          part(
            'chassis',
            CuboidGeometry(vm.Vector3(0.52, 0.14, 0.28)),
            0,
            1.08,
            0,
          );
        case 'kiosk_arcade':
          part(
            'cabinet_base',
            _GalleryStone.cabinet.mesh,
            0,
            0.575,
            0,
            overrideMaterial: pedestalMaterial,
          );
          part(
            'cabinet_screen',
            CuboidGeometry(vm.Vector3(0.48, 0.38, 0.12)),
            0,
            1.36,
            0.08,
            overrideMaterial: glowMaterial,
          );
          for (final side in const [-1.0, 1.0]) {
            part(
              'gem_$side',
              SphereGeometry(radius: 0.12, segments: 16, rings: 12),
              side * 0.36,
              1.25,
              0,
              overrideMaterial: glowMaterial,
            );
          }
        case 'kiosk_strategy':
          part(
            'table_base',
            _GalleryStone.table.mesh,
            0,
            0.475,
            0,
            overrideMaterial: pedestalMaterial,
          );
          for (var i = 0; i < 3; i++) {
            part(
              'tower_$i',
              CuboidGeometry(vm.Vector3(0.16, 0.32 + i * 0.12, 0.16)),
              (i - 1) * 0.22,
              1.12 + i * 0.06,
              0,
            );
          }
          part(
            'crest_orb',
            SphereGeometry(radius: 0.16, segments: 20, rings: 14),
            0,
            1.56,
            0,
            overrideMaterial: glowMaterial,
          );
        case 'kiosk_worlds':
          part(
            'island_base',
            _GalleryStone.island.mesh,
            0,
            0.475,
            0,
            overrideMaterial: pedestalMaterial,
          );
          part(
            'mountain_peak',
            SphereGeometry(radius: 0.28, segments: 20, rings: 14),
            -0.12,
            1.22,
            0,
          );
          part(
            'beacon_tower',
            CuboidGeometry(vm.Vector3(0.14, 0.48, 0.14)),
            0.18,
            1.28,
            0,
            overrideMaterial: glowMaterial,
          );
        case 'kiosk_labs':
          part(
            'pedestal',
            _GalleryStone.lab.mesh,
            0,
            0.475,
            0,
            overrideMaterial: pedestalMaterial,
          );
          for (final side in const [-1.0, 1.0]) {
            part(
              'probe_sphere_$side',
              SphereGeometry(radius: 0.19, segments: 20, rings: 14),
              side * 0.22,
              1.36,
              0,
              overrideMaterial: glowMaterial,
            );
          }
          part(
            'bridge_bar',
            CuboidGeometry(vm.Vector3(0.48, 0.08, 0.08)),
            0,
            1.36,
            0,
          );
        case 'rotunda_openworld':
        case 'mall_directory':
          for (final side in const [-1.0, 1.0]) {
            part(
              'arch_pillar_$side',
              _GalleryStone.pillar.mesh,
              side * 0.92,
              0.975,
              0,
              overrideMaterial: pedestalMaterial,
            );
          }
          part(
            'arch_lintel',
            _GalleryStone.lintel.mesh,
            0,
            1.98,
            0,
            overrideMaterial: pedestalMaterial,
          );
          part(
            'portal_globe',
            SphereGeometry(radius: 0.42, segments: 24, rings: 16),
            0,
            1.25,
            0,
            overrideMaterial: glowMaterial,
          );
          part(
            'compass_ring',
            RingGeometry(innerRadius: 0.54, outerRadius: 0.68, segments: 32),
            0,
            1.25,
            0,
          );
      }
      part(
        'placard',
        CuboidGeometry(vm.Vector3(2.15, 0.5, 0.08)),
        0,
        2.35,
        0.04,
        overrideMaterial: pedestalMaterial,
      );
    }
  }

  void _setupWallMurals(Node root) {
    if (_wallMurals.isEmpty) return;
    final frameMat = _matte(0xFF142133, roughness: 0.36, metallic: 0.42);
    final bronzeMat = _matte(0xFFC8A45D, roughness: 0.26, metallic: 0.78);
    for (final mural in _wallMurals) {
      final group = Node(name: 'wall_mural_${mural.id}')
        ..localTransform = (vm.Matrix4.translationValues(
          mural.x,
          mural.y,
          mural.z,
        )..rotateY(mural.yaw));
      root.add(group);
      _muralGroups[mural.id] = group;

      final accentMat = _matte(
        mural.accentColor,
        roughness: 0.22,
        metallic: 0.28,
        emissiveBoost: 0.38,
      );

      void addFramePart(
        String suffix,
        Geometry geo,
        PhysicallyBasedMaterial mat,
        double lx,
        double ly,
        double lz,
      ) {
        final node = Node(
          name: 'wall_mural_${mural.id}_$suffix',
          mesh: Mesh(geo, mat),
        )
          ..localTransform = vm.Matrix4.translationValues(lx, ly, lz)
          ..shadowCastingMode = ShadowCastingMode.off;
        group.add(node);
        _murals[node] = mural;
      }

      // Main recessed obsidian-slate architectural backing board (front at z=+0.04).
      addFramePart(
        'backing',
        CuboidGeometry(vm.Vector3(mural.width + 0.20, mural.height + 0.20, 0.12)),
        frameMat,
        0,
        0,
        -0.02,
      );
      // Champagne-bronze top & bottom cornice bars (strictly outside backing).
      for (final side in const [-1.0, 1.0]) {
        addFramePart(
          'bezel_${side < 0 ? 'b' : 't'}',
          CuboidGeometry(vm.Vector3(mural.width + 0.28, 0.06, 0.15)),
          bronzeMat,
          0,
          side * (mural.height * 0.5 + 0.135),
          -0.01,
        );
        // Vertical glowing accent edge strips (strictly outside backing).
        addFramePart(
          'glow_${side < 0 ? 'l' : 'r'}',
          CuboidGeometry(vm.Vector3(0.05, mural.height + 0.16, 0.14)),
          accentMat,
          side * (mural.width * 0.5 + 0.13),
          0,
          -0.01,
        );
      }
      // Optional slender bronze pedestal struts anchoring freestanding murals.
      if (mural.standHeight > 0.05) {
        final strutY = -(mural.height * 0.5 + 0.17 + mural.standHeight * 0.5);
        for (final side in const [-1.0, 1.0]) {
          addFramePart(
            'strut_${side < 0 ? 'l' : 'r'}',
            CylinderGeometry(
              topRadius: 0.042,
              bottomRadius: 0.052,
              height: mural.standHeight,
            ),
            bronzeMat,
            side * (mural.width * 0.36),
            strutY,
            -0.02,
          );
        }
      }
    }
  }

  /// Refreshes the displayed regional headlines/events on mounted wall murals
  /// in-place without rebuilding any surrounding 3D world geometry.
  void updateWallMurals(Iterable<HomeWallMural> nextMurals) {
    _wallMurals = List<HomeWallMural>.unmodifiable(nextMurals);
    final byId = <String, HomeWallMural>{
      for (final m in _wallMurals) m.id: m,
    };
    for (final entry in _murals.entries.toList()) {
      final updated = byId[entry.value.id];
      if (updated != null) {
        _murals[entry.key] = updated;
      }
    }
    final muralGen = ++_muralGeneration;
    if (_environmentRoot == null) return;
    if (_muralGroups.isEmpty && _wallMurals.isNotEmpty) {
      _setupWallMurals(_environmentRoot!);
    }
    unawaited(_refreshWallMuralScreens(_generation, muralGen));
  }

  Future<void> _refreshWallMuralScreens(
    int generation,
    int muralGeneration,
  ) async {
    if (_wallMurals.isEmpty) return;
    try {
      await Scene.initializeStaticResources();
      if (!Scene.isReadyToRender ||
          generation != _generation ||
          muralGeneration != _muralGeneration) {
        return;
      }
      for (final mural in _wallMurals) {
        final group = _muralGroups[mural.id];
        if (group == null) continue;
        final bitmap = await HomeWallMuralRaster.rasterize(mural);
        if (generation != _generation || muralGeneration != _muralGeneration) {
          return;
        }
        final previous = _muralScreenNodes.remove(mural.id);
        if (previous != null) {
          _murals.remove(previous);
          previous.parent?.remove(previous);
        }
        final screen = VrTextLabel.fromBitmap(
          bitmap,
          mural.title,
          center: vm.Vector3.zero(),
          height: math.min(mural.height, mural.width / bitmap.aspect),
          name: 'wall_mural_${mural.id}_screen',
        );
        screen.node
          ..localTransform = (vm.Matrix4.translationValues(0, 0, 0.065)
            ..rotateX(math.pi / 2)
            ..scaleByVector3(vm.Vector3(-1, 1, 1)))
          ..shadowCastingMode = ShadowCastingMode.off;
        group.add(screen.node);
        _muralScreenNodes[mural.id] = screen.node;
        _murals[screen.node] = mural;
      }
    } catch (error) {
      debugPrint('Home wall murals unavailable: $error');
    }
  }

  Future<void> _setupLabels(Scene scene, Node root, int generation) async {
    try {
      await Scene.initializeStaticResources();
      if (!Scene.isReadyToRender || generation != _generation) return;
      if (_lighting == null) _installThemeSkyEnvironment(scene);
      _crowd?.mountGpu(root);
      _interactiveProps?.mountGpu(root);
      for (final exhibit in exhibits) {
        if (exhibit.retroDisplay case final display?) {
          final group = root.getChildByName('exhibit_${exhibit.id}')!;
          for (final face in RetroMuseumFace.values) {
            try {
              final bitmap = await face.rasterize(display);
              if (generation != _generation) return;
              final marquee = face == RetroMuseumFace.marquee;
              final label = VrTextLabel.fromBitmap(
                bitmap,
                marquee ? display.caption : display.action,
                center: vm.Vector3(0, face.y, face.z),
                height: face.height,
                name: marquee ? '${exhibit.id}_label' : '${exhibit.id}_screen',
              );
              label.node.shadowCastingMode = ShadowCastingMode.off;
              group.add(label.node);
              _exhibits[label.node] = exhibit;
            } catch (error) {
              // A failed upload must not suppress signs for the rest of Home.
              if (generation != _generation) return;
              debugPrint('Home ${exhibit.id} ${face.name} unavailable: $error');
            }
          }
          continue;
        }
        final isNexusMonolith = exhibit.id.startsWith('nexus_');
        final actionHint = exhibit.id == 'mall_directory'
            ? 'A · Cambiar de Plaza Famosa'
            : 'A · Abrir experiencia';
        final label = await VrTextLabel.create(
          '${exhibit.title}\n$actionHint',
          center: vm.Vector3.zero(),
          height: isNexusMonolith ? 0.24 : 0.28,
          maxLines: 2,
          maxWidthPx: 1100,
          name: '${exhibit.id}_label',
        );
        if (generation != _generation) return;
        label.node.localTransform =
            vm.Matrix4.translationValues(
                exhibit.x,
                isNexusMonolith ? 2.08 : 2.35,
                exhibit.z,
              )
              ..rotateY(exhibit.yaw)
              ..translateByVector3(vm.Vector3(0, 0, 0.09))
              ..rotateX(math.pi / 2)
              ..scaleByVector3(vm.Vector3(-1, 1, 1));
        label.node.shadowCastingMode = ShadowCastingMode.off;
        root.add(label.node);
        _exhibits[label.node] = exhibit;
      }
      final isNexusRotunda = ecosystemLayout.rooms.any(
        (r) => r.id == 'nexus_rotunda',
      );
      for (final portal in ecosystemLayout.portals) {
        final identity = HomeRoomIdentity.forRoom(portal.room);
        final isForLease = portal.room.isForLease;
        final doorSubtitle =
            portal.room.doorBadge ??
            (isForLease
                ? '★ EN RENTA · TU DOMINIO .COM EN VR'
                : identity.category);
        // Exterior architectural doorway marquee only — interior rooms use
        // sculpted animated 3D portal gateways + progressive immersion instead
        // of flat wall TV-screen text blocks.
        final doorSign = await _createRoomSign(
          '${portal.room.title}\n$doorSubtitle',
          height: .54,
          maxWorldWidth: 3.24,
          maxLines: 2,
          maxWidthPx: 1700,
          name: 'ecosystem_${portal.room.id}_sign',
          forLeaseStyle: isForLease,
        );
        if (generation != _generation) return;
        doorSign.node
          ..localTransform =
              (vm.Matrix4.translationValues(
                  portal.signX,
                  isNexusRotunda ? 3.94 : 3.68,
                  portal.signZ,
                )
                ..rotateY(portal.yaw)
                ..translateByVector3(vm.Vector3(0, 0, .16))
                ..rotateX(math.pi / 2)
                ..scaleByVector3(vm.Vector3(-1, 1, 1)))
          ..raycastable = false
          ..shadowCastingMode = ShadowCastingMode.off;
        root.add(doorSign.node);

        // For-lease storefronts also mount a crisp commercial vitrine sign right
        // beside the exterior doorway so passersby recognize rentable spaces.
        if (isForLease) {
          final codeLabel = portal.room.boothCode != null
              ? ' · ${portal.room.boothCode}'
              : '';
          final windowSign = await _createRoomSign(
            '★ EN RENTA$codeLabel ★\nTU DOMINIO .COM EN VR',
            height: .56,
            maxWorldWidth: 1.44,
            maxLines: 2,
            maxWidthPx: 1100,
            name: 'ecosystem_${portal.room.id}_window_lease_sign',
            forLeaseStyle: true,
          );
          if (generation != _generation) return;
          final offset = portal.displayOffset;
          final wx = portal.isNorthSouth
              ? portal.signX + offset
              : portal.signX;
          final wz = portal.isNorthSouth
              ? portal.signZ
              : portal.signZ + offset;
          windowSign.node
            ..localTransform =
                (vm.Matrix4.translationValues(wx, 1.56, wz)
                  ..rotateY(portal.yaw)
                  ..translateByVector3(vm.Vector3(0, 0, .28))
                  ..rotateX(math.pi / 2)
                  ..scaleByVector3(vm.Vector3(-1, 1, 1)))
            ..shadowCastingMode = ShadowCastingMode.off;
          root.add(windowSign.node);
          _rooms[windowSign.node] = portal.room;
        }
      }
      if (includeLobbyBackdrop) {
        if (ecosystemLayout.portals.isNotEmpty) {
          final sign = await _createRoomSign(
            plazaBannerText ?? 'PLAZA VRLIZATE\nExplora sus espacios',
            height: .44,
            maxWorldWidth: 2.6,
            maxLines: 2,
            maxWidthPx: 1300,
            name: 'ecosystem_wing_sign',
          );
          if (generation != _generation) return;
          sign.node.localTransform = vm.Matrix4.translationValues(0, 3.82, 12.34)
            ..rotateY(math.pi)
            ..rotateX(math.pi / 2)
            ..scaleByVector3(vm.Vector3(-1, 1, 1));
          sign.node.raycastable = false;
          root.add(sign.node);
        }
        final instructions = await VrTextLabel.create(
          ecosystemLayout.portals.isEmpty
              ? 'Explora las salas · Stick izquierdo: caminar · Derecho: mirar · A: elegir'
              : 'Plaza: detrás de la galería · Stick izquierdo: caminar · A: elegir',
          center: vm.Vector3(0, 3.25, -5.0),
          height: 0.12,
          maxWidthPx: 2200,
          name: 'home_walk_instructions',
        );
        instructions.node.shadowCastingMode = ShadowCastingMode.off;
        if (generation == _generation) root.add(instructions.node);
      } else if (plazaBannerText != null) {
        final isNexus = ecosystemLayout.rooms.any(
          (r) => r.id == 'nexus_rotunda',
        );
        final sign = await _createRoomSign(
          plazaBannerText!,
          height: isNexus ? .66 : .72,
          maxWorldWidth: isNexus ? 5.2 : 5.8,
          maxLines: 2,
          maxWidthPx: 2000,
          name: 'ecosystem_wing_sign',
        );
        if (generation != _generation) return;
        sign.node.localTransform = vm.Matrix4.translationValues(
          0,
          isNexus ? 5.48 : 5.55,
          isNexus ? -20.88 : -17.35,
        )
          ..rotateX(math.pi / 2)
          ..scaleByVector3(vm.Vector3(-1, 1, 1));
        sign.node.raycastable = false;
        root.add(sign.node);
        if (isNexus) {
          final hint = await VrTextLabel.create(
            'Recorre la plaza libremente · Apunta a un mural o portal · Y: Menú',
            center: vm.Vector3(0, 4.72, -20.85),
            height: 0.16,
            maxWidthPx: 2200,
            name: 'home_walk_instructions',
          );
          hint.node.shadowCastingMode = ShadowCastingMode.off;
          if (generation == _generation) root.add(hint.node);
        }
      }
    } catch (error) {
      // Geometry remains usable if optional labels cannot allocate GPU text.
      debugPrint('Home room labels unavailable: $error');
    }
  }

  /// High-contrast amber-gold & obsidian commercial sign palette for rentable
  /// `"EN RENTA"` VR domain storefronts so visitors recognize them immediately.
  static const Color forLeaseSignBackground = Color(0xFF0E1726);
  static const Color forLeaseSignForeground = Color(0xFFFEF3C7);
  static const Color forLeaseSignBorder = Color(0xFFF59E0B);

  /// The backing is composited into the existing text texture. No extra mesh,
  /// light-sensitive material or invisible picking surface is introduced.
  /// This CPU raster stage can be tested without a Flutter GPU context.
  @visibleForTesting
  static Future<VrTextBitmap> rasterizeRoomSign(
    String text, {
    int maxLines = 2,
    double maxWidthPx = 1700,
    bool forLeaseStyle = false,
  }) async {
    final fg = forLeaseStyle ? forLeaseSignForeground : roomSignForeground;
    final bg = forLeaseStyle ? forLeaseSignBackground : roomSignBackground;
    final bitmap = await VrTextRaster.rasterize(
      text,
      color: fg,
      fontWeight: FontWeight.w800,
      fontSize: 96,
      paddingPx: 24,
      maxLines: maxLines,
      maxWidthPx: maxWidthPx,
    );
    final pixels = Uint8List.fromList(bitmap.pixels);
    final argb = bg.toARGB32();
    final background = [(argb >> 16) & 255, (argb >> 8) & 255, argb & 255];
    final borderArgb = forLeaseSignBorder.toARGB32();
    final border = [
      (borderArgb >> 16) & 255,
      (borderArgb >> 8) & 255,
      borderArgb & 255,
    ];
    final width = bitmap.width;
    final height = bitmap.height;
    const stripeThickness = 10;
    for (var y = 0; y < height; y++) {
      final isBorderRow =
          forLeaseStyle && (y < stripeThickness || y >= height - stripeThickness);
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        final isBorderCol =
            forLeaseStyle && (x < stripeThickness || x >= width - stripeThickness);
        if (isBorderRow || isBorderCol) {
          pixels[i] = border[0];
          pixels[i + 1] = border[1];
          pixels[i + 2] = border[2];
          pixels[i + 3] = 255;
          continue;
        }
        final alpha = pixels[i + 3];
        for (var channel = 0; channel < 3; channel++) {
          pixels[i + channel] =
              (pixels[i + channel] * alpha +
                  background[channel] * (255 - alpha) +
                  127) ~/
              255;
        }
        pixels[i + 3] = 255;
      }
    }
    return VrTextBitmap(pixels, width, height);
  }

  Future<VrTextLabel> _createRoomSign(
    String text, {
    required double height,
    required double maxWorldWidth,
    required String name,
    int maxLines = 2,
    double maxWidthPx = 1700,
    bool forLeaseStyle = false,
  }) async {
    final bitmap = await rasterizeRoomSign(
      text,
      maxLines: maxLines,
      maxWidthPx: maxWidthPx,
      forLeaseStyle: forLeaseStyle,
    );
    final label = VrTextLabel.fromBitmap(
      bitmap,
      text,
      center: vm.Vector3.zero(),
      height: math.min(height, maxWorldWidth / bitmap.aspect),
      name: name,
    );
    label.node.shadowCastingMode = ShadowCastingMode.off;
    return label;
  }

  void dispose() {
    _generation++;
    for (final showcase in _showcases) {
      showcase.dispose();
    }
    _showcases.clear();
    _environmentRoot?.parent?.remove(_environmentRoot!);
    _environmentRoot = null;
    _ambientMotesNode = null;
    _scene = null;
    _sunNode = null;
    _sunLight = null;
    _exhibits.clear();
    _murals.clear();
    _muralGroups.clear();
    _muralScreenNodes.clear();
    _muralGeneration++;
    _rooms.clear();
    _roomPortals.clear();
    _immersionFogDirty = false;
    _lastImmersionRoomId = null;
    _lastImmersionStrength = -1.0;
    _occluders.clear();
    _ambientMotesNode = null;
    _architecture.clear();
    _elevationVariant = null;
    _crowd?.dispose();
    _crowd = null;
    _interactiveProps?.dispose();
    _interactiveProps = null;
    _lastPropTickTime = null;
    _waterController.clear();
    _lastWaterTickTime = null;
  }

  void _installThemeSkyEnvironment(Scene scene) {
    final isDark = _isDarkAtmosphere;
    final isMidnight = theme.id == 'midnight';
    if (isDark) {
      final fogHorizon = isMidnight
          ? vm.Vector3(0.08, 0.08, 0.19)
          : vm.Vector3(0.04, 0.13, 0.20);
      _baseFogColor = fogHorizon.clone();
      _baseFogDensity = isMidnight ? 0.0040 : 0.0034;
      _immersionFogDirty = false;
      VrAtmosphericFogProfile(
        enabled: true,
        color: fogHorizon,
        density: _baseFogDensity,
        maxOpacity: 0.44,
        heightFalloff: 0.045,
        cutoffDistance: 220.0,
        skyColorInfluence: 0.20,
        sunInScatter: 0.06,
      ).applyTo(scene);
      unawaited(_applyStellarSky(scene, _generation));
      return;
    }
    final zenith = Color.lerp(
      const Color(0xFF4F82B8),
      theme.secondary,
      .38,
    )!;
    final horizon = Color.lerp(
      const Color(0xFFD8E8F4),
      theme.foreground,
      .28,
    )!;
    final ground = Color.lerp(
      theme.surface,
      const Color(0xFF6B655D),
      .35,
    )!;
    final sky = GradientSkySource(
      zenithColor: vm.Vector3(
        _linearChannel(zenith.r),
        _linearChannel(zenith.g),
        _linearChannel(zenith.b),
      ),
      horizonColor: vm.Vector3(
        _linearChannel(horizon.r),
        _linearChannel(horizon.g),
        _linearChannel(horizon.b),
      ),
      groundColor: vm.Vector3(
        _linearChannel(ground.r),
        _linearChannel(ground.g),
        _linearChannel(ground.b),
      ),
      sunDirection: vm.Vector3(0.3, 0.8, -0.55)..normalize(),
      sunColor: vm.Vector3(1.55, 1.46, 1.28),
      sunSharpness: 320,
    );
    scene
      ..skybox = Skybox(sky)
      ..skyEnvironment = SkyEnvironment(
        sky,
        faceResolution: 64,
        equirectWidth: 256,
      )
      ..environmentIntensity = 0.82;
    _baseFogColor = sky.horizonColor.clone();
    _baseFogDensity = 0.0030;
    _immersionFogDirty = false;
    VrAtmosphericFogProfile(
      enabled: true,
      color: sky.horizonColor,
      density: _baseFogDensity,
      maxOpacity: 0.42,
      heightFalloff: 0.045,
      cutoffDistance: 220.0,
      skyColorInfluence: 0.24,
      sunInScatter: 0.16,
    ).applyTo(scene);
  }

  PhysicallyBasedMaterial _matte(
    int argb, {
    required double roughness,
    double metallic = 0,
    double emissiveBoost = 0,
  }) {
    final color = Color(argb);
    final r = _linearChannel(color.r);
    final g = _linearChannel(color.g);
    final b = _linearChannel(color.b);
    return PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(r, g, b, 1)
      ..roughnessFactor = roughness
      ..metallicFactor = metallic
      ..emissiveFactor = vm.Vector4(
        r * emissiveBoost,
        g * emissiveBoost,
        b * emissiveBoost,
        1,
      )
      ..vertexColorWeight = 0;
  }

  // PBR factors are linear; Color channels encode the authored sRGB palette.
  double _linearChannel(double value) => value <= 0.04045
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();

  void _setupPanorama(Node root) {
    // One opaque, static mesh: muted ground, bright horizon, blue-gray sky.
    // It is far behind the window and leaves the entire UI volume clear.
    final rows = <(double, Color)>[
      (-12, theme.surface),
      (0.2, theme.muted),
      (1.8, theme.foreground),
      (13, theme.secondary),
    ];
    final positions = Float32List(rows.length * 6);
    final colors = Float32List(rows.length * 8);
    final indices = <int>[];
    for (var i = 0; i < rows.length; i++) {
      final (y, color) = rows[i];
      final r = _linearChannel(color.r);
      final g = _linearChannel(color.g);
      final b = _linearChannel(color.b);
      positions.setAll(i * 6, [-40, y, -24, 40, y, -24]);
      colors.setAll(i * 8, [r, g, b, 1, r, g, b, 1]);
      if (i == rows.length - 1) continue;
      final vertex = i * 2;
      indices.addAll([
        vertex,
        vertex + 1,
        vertex + 3,
        vertex,
        vertex + 3,
        vertex + 2,
      ]);
    }
    root.add(
      Node(
        name: 'lobby_distant_panorama',
        mesh: Mesh(
          MeshGeometry.fromArrays(
            positions: positions,
            colors: colors,
            indices: indices,
          ),
          UnlitMaterial()
            // Visible from the room despite the renderer's view-basis winding.
            ..doubleSided = true
            ..baseColorFactor = vm.Vector4(1, 1, 1, 1)
            ..vertexColorWeight = 1,
        ),
      )..shadowCastingMode = ShadowCastingMode.off,
    );
  }

  void _setupWaypoints(Node root) {
    final color = theme.accent;
    for (final def in ecosystemLayout.waypoints) {
      final material = _matte(color.toARGB32(), roughness: 0.9);
      final node =
          Node(
              name: 'waypoint_${def.id}',
              mesh: Mesh(
                CuboidGeometry(vm.Vector3(0.38, 0.014, 0.38)),
                material,
              ),
            )
            ..localTransform = vm.Matrix4.translation(
              vm.Vector3(def.x, 0.018, def.z),
            );
      root.add(node);
      waypoints.add(
        FloorWaypoint(
          id: def.id,
          name: def.name,
          position: vm.Vector3(def.x, 0, def.z),
          color: color,
          node: node,
          material: material,
        ),
      );
    }
  }

  /// Selection feedback and proximity for the bounded animation pilot.
  void tick(
    double time, {
    FloorWaypoint? hoveredWaypoint,
    PortalPedestal? hoveredPedestal,
    vm.Vector3? eyePosition,
    vm.Vector3? viewerForward,
    void Function(vm.Vector3 visitorPosition)? onVisitorGreeted,
    bool hideBarkBubble = false,
    bool canTalkToVisitors = false,
    String? activeTalkingNpcId,
    String? activeTalkingNpcText,
    bool activeNpcSpeakingTts = false,
    bool activeNpcBusy = false,
    HomeRoomPortalImmersionSnapshot? activeImmersion,
  }) {
    if (time.isFinite) {
      final prev = _lastWaterTickTime;
      _lastWaterTickTime = time;
      if (prev != null && time > prev) {
        _waterController.update(time - prev);
      }
      final prevProp = _lastPropTickTime;
      _lastPropTickTime = time;
      final propDt = (prevProp != null && time > prevProp)
          ? (time - prevProp).clamp(0.0, 0.1)
          : (1.0 / 60.0);
      _interactiveProps?.tick(propDt, time);
      _animateRoomPortals(
        time,
        eyePosition: eyePosition,
        activeImmersion: activeImmersion,
      );
    }
    _applyImmersionAtmosphere(activeImmersion);
    if (eyePosition != null) observe(eyePosition);
    _crowd?.tick(
      time,
      eyePosition: eyePosition,
      viewerForward: viewerForward,
      onVisitorGreeted: onVisitorGreeted,
      hideBarkBubble: hideBarkBubble,
      canTalkToVisitors: canTalkToVisitors,
      activeTalkingNpcId: activeTalkingNpcId,
      activeTalkingNpcText: activeTalkingNpcText,
      activeNpcSpeakingTts: activeNpcSpeakingTts,
      activeNpcBusy: activeNpcBusy,
    );
    if (identical(_hoveredWaypoint, hoveredWaypoint)) return;
    _hoveredWaypoint?.material.emissiveFactor.setValues(0, 0, 0, 1);
    _hoveredWaypoint = hoveredWaypoint;
    hoveredWaypoint?.material.emissiveFactor.setValues(0.06, 0.09, 0.1, 1);
  }

  void _animateRoomPortals(
    double time, {
    vm.Vector3? eyePosition,
    HomeRoomPortalImmersionSnapshot? activeImmersion,
  }) {
    if (_roomPortals.isEmpty) return;
    final activeId = activeImmersion?.portal.room.id;
    for (final rig in _roomPortals) {
      final isActive = activeId != null && rig.roomId == activeId;
      if (!isActive && eyePosition != null) {
        final dx = rig.portalX - eyePosition.x;
        final dz = rig.portalZ - eyePosition.z;
        if (dx * dx + dz * dz > 26.0 * 26.0) continue;
      }
      final depth = isActive ? activeImmersion!.depth : 0.0;
      final aura = isActive ? activeImmersion!.auraIntensity : 0.0;
      final spinSpeed = isActive ? activeImmersion!.ringSpinMultiplier : 1.0;
      final scale = isActive ? activeImmersion!.portalScale : 1.0;
      final pulse = 0.5 + 0.5 * math.sin(time * (1.8 + depth * 3.0));

      rig.outerRing.localTransform =
          vm.Matrix4.translationValues(0, 1.54, 0.14 + depth * 0.05)
            ..rotateX(math.pi / 2)
            ..rotateY(time * 0.35 * spinSpeed)
            ..scaleByDouble(scale, scale, scale, 1.0);
      rig.outerRing.markTransformDirty();

      final innerScale = scale * (0.98 + pulse * 0.04);
      rig.innerRing.localTransform =
          vm.Matrix4.translationValues(0, 1.54, 0.21 + depth * 0.08)
            ..rotateX(math.pi / 2)
            ..rotateY(-time * 0.58 * spinSpeed)
            ..scaleByDouble(innerScale, innerScale, innerScale, 1.0);
      rig.innerRing.markTransformDirty();

      final bobY = 1.54 + math.sin(time * (1.6 + depth * 2.0)) * 0.07;
      final coreScale = 1.0 + depth * 0.22 + pulse * 0.04;
      rig.coreRoot.localTransform =
          vm.Matrix4.translationValues(0, bobY, 0.30 + depth * 0.10)
            ..rotateY(time * (0.65 + depth * 1.9))
            ..rotateX(math.sin(time * 0.9) * 0.14)
            ..scaleByDouble(coreScale, coreScale, coreScale, 1.0);
      rig.coreRoot.markTransformDirty();

      final membraneBoost = 0.22 + aura * 0.85 + pulse * 0.08;
      final ringBoost = 0.45 + aura * 0.95 + pulse * 0.14;
      final coreBoost = 0.55 + aura * 1.10 + pulse * 0.16;
      final stripBoost = 0.38 + aura * 0.80;

      rig.membraneMaterial.emissiveFactor.setValues(
        rig.glowR * membraneBoost,
        rig.glowG * membraneBoost,
        rig.glowB * membraneBoost,
        1,
      );
      rig.ringMaterial.emissiveFactor.setValues(
        rig.glowR * ringBoost,
        rig.glowG * ringBoost,
        rig.glowB * ringBoost,
        1,
      );
      rig.coreMaterial.emissiveFactor.setValues(
        rig.glowR * coreBoost,
        rig.glowG * coreBoost,
        rig.glowB * coreBoost,
        1,
      );
      rig.stripMaterial.emissiveFactor.setValues(
        rig.glowR * stripBoost,
        rig.glowG * stripBoost,
        rig.glowB * stripBoost,
        1,
      );
    }
  }

  void _applyImmersionAtmosphere(
    HomeRoomPortalImmersionSnapshot? activeImmersion,
  ) {
    final scene = _scene;
    final baseColor = _baseFogColor;
    if (scene == null || baseColor == null) return;

    final strength = activeImmersion?.fogBlendStrength ?? 0.0;
    final roomId = activeImmersion?.portal.room.id;
    if (strength <= 0.01) {
      if (!_immersionFogDirty) return;
      _immersionFogDirty = false;
      _lastImmersionRoomId = null;
      _lastImmersionStrength = 0.0;
      final isMidnight = theme.id == 'midnight';
      VrAtmosphericFogProfile(
        enabled: true,
        color: baseColor,
        density: _baseFogDensity,
        maxOpacity: 0.42,
        heightFalloff: 0.045,
        cutoffDistance: 220.0,
        skyColorInfluence: 0.24,
        sunInScatter: isMidnight ? 0.08 : 0.16,
      ).applyTo(scene);
      return;
    }

    if (roomId == _lastImmersionRoomId &&
        (strength - _lastImmersionStrength).abs() < 0.03) {
      return;
    }
    _immersionFogDirty = true;
    _lastImmersionRoomId = roomId;
    _lastImmersionStrength = strength;

    final accent = activeImmersion!.accentColor;
    final ar = _linearChannel(accent.r);
    final ag = _linearChannel(accent.g);
    final ab = _linearChannel(accent.b);
    final tintMix = (strength * 0.58).clamp(0.0, 0.58);
    final fogColor = vm.Vector3(
      baseColor.x + (ar - baseColor.x) * tintMix,
      baseColor.y + (ag - baseColor.y) * tintMix,
      baseColor.z + (ab - baseColor.z) * tintMix,
    );
    VrAtmosphericFogProfile(
      enabled: true,
      color: fogColor,
      density: _baseFogDensity + strength * 0.012,
      maxOpacity: 0.42 + strength * 0.24,
      heightFalloff: 0.045,
      cutoffDistance: 220.0 - strength * 120.0,
      skyColorInfluence: 0.24 * (1.0 - strength * 0.5),
      sunInScatter: 0.12 + strength * 0.10,
    ).applyTo(scene);
  }

  /// Alias for consumers that use update rather than Home's existing tick.
  void update(
    double time, {
    FloorWaypoint? hoveredWaypoint,
    PortalPedestal? hoveredPedestal,
    vm.Vector3? eyePosition,
  }) => tick(
    time,
    hoveredWaypoint: hoveredWaypoint,
    hoveredPedestal: hoveredPedestal,
    eyePosition: eyePosition,
  );
}

// Shared by the six gallery kiosks, the Puerto Neom arch and mall directory.
// Keep the original picking bounds and material slots. One chamfer per edge
// catches grazing light without adding a trim mesh or another draw per eye.
enum _GalleryStone {
  pedestal(0.55, 0.95, 0.45, .062, .032),
  cabinet(0.56, 1.15, 0.46, .062, .032),
  table(0.62, 0.95, 0.52, .066, .035),
  island(0.68, 0.95, 0.52, .072, .038),
  lab(0.58, 0.95, 0.46, .062, .032),
  pillar(0.28, 1.95, 0.28, .044, .024),
  lintel(2.15, 0.26, 0.32, .075, .032);

  const _GalleryStone(this.width, this.height, this.depth, this.radius, this.bevel);

  final double width, height, depth, radius, bevel;

  MeshGeometry get mesh => build(VrSculptedGeometry.beveledBox);

  T build<T>(
    T Function(
      vm.Vector3, {
      required double cornerRadius,
      required double bevelZ,
      required int cornerSegments,
      required int bevelSegments,
    }) create,
  ) => create(
    vm.Vector3(width, height, depth),
    cornerRadius: radius,
    bevelZ: bevel,
    cornerSegments: 1,
    bevelSegments: 1,
  );
}

// sRGB colors become linear vertex colors in HomeArchitectureBatch. Keep
// the deck and the four walking lanes distinct even without texture maps.
typedef _NexusPalette = ({
  int deck,
  int path,
  int pillar,
  int trim,
  int wood,
  double? roughness,
  double? metallic,
});

const _nexusPalettes = <VrHomeVisualStyle, _NexusPalette>{
  VrHomeVisualStyle.realistic: (
    deck: 0xFFC7B49B,
    path: 0xFF4E555C,
    pillar: 0xFFE1D4BF,
    trim: 0xFFAD7D45,
    wood: 0xFF865638,
    roughness: null,
    metallic: null,
  ),
  VrHomeVisualStyle.cartoon: (
    deck: 0xFFFFD885,
    path: 0xFF276593,
    pillar: 0xFFFFF0CD,
    trim: 0xFFF66449,
    wood: 0xFF355779,
    roughness: .89,
    metallic: .02,
  ),
  VrHomeVisualStyle.blocks: (
    deck: 0xFFA7B987,
    path: 0xFF6A4C43,
    pillar: 0xFFCFB589,
    trim: 0xFFD89033,
    wood: 0xFF754328,
    roughness: .97,
    metallic: 0.0,
  ),
  VrHomeVisualStyle.playful: (
    deck: 0xFFACEDD8,
    path: 0xFF7253B7,
    pillar: 0xFFFFD6DE,
    trim: 0xFFFFB348,
    wood: 0xFF3BB8C3,
    roughness: .39,
    metallic: .08,
  ),
  VrHomeVisualStyle.neon: (
    deck: 0xFF1C2446,
    path: 0xFF5E448E,
    pillar: 0xFF43547F,
    trim: 0xFF34E5F1,
    wood: 0xFF883FA6,
    roughness: .36,
    metallic: .42,
  ),
};

/// Keeps one node/picking identity while switching quality. Each GPU variant
/// uploads at most once per world build, and only if that quality is requested.
class _HomeArchitectureVariant {
  _HomeArchitectureVariant({
    required this.node,
    required this.batch,
    required this.defaultColor,
    required this.pbrMaterial,
    required this.bakedMaterial,
  });

  final Node node;
  final HomeArchitectureBatch batch;
  final int defaultColor;
  final PhysicallyBasedMaterial pbrMaterial;
  final UnlitMaterial bakedMaterial;
  Mesh? _pbrMesh, _bakedMesh;

  void apply({required bool baked}) {
    // Assign through Node.mesh so Scene refreshes cached render items and
    // bounds. Directly changing a MeshPrimitive would leave cached materials.
    node.mesh = baked
        ? (_bakedMesh ??= _createMesh(baked: true))
        : (_pbrMesh ??= _createMesh(baked: false));
  }

  Mesh _createMesh({required bool baked}) {
    final data = batch.build(
      defaultColor: defaultColor,
      bakedVertexShading: baked,
      architecturalContactAo: true,
    );
    return Mesh(
      MeshGeometry.fromArrays(
        positions: data.positions,
        normals: data.normals,
        texCoords: data.textureCoordinates,
        tangents: data.tangents,
        colors: data.colors,
        indices: data.indices,
      ),
      baked ? bakedMaterial : pbrMaterial,
    );
  }
}

class _HomeElevationVariant {
  _HomeElevationVariant({
    required this.node,
    required this.elevations,
    required this.color,
    required this.pbrMaterial,
    required this.bakedMaterial,
  });

  final Node node;
  final List<HomeWalkableElevation> elevations;
  final int color;
  final PhysicallyBasedMaterial pbrMaterial;
  final UnlitMaterial bakedMaterial;
  Mesh? _pbrMesh, _bakedMesh;

  void apply({required bool baked}) {
    final mesh = baked
        ? (_bakedMesh ??= _createMesh(baked: true))
        : (_pbrMesh ??= _createMesh(baked: false));
    if (mesh != null) {
      node.mesh = mesh;
    }
  }

  Mesh? _createMesh({required bool baked}) {
    final data = HomeArchitectureBatch.buildElevationSurfaces(
      elevations: elevations,
      color: color,
      bakedVertexShading: baked,
      architecturalContactAo: true,
    );
    if (data == null) return null;
    return Mesh(
      MeshGeometry.fromArrays(
        positions: data.positions,
        normals: data.normals,
        texCoords: data.textureCoordinates,
        tangents: data.tangents,
        colors: data.colors,
        indices: data.indices,
      ),
      baked ? bakedMaterial : pbrMaterial,
    );
  }
}

final class _RoomPointLightSpec {
  const _RoomPointLightSpec({
    required this.x,
    required this.y,
    required this.z,
    required this.r,
    required this.g,
    required this.b,
    required this.intensity,
    required this.range,
  });

  final double x;
  final double y;
  final double z;
  final double r;
  final double g;
  final double b;
  final double intensity;
  final double range;
}

final class _PooledPointLight {
  const _PooledPointLight({required this.node, required this.light});

  final Node node;
  final PointLight light;
}

final class _RoomPortalRig {
  const _RoomPortalRig({
    required this.roomId,
    required this.glowR,
    required this.glowG,
    required this.glowB,
    required this.membraneMaterial,
    required this.ringMaterial,
    required this.coreMaterial,
    required this.stripMaterial,
    required this.outerRing,
    required this.innerRing,
    required this.coreRoot,
    required this.portalX,
    required this.portalZ,
  });

  final String roomId;
  final double glowR;
  final double glowG;
  final double glowB;
  final PhysicallyBasedMaterial membraneMaterial;
  final PhysicallyBasedMaterial ringMaterial;
  final PhysicallyBasedMaterial coreMaterial;
  final PhysicallyBasedMaterial stripMaterial;
  final Node outerRing;
  final Node innerRing;
  final Node coreRoot;
  final double portalX;
  final double portalZ;
}
