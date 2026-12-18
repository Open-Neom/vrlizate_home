import 'dart:ui' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/src/spatial/vr_demo_library_panel.dart';
import 'package:vrlizate_home/vrlizate_home_catalog.dart';

VrDemoLibraryEntry _entry(
  String id, {
  String? title,
  List<String> aliases = const [],
  List<String> tags = const [],
}) => VrDemoLibraryEntry(
  id: id,
  title: title ?? id,
  subtitle: 'Contenido del anfitrión',
  category: VrDemoLibraryCategory.learn,
  accent: 0xFF2299AA,
  icon: 'museum',
  featured: true,
  aliases: aliases,
  tags: tags,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'cover draws both title lines above the subtitle at 640 × 424',
    () async {
      final cover = await const VrLibraryArtwork(
        title: 'Museo Nuevo\nMonterrey',
        subtitle: 'Contenido del anfitrión',
        cover: true,
      ).rasterize();
      final background = await const VrLibraryArtwork(
        title: '',
        subtitle: 'Contenido del anfitrión',
        cover: true,
      ).rasterize();
      expect((cover.width, cover.height), (640, 424));
      final titleRows = <int>[];
      final stride = cover.width * 4;
      for (var y = 0; y < cover.height; y++) {
        final start = y * stride;
        for (var index = start; index < start + stride; index++) {
          if (cover.pixels[index] != background.pixels[index]) {
            titleRows.add(y);
            break;
          }
        }
      }
      expect(titleRows.any((y) => y >= 183 && y < 230), isTrue);
      expect(titleRows.any((y) => y >= 244 && y < 306), isTrue);
      expect(titleRows.every((y) => y < 306), isTrue);
    },
  );

  test('cover status stays legible over a pale catalog accent', () async {
    final cover = await const VrLibraryArtwork(
      title: 'Portales',
      badge: 'Instalado',
      cover: true,
      accent: Color(0xffffff99),
    ).rasterize();
    Color pixel(int x, int y) {
      final i = (y * cover.width + x) * 4;
      return Color.fromARGB(
        255,
        cover.pixels[i],
        cover.pixels[i + 1],
        cover.pixels[i + 2],
      );
    }

    final background = pixel(32, 142).computeLuminance();
    final lightest = [
      for (int y = 130; y < 164; y++)
        for (int x = 36; x < 230; x++) pixel(x, y).computeLuminance(),
    ].reduce((a, b) => a > b ? a : b);
    expect((lightest + .05) / (background + .05), greaterThan(7));
    expect((cover.width, cover.height), (640, 424));
  });

  test(
    'two hosts can use the same route without sharing inventory or focus',
    () {
      final first = VrDemoCatalog([
        _entry('museum', title: 'Museo de Oaxaca', aliases: ['legacy']),
        _entry('garden'),
      ]);
      final second = VrDemoCatalog([
        _entry('museum', title: 'Museo de Monterrey'),
      ]);
      final firstState = VrDemoLibraryState(
        catalog: first,
      ).focusRoute('legacy').moveFocus(VrLibraryDirection.right);
      final secondState = VrDemoLibraryState(catalog: second);

      expect(first.resolveRoute('legacy'), same(first.resolveRoute('museum')));
      expect(second.resolveRoute('legacy'), isNull);
      expect(firstState.focusedId, 'garden');
      expect(secondState.focusedEntry!.title, 'Museo de Monterrey');
      expect(first.entries.first.title, 'Museo de Oaxaca');
      expect(
        () => first.entries.add(_entry('injected')),
        throwsUnsupportedError,
      );
      expect(() => second.routeIds.add('injected'), throwsUnsupportedError);
    },
  );

  test('search, aliases and page navigation use only the injected catalog', () {
    final catalog = VrDemoCatalog([
      for (var i = 0; i < 14; i++)
        _entry(
          'room_$i',
          title: 'Colección $i',
          aliases: ['old_$i'],
          tags: ['arte'],
        ),
    ]);
    final state = VrDemoLibraryState(
      catalog: catalog,
    ).setCategory(VrDemoLibraryCategory.all).goToPage(2);
    expect(state.pageEntries.map((entry) => entry.id), ['room_12', 'room_13']);
    expect(state.focusRoute('old_3').focusedId, 'room_3');
    expect(state.search('coleccion arte 13').focusedId, 'room_13');
    expect(state.search('VRlizate ajedrez').resultCount, 0);
    expect(state.pageIndex, 2, reason: 'Snapshots remain immutable.');
  });

  test('ambiguous host aliases fail at catalog construction', () {
    expect(
      () => VrDemoCatalog([
        _entry('one', aliases: ['shared']),
        _entry('two', aliases: ['shared']),
      ]),
      throwsStateError,
    );
    expect(
      () => VrDemoCatalog([
        _entry('one'),
        _entry('two', aliases: ['one']),
      ]),
      throwsStateError,
    );
  });

  test(
    'an empty host catalog is navigable without inventing an experience',
    () {
      final state = VrDemoLibraryState(catalog: VrDemoCatalog(const []));
      expect(state.pageCount, 0);
      expect(state.focusedEntry, isNull);
      expect(state.moveFocus(VrLibraryDirection.right).focusedId, isNull);
      expect(state.goToPage(500).pageEntries, isEmpty);
      expect(state.search('anything').pageEntries, isEmpty);
    },
  );
}
