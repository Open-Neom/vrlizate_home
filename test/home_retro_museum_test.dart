import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/src/spatial/home_retro_museum.dart';

void main() {
  test('retro cabinet is one bounded batch with finite vertex data', () {
    final mesh = HomeRetroMuseum.cabinet(
      0xFFFF4422,
    ).build(defaultColor: 0xFFFFFFFF);
    expect(mesh.indices.length ~/ 3, inInclusiveRange(1, 1500));
    expect(mesh.positions.every((x) => x.isFinite), isTrue);
    expect(mesh.tangents.every((x) => x.isFinite), isTrue);
    expect(
      mesh.indices.every((i) => i >= 0 && i < mesh.positions.length ~/ 3),
      isTrue,
    );
  });

  testWidgets(
    'marquee and CRT are distinct, legible textures before GPU upload',
    (tester) async {
      const copy = (
        collection: 'Museo',
        headline: 'PC',
        caption: 'Una historia para jugar',
        action: 'Iniciar',
      );
      for (final face in RetroMuseumFace.values) {
        final bitmap = (await tester.runAsync(() => face.rasterize(copy)))!;
        expect(bitmap.width, face.pxWidth);
        expect(bitmap.height, face.pxHeight);
        expect(bitmap.pixels.length, bitmap.width * bitmap.height * 4);
        final colors = bitmap.pixels.buffer.asUint32List().toSet();
        expect(colors.length, greaterThan(2));
        final width = face.height * bitmap.aspect;
        expect(width, lessThan(face == RetroMuseumFace.screen ? .85 : 2.5));
      }
    },
  );
}
