import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/src/spatial/home_architecture_batch.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  final layout = HomeEcosystemLayout(
    VrHomeEcosystemRoom.defaults,
    topology: HomePlazaTopology.distributedCruciform,
  );
  final ramps = layout.elevations
      .where((zone) => zone.kind == HomeWalkableElevationKind.ramp)
      .toList();

  for (final baked in [false, true]) {
    for (final color in [0xFFE5DDD0, 0xFF474354]) {
      test(
        'both ramp landings contrast with the floor ($color, baked=$baked)',
        () {
          expect(ramps, hasLength(4));
          for (final ramp in ramps) {
            final original = HomeWalkableElevation.ramp(
              minX: ramp.minX,
              maxX: ramp.maxX,
              minZ: ramp.minZ,
              maxZ: ramp.maxZ,
              axis: ramp.axis,
              startElevationMeters: ramp.startElevationMeters,
              endElevationMeters: ramp.endElevationMeters,
            );
            HomeArchitectureMeshData build(HomeWalkableElevation surface) =>
                HomeArchitectureBatch.buildElevationSurfaces(
                  elevations: [surface],
                  color: color,
                  bakedVertexShading: baked,
                  architecturalContactAo: true,
                )!;
            final mesh = build(ramp);
            final plain = build(original);

            expect(mesh.indices.length, plain.indices.length);
            expect(mesh.positions.length, plain.positions.length + 4 * 3);
            final alongX = ramp.axis == HomeElevationAxis.posX;
            final start = alongX ? ramp.minX : ramp.minZ;
            final end = alongX ? ramp.maxX : ramp.maxZ;
            var markedTriangles = 0;
            final terminals = <bool>{};

            for (var i = 0; i < mesh.indices.length; i += 3) {
              var markedCorners = 0;
              var center = 0.0;
              for (var j = i; j < i + 3; j++) {
                final a = mesh.indices[j], b = plain.indices[j];
                for (var axis = 0; axis < 3; axis++) {
                  expect(
                    mesh.positions[a * 3 + axis],
                    plain.positions[b * 3 + axis],
                  );
                  expect(
                    mesh.normals[a * 3 + axis],
                    plain.normals[b * 3 + axis],
                  );
                }
                center += mesh.positions[a * 3 + (alongX ? 0 : 2)] / 3;
                final luminance = _luminance(mesh, a);
                final base = _luminance(plain, b);
                if (luminance != base) {
                  final contrast = (luminance + 0.05) / (base + 0.05);
                  expect(
                    color == 0xFFE5DDD0 ? 1 / contrast : contrast,
                    greaterThan(2.5),
                  );
                  expect(mesh.normals[a * 3 + 1], greaterThan(0.7));
                  markedCorners++;
                }
              }
              final t = (center - start) / (end - start);
              final top = mesh.normals[mesh.indices[i] * 3 + 1] > 0.7;
              final atLanding = top && (t < 1 / 12 || t > 11 / 12);
              expect(markedCorners, atLanding ? 3 : 0, reason: ramp.id);
              if (atLanding) {
                markedTriangles++;
                terminals.add(t < 0.5);
              }
            }
            expect(markedTriangles, 4);
            expect(terminals, {true, false});
          }
        },
      );
    }
  }
}

double _luminance(HomeArchitectureMeshData mesh, int vertex) {
  final offset = vertex * 4;
  return mesh.colors[offset] * .2126 +
      mesh.colors[offset + 1] * .7152 +
      mesh.colors[offset + 2] * .0722;
}
