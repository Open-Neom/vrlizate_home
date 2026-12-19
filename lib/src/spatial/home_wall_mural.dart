import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show VrTextBitmap;

/// A single article, regional event, or open-knowledge entry rendered onto an
/// architectural [HomeWallMural] and inspectable inside VR or the VR Browser.
class HomeWallMuralItem {
  const HomeWallMuralItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.url,
    this.summary = '',
  });

  final String title;
  final String subtitle;
  final String category;
  final String url;
  final String summary;

  @override
  bool operator ==(Object other) =>
      other is HomeWallMuralItem &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.category == category &&
      other.url == url &&
      other.summary == summary;

  @override
  int get hashCode => Object.hash(title, subtitle, category, url, summary);
}

/// Visual editorial layout rendered onto a [HomeWallMural].
enum HomeWallMuralStyle {
  /// Default 2×2 editorial grid for regional news, local events, & open web.
  editorialFeed,

  /// Visual illustrated wall guide teaching hand-tracking gestures (Pinch &
  /// Anjali vMudra) right in front of the smartphone camera.
  handGestureGuide,
}

/// An architectural 3D media wall mounted directly onto a Home/Nexus wall bay.
///
/// Displays live regional headlines, local events, or open cultural feeds right
/// inside the 3D space so visitors can consume content in-world and jump into
/// the VR Stereo Browser or Handheld Console mode with one click.
class HomeWallMural {
  const HomeWallMural({
    required this.id,
    required this.badge,
    required this.title,
    required this.regionLabel,
    required this.x,
    required this.y,
    required this.z,
    required this.yaw,
    required this.items,
    required this.moreUrl,
    this.width = 4.2,
    this.height = 2.36,
    this.accentColor = 0xFF00E5FF,
    this.footerHint = 'A / Láser · Leer aquí o abrir en Browser VR / Consola',
    this.standHeight = 0.0,
    this.style = HomeWallMuralStyle.editorialFeed,
  });

  final String id;
  final String badge;
  final String title;
  final String regionLabel;
  final double x;
  final double y;
  final double z;
  final double yaw;
  final double width;
  final double height;
  final int accentColor;
  final String footerHint;
  final List<HomeWallMuralItem> items;
  final String moreUrl;

  /// Optional height of slender architectural floor-to-frame pedestal struts
  /// anchoring freestanding bay murals cleanly down to `y = 0`.
  final double standHeight;
  final HomeWallMuralStyle style;

  HomeWallMural copyWith({
    String? badge,
    String? title,
    String? regionLabel,
    List<HomeWallMuralItem>? items,
    String? moreUrl,
    int? accentColor,
    String? footerHint,
    HomeWallMuralStyle? style,
  }) => HomeWallMural(
    id: id,
    badge: badge ?? this.badge,
    title: title ?? this.title,
    regionLabel: regionLabel ?? this.regionLabel,
    x: x,
    y: y,
    z: z,
    yaw: yaw,
    width: width,
    height: height,
    accentColor: accentColor ?? this.accentColor,
    footerHint: footerHint ?? this.footerHint,
    items: items ?? this.items,
    moreUrl: moreUrl ?? this.moreUrl,
    standHeight: standHeight,
    style: style ?? this.style,
  );
}

/// High-DPI CPU rasterizer that paints a crisp editorial board for a
/// [HomeWallMural] onto a reusable RGBA [VrTextBitmap] (zero per-frame GPU cost).
abstract final class HomeWallMuralRaster {
  static Future<VrTextBitmap> rasterize(
    HomeWallMural mural, {
    int widthPx = 1152,
    int heightPx = 648,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, widthPx.toDouble(), heightPx.toDouble()),
    );
    final w = widthPx.toDouble();
    final h = heightPx.toDouble();
    final accent = Color(mural.accentColor);

    // 1. Deep architectural midnight-obsidian glass backdrop with soft header glow.
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, h),
        const [Color(0xFF0A1424), Color(0xFF101D32), Color(0xFF09111E)],
        const [0.0, 0.55, 1.0],
      );
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bgPaint);

    final glowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.16, h * 0.08),
        w * 0.52,
        [accent.withValues(alpha: 0.24), accent.withValues(alpha: 0.0)],
      );
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.5), glowPaint);

    // Subtle crisp champagne-accent border framing the editorial screen.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(10, 10, w - 20, h - 20),
        const Radius.circular(18),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = accent.withValues(alpha: 0.65),
    );

    // 2. Top header bar: Live badge pill + Region tag + Editorial Title.
    const padX = 40.0;
    const headerTop = 30.0;

    final badgeText = mural.badge.toUpperCase();
    final badgePainter = _layoutText(
      badgeText,
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: const Color(0xFF06111D),
      maxWidth: w * 0.45,
      maxLines: 1,
    );
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        padX,
        headerTop,
        badgePainter.width + 32,
        badgePainter.height + 12,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(badgeRect, Paint()..color = accent);
    badgePainter.paint(canvas, const Offset(padX + 16, headerTop + 6));

    // Region chip on the top-right.
    final regionPainter = _layoutText(
      '📍 ${mural.regionLabel}',
      fontSize: 21,
      fontWeight: FontWeight.w700,
      color: const Color(0xFFE2ECF8),
      maxWidth: w * 0.46,
      maxLines: 1,
    );
    final regionRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        w - padX - regionPainter.width - 30,
        headerTop - 1,
        regionPainter.width + 30,
        regionPainter.height + 14,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(
      regionRect,
      Paint()..color = const Color(0xFF1A2C44),
    );
    canvas.drawRRect(
      regionRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = accent.withValues(alpha: 0.45),
    );
    regionPainter.paint(
      canvas,
      Offset(w - padX - regionPainter.width - 15, headerTop + 6),
    );

    // Main mural headline.
    final titlePainter = _layoutText(
      mural.title,
      fontSize: 38,
      fontWeight: FontWeight.w900,
      color: const Color(0xFFF8FAFC),
      maxWidth: w - padX * 2,
      maxLines: 1,
    );
    titlePainter.paint(canvas, const Offset(padX, headerTop + 48));

    // Divider line under header.
    const listTop = 136.0;
    canvas.drawLine(
      Offset(padX, listTop - 10),
      Offset(w - padX, listTop - 10),
      Paint()
        ..color = accent.withValues(alpha: 0.35)
        ..strokeWidth = 2.0,
    );

    // 3. Body layout: either illustrated hand-gesture guide OR 2×2 news grid.
    const footerH = 60.0;
    final gridBottom = h - footerH - 18;
    final gridH = gridBottom - listTop;
    if (mural.style == HomeWallMuralStyle.handGestureGuide) {
      _paintHandGestureGuideBody(
        canvas: canvas,
        mural: mural,
        accent: accent,
        left: padX,
        top: listTop,
        width: w - padX * 2,
        height: gridH,
      );
    } else {
      final visible = mural.items.take(4).toList(growable: false);
      const gapX = 22.0;
      const gapY = 18.0;
      final cardW = (w - padX * 2 - gapX) * 0.5;
      final cardH = (gridH - gapY) * 0.5;

      for (var i = 0; i < visible.length; i++) {
        final item = visible[i];
        final col = i % 2;
        final row = i ~/ 2;
        final cx = padX + col * (cardW + gapX);
        final cy = listTop + row * (cardH + gapY);

        final cardRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(cx, cy, cardW, cardH),
          const Radius.circular(14),
        );
        canvas.drawRRect(
          cardRect,
          Paint()..color = const Color(0xFF14243B),
        );
        canvas.drawRRect(
          cardRect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = const Color(0xFF28415F),
        );

        // Left vertical accent ribbon.
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx + 10, cy + 16, 6, cardH - 32),
            const Radius.circular(3),
          ),
          Paint()..color = accent,
        );

        // Category label + index.
        final catPainter = _layoutText(
          '0${i + 1} · ${item.category.toUpperCase()}',
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: accent,
          maxWidth: cardW - 44,
          maxLines: 1,
        );
        catPainter.paint(canvas, Offset(cx + 28, cy + 16));

        // Article / event headline (up to 3 crisp lines).
        final headPainter = _layoutText(
          item.title,
          fontSize: 25,
          fontWeight: FontWeight.w800,
          color: const Color(0xFFF8FAFC),
          maxWidth: cardW - 44,
          maxLines: 3,
        );
        headPainter.paint(canvas, Offset(cx + 28, cy + 44));

        // Source / date / venue metadata pinned near card bottom.
        final metaPainter = _layoutText(
          item.subtitle,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: const Color(0xFFA9C1DB),
          maxWidth: cardW - 44,
          maxLines: 1,
        );
        metaPainter.paint(
          canvas,
          Offset(cx + 28, cy + cardH - metaPainter.height - 16),
        );
      }
    }

    // 4. Bottom action bar inviting in-world reading OR VR Browser / Console mode.
    final footerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(padX, h - footerH - 6, w - padX * 2, 46),
      const Radius.circular(12),
    );
    canvas.drawRRect(
      footerRect,
      Paint()..color = accent.withValues(alpha: 0.16),
    );
    canvas.drawRRect(
      footerRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = accent.withValues(alpha: 0.55),
    );
    final footerPainter = _layoutText(
      '⚡ ${mural.footerHint}',
      fontSize: 21,
      fontWeight: FontWeight.w800,
      color: const Color(0xFFF8FAFC),
      maxWidth: w - padX * 2 - 36,
      maxLines: 1,
    );
    footerPainter.paint(
      canvas,
      Offset(
        padX + 18,
        h - footerH - 6 + (46 - footerPainter.height) * 0.5,
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(widthPx, heightPx);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bytes == null) {
        throw StateError('Failed to rasterize HomeWallMural ${mural.id}');
      }
      return VrTextBitmap(
        Uint8List.fromList(bytes.buffer.asUint8List()),
        widthPx,
        heightPx,
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  static void _paintHandGestureGuideBody({
    required Canvas canvas,
    required HomeWallMural mural,
    required Color accent,
    required double left,
    required double top,
    required double width,
    required double height,
  }) {
    // Prominent hero instruction banner right at the top of the mural body.
    const bannerH = 56.0;
    final bannerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, width, bannerH),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      bannerRect,
      Paint()..color = const Color(0xFF17304B),
    );
    canvas.drawRRect(
      bannerRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = accent.withValues(alpha: 0.75),
    );
    final bannerText = _layoutText(
      '🖐️ Crea esta posición con tu mano frente a tu smartphone para controlar VRlizate sin mandos',
      fontSize: 23,
      fontWeight: FontWeight.w800,
      color: const Color(0xFFFFF8DC),
      maxWidth: width - 36,
      maxLines: 1,
    );
    bannerText.paint(
      canvas,
      Offset(left + 18, top + (bannerH - bannerText.height) * 0.5),
    );

    // Three tall illustrated gesture cards side-by-side.
    final cardsTop = top + bannerH + 16;
    final cardH = height - bannerH - 16;
    const gap = 18.0;
    final cardW = (width - gap * 2) / 3;
    final items = mural.items;

    const cardColors = <Color>[
      Color(0xFF00E5FF),
      Color(0xFFFBBF24),
      Color(0xFF34D399),
    ];

    for (var i = 0; i < 3; i++) {
      final cx = left + i * (cardW + gap);
      final colAccent = cardColors[i];
      final cardRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx, cardsTop, cardW, cardH),
        const Radius.circular(16),
      );
      canvas.drawRRect(cardRect, Paint()..color = const Color(0xFF132238));
      canvas.drawRRect(
        cardRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = colAccent.withValues(alpha: 0.55),
      );

      // Illustrated gesture diagram stage in upper half of card.
      final stageRect = Rect.fromLTWH(cx + 16, cardsTop + 16, cardW - 32, 168);
      canvas.drawRRect(
        RRect.fromRectAndRadius(stageRect, const Radius.circular(12)),
        Paint()..color = const Color(0xFF0A1424),
      );
      _paintGestureIllustration(
        canvas: canvas,
        stage: stageRect,
        variant: i,
        accent: colAccent,
      );

      // Gesture title + clear how-to copy.
      final item = i < items.length ? items[i] : null;
      final stepTitle = item?.title ??
          switch (i) {
            0 => '1. Pellizco (Pinch)',
            1 => '2. Dos Palmas (Anjali)',
            _ => '3. Apunta y Camina',
          };
      final stepDesc = item?.summary ??
          switch (i) {
            0 =>
              'Une pulgar e índice frente a la cámara para abrir murales, portales o menús.',
            1 =>
              'Junta ambas palmas frente a tu smartphone para abrir o guardar el Menú 3D.',
            _ =>
              'Mantén tu mano a 30–50 cm de la cámara. Entra al Santuario vMudras para practicar.',
          };

      final titleP = _layoutText(
        stepTitle,
        fontSize: 23,
        fontWeight: FontWeight.w900,
        color: colAccent,
        maxWidth: cardW - 32,
        maxLines: 1,
      );
      titleP.paint(canvas, Offset(cx + 16, cardsTop + 198));

      final descP = _layoutText(
        stepDesc,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        color: const Color(0xFFE2ECF8),
        maxWidth: cardW - 32,
        maxLines: 4,
      );
      descP.paint(canvas, Offset(cx + 16, cardsTop + 232));
    }
  }

  static void _paintGestureIllustration({
    required Canvas canvas,
    required Rect stage,
    required int variant,
    required Color accent,
  }) {
    final cx = stage.center.dx;
    final cy = stage.center.dy;

    // Smartphone camera frame on the left edge of the stage showing FOV cone.
    final phoneRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(stage.left + 16, cy - 36, 28, 72),
      const Radius.circular(6),
    );
    canvas.drawRRect(phoneRect, Paint()..color = const Color(0xFF1F3552));
    canvas.drawRRect(
      phoneRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFF94A3B8),
    );
    // Camera lens dot.
    canvas.drawCircle(
      Offset(stage.left + 38, cy - 18),
      4.5,
      Paint()..color = accent,
    );
    // Translucent camera vision cone toward the hand gesture.
    final cone = Path()
      ..moveTo(stage.left + 44, cy - 18)
      ..lineTo(stage.right - 22, stage.top + 14)
      ..lineTo(stage.right - 22, stage.bottom - 14)
      ..close();
    canvas.drawPath(
      cone,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(stage.left + 44, cy),
          Offset(stage.right - 20, cy),
          [accent.withValues(alpha: 0.24), accent.withValues(alpha: 0.02)],
        ),
    );

    final hx = cx + 30;
    final stroke = Paint()
      ..color = const Color(0xFFF8FAFC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final glowStroke = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    if (variant == 0) {
      // Variant 0: PINCH (thumb + index tips meeting inside a glowing halo).
      // Palm & wrist silhouette.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(hx + 24, cy + 28), width: 46, height: 50),
          const Radius.circular(18),
        ),
        Paint()..color = const Color(0xFF284664),
      );
      // Raised middle/ring/pinky fingers gently fanned behind.
      canvas.drawLine(Offset(hx + 22, cy + 4), Offset(hx + 34, cy - 42), stroke);
      canvas.drawLine(Offset(hx + 34, cy + 8), Offset(hx + 52, cy - 34), stroke);
      canvas.drawLine(Offset(hx + 42, cy + 16), Offset(hx + 62, cy - 16), stroke);
      // Curved index finger & thumb forming a crisp "O" pinch ring.
      final indexArc = Path()
        ..moveTo(hx + 10, cy + 6)
        ..quadraticBezierTo(hx - 14, cy - 34, hx - 26, cy - 2);
      final thumbArc = Path()
        ..moveTo(hx + 4, cy + 32)
        ..quadraticBezierTo(hx - 24, cy + 28, hx - 26, cy - 2);
      canvas.drawPath(indexArc, stroke);
      canvas.drawPath(thumbArc, stroke);
      // Glowing cyan pinch contact ring right where index & thumb meet!
      canvas.drawCircle(
        Offset(hx - 26, cy - 2),
        16,
        Paint()..color = accent.withValues(alpha: 0.28),
      );
      canvas.drawCircle(Offset(hx - 26, cy - 2), 16, glowStroke);
      canvas.drawCircle(Offset(hx - 26, cy - 2), 6, Paint()..color = accent);
    } else if (variant == 1) {
      // Variant 1: ANJALI MUDRA (two glowing symmetric palms pressed together).
      final leftHand = Path()
        ..moveTo(hx - 4, cy + 48)
        ..lineTo(hx - 26, cy + 18)
        ..quadraticBezierTo(hx - 24, cy - 22, hx - 4, cy - 52)
        ..close();
      final rightHand = Path()
        ..moveTo(hx + 4, cy + 48)
        ..lineTo(hx + 26, cy + 18)
        ..quadraticBezierTo(hx + 24, cy - 22, hx + 4, cy - 52)
        ..close();
      canvas.drawPath(leftHand, Paint()..color = const Color(0xFF284664));
      canvas.drawPath(rightHand, Paint()..color = const Color(0xFF284664));
      canvas.drawPath(leftHand, stroke);
      canvas.drawPath(rightHand, stroke);
      // Golden vertical symmetry radiance between the two palms.
      canvas.drawLine(Offset(hx, cy - 56), Offset(hx, cy + 52), glowStroke);
      canvas.drawCircle(
        Offset(hx, cy - 4),
        34,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = accent.withValues(alpha: 0.65),
      );
    } else {
      // Variant 2: OPEN HAND / POINTING RAY (open palm facing smartphone).
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(hx + 4, cy + 22), width: 48, height: 52),
          const Radius.circular(18),
        ),
        Paint()..color = const Color(0xFF284664),
      );
      // 5 clearly articulated glowing fingers.
      canvas.drawLine(Offset(hx - 18, cy + 16), Offset(hx - 36, cy - 4), stroke);
      canvas.drawLine(Offset(hx - 12, cy - 2), Offset(hx - 16, cy - 50), stroke);
      canvas.drawLine(Offset(hx + 2, cy - 4), Offset(hx + 2, cy - 56), stroke);
      canvas.drawLine(Offset(hx + 16, cy - 2), Offset(hx + 22, cy - 48), stroke);
      canvas.drawLine(Offset(hx + 24, cy + 8), Offset(hx + 38, cy - 28), stroke);
      // Subtle sensor tracking nodes on fingertips (MediaPipe-style dots!).
      for (final tip in [
        Offset(hx - 36, cy - 4),
        Offset(hx - 16, cy - 50),
        Offset(hx + 2, cy - 56),
        Offset(hx + 22, cy - 48),
        Offset(hx + 38, cy - 28),
      ]) {
        canvas.drawCircle(tip, 5.0, Paint()..color = accent);
      }
    }
  }

  static TextPainter _layoutText(
    String text, {
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    required double maxWidth,
    required int maxLines,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.20,
          letterSpacing: 0.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    return painter;
  }
}
