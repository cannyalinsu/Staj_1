import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/furniture.dart';
import '../themes/app_theme.dart';
import 'plan_painter.dart';

IconData furnitureIcon(FurnitureKind k) => switch (k) {
  FurnitureKind.singleBed => Icons.single_bed,
  FurnitureKind.doubleBed => Icons.bed,
  FurnitureKind.sofa => Icons.weekend,
  FurnitureKind.armchair => Icons.chair,
  FurnitureKind.diningTable => Icons.table_restaurant,
  FurnitureKind.chair => Icons.chair_alt,
  FurnitureKind.desk => Icons.desk,
  FurnitureKind.wardrobe => Icons.door_sliding,
  FurnitureKind.bookshelf => Icons.shelves,
  FurnitureKind.tvUnit => Icons.tv,
  FurnitureKind.nightstand => Icons.table_bar,
  FurnitureKind.fridge => Icons.kitchen,
  FurnitureKind.washer => Icons.local_laundry_service,
  FurnitureKind.plant => Icons.local_florist,
  FurnitureKind.generic => Icons.inventory_2_outlined,
  FurnitureKind.rug => Icons.texture,
};

/// Mobilyaları 2B plan önizlemesine üstten çizer; halılar en altta.
void paintFurniture(
  Canvas canvas,
  PlanTransform t,
  List<Furniture> items,
  OdaPalette p,
) {
  final ordered = [...items]
    ..sort(
      (a, b) => (a.kind.overlaps ? 0 : 1).compareTo(b.kind.overlaps ? 0 : 1),
    );

  for (final f in ordered) {
    final pts = [for (final c in f.corners) t.toScreen(c)];
    final shape = Path()..addPolygon(pts, true);
    final rect = shape.getBounds();
    final side = math.min(
      (pts[0] - pts[1]).distance,
      (pts[1] - pts[2]).distance,
    );
    final fill = f.kind.overlaps ? p.tape.withValues(alpha: 0.14) : p.paper;
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(
      shape,
      Paint()
        ..color = p.inkSoft
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final iconSize = (side * 0.45).clamp(0.0, 28.0);
    if (iconSize < 10) continue;
    final icon = furnitureIcon(f.kind);
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: iconSize,
          color: p.ink.withValues(alpha: 0.7),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
  }
}
