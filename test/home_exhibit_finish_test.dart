import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  test('gallery bevels keep the original footprint and a bounded mesh', () {
    const sizes = {
      'pedestal': [.55, .95, .45],
      'cabinet': [.56, 1.15, .46],
      'table': [.62, .95, .52],
      'island': [.68, .95, .52],
      'lab': [.58, .95, .46],
      'pillar': [.28, 1.95, .28],
      'lintel': [2.15, .26, .32],
    };
    final samples = VirtualHomeWorldBuilder.galleryStoneSamples();
    expect(samples.keys, unorderedEquals(sizes.keys));
    for (final entry in samples.entries) {
      final geometry = entry.value;
      final size = sizes[entry.key]!;
      expect(geometry.vertexCount, lessThanOrEqualTo(54), reason: entry.key);
      expect(geometry.triangleCount, lessThanOrEqualTo(64), reason: entry.key);
      expect(geometry.tangents.every((v) => v.isFinite), isTrue);

      final low = List.filled(3, double.infinity);
      final high = List.filled(3, double.negativeInfinity);
      var frontInset = 0.0;
      for (var i = 0; i < geometry.positions.length; i += 3) {
        for (var axis = 0; axis < 3; axis++) {
          final p = geometry.positions[i + axis];
          low[axis] = math.min(low[axis], p);
          high[axis] = math.max(high[axis], p);
        }
        // Front face must be inset from the side, unlike a flat cuboid.
        if ((geometry.positions[i + 2] - size[2] / 2).abs() < 1e-6) {
          frontInset = math.max(frontInset, geometry.positions[i].abs());
        }
      }
      for (var axis = 0; axis < 3; axis++) {
        expect(low[axis], closeTo(-size[axis] / 2, 1e-6), reason: entry.key);
        expect(high[axis], closeTo(size[axis] / 2, 1e-6), reason: entry.key);
      }
      expect(
        size[0] / 2 - frontInset,
        inInclusiveRange(.02, .04),
        reason: entry.key,
      );
    }
  });
}
