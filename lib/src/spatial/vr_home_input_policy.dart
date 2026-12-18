import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate/vrlizate.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show StereoHeadRig;

import 'package:vrlizate_joystick/vrlizate_joystick.dart';
import '../../utils/constants/vr_home_constants.dart';

/// Returns `true` when the spatial Library window is visible, not hidden by the
/// user, within [maxHorizontalRadiusMeters] horizontally (covering the initial
/// `4.8 m` spawn distance), and inside the viewer's forward cone.
bool isHomeLibraryInFrontOfViewer({
  required vm.Vector3 eyePosition,
  required vm.Vector3 viewerForward,
  required vm.Vector3 libraryPosition,
  required bool libraryVisible,
  required bool libraryHiddenByUser,
  double maxHorizontalRadiusMeters = VrHomeConstants.mainMenuNearbyRadiusMeters,
  double minForwardDot = VrHomeConstants.mainMenuMinForwardDot,
}) {
  if (libraryHiddenByUser || !libraryVisible) {
    return false;
  }
  final dx = libraryPosition.x - eyePosition.x;
  final dz = libraryPosition.z - eyePosition.z;
  final horizontalDist = math.sqrt(dx * dx + dz * dz);
  if (horizontalDist > maxHorizontalRadiusMeters || horizontalDist < 0.05) {
    return false;
  }
  final dirX = dx / horizontalDist;
  final dirZ = dz / horizontalDist;
  final forwardLen = math.sqrt(
    viewerForward.x * viewerForward.x + viewerForward.z * viewerForward.z,
  );
  if (forwardLen < 1e-4) return true;
  final dot =
      (dirX * (viewerForward.x / forwardLen)) +
      (dirZ * (viewerForward.z / forwardLen));
  return dot >= minForwardDot;
}

enum VrHomeGamepadAction {
  none,
  primary,
  back,
  previousCategory,
  nextCategory,
  toggleMainMenu,
  scrollUp,
  scrollDown,
  togglePassthrough,
}

/// Empty-space taps may reveal preparation only when no world modal owns
/// input. This also includes a modal whose GPU labels are still loading:
/// hiding its gaze would leave no toolbar or touch path to recover it.
bool shouldRevealHomePreparationOnMiss({
  required bool controlsHidden,
  required bool hasWorldModal,
}) => controlsHidden && !hasWorldModal;

/// A connected phone owns hover only with a permitted pointer posture and an
/// interactive hit. The shared pointer policy supplies [remoteLaserMode].
/// Invalid/legacy posture, hidden feedback or a miss returns hover and button
/// `A` to head gaze / focused-library-card activation, retaining locomotion.
bool shouldLaserOwnHomeHover({
  required bool isRemoteConnected,
  required bool remoteLaserMode,
  required bool remoteLaserHitsTarget,
}) => isRemoteConnected && remoteLaserMode && remoteLaserHitsTarget;

/// The reference driver encodes X/Y/L2 as `trigger` plus a button payload.
/// Reserve these events before the scene interprets a generic primary action.
class VrHomeGamepadPolicy {
  final List<bool> _held = List.filled(7, false);
  bool _sprintHeld = false;
  final VrSpatialInputState motion = VrSpatialInputState();
  final vm.Ray _ray = vm.Ray();

  /// True while the user is holding `L3` (Sprint/Turbo) on LinYuvo KS31-04.
  bool get isSprintHeld => _sprintHeld;

  /// Borrowed for one selection. Reproject from the current head pose, even
  /// when the controller has not moved since the previous frame.
  vm.Ray? pointerRay(StereoHeadRig rig) {
    if (motion.pointerSource != VrInputSource.gamepad) return null;
    motion.writeRay(
      _ray,
      origin: rig.eyeCenter,
      forward: rig.forward,
      screenRight: rig.screenRight,
      up: rig.up,
    );
    return _ray;
  }

  VrHomeGamepadAction handle(VrInputEvent event) {
    if (event.source != VrInputSource.gamepad || event.handled) {
      return VrHomeGamepadAction.none;
    }
    if (event.type == VrInputType.navigate ||
        event.type == VrInputType.pointerMove) {
      // The StereoSceneView also needs the pointer to draw its reticle.
      motion.handleEvent(event);
      return VrHomeGamepadAction.none;
    }
    if (event.type == VrInputType.select || event.type == VrInputType.back) {
      event.consume();
      if (!event.active) return VrHomeGamepadAction.none;
      // A/B are press-only events in VrGamepadDriver, not held-state triggers.
      return event.type == VrInputType.back
          ? VrHomeGamepadAction.back
          : VrHomeGamepadAction.primary;
    }
    final button = event.data?[VrGamepadDriver.buttonKey];
    if (event.type == VrInputType.trigger && button == 'sprint') {
      event.consume();
      _sprintHeld = event.active;
      return VrHomeGamepadAction.none;
    }
    final isX =
        event.type == VrInputType.buttonX ||
        (event.type == VrInputType.trigger &&
            (button == VrGamepadButton.x ||
                button == 'x' ||
                button == 'nav_back'));
    final isY =
        event.type == VrInputType.buttonY ||
        (event.type == VrInputType.trigger &&
            (button == VrGamepadButton.y ||
                button == 'y' ||
                button == 'nav_forward'));
    final isMenuToggle =
        event.type == VrInputType.trigger &&
        (button == 'l1' ||
            button == 'r1' ||
            button == 'start' ||
            button == 'select' ||
            button == 'menu');
    final isScrollUp =
        event.type == VrInputType.trigger && button == 'scroll_up';
    final isScrollDown =
        event.type == VrInputType.trigger && button == 'scroll_down';
    final isPassthrough =
        event.type == VrInputType.trigger && button == 'passthrough';
    final isPrimary =
        event.type == VrInputType.trigger &&
        (button == null || button == VrGamepadButton.r2 || button == 'r2');
    if (!isX &&
        !isY &&
        !isMenuToggle &&
        !isScrollUp &&
        !isScrollDown &&
        !isPassthrough &&
        !isPrimary) {
      // L2/unknown secondary triggers must never open the focused demo.
      if (event.type == VrInputType.trigger) event.consume();
      return VrHomeGamepadAction.none;
    }
    event.consume();
    final index = isX
        ? 0
        : (isY
              ? 1
              : (isMenuToggle
                    ? 3
                    : (isScrollUp
                          ? 4
                          : (isScrollDown ? 5 : (isPassthrough ? 6 : 2)))));
    final pressed = event.active && !_held[index];
    _held[index] = event.active;
    if (!pressed) return VrHomeGamepadAction.none;
    if (isMenuToggle) return VrHomeGamepadAction.toggleMainMenu;
    if (isScrollUp) return VrHomeGamepadAction.scrollUp;
    if (isScrollDown) return VrHomeGamepadAction.scrollDown;
    if (isPassthrough) return VrHomeGamepadAction.togglePassthrough;
    return isX
        ? VrHomeGamepadAction.previousCategory
        : (isY
              ? VrHomeGamepadAction.nextCategory
              : VrHomeGamepadAction.primary);
  }

  void reset() {
    _held.fillRange(0, _held.length, false);
    _sprintHeld = false;
    motion.reset();
  }
}

/// Resolves the same touch-pad direction as demos without publishing a second
/// pointer owner to the Home arbiter. Outputs are borrowed, allocation-free
/// vectors/quaternions; the existing arm model still estimates the ray origin.
class VrHomeRemotePointer {
  VrHomeRemotePointer({VrInputEventPool? eventPool})
    : _pool = eventPool ?? VrInputEventPool(capacity: 1);

  final VrInputEventPool _pool;
  final VrSpatialInputState _spatial = VrSpatialInputState();
  final Map<String, dynamic> _payload = {
    'laserX': 0.0,
    'laserY': 0.0,
    'relativeToHead': true,
  };
  final vm.Ray _ray = vm.Ray();
  final vm.Quaternion orientation = vm.Quaternion.identity();
  vm.Vector3 get forward => _ray.direction;

  static bool isPointing(RemoteControllerState state) =>
      VrPhonePointerPolicy.isPointing(state);

  void resolve({
    required RemoteControllerState state,
    required StereoHeadRig rig,
  }) {
    VrPhonePointerPolicy.writePayload(_payload, state);
    final event = _pool.acquire(
      type: VrInputType.pointerMove,
      source: VrInputSource.remotePhone,
      timestampMicrosecondsSinceEpoch: 0,
      data: _payload,
      active: isPointing(state),
    );
    try {
      _spatial.handleEvent(event);
    } finally {
      _pool.release(event);
    }
    _spatial.writeRay(
      _ray,
      origin: rig.eyeCenter,
      forward: rig.forward,
      screenRight: rig.screenRight,
      up: rig.up,
    );
    // Shortest rotation from local -Z to the resolved touch ray. The visible
    // beam always matches selection, even after release or a controller shake.
    final w = 1 - forward.z;
    if (w < 1e-8) {
      orientation.setValues(1, 0, 0, 0);
    } else {
      orientation.setValues(forward.y, -forward.x, 0, w);
      orientation.normalize();
    }
  }

  void reset() {
    _spatial.reset();
    _ray.direction.setValues(0, 0, -1);
    orientation.setValues(0, 0, 0, 1);
  }
}
