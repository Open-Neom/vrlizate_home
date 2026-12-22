import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' hide LatheGeometry;
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_scene/vrlizate_scene.dart' show LatheGeometry;

/// Category of tangible 3D object placed around the VRlizate plaza that users
/// can grab, lift, reposition, or spin via hand Pinch.
enum HomePlazaPropKind {
  terracottaPlanter,
  jadePlanter,
  zenBonsai,
  artisanVase,
  luminousOrb,
  spatialCube,
}

/// Interactive grabbable 3D prop inside Virtual Home's arrival plaza.
final class HomePlazaPropItem {
  HomePlazaPropItem({
    required this.id,
    required this.displayName,
    required this.kind,
    required vm.Vector3 homePosition,
    required this.pickRadiusMeters,
    required this.pickCenterOffsetY,
    required this.floating,
  }) : _homePosition = homePosition.clone(),
       _position = homePosition.clone(),
       root = Node(name: 'plaza_prop_$id') {
    root.localTransform = vm.Matrix4.translationValues(
      _position.x,
      _position.y,
      _position.z,
    );
  }

  final String id;
  final String displayName;
  final HomePlazaPropKind kind;
  final double pickRadiusMeters;
  final double pickCenterOffsetY;
  final bool floating;
  final Node root;

  final vm.Vector3 _homePosition;
  final vm.Vector3 _position;
  final List<PhysicallyBasedMaterial> _accentMaterials = [];
  final List<vm.Vector4> _baseEmissives = [];

  bool _grabbed = false;
  double _yaw = 0.0;
  double _spinVelocity = 0.0;
  double _settleTargetY = 0.0;
  bool _settling = false;
  double _verticalVel = 0.0;
  double _phase = 0.0;
  double _accentBoost = 0.0;

  bool get isGrabbed => _grabbed;
  vm.Vector3 get position => _position.clone();
  vm.Vector3 get homePosition => _homePosition.clone();

  vm.Vector3 get pickCenterWorld =>
      vm.Vector3(_position.x, _position.y + pickCenterOffsetY, _position.z);

  void registerAccentMaterial(PhysicallyBasedMaterial mat) {
    _accentMaterials.add(mat);
    _baseEmissives.add(mat.emissiveFactor.clone());
  }

  void setGrabbed(bool grabbed) {
    if (_grabbed == grabbed) return;
    _grabbed = grabbed;
    if (grabbed) {
      _settling = false;
      _verticalVel = 0.0;
      _accentBoost = 1.0;
    }
    _syncEmissive();
  }

  void moveTo(vm.Vector3 worldPos) {
    final clampedY = worldPos.y.clamp(_homePosition.y - 0.10, 4.2);
    _position.setValues(worldPos.x, clampedY, worldPos.z);
    _settling = false;
    _verticalVel = 0.0;
    _applyTransform();
  }

  /// Releases the prop: grounded objects (planters, vases) softly settle down
  /// to [floorY] with a subtle spring bounce, while floating relics hover right
  /// where the user placed them.
  void release({required double floorY}) {
    setGrabbed(false);
    if (!floating && _position.y > floorY + 0.02) {
      _settleTargetY = floorY;
      _settling = true;
      _verticalVel = 0.0;
    } else if (!floating && _position.y < floorY) {
      _position.y = floorY;
      _settling = false;
      _applyTransform();
    }
  }

  /// Double-Pinch secondary click action: triggers a joyful spin & glow pulse.
  void triggerSecondaryAction() {
    _spinVelocity = 7.4;
    _accentBoost = 1.0;
    _syncEmissive();
  }

  void tick(double dt, double time) {
    var dirty = false;
    if (_spinVelocity.abs() > 0.02) {
      _yaw = (_yaw + _spinVelocity * dt) % (math.pi * 2);
      _spinVelocity *= math.exp(-3.2 * dt);
      if (_spinVelocity.abs() <= 0.02) _spinVelocity = 0.0;
      dirty = true;
    }
    if (_accentBoost > 0.001 && !_grabbed) {
      _accentBoost = math.max(0.0, _accentBoost - dt * 1.4);
      _syncEmissive();
    }
    if (_settling && !_grabbed) {
      // Smooth playful gravity drop with gentle damped landing bounce.
      _verticalVel -= 9.2 * dt;
      _position.y += _verticalVel * dt;
      if (_position.y <= _settleTargetY) {
        _position.y = _settleTargetY;
        if (_verticalVel.abs() > 0.85) {
          _verticalVel = -_verticalVel * 0.24;
        } else {
          _verticalVel = 0.0;
          _settling = false;
        }
      }
      dirty = true;
    } else if (floating && !_grabbed) {
      _phase = time * 1.55 + _homePosition.x * 1.3;
      _yaw = (_yaw + 0.45 * dt) % (math.pi * 2);
      dirty = true;
    }
    if (dirty) _applyTransform();
  }

  void _applyTransform() {
    final bobY = (floating && !_grabbed) ? math.sin(_phase) * 0.045 : 0.0;
    final m = vm.Matrix4.translationValues(
      _position.x,
      _position.y + bobY,
      _position.z,
    );
    if (_yaw != 0.0) m.rotateY(_yaw);
    root.localTransform = m;
  }

  void _syncEmissive() {
    final boost = _grabbed ? 0.24 : _accentBoost * 0.22;
    for (var i = 0; i < _accentMaterials.length; i++) {
      final base = _baseEmissives[i];
      _accentMaterials[i].emissiveFactor.setValues(
        (base.x + boost * 0.7).clamp(0.0, 1.0),
        (base.y + boost).clamp(0.0, 1.0),
        (base.z + boost * 1.1).clamp(0.0, 1.0),
        1.0,
      );
    }
  }
}

/// Manages a curated set of tactile, grabbable 3D planters (`Macetas`),
/// artisan ceramics, and floating luminous relics placed right inside the
/// arrival plaza so users can immediately practice grabbing, moving, and
/// Double-Pinching real 3D objects.
final class HomePlazaInteractiveProps {
  HomePlazaInteractiveProps._({
    required this.items,
    required this.groundYAt,
  });

  final List<HomePlazaPropItem> items;
  final double Function(double x, double z) groundYAt;
  final Node root = Node(name: 'home_plaza_interactive_props');
  final Map<Node, HomePlazaPropItem> _nodeToItem = {};
  bool _gpuMounted = false;
  bool _disposed = false;

  factory HomePlazaInteractiveProps.plan({
    required double Function(double x, double z) groundYAt,
  }) {
    HomePlazaPropItem grounded(
      String id,
      String name,
      HomePlazaPropKind kind,
      double x,
      double z, {
      double pickRadius = 0.44,
      double centerY = 0.40,
    }) => HomePlazaPropItem(
      id: id,
      displayName: name,
      kind: kind,
      homePosition: vm.Vector3(x, groundYAt(x, z), z),
      pickRadiusMeters: pickRadius,
      pickCenterOffsetY: centerY,
      floating: false,
    );

    HomePlazaPropItem levitating(
      String id,
      String name,
      HomePlazaPropKind kind,
      double x,
      double yAboveFloor,
      double z, {
      double pickRadius = 0.36,
    }) => HomePlazaPropItem(
      id: id,
      displayName: name,
      kind: kind,
      homePosition: vm.Vector3(x, groundYAt(x, z) + yAboveFloor, z),
      pickRadiusMeters: pickRadius,
      pickCenterOffsetY: 0.0,
      floating: true,
    );

    final items = <HomePlazaPropItem>[
      grounded(
        'maceta_terracota',
        '🪴 Maceta Terracota',
        HomePlazaPropKind.terracottaPlanter,
        -4.80,
        -3.20,
      ),
      grounded(
        'maceta_jade',
        '🌿 Maceta Jade',
        HomePlazaPropKind.jadePlanter,
        4.80,
        -3.20,
      ),
      grounded(
        'maceta_bonsai',
        '🌳 Bonsái Zen',
        HomePlazaPropKind.zenBonsai,
        -5.60,
        -4.50,
      ),
      grounded(
        'vasija_artesanal',
        '🏺 Vasija Artesanal',
        HomePlazaPropKind.artisanVase,
        5.60,
        -4.50,
        pickRadius: 0.40,
        centerY: 0.36,
      ),
      levitating(
        'orbe_luminico',
        '🔮 Orbe Lumínico',
        HomePlazaPropKind.luminousOrb,
        5.00,
        1.32,
        -3.85,
      ),
      levitating(
        'cubo_espacial',
        '🧊 Cubo Espacial',
        HomePlazaPropKind.spatialCube,
        -5.00,
        1.28,
        -3.85,
      ),
    ];

    final props = HomePlazaInteractiveProps._(
      items: List.unmodifiable(items),
      groundYAt: groundYAt,
    );
    for (final item in items) {
      props._nodeToItem[item.root] = item;
    }
    return props;
  }

  /// Resolves the owning [HomePlazaPropItem] from any child or root [Node].
  HomePlazaPropItem? itemForNode(Node? node) {
    if (node == null) return null;
    final direct = _nodeToItem[node];
    if (direct != null) return direct;
    var cur = node.parent;
    while (cur != null) {
      final hit = _nodeToItem[cur];
      if (hit != null) return hit;
      cur = cur.parent;
    }
    return null;
  }

  bool ownsNode(Node? node) => itemForNode(node) != null;

  /// Picks the closest grabbable prop hit either by direct 3D hand reach or by
  /// the user's pointing/gaze ray (VisionOS-style distant pinch-grab!).
  HomePlazaPropItem? pick({
    required vm.Ray ray,
    vm.Vector3? handWorldPosition,
    double maxRayDistance = 6.5,
  }) {
    // 1. Direct physical reach near hand tip takes highest priority.
    if (handWorldPosition != null) {
      HomePlazaPropItem? bestReach;
      var bestReachDist = double.infinity;
      for (final item in items) {
        final d = (item.pickCenterWorld - handWorldPosition).length;
        if (d <= item.pickRadiusMeters + 0.28 && d < bestReachDist) {
          bestReachDist = d;
          bestReach = item;
        }
      }
      if (bestReach != null) return bestReach;
    }

    // 2. Forgiving ray-sphere pick so distant pinch-grab works effortlessly.
    final dirLen = ray.direction.length;
    if (dirLen < 1e-5) return null;
    final dir = ray.direction / dirLen;
    HomePlazaPropItem? bestRay;
    var bestScore = double.infinity;
    for (final item in items) {
      final toCenter = item.pickCenterWorld - ray.origin;
      final t = toCenter.dot(dir);
      if (t < 0.25 || t > maxRayDistance) continue;
      final closest = ray.origin + dir * t;
      final perpDist = (item.pickCenterWorld - closest).length;
      final effectiveRadius = item.pickRadiusMeters + 0.10;
      if (perpDist <= effectiveRadius) {
        final score = perpDist + t * 0.03;
        if (score < bestScore) {
          bestScore = score;
          bestRay = item;
        }
      }
    }
    return bestRay;
  }

  /// Mounts sculpted 3D PBR meshes onto [parent] when Flutter GPU is ready.
  void mountGpu(Node parent) {
    if (_disposed || _gpuMounted || !Scene.isReadyToRender) return;
    _gpuMounted = true;
    for (final item in items) {
      _buildItemMeshes(item);
      root.add(item.root);
    }
    parent.add(root);
  }

  void _buildItemMeshes(HomePlazaPropItem item) {
    Node part(
      String suffix,
      Geometry geo,
      PhysicallyBasedMaterial mat, {
      double x = 0,
      double y = 0,
      double z = 0,
      double rotX = 0,
      double rotY = 0,
      double rotZ = 0,
      bool accent = false,
    }) {
      if (accent) item.registerAccentMaterial(mat);
      final n = Node(name: 'plaza_prop_${item.id}_$suffix')
        ..raycastable = true
        ..addComponent(MeshComponent(Mesh(geo, mat)));
      final m = vm.Matrix4.translationValues(x, y, z);
      if (rotY != 0) m.rotateY(rotY);
      if (rotX != 0) m.rotateX(rotX);
      if (rotZ != 0) m.rotateZ(rotZ);
      n.localTransform = m;
      _nodeToItem[n] = item;
      item.root.add(n);
      return n;
    }

    switch (item.kind) {
      case HomePlazaPropKind.terracottaPlanter:
      case HomePlazaPropKind.jadePlanter:
        final isJade = item.kind == HomePlazaPropKind.jadePlanter;
        final potMat = PhysicallyBasedMaterial()
          ..baseColorFactor = isJade
              ? vm.Vector4(0.14, 0.50, 0.48, 1.0)
              : vm.Vector4(0.76, 0.38, 0.22, 1.0)
          ..roughnessFactor = isJade ? 0.28 : 0.72
          ..metallicFactor = isJade ? 0.14 : 0.04;
        final potGeo = LatheGeometry.revolve([
          vm.Vector2(0.0, 0.0),
          vm.Vector2(0.15, 0.0),
          vm.Vector2(0.21, 0.16),
          vm.Vector2(0.24, 0.34),
          vm.Vector2(0.26, 0.39),
          vm.Vector2(0.23, 0.41),
          vm.Vector2(0.20, 0.36),
          vm.Vector2(0.0, 0.36),
        ], segments: 24);
        part('pot', potGeo, potMat, accent: true);

        final soilMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.20, 0.14, 0.10, 1.0)
          ..roughnessFactor = 0.92;
        part(
          'soil',
          SphereGeometry(radius: 0.19, segments: 14, rings: 8),
          soilMat,
          y: 0.34,
        );

        final leafMat = PhysicallyBasedMaterial()
          ..baseColorFactor = isJade
              ? vm.Vector4(0.16, 0.64, 0.36, 1.0)
              : vm.Vector4(0.22, 0.56, 0.26, 1.0)
          ..roughnessFactor = 0.56;
        final leafGeo = SphereGeometry(radius: 0.16, segments: 14, rings: 10);
        part('foliage_c', leafGeo, leafMat, y: 0.56);
        for (var k = 0; k < 5; k++) {
          final ang = k * (math.pi * 2 / 5);
          part(
            'leaf_$k',
            SphereGeometry(radius: 0.125, segments: 12, rings: 8),
            leafMat,
            x: math.cos(ang) * 0.14,
            y: 0.48 + (k.isEven ? 0.06 : 0.0),
            z: math.sin(ang) * 0.14,
          );
        }

      case HomePlazaPropKind.zenBonsai:
        final trayMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.24, 0.27, 0.32, 1.0)
          ..roughnessFactor = 0.56
          ..metallicFactor = 0.14;
        part(
          'tray',
          CylinderGeometry(topRadius: 0.25, bottomRadius: 0.20, height: 0.14),
          trayMat,
          y: 0.07,
          accent: true,
        );
        final rimMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.84, 0.68, 0.38, 1.0)
          ..roughnessFactor = 0.28
          ..metallicFactor = 0.78;
        part(
          'tray_rim',
          RingGeometry(innerRadius: 0.22, outerRadius: 0.26, segments: 24),
          rimMat,
          y: 0.142,
        );
        final trunkMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.44, 0.29, 0.18, 1.0)
          ..roughnessFactor = 0.80;
        part(
          'trunk',
          CylinderGeometry(topRadius: 0.032, bottomRadius: 0.052, height: 0.34),
          trunkMat,
          x: -0.02,
          y: 0.28,
          rotZ: 0.22,
        );
        final canopyMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.18, 0.54, 0.30, 1.0)
          ..roughnessFactor = 0.62;
        part(
          'canopy_a',
          SphereGeometry(radius: 0.17, segments: 16, rings: 10),
          canopyMat,
          x: -0.09,
          y: 0.50,
        );
        part(
          'canopy_b',
          SphereGeometry(radius: 0.135, segments: 14, rings: 10),
          canopyMat,
          x: 0.10,
          y: 0.43,
          z: 0.04,
        );

      case HomePlazaPropKind.artisanVase:
        final vaseMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.88, 0.82, 0.72, 1.0)
          ..roughnessFactor = 0.34
          ..metallicFactor = 0.08;
        final vaseGeo = LatheGeometry.revolve([
          vm.Vector2(0.0, 0.0),
          vm.Vector2(0.13, 0.0),
          vm.Vector2(0.22, 0.18),
          vm.Vector2(0.20, 0.34),
          vm.Vector2(0.11, 0.46),
          vm.Vector2(0.15, 0.56),
          vm.Vector2(0.12, 0.58),
          vm.Vector2(0.0, 0.54),
        ], segments: 24);
        part('vase', vaseGeo, vaseMat, accent: true);
        final bandMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.14, 0.72, 0.78, 1.0)
          ..emissiveFactor = vm.Vector4(0.04, 0.14, 0.18, 1.0)
          ..roughnessFactor = 0.24
          ..metallicFactor = 0.35;
        part(
          'band',
          SphereGeometry(radius: 0.212, segments: 20, rings: 10),
          bandMat,
          y: 0.22,
          accent: true,
        );

      case HomePlazaPropKind.luminousOrb:
        final orbMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.20, 0.84, 0.98, 1.0)
          ..emissiveFactor = vm.Vector4(0.10, 0.34, 0.48, 1.0)
          ..roughnessFactor = 0.14
          ..metallicFactor = 0.45;
        part(
          'orb',
          SphereGeometry(radius: 0.19, segments: 22, rings: 16),
          orbMat,
          accent: true,
        );
        final ringMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.96, 0.78, 0.36, 1.0)
          ..emissiveFactor = vm.Vector4(0.18, 0.12, 0.04, 1.0)
          ..roughnessFactor = 0.22
          ..metallicFactor = 0.78;
        part(
          'ring',
          RingGeometry(innerRadius: 0.23, outerRadius: 0.29, segments: 32),
          ringMat,
          rotX: 0.42,
          rotZ: 0.24,
          accent: true,
        );

      case HomePlazaPropKind.spatialCube:
        final cubeMat = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.52, 0.32, 0.96, 1.0)
          ..emissiveFactor = vm.Vector4(0.14, 0.08, 0.32, 1.0)
          ..roughnessFactor = 0.18
          ..metallicFactor = 0.55;
        part(
          'cube',
          CuboidGeometry(vm.Vector3(0.26, 0.26, 0.26)),
          cubeMat,
          rotX: 0.45,
          rotY: 0.65,
          accent: true,
        );
    }
  }

  void tick(double dt, double time) {
    if (_disposed) return;
    final clampedDt = dt.isFinite ? dt.clamp(0.0, 0.1) : 0.0;
    for (final item in items) {
      item.tick(clampedDt, time);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _nodeToItem.clear();
    root.parent?.remove(root);
  }
}
