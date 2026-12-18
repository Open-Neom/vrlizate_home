import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show VrTextBitmap;

import '../../utils/constants/vr_home_constants.dart';
import 'home_architecture_batch.dart';
import 'home_lobby_layout.dart';

/// One vertex-colored mesh for the whole PC, including the keyboard.
abstract final class HomeRetroMuseum {
  static const _width = 1.64;
  static const _depth = 1.12;

  // Physics uses axis-aligned boxes. Split diagonal plinths into strips
  // so their bounding corners do not block the approach to the keyboard.
  static Iterable<HomeLobbyBox> footprint(HomeExhibit exhibit) sync* {
    final c = math.cos(exhibit.yaw), s = math.sin(exhibit.yaw);
    final count = (c * s).abs() < .001 ? 1 : 4;
    final strip = _width / count;
    for (var i = 0; i < count; i++) {
      final x = (i + .5) * strip - _width / 2;
      yield HomeLobbyBox(
        '${exhibit.id}_footprint_$i',
        x: exhibit.x + c * x,
        y: .48,
        z: exhibit.z - s * x,
        width: c.abs() * strip + s.abs() * _depth,
        height: .96,
        depth: s.abs() * strip + c.abs() * _depth,
        finish: HomeLobbyFinish.trim,
      );
    }
  }

  static HomeArchitectureBatch cabinet(int accent) {
    const steel = 0xFF313442, edge = 0xFF696779, ink = 0xFF131523;
    const plastic = 0xFFE2D5B9, shadow = 0xFF968F81;
    final boxes = <HomeLobbyBox>[];
    void add(
      String name,
      int color,
      double x,
      double y,
      double z,
      double w,
      double h,
      double d, {
      bool bevel = false,
    }) {
      boxes.add(
        HomeLobbyBox(
          name,
          x: x,
          y: y,
          z: z,
          width: w,
          height: h,
          depth: d,
          color: color,
          finish: HomeLobbyFinish.trim,
          shape: bevel ? HomeLobbyShape.beveledBox : HomeLobbyShape.cuboid,
        ),
      );
    }

    // Plinth, recessed trim and two uprights supporting the marquee.
    add('foot', ink, 0, .06, 0, _width, .12, _depth, bevel: true);
    add('inlay', accent, 0, .125, 0, 1.48, .03, 1);
    add('plinth', steel, 0, .5, 0, 1.46, .72, .98, bevel: true);
    for (final side in [-1, 1]) {
      add('rail', edge, side * .68, .49, .49, .024, .66, .018);
      add('support', steel, side * .69, 1.45, -.408, .09, 1.12, .12);
      add('stripe', accent, side * .69, 1.49, -.343, .03, 1, .014);
    }
    add('rim', accent, 0, .87, 0, 1.53, .03, 1.03);
    add('desk', ink, 0, .925, 0, _width, .08, _depth, bevel: true);
    add('frame', steel, 0, 2.4, -.36, 2.5, .96, .2, bevel: true);

    // Horizontal desktop case with floppy drive, power LED and CRT.
    add('desktop', plastic, 0, 1.055, -.08, 1.12, .18, .61, bevel: true);
    add('drive', shadow, .26, 1.06, .228, .43, .101, .012);
    add('slot', ink, .26, 1.069, .238, .35, .023, .012);
    add('led', 0xFF4FD5A4, -.415, 1.06, .229, .07, .035, .014);
    add('swivel', shadow, 0, 1.174, -.08, .65, .065, .42, bevel: true);
    add('tube', shadow, 0, 1.55, -.2, .82, .62, .4, bevel: true);
    add('monitor', plastic, 0, 1.55, .092, .996, .71, .24, bevel: true);
    add('bezel', ink, 0, 1.56, .21, .85, .596, .04, bevel: true);

    add('keyboard', shadow, .105, .99, .39, .93, .05, .25, bevel: true);
    for (var row = 0; row < 3; row++) {
      for (var k = 0; k < 12; k++) {
        add(
          'key',
          k == 0 && row == 0 ? accent : plastic,
          .505 - .071 * k - row * .01,
          1.023,
          .306 + row * .05,
          .064,
          .021,
          .044,
        );
      }
    }
    add('space', plastic, .12, 1.023, .465, .388, .021, .05);
    add('mouse', plastic, -.537, .999, .39, .131, .072, .197, bevel: true);
    return HomeArchitectureBatch.group(boxes).single;
  }
}

/// Fixed-size unlit textures. Rasterized only when mounting the exhibit.
enum RetroMuseumFace {
  marquee(1024, 368, 2.4, -.253, .86),
  screen(512, 352, 1.56, .236, .54);

  const RetroMuseumFace(
    this.pxWidth,
    this.pxHeight,
    this.y,
    this.z,
    this.height,
  );
  final int pxWidth, pxHeight;
  final double y, z, height;

  Future<VrTextBitmap> rasterize(HomeRetroDisplay display) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final w = pxWidth.toDouble(), h = pxHeight.toDouble();
    const paper = Color(0xFFFFF5DC), amber = Color(0xFFFFB05C);
    const ink = Color(0xFF130F1A);
    final paint = Paint();

    void line(
      String text,
      double centerY,
      double size,
      Color color, {
      double spacing = 0,
    }) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: VrHomeConstants.robotoFontFamily,
            color: color,
            fontSize: size,
            fontWeight: FontWeight.w900,
            letterSpacing: spacing,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final scale = math.min(1.0, (w - 64) / math.max(1, painter.width));
      canvas.save();
      canvas.translate(w / 2, centerY);
      canvas.scale(scale);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
      painter.dispose();
    }

    canvas.drawColor(ink, BlendMode.src);
    if (this == marquee) {
      // Warm side rails and a restrained museum accession line.
      for (final x in [0.0, w - 10]) {
        canvas.drawRect(Rect.fromLTWH(x, 0, 10, h), paint..color = amber);
      }
      line(display.collection, 47, 36, amber, spacing: 4);
      line(display.headline, 172, 186, paper, spacing: 9);
      line(display.caption, 309, 55, paper);
    } else {
      // Original scanline sunset and receding grid, drawn directly on the CRT.
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, 174));
      paint.shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(0, 208),
        const [Color(0xFFFFD67C), Color(0xFFFF4935), Color(0xFF9C1847)],
        const [0, .55, 1],
      );
      canvas.drawCircle(const Offset(256, 140), 120, paint);
      paint.shader = null;
      paint.color = ink;
      for (var y = 77.0; y < 174; y += 17) {
        canvas.drawRect(Rect.fromLTWH(0, y, w, y / 23), paint);
      }
      canvas.restore();
      paint
        ..color = const Color(0xFFB73840)
        ..strokeWidth = 2;
      for (var i = -8; i <= 8; i++) {
        canvas.drawLine(
          Offset(256 + i * 28, 174),
          Offset(256 + i * 91, 263),
          paint,
        );
      }
      for (final y in [174.0, 184.0, 202.0, 233.0]) {
        canvas.drawLine(Offset(0, y), Offset(w, y), paint);
      }
      canvas.drawRect(Rect.fromLTWH(0, 262, w, 90), paint..color = amber);
      line(display.action, 307, 43, ink);
    }

    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(pxWidth, pxHeight);
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return VrTextBitmap(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          pxWidth,
          pxHeight,
        );
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }
}
