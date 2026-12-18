import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_home/src/spatial/laser_pointer_node.dart';

void main() {
  group('LaserPointerNode full 3D laser beam line', () {
    test('computeBeamLength scales precisely to hit surface and defaults to beamLength on miss', () {
      final origin = vm.Vector3(0.2, 1.3, -0.3);
      expect(
        LaserPointerNode.computeBeamLength(origin: origin, hitPoint: null),
        LaserPointerNode.beamLength,
      );

      final hit3m = origin + vm.Vector3(0, 0, -3.0);
      expect(
        LaserPointerNode.computeBeamLength(origin: origin, hitPoint: hit3m),
        closeTo(3.0 - LaserPointerNode.beamStartOffset, 1e-5),
      );

      // Very close surfaces stay clamped safely above 0.12 m
      final nearHit = origin + vm.Vector3(0, 0, -0.05);
      expect(
        LaserPointerNode.computeBeamLength(origin: origin, hitPoint: nearHit),
        closeTo(0.12, 1e-5),
      );

      // Far hits clamp cleanly to 18.0 m
      final farHit = origin + vm.Vector3(0, 0, -30.0);
      expect(
        LaserPointerNode.computeBeamLength(origin: origin, hitPoint: farHit),
        closeTo(18.0, 1e-5),
      );
    });

    test('reticleRadius scales smoothly with distance and shrinks on trigger press', () {
      final at4m = LaserPointerNode.reticleRadius(4.0);
      final pressed = LaserPointerNode.reticleRadius(4.0, pressed: true);
      expect(at4m, closeTo(4.0 * LaserPointerNode.reticleRadiusPerMeter, 1e-6));
      expect(pressed, closeTo(at4m * LaserPointerNode.reticlePressedScale, 1e-6));
    });
  });
}
