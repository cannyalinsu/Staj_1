import 'package:material_ui/material_ui.dart';

import '../../../domain/geometry.dart';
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
  FurnitureKind.rug => Icons.texture,
};

/// Mobilyaları plan üstüne çizer: halılar önce, seçili olan en üstte.
/// Çakışan ya da duvardan taşan mobilyalar ölçü kırmızısıyla gösterilir.
void paintFurniture(
  Canvas canvas,
  PlanTransform t,
  List<Furniture> items,
  OdaPalette p, {
  int? selected,
  Set<int> invalid = const {},
  bool labels = true,
}) {
  final ordered = [...items]
    ..sort((a, b) {
      int rank(Furniture f) => f.id == selected ? 2 : (f.kind.overlaps ? 0 : 1);
      return rank(a).compareTo(rank(b));
    });

  for (final f in ordered) {
    final r = f.rect;
    final rect = Rect.fromPoints(
      t.toScreen(Vec2(r.minX, r.minY)),
      t.toScreen(Vec2(r.maxX, r.maxY)),
    );
    final bad = invalid.contains(f.id);
    final sel = f.id == selected;

    final fill = f.kind.overlaps
        ? p.tape.withValues(alpha: 0.14)
        : (bad ? p.dimension.withValues(alpha: 0.18) : p.paper);
    canvas.drawRect(rect, Paint()..color = fill);
    canvas.drawRect(
      rect,
      Paint()
        ..color = bad ? p.dimension : (sel ? p.tape : p.inkSoft)
        ..style = PaintingStyle.stroke
        ..strokeWidth = sel ? 3 : 1.5,
    );

    if (!labels) continue;
    final iconSize = (rect.shortestSide * 0.45).clamp(0.0, 28.0);
    if (iconSize < 10) continue;
    final icon = furnitureIcon(f.kind);
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: iconSize,
          color: bad ? p.dimension : p.ink.withValues(alpha: 0.7),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
  }
}
