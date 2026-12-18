import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate/vrlizate.dart';
import 'package:vrlizate_home/src/spatial/vr_home_panel_input.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart';

RemoteControllerState _packet({
  bool a = false,
  bool b = false,
  bool grip = false,
  bool laser = false,
  bool pose = false,
  bool neutralized = false,
  double rightX = 0,
  double rightY = 0,
  double depth = 0,
}) => RemoteControllerState(
  orientation: vm.Quaternion.identity(),
  btnA: a,
  btnB: b,
  btnGrip: grip,
  laserSlideActive: laser,
  pointerPoseReady: pose,
  isNeutralized: neutralized,
  turnRate: rightX,
  pitchRate: rightY,
  stickY: depth,
);

void main() {
  late VrHomePanelInput bridge;
  late VrInputArbiter input;
  late VrSpatialInputState axes;
  final edges = <(VrInputType, bool)>[];

  setUp(() {
    bridge = VrHomePanelInput();
    input = VrInputArbiter();
    addTearDown(input.dispose);
    axes = VrSpatialInputState();
    edges.clear();
    input.addListener((e) {
      expect(e.source, VrInputSource.remotePhone);
      axes.handleEvent(e);
      if (e.type != VrInputType.navigate && e.type != VrInputType.pointerMove) {
        edges.add((e.type, e.active));
      }
    });
  });

  test('Home cedes sticks without replaying A or walking on close', () {
    final held = _packet(a: true);
    expect(bridge.route(input, held), isFalse);
    bridge.setVisible(true, held);
    expect(bridge.route(input, held), isTrue);
    expect(edges, isEmpty);
    final moving = _packet(rightX: .3, rightY: -.4, depth: .8);
    bridge.route(input, moving);
    expect([axes.lookX, axes.lookY, axes.moveY], [.3, -.4, .8]);
    expect(bridge.blocksMotion, isTrue);
    expect(bridge.route(input, held), isTrue);
    expect(bridge.route(input, held), isTrue);
    expect(edges, [(VrInputType.select, true)]);
    expect(bridge.route(input, _packet(a: true, b: true)), isTrue);
    expect(edges.last, (VrInputType.back, true));
    bridge.setVisible(false, moving);
    expect(bridge.route(input, moving), isFalse);
    expect(bridge.blocksMotion, isTrue);
    expect(bridge.route(input, _packet()), isFalse);
    expect(bridge.blocksMotion, isFalse);
  });

  test('laser grip respects posture and a watchdog cancels a held window', () {
    bridge.setVisible(true, _packet());
    bridge.route(input, _packet(grip: true, laser: true));
    expect(axes.pointerActive, isFalse);
    expect(edges, isEmpty);
    bridge.route(input, _packet());
    edges.clear();
    final valid = _packet(grip: true, laser: true, pose: true);
    bridge.route(input, valid);
    bridge.route(input, valid);
    expect(axes.pointerActive, isTrue);
    expect(edges, [(VrInputType.grip, true)]);
    var cancels = 0;
    input.addListener((e) {
      if (e.type == VrInputType.navigate &&
          e.data?['cancelGrab'] == true &&
          !e.active) {
        cancels++;
      }
    });
    bridge.route(input, _packet(neutralized: true));
    expect(axes.pointerActive, isFalse);
    expect(cancels, 1);
    bridge.route(input, valid);
    expect(edges, [
      (VrInputType.grip, true),
    ], reason: 'a held grip cannot replay');
    bridge.route(input, _packet());
    expect(edges.last, (VrInputType.grip, false));
  });
}
