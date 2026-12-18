import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show VrStarfieldRequest;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('moonlight changes diffuse illumination independently of the star image', () {
    const existing = VrStarfieldRequest();
    const moon = VrStarfieldRequest(ambientRadiance: (r: .24, g: .32, b: .46));
    expect(existing.diffuseLightCoefficients(), isNull);
    expect(moon, isNot(existing));
    final coefficients = moon.diffuseLightCoefficients()!;
    expect(coefficients.length, 9);
    expect(coefficients[0].x * .28209479177387814, closeTo(.24, 1e-6));
    expect(coefficients.skip(1).every((v) => v.length2 == 0), isTrue);
  });

  test('uses the local clock at each phase boundary, including midnight', () {
    const mode = VrHomeLighting.automatic;
    for (final (hour, minute, phase) in [
      (0, 0, VrHomeLighting.night),
      (5, 59, VrHomeLighting.night),
      (6, 0, VrHomeLighting.dawn),
      (7, 59, VrHomeLighting.dawn),
      (8, 0, VrHomeLighting.day),
      (17, 59, VrHomeLighting.day),
      (18, 0, VrHomeLighting.dusk),
      (19, 59, VrHomeLighting.dusk),
      (20, 0, VrHomeLighting.night),
      (23, 59, VrHomeLighting.night),
    ]) {
      final local = DateTime(2026, 12, 10, hour, minute);
      expect(mode.at(local), phase);
      expect(mode.at(local.toUtc()), phase);
      expect(VrHomeLighting.day.at(local), VrHomeLighting.day);
    }
  });
}
