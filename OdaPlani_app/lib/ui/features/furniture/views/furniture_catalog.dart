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
Future<({double width, double depth})?> showSizeDialog(
  BuildContext context,
  Furniture f,
) {
  final w = TextEditingController(text: _cm(f.width));
  final d = TextEditingController(text: _cm(f.depth));
  ({double width, double depth})? parse() {
    final a = int.tryParse(w.text.trim()), b = int.tryParse(d.text.trim());
    if (a == null || b == null || a < 10 || b < 10 || a > 1000 || b > 1000) {
      return null;
    }
    return (width: a / 100, depth: b / 100);
  }

  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(f.name),
      content: Row(
        children: [
          Expanded(
            child: TextField(
              controller: w,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'En',
                suffixText: 'cm',
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('×'),
          ),
          Expanded(
            child: TextField(
              controller: d,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Derinlik',
                suffixText: 'cm',
              ),
            ),
          ),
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
