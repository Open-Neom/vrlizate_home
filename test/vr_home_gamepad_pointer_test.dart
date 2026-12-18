import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate/vrlizate.dart';
import 'package:vrlizate_home/src/spatial/vr_home_input_policy.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show StereoHeadRig;

void main() {
  late VrHomeGamepadPolicy policy;
  late VrInputArbiter arbiter;
  late VrGamepadDriver driver;
  late StereoHeadRig rig;
  late List<vm.Vector3?> selections;
  late List<VrInputType> consumed;

  setUp(() {
    policy = VrHomeGamepadPolicy();
    rig = StereoHeadRig();
    selections = [];
    consumed = [];
    driver = VrGamepadDriver();
    arbiter = VrInputArbiter();
    addTearDown(arbiter.dispose);
    arbiter.attachDriver(driver);
    arbiter.addListener((event) {
      final action = policy.handle(event);
      if (event.handled) consumed.add(event.type);
      if (action == VrHomeGamepadAction.primary) {
        selections.add(policy.pointerRay(rig)?.direction.clone());
      }
    });
  });

  test(
    'VR-PARK keeps the reticle event and aims A and R2 from the current pose',
    () {
      driver.updatePointer(.5, 0, active: true);
      driver.updateButton(VrGamepadButton.a, true);
      driver.updateButton(VrGamepadButton.a, false);
      expect(selections.single!.dot(rig.screenRight), closeTo(.70710678, 1e-5));
      rig.setOrientation(.5, -.2);
      driver.updateTrigger(VrGamepadButton.r2, 1);
      driver.updateTrigger(VrGamepadButton.r2, .9);
      driver.updateTrigger(VrGamepadButton.r2, 0);
      driver.updateTrigger(VrGamepadButton.l2, 1);
      expect(selections, hasLength(2));
      expect(selections.last!.dot(rig.screenRight), closeTo(.70710678, 1e-5));
      expect(selections.last!.dot(rig.forward), closeTo(.70710678, 1e-5));
      expect(consumed, isNot(contains(VrInputType.pointerMove)));
      expect(consumed, contains(VrInputType.select));
      expect(arbiter.pool.inUseCount, 0);
    },
  );

  test(
    'Retro releases the pointer and keeps stick movement and gaze selection',
    () {
      driver.updatePointer(.5, -.2, active: true);
      expect(policy.pointerRay(rig), isNotNull);
      driver.updatePointer(0, 0, active: false);
      driver.updateStick(.8, 0);
      driver.updateButton(VrGamepadButton.a, true);
      expect(policy.motion.moveX, closeTo(.8, 1e-5));
      expect(selections.single, isNull);
    },
  );

  test('overlay and remote phone events cannot steal the gamepad pointer', () {
    driver.updatePointer(.5, 0, active: true);
    policy.motion.reset();
    for (final source in [VrInputSource.gamepad, VrInputSource.remotePhone]) {
      final event = arbiter.acquire(
        type: VrInputType.pointerMove,
        source: source,
        active: true,
        data: {'relativeToHead': true, 'laserX': .8, 'laserY': 0.0},
      );
      if (source == VrInputSource.gamepad) event.consume();
      expect(policy.handle(event), VrHomeGamepadAction.none);
      expect(policy.motion.pointerSource, isNull);
      arbiter.release(event);
    }
  });

  test('disconnect clears the pointer and the previous trigger hold', () {
    driver.updatePointer(-.5, 0, active: true);
    driver.updateTrigger(VrGamepadButton.r2, 1);
    policy.reset();
    driver.updateTrigger(VrGamepadButton.r2, 1);
    expect(selections, hasLength(2));
    expect(selections.first, isNotNull);
    expect(selections.last, isNull);
  });
}
