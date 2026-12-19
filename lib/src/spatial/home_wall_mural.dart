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

  HomeWallMural copyWith({
    String? badge,
    String? title,
    String? regionLabel,
    List<HomeWallMuralItem>? items,
    String? moreUrl,
    int? accentColor,
    String? footerHint,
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

    // 3. Up to 4 editorial cards (clean 2×2 grid for readability from 4–12 m away).
    final visible = mural.items.take(4).toList(growable: false);
    const footerH = 60.0;
    final gridBottom = h - footerH - 18;
    final gridH = gridBottom - listTop;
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
