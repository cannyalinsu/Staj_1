import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/furniture.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/furniture_painter.dart';

String _cm(double m) => (m * 100).round().toString();

/// Katalogdan mobilya türü seçtirir.
Future<FurnitureKind?> showFurnitureCatalog(BuildContext context) {
  return showModalBottomSheet<FurnitureKind>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final p = OdaPalette.of(context);
      final t = Theme.of(context).textTheme;
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.6,
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.95,
            ),
            itemCount: FurnitureKind.values.length,
            itemBuilder: (_, i) {
              final k = FurnitureKind.values[i];
              return Card(
                child: InkWell(
                  onTap: () => Navigator.pop(context, k),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(furnitureIcon(k), size: 30, color: p.ink),
                        const SizedBox(height: 6),
                        Text(
                          k.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: t.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${_cm(k.width)}×${_cm(k.depth)}',
                          style: t.labelSmall?.copyWith(
                            color: p.inkSoft,
                            letterSpacing: 0,
                            fontFeatures: AppTheme.figures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

/// Mobilya ölçüsü (cm) sorar; sonuç metre.
Future<({double width, double depth, double height})?> showSizeDialog(
  BuildContext context,
  Furniture f,
) {
  final fields = [
    ('En', TextEditingController(text: _cm(f.width))),
    ('Derinlik', TextEditingController(text: _cm(f.depth))),
    ('Yükseklik', TextEditingController(text: _cm(f.height))),
  ];
  ({double width, double depth, double height})? parse() {
    final v = [for (final (_, c) in fields) int.tryParse(c.text.trim())];
    if (v.any((n) => n == null || n < 1 || n > 1000)) return null;
    return (width: v[0]! / 100, depth: v[1]! / 100, height: v[2]! / 100);
  }

  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(f.name),
      content: Row(
        children: [
          for (final (i, (label, c)) in fields.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: c,
                autofocus: i == 0,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: label, suffixText: 'cm'),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            final r = parse();
            if (r != null) Navigator.pop(ctx, r);
          },
          child: const Text('Tamam'),
        ),
      ],
    ),
  );
}
