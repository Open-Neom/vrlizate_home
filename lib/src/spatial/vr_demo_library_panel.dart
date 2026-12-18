import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_scene/vrlizate_scene.dart';

import '../theme/vr_home_theme.dart';
import 'vr_demo_library_model.dart';
import 'home_spatial_metrics.dart';

/// Injectable geometry/texture creation; CPU tests explicitly use meshless nodes.
typedef VrLibraryBoxBuilder =
    Node Function(double w, double h, double d, Color color);
typedef VrLibrarySurfaceBuilder =
    Future<Node> Function(VrLibraryArtwork artwork, double w, double h);

/// A small immutable description of a UI surface, not a screenshot of a game.
class VrLibraryArtwork {
  const VrLibraryArtwork({
    required this.title,
    this.subtitle = '',
    this.badge = '',
    this.accent = const Color(0xFF77DDD1),
    this.icon,
    this.cover = false,
    this.disabled = false,
    this.theme = VrHomeThemeData.aurora,
  });
  final String title, subtitle, badge;
  final Color accent;
  final IconData? icon;
  final bool cover;
  final bool disabled;
  final VrHomeThemeData theme;

  /// Rasterize only the UI surface. Geometry, depth and interaction remain 3D.
  Future<VrTextBitmap> rasterize({double? aspectRatio}) async {
    const width = 640;
    // Match the physical plane, so short tabs are not horizontally compressed
    // and the wide title is not stretched. Keep uploads bounded.
    final height = cover
        ? 424
        : aspectRatio != null && aspectRatio.isFinite && aspectRatio > 0
        ? (width / aspectRatio).round().clamp(80, 320)
        : (subtitle.isEmpty ? 112 : 160);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, const Radius.circular(24)),
      Paint()..color = theme.surface,
    );
    if (cover) {
      const art = Rect.fromLTWH(0, 0, 640, 168);
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(bounds, const Radius.circular(24)),
      );
      canvas.clipRect(art);
      canvas.drawRect(
        art,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: .7),
              theme.secondary.withValues(alpha: .24),
            ],
          ).createShader(art),
      );
      // Abstract cover artwork, deliberately not presented as an in-game capture.
      for (var i = 0; i < 5; i++) {
        canvas.drawCircle(
          Offset(550 + i * 22.0, 30),
          120 + i * 48.0,
          Paint()
            ..color = Colors.white.withValues(alpha: .06)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      canvas.restore();
      _text(
        canvas,
        String.fromCharCode((icon ?? Icons.view_in_ar_rounded).codePoint),
        const Offset(36, 26),
        74,
        fontFamily: (icon ?? Icons.view_in_ar_rounded).fontFamily,
        width: 170,
      );
      if (badge.isNotEmpty) {
        // Status text can sit over any catalog accent, including pale yellow.
        canvas.drawRect(const Rect.fromLTWH(0, 122, 640, 46),
            Paint()..color = const Color(0xFF182433));
        _text(canvas, badge.toUpperCase(), const Offset(36, 128), 28,
            color: Colors.white, width: 568, weight: FontWeight.w600);
      }
      _text(
        canvas,
        title,
        const Offset(30, 183),
        46,
        width: 580,
        color: theme.foreground,
        weight: FontWeight.w700,
        lines: 2,
      );
      _text(
        canvas,
        subtitle,
        const Offset(30, 306),
        34,
        width: 580,
        color: theme.muted,
        lines: 2,
      );
    } else {
      final leading = icon == null ? 24.0 : height * .82;
      if (icon != null) {
        _text(
          canvas,
          String.fromCharCode(icon!.codePoint),
          Offset(24, height * .24),
          height * .45,
          fontFamily: icon!.fontFamily,
          width: height * .6,
          color: accent,
        );
      }
      _text(
        canvas,
        title,
        Offset(leading, height * (subtitle.isEmpty ? .25 : .08)),
        height * .4,
        width: 615 - leading,
        weight: FontWeight.w600,
        color: disabled ? theme.muted.withValues(alpha: .6) : theme.foreground,
      );
      if (subtitle.isNotEmpty) {
        _text(
          canvas,
          subtitle,
          Offset(leading, height * .62),
          height * .25,
          width: 615 - leading,
          color: theme.muted,
        );
      }
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final data = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        if (data == null) {
          throw StateError('Library surface could not be rasterized.');
        }
        return VrTextBitmap(data.buffer.asUint8List(), width, height);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  static void _text(
    Canvas canvas,
    String text,
    Offset at,
    double size, {
    Color color = Colors.white,
    FontWeight weight = FontWeight.w500,
    String? fontFamily,
    required double width,
    int lines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          height: 1.15,
          color: color,
          fontWeight: weight,
          fontFamily: fontFamily ?? 'Roboto',
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: lines,
      ellipsis: '…',
    )..layout(maxWidth: width);
    painter.paint(canvas, at);
    painter.dispose();
  }
}

/// Library window + dock. Its transform changes only on explicit repositioning.
/// Six cards per page; no orbiting game objects and no head-following UI.
class VrDemoLibraryPanel {
  VrDemoLibraryPanel._(
    this._boxBuilder,
    this._surfaceBuilder,
    this.onOpen,
    this.onAction,
    VrDemoCatalog catalog,
    this.theme,
    this.dockActions,
    VrDemoLibraryState? initialState,
  ) : state = initialState ?? VrDemoLibraryState(catalog: catalog) {
    root.localTransform = vm.Matrix4.translationValues(
      0,
      1.67,
      -HomeSpatialMetrics.libraryDistance,
    )..scaleByVector3(vm.Vector3.all(worldScale));
    _frameBackdrop = _addBox(
      root,
      3.94,
      2.42,
      .065,
      theme.background,
      0,
      0,
      -.05,
    )
      ..name = 'library_move_frame'
      ..raycastable = true;
    _addBox(root, 3.50, .28, .055, theme.background, 0, -1.49, -.03);
  }

  static const width = 3.94, height = 2.42;
  // Leave optical-inset margin in both eyes at a 19.5:9 landscape viewport,
  // default 60° vertical FOV. Custom lens calibration may change visibility.
  static const worldScale = .88;
  final VrHomeThemeData theme;
  final List<(String, String)> dockActions;
  final Node root = Node(name: 'vr_library_root')..raycastable = false;
  late final Node _frameBackdrop;
  final VrLibraryBoxBuilder _boxBuilder;
  final VrLibrarySurfaceBuilder _surfaceBuilder;
  final void Function(VrDemoLibraryEntry entry) onOpen;
  final void Function(String action) onAction;
  VrDemoLibraryState state;
  final Map<Node, VoidCallback> _actions = Map.identity();
  final Map<Node, String> _routes = Map.identity();
  final Set<Node> _moveHandles = Set.identity();
  final Map<String, Node> _highlights = {};
  Node? _moveHandleGlow;
  final List<Node> _content = [];
  VoidCallback? _clearSurfaceCache;
  int _revision = 0;
  bool _disposed = false, _busy = false, _isMoving = false;
  String? _hoveredRoute;
  VoidCallback? _hoveredAction;
  String _zone = 'cards'; // 'categories' | 'cards' | 'dock'
  int _focusedCategoryIndex = 0;
  int _focusedDockIndex = 0;

  bool get busy => _busy;
  bool get isMoving => _isMoving;
  String? get hoveredRoute => _hoveredRoute;
  String? get focusedLabel {
    if (_zone == 'categories') {
      return 'Categoría: ${VrDemoLibraryCategory.values[_focusedCategoryIndex.clamp(0, VrDemoLibraryCategory.values.length - 1)].label}';
    }
    if (_zone == 'dock' && dockActions.isNotEmpty) {
      return 'Acción: ${dockActions[_focusedDockIndex.clamp(0, dockActions.length - 1)].$2}';
    }
    final entry = state.catalog.resolveRoute(state.focusedId ?? '');
    return entry?.title;
  }
  vm.Vector3 get worldPosition => root.localTransform.getTranslation();
  bool owns(Node node) =>
      !_disposed && !busy && root.visible && _actions.containsKey(node);

  /// Returns `true` when [node] is one of the Giant 3D Screen's Pinch-Move
  /// handles (top title bar, VisionOS-style bottom grab pill, or outer frame).
  bool isMoveHandle(Node? node) =>
      node != null &&
      !_disposed &&
      root.visible &&
      (identical(node, _frameBackdrop) || _moveHandles.contains(node));

  String? routeFor(Node node) => _routes[node];

  /// Highlights the bottom VisionOS grab pill while the user moves the Giant
  /// 3D Screen in 3D space with Index Pinch.
  void setMoving(bool active) {
    if (_isMoving == active) return;
    _isMoving = active;
    _moveHandleGlow?.visible = active;
  }

  /// Moves the Giant 3D Screen to [targetPosition] in 3D space while smoothly
  /// rotating its yaw to face [viewerEye], keeping comfortable reading bounds
  /// (`1.35–5.80 m` distance, `0.85–3.40 m` height) and preserving [worldScale].
  void moveWithViewerOrientation({
    required vm.Vector3 targetPosition,
    required vm.Vector3 viewerEye,
  }) {
    if (_disposed) return;
    final dx = targetPosition.x - viewerEye.x;
    final dz = targetPosition.z - viewerEye.z;
    final rawHoriz = math.sqrt(dx * dx + dz * dz);
    final horizDir = rawHoriz > 1e-4
        ? vm.Vector3(dx / rawHoriz, 0, dz / rawHoriz)
        : vm.Vector3(0, 0, -1);
    final clampedDist = rawHoriz.clamp(1.35, 5.80);
    final clampedY = targetPosition.y.clamp(0.85, 3.40);
    place(
      VrWorldPose.fromViewer(
        eye: vm.Vector3(viewerEye.x, clampedY, viewerEye.z),
        forward: horizDir,
        distance: clampedDist,
      ),
    );
  }

  /// Moves the Giant 3D Screen during a Pinch-Grab, automatically magnetically
  /// snapping it flush onto any real physical ARCore wall within `45 cm`.
  VrSpatialSnapResult moveWithWallSnap({
    required vm.Vector3 targetPosition,
    required vm.Vector3 viewerEye,
    required Iterable<VrRoomPlane> planes,
  }) {
    final snap = VrSpatialSurfaceSnapEngine.trySnapWall(
      targetPosition: targetPosition,
      viewerEye: viewerEye,
      planes: planes,
    );
    if (snap.snapped) {
      final clampedY = snap.position.y.clamp(0.85, 3.40);
      place(
        VrWorldPose.fromViewer(
          eye: vm.Vector3(
            snap.position.x - snap.facingDirection.x,
            clampedY,
            snap.position.z - snap.facingDirection.z,
          ),
          forward: snap.facingDirection,
          distance: 1.0,
        ),
      );
      return snap;
    }
    moveWithViewerOrientation(
      targetPosition: targetPosition,
      viewerEye: viewerEye,
    );
    return snap;
  }

  /// Returns `true` when a world-space ray (with unit-length [direction])
  /// passes through the Library panel, dock, or bottom grab bar closer than
  /// [maxDistance], preventing portals/exhibits behind card gaps from stealing A.
  bool occludesRay({
    required vm.Vector3 origin,
    required vm.Vector3 direction,
    required double maxDistance,
  }) {
    if (_disposed || !root.visible || maxDistance <= 0.05) return false;
    final inv = vm.Matrix4.copy(root.localTransform);
    if (inv.invert() == 0.0) return false;
    final localOrigin = inv.transform3(origin.clone());
    final localUnitStep = inv.transform3(origin + direction) - localOrigin;
    if (localUnitStep.z.abs() < 1e-6) return false;
    final t = -localOrigin.z / localUnitStep.z;
    if (t <= 0.05 || t >= maxDistance) return false;
    final lx = localOrigin.x + localUnitStep.x * t;
    final ly = localOrigin.y + localUnitStep.y * t;
    const dockBottomLocalY = -1.78 - 0.10;
    return lx.abs() <= width / 2 &&
        ly >= dockBottomLocalY &&
        ly <= height / 2;
  }

  static Future<VrDemoLibraryPanel> create({
    required VrDemoCatalog catalog,
    VrHomeThemeData theme = VrHomeThemeData.aurora,
    VrDemoLibraryState? initialState,
    List<(String, String)> dockActions = const [
      ('library', 'Biblioteca'),
      ('place', 'Colocar'),
    ],
    required void Function(VrDemoLibraryEntry) onOpen,
    required void Function(String) onAction,
    VrLibraryBoxBuilder? boxBuilder,
    VrLibrarySurfaceBuilder? surfaceBuilder,
  }) async {
    if (initialState != null && !identical(initialState.catalog, catalog)) {
      throw ArgumentError('Library state belongs to a different catalog.');
    }
    // Cache GPU surfaces per window, bounded across pagination; a cache hit
    // creates a lightweight node sharing geometry/material, not another upload.
    final cache = <Object, Mesh>{};
    var cacheActive = true;
    Future<Node> cachedSurface(VrLibraryArtwork art, double w, double h) async {
      final key = (
        art.title,
        art.subtitle,
        art.badge,
        art.accent,
        art.icon,
        art.cover,
        art.disabled,
        art.theme,
        w,
        h,
      );
      final cached = cache.remove(key);
      if (cached != null) {
        cache[key] = cached;
        return Node(mesh: cached);
      }
      final node = await _surface(art, w, h);
      if (cacheActive) {
        if (cache.length >= 32) cache.remove(cache.keys.first);
        cache[key] = node.mesh!;
      }
      return node;
    }

    final panel = VrDemoLibraryPanel._(
      boxBuilder ?? _box,
      surfaceBuilder ?? cachedSurface,
      onOpen,
      onAction,
      catalog,
      theme,
      List.unmodifiable(dockActions),
      initialState,
    );
    panel._clearSurfaceCache = () {
      cacheActive = false;
      cache.clear();
    };
    await panel.refresh();
    return panel;
  }

  static Node _box(double w, double h, double d, Color color) {
    double linear(double channel) => channel <= .04045
        ? channel / 12.92
        : math.pow((channel + .055) / 1.055, 2.4).toDouble();
    final material = UnlitMaterial()
      ..alphaMode = AlphaMode.blend
      ..vertexColorWeight = 0
      ..baseColorFactor = vm.Vector4(
        linear(color.r),
        linear(color.g),
        linear(color.b),
        0.64,
      );
    return Node(mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, d)), material));
  }

  static Future<Node> _surface(VrLibraryArtwork art, double w, double h) async {
    final bitmap = await art.rasterize(aspectRatio: w / h);
    final texture = Texture2D.fromPixels(
      bitmap.pixels,
      bitmap.width,
      bitmap.height,
      sampling: const TextureSampling(mipmaps: true, maxAnisotropy: 8),
    );
    final material = UnlitMaterial(colorTexture: texture)
      ..alphaMode = AlphaMode.blend
      ..vertexColorWeight = 0;
    return Node(
      mesh: Mesh(PlaneGeometry(width: w, depth: h), material),
    );
  }

  Node _addBox(
    Node parent,
    double w,
    double h,
    double d,
    Color color,
    double x,
    double y,
    double z,
  ) {
    final node = _boxBuilder(w, h, d, color)
      ..raycastable = false
      ..localTransform = vm.Matrix4.translationValues(-x, y, z);
    parent.add(node);
    return node;
  }

  /// Screen-right is -X in this renderer. Do not mirror the camera or eye order.
  static vm.Matrix4 surfaceTransform(double screenX, double y, double z) =>
      vm.Matrix4.translationValues(-screenX, y, z)
        ..rotateX(math.pi / 2)
        ..scaleByVector3(vm.Vector3(-1, 1, 1));

  Future<void> refresh() async {
    if (_disposed) return;
    final revision = ++_revision;
    _busy = true;
    _hoveredAction = null;
    _hoveredRoute = null;
    final content = <Node>[];
    final actions = <Node, VoidCallback>{};
    final routes = <Node, String>{};
    final moveHandles = Set<Node>.identity();
    final highlights = <String, Node>{};
    Node? moveHandleGlow;
    Future<void> tile(
      String id,
      VrLibraryArtwork art,
      double x,
      double y,
      double w,
      double h,
      VoidCallback? action, {
      String? route,
      bool selected = false,
      bool moveHandle = false,
    }) async {
      final group = Node(name: 'library_$id')..raycastable = false;
      final border = _addBox(
        group,
        w + .025,
        h + .025,
        .02,
        theme.accent,
        x,
        y,
        -.005,
      )..visible = selected;
      if (route != null) highlights[route] = border;
      if (id == 'move_handle') moveHandleGlow = border;
      final surface = await _surfaceBuilder(art, w, h);
      surface.name = 'library_$id';
      surface.localTransform = surfaceTransform(x, y, .018);
      surface.raycastable = action != null || moveHandle;
      group.add(surface);
      if (action != null) actions[surface] = action;
      if (moveHandle) moveHandles.add(surface);
      if (route != null) routes[surface] = route;
      content.add(group);
    }

    // One sequential upload queue, not dozens of competing toImage operations.
    try {
      await tile(
        'title',
        VrLibraryArtwork(
          theme: theme,
          title: 'VRlizate  /  Biblioteca',
          subtitle:
              '${state.filteredEntries.length} experiencias · ${state.category.label}',
        ),
        -.72,
        .97,
        2.22,
        .29,
        null,
        moveHandle: true,
      );
      await tile(
        'hint',
        VrLibraryArtwork(
          theme: theme,
          title: 'Pinza para abrir',
        ),
        1.18,
        .97,
        1.20,
        .22,
        null,
        moveHandle: true,
      );
      for (var i = 0; i < VrDemoLibraryCategory.values.length; i++) {
        final category = VrDemoLibraryCategory.values[i];
        await tile(
          'category_${category.name}',
          VrLibraryArtwork(theme: theme, title: category.label),
          -1.50,
          .55 - i * .255,
          .65,
          .19,
          () => setCategory(category),
          route: 'cat:${category.name}',
          selected: _zone == 'categories'
              ? i == _focusedCategoryIndex
              : state.category == category,
        );
      }
      for (var i = 0; i < state.pageEntries.length; i++) {
        final entry = state.pageEntries[i];
        await tile(
          'demo_${entry.id}',
          VrLibraryArtwork(
            theme: theme,
            title: entry.title,
            subtitle: entry.subtitle,
            badge: entry.status.label,
            accent: Color(entry.accent),
            icon: _icon(entry.icon),
            cover: true,
          ),
          -.57 + (i % 3) * .98,
          .37 - (i ~/ 3) * .78,
          .91,
          .63,
          () => onOpen(entry),
          route: entry.id,
          selected: _zone == 'cards' && entry.id == state.focusedId,
        );
      }
      await tile(
        'previous',
        VrLibraryArtwork(
          theme: theme,
          title: '‹  Anterior',
          disabled: !state.hasPreviousPage,
        ),
        -.44,
        -.99,
        .83,
        .17,
        state.hasPreviousPage ? () => goToPage(state.pageIndex - 1) : null,
      );
      await tile(
        'page',
        VrLibraryArtwork(
          theme: theme,
          title:
              '${state.pageCount == 0 ? 0 : state.pageIndex + 1} / ${state.pageCount}',
        ),
        .54,
        -.99,
        .52,
        .17,
        null,
      );
      await tile(
        'next',
        VrLibraryArtwork(
          theme: theme,
          title: 'Siguiente  ›',
          disabled: !state.hasNextPage,
        ),
        1.39,
        -.99,
        .83,
        .17,
        state.hasNextPage ? () => goToPage(state.pageIndex + 1) : null,
      );
      final dock = dockActions;
      for (var i = 0; i < dock.length; i++) {
        final (id, label) = dock[i];
        await tile(
          'dock_$id',
          VrLibraryArtwork(theme: theme, title: label),
          -(dock.length - 1) * .345 + i * .69,
          -1.49,
          .63,
          .20,
          () => id == 'library'
              ? setCategory(VrDemoLibraryCategory.featured)
              : onAction(id),
          route: 'dock:$id',
          selected: _zone == 'dock' && i == _focusedDockIndex,
        );
      }
      // VisionOS-style 3D Pinch-Move Handle Bar centered right beneath the dock.
      await tile(
        'move_handle',
        VrLibraryArtwork(
          theme: theme,
          title: 'Pinza y arrastra la barra',
          accent: theme.accent,
          icon: Icons.open_with_rounded,
        ),
        0,
        -1.78,
        1.86,
        .16,
        null,
        selected: _isMoving,
        moveHandle: true,
      );
      if (_disposed || revision != _revision) return;
      for (final node in _content) {
        root.remove(node);
      }
      _content
        ..clear()
        ..addAll(content);
      _actions
        ..clear()
        ..addAll(actions);
      _routes
        ..clear()
        ..addAll(routes);
      _moveHandles
        ..clear()
        ..addAll(moveHandles);
      _moveHandleGlow = moveHandleGlow;
      _highlights
        ..clear()
        ..addAll(highlights);
      for (final node in content) {
        root.add(node);
      }
    } finally {
      if (revision == _revision) _busy = false;
    }
  }

  Future<void> setCategory(VrDemoLibraryCategory category) async {
    if (_disposed) return;
    final next = state.setCategory(category);
    if (identical(next, state)) return;
    state = next;
    await refresh();
  }

  Future<void> goToPage(int page) async {
    if (_disposed) return;
    final next = state.goToPage(page);
    if (identical(next, state)) return;
    state = next;
    await refresh();
  }

  Future<void> moveFocus(VrLibraryDirection direction) async {
    if (_disposed || !root.visible || busy) return;
    _hoveredAction = null;
    _hoveredRoute = null;

    if (_zone == 'categories') {
      const cats = VrDemoLibraryCategory.values;
      if (direction == VrLibraryDirection.up) {
        _focusedCategoryIndex =
            (_focusedCategoryIndex - 1 + cats.length) % cats.length;
      } else if (direction == VrLibraryDirection.down) {
        if (_focusedCategoryIndex + 1 < cats.length) {
          _focusedCategoryIndex++;
        } else if (dockActions.isNotEmpty) {
          _zone = 'dock';
          _focusedDockIndex = 0;
        }
      } else if (direction == VrLibraryDirection.right) {
        _zone = 'cards';
      }
      _updateHighlight();
      return;
    }

    if (_zone == 'dock') {
      final count = dockActions.length;
      if (count == 0) {
        _zone = 'cards';
        _updateHighlight();
        return;
      }
      if (direction == VrLibraryDirection.left) {
        _focusedDockIndex = (_focusedDockIndex - 1 + count) % count;
      } else if (direction == VrLibraryDirection.right) {
        _focusedDockIndex = (_focusedDockIndex + 1) % count;
      } else if (direction == VrLibraryDirection.up) {
        _zone = 'cards';
      }
      _updateHighlight();
      return;
    }

    // _zone == 'cards': check boundary transitions into Categories (left) or Dock (down)
    final pageItems = state.pageEntries;
    final localIdx = pageItems.indexWhere((e) => e.id == state.focusedId);
    if (direction == VrLibraryDirection.left &&
        localIdx >= 0 &&
        localIdx % VrDemoCatalog.columns == 0 &&
        !state.hasPreviousPage) {
      _zone = 'categories';
      _focusedCategoryIndex = state.category.index;
      _updateHighlight();
      return;
    }
    if (direction == VrLibraryDirection.down &&
        dockActions.isNotEmpty &&
        (pageItems.isEmpty ||
            (localIdx >= 0 &&
                localIdx + VrDemoCatalog.columns >= pageItems.length))) {
      _zone = 'dock';
      final col = localIdx >= 0 ? (localIdx % VrDemoCatalog.columns) : 0;
      _focusedDockIndex = ((col / 2) * (dockActions.length - 1)).round().clamp(
        0,
        dockActions.length - 1,
      );
      _updateHighlight();
      return;
    }

    final before = state.pageIndex;
    state = state.moveFocus(direction);
    if (before != state.pageIndex) {
      await refresh();
    } else {
      _updateHighlight();
    }
  }

  void hover(Node? node) {
    if (_disposed || !root.visible || busy) return;
    _hoveredAction = _actions[node];
    _hoveredRoute = _routes[node];
    if (_hoveredRoute != null) {
      if (_hoveredRoute!.startsWith('cat:')) {
        final name = _hoveredRoute!.substring(4);
        final idx = VrDemoLibraryCategory.values.indexWhere(
          (c) => c.name == name,
        );
        if (idx >= 0) {
          _zone = 'categories';
          _focusedCategoryIndex = idx;
        }
      } else if (_hoveredRoute!.startsWith('dock:')) {
        final id = _hoveredRoute!.substring(5);
        final idx = dockActions.indexWhere((d) => d.$1 == id);
        if (idx >= 0) {
          _zone = 'dock';
          _focusedDockIndex = idx;
        }
      } else {
        _zone = 'cards';
        state = state.focusRoute(_hoveredRoute!);
      }
    }
    _updateHighlight();
  }

  void _updateHighlight() {
    final activeCategoryKey = 'cat:${state.category.name}';
    final focusedCategoryKey =
        'cat:${VrDemoLibraryCategory.values[_focusedCategoryIndex.clamp(0, VrDemoLibraryCategory.values.length - 1)].name}';
    final focusedDockKey = dockActions.isEmpty
        ? ''
        : 'dock:${dockActions[_focusedDockIndex.clamp(0, dockActions.length - 1)].$1}';
    for (final entry in _highlights.entries) {
      final k = entry.key;
      if (k.startsWith('cat:')) {
        entry.value.visible = _zone == 'categories'
            ? k == focusedCategoryKey
            : k == activeCategoryKey;
      } else if (k.startsWith('dock:')) {
        entry.value.visible = _zone == 'dock' && k == focusedDockKey;
      } else {
        entry.value.visible = _zone == 'cards' && k == state.focusedId;
      }
    }
  }

  void select(Node node) {
    if (owns(node)) _actions[node]?.call();
  }

  void activateFocused() {
    if (_disposed || busy || !root.visible) return;
    if (_hoveredAction != null) {
      _hoveredAction!();
      return;
    }
    if (_zone == 'categories') {
      final cat =
          VrDemoLibraryCategory.values[_focusedCategoryIndex.clamp(
            0,
            VrDemoLibraryCategory.values.length - 1,
          )];
      _zone = 'cards';
      setCategory(cat);
      return;
    }
    if (_zone == 'dock' && dockActions.isNotEmpty) {
      final (id, _) =
          dockActions[_focusedDockIndex.clamp(0, dockActions.length - 1)];
      if (id == 'library') {
        _zone = 'cards';
        setCategory(VrDemoLibraryCategory.featured);
      } else {
        onAction(id);
      }
      return;
    }
    final entry = state.catalog.resolveRoute(state.focusedId ?? '');
    if (entry != null) onOpen(entry);
  }

  /// Explicit one-shot placement only, never called from a frame tick.
  void place(VrWorldPose pose) {
    root.localTransform = pose.transformAt(vm.Vector3.zero())
      ..scaleByVector3(vm.Vector3.all(worldScale));
  }

  void dispose() {
    _disposed = true;
    root.visible = false;
    _hoveredAction = null;
    _hoveredRoute = null;
    _revision++;
    _actions.clear();
    _routes.clear();
    _moveHandles.clear();
    _moveHandleGlow = null;
    _highlights.clear();
    root.children.toList().forEach(root.remove);
    _content.clear();
    _clearSurfaceCache?.call();
  }

  static IconData _icon(String id) => switch (id) {
    'motorsport' => Icons.sports_motorsports_rounded,
    'flame' => Icons.local_fire_department_rounded,
    'shield' => Icons.shield_rounded,
    'kanban' => Icons.view_kanban_rounded,
    'note' => Icons.note_alt_rounded,
    'keyboard' => Icons.gesture_rounded,
    'chart' => Icons.bar_chart_rounded,
    'tune' => Icons.tune_rounded,
    'cinema' => Icons.movie_rounded,
    'museum' => Icons.museum_rounded,
    'landscape' => Icons.landscape_rounded,
    'chess' => Icons.extension_rounded,
    'rocket' => Icons.rocket_launch_rounded,
    'castle' => Icons.castle_rounded,
    'diamond' => Icons.diamond_rounded,
    _ => Icons.view_in_ar_rounded,
  };
}
