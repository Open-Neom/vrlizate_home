import 'package:flutter_scene/scene.dart' show Node;
import 'package:vrlizate/vrlizate.dart' show VrInputSource, VrSpatialInputState;
import 'package:vrlizate_joystick/vrlizate_joystick.dart'
    show RemoteControllerState;
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show StereoHeadRig, VrRoomPlane;

import 'vr_demo_library_panel.dart';

/// Controller ownership for the giant library. The phone and a hardware pad
/// can never take a library that the optical pinch controller is moving.
class VrHomeLibraryDrag {
  VrDemoLibraryPanel? _panel;
  VrInputSource? _source;

  bool get active => _panel != null;
  bool get ownsAxes => _source != null;
  bool get byPhone => _source == VrInputSource.remotePhone;

  /// A selects only a real grip surface, never an experience card.
  bool begin(VrDemoLibraryPanel? panel, Node? hit, VrInputSource source) {
    if (panel == null || !panel.isMoveHandle(hit)) return false;
    if (active || panel.isMoving) return true;
    _panel = panel;
    _source = source;
    panel.setMoving(true);
    return true;
  }

  void release({bool reset = false}) {
    _panel?.setMoving(false);
    _panel = null;
    // Keep swallowing the held axes until the controller comes to rest.
    if (reset) _source = null;
  }

  void update({
    required double dt,
    required StereoHeadRig rig,
    required VrSpatialInputState gamepad,
    required RemoteControllerState phone,
    required Iterable<VrRoomPlane> Function()? planes,
  }) {
    if (!ownsAxes || !dt.isFinite || dt <= 0) return;
    if (byPhone && phone.isNeutralized) {
      release(reset: true);
      return;
    }
    double axis(double n) =>
        n.isFinite && n.abs() > .12 ? n.clamp(-1.0, 1.0) : 0;
    final x = axis(byPhone ? phone.turnRate : gamepad.lookX);
    final y = axis(byPhone ? phone.pitchRate : gamepad.lookY);
    final depth = axis(byPhone ? phone.stickY : gamepad.moveY);
    final panel = _panel;
    if (panel == null) {
      if (x == 0 &&
          y == 0 &&
          depth == 0 &&
          axis(byPhone ? phone.stickX : gamepad.moveX) == 0) {
        _source = null;
      }
      return;
    }
    if (x == 0 && y == 0 && depth == 0) return;
    final step = dt.clamp(0.0, .1);
    final target = panel.worldPosition;
    final away = target - rig.eyeCenter;
    away.y = 0;
    if (away.normalize() < .001) return;
    target
      ..addScaled(rig.screenRight, x * step * 1.25)
      ..addScaled(away, depth * step * 1.6);
    target.y += y * step;
    panel.moveWithWallSnap(
      targetPosition: target,
      viewerEye: rig.eyeCenter,
      planes: planes?.call() ?? const [],
    );
  }
}
