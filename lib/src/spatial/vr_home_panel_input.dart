import 'package:vrlizate/vrlizate.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart';

/// Hands the phone to the active spatial surface. Home normally consumes its
/// own stick and button snapshots outside the stereo scene's input arbiter.
class VrHomePanelInput {
  bool _visible = false, _waitForNeutral = false;
  bool _a = false, _b = false, _grip = false;
  final _pointer = <String, dynamic>{};
  final _axes = <String, dynamic>{};

  bool get visible => _visible;
  bool get blocksMotion => _visible || _waitForNeutral;

  static bool _moving(RemoteControllerState s) =>
      s.stickX.abs() > .015 ||
      s.stickY.abs() > .015 ||
      s.turnRate.abs() > .015 ||
      s.pitchRate.abs() > .015;

  void setVisible(bool open, RemoteControllerState state) {
    _visible = open;
    _waitForNeutral = !open && _moving(state);
    _a = state.btnA;
    _b = state.btnB || state.isActionPressed;
    _grip = state.btnGrip;
  }

  void disconnect(VrInputArbiter input) {
    _waitForNeutral = false;
    if (!_visible) return;
    input.emit(
      type: VrInputType.navigate,
      source: VrInputSource.remotePhone,
      data: const {'cancelGrab': true},
      active: false,
    );
    input.emit(
      type: VrInputType.pointerMove,
      source: VrInputSource.remotePhone,
      active: false,
    );
  }

  /// True means no button, gaze or locomotion in Home may use this packet,
  /// even when this very press closes the surface.
  bool route(VrInputArbiter input, RemoteControllerState state) {
    if (!_visible) {
      if (!state.isNeutralized && !_moving(state)) _waitForNeutral = false;
      return false;
    }
    if (state.isNeutralized) {
      disconnect(input);
      return true;
    }
    final pointing = VrPhonePointerPolicy.isPointing(state);
    VrPhonePointerPolicy.writePayload(_pointer, state);
    input.emit(
      type: VrInputType.pointerMove,
      source: VrInputSource.remotePhone,
      data: _pointer,
      active: pointing,
    );
    _axes
      ..['stickX'] = state.stickX
      ..['stickY'] = state.stickY
      ..['lookX'] = state.turnRate
      ..['lookY'] = state.pitchRate;
    input.emit(
      type: VrInputType.navigate,
      source: VrInputSource.remotePhone,
      data: _axes,
      active: _moving(state),
    );
    final back = state.btnB || state.isActionPressed;
    if (back && !_b) {
      input.emit(type: VrInputType.back, source: VrInputSource.remotePhone);
    } else if (state.btnGrip != _grip &&
        (!state.btnGrip ||
            (!back && !state.btnA && (!state.laserSlideActive || pointing)))) {
      input.emit(
        type: VrInputType.grip,
        source: VrInputSource.remotePhone,
        active: state.btnGrip,
      );
    } else if (state.btnA && !_a && !state.btnGrip && !back) {
      input.emit(type: VrInputType.select, source: VrInputSource.remotePhone);
    }
    _a = state.btnA;
    _b = back;
    _grip = state.btnGrip;
    return true;
  }
}
