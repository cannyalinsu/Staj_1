import 'package:material_ui/material_ui.dart';

import '../../../domain/models/drawing.dart';
import '../themes/app_theme.dart';
import '../view_models/drawing_tools.dart';

/// Çizim araç çubuğu: kalem / fosforlu / silgi, renkler ve kalınlık.
/// El yazısı ekranında ve PDF üzerine not alırken kullanılır.
class DrawingToolbar extends StatelessWidget {
  const DrawingToolbar({super.key, required this.tools});

  final DrawingTools tools;

  @override
  Widget build(BuildContext context) {
    final vm = tools;
    final p = NotesPalette.of(context);
    final showColors = vm.tool != StrokeTool.eraser;

    return Material(
      color: p.sheet,
      shape: Border(top: BorderSide(color: p.hairline)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<StrokeTool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: StrokeTool.pen,
                  icon: Icon(Icons.edit),
                  label: Text('Kalem'),
                ),
                ButtonSegment(
                  value: StrokeTool.highlighter,
                  icon: Icon(Icons.highlight),
                  label: Text('Fosforlu'),
                ),
                ButtonSegment(
                  value: StrokeTool.eraser,
                  icon: Icon(Icons.auto_fix_normal),
                  label: Text('Silgi'),
                ),
              ],
              selected: {vm.tool},
              onSelectionChanged: (s) => vm.selectTool(s.single),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (showColors)
                    for (final c in drawingColors)
                      _ColorDot(
                        color: Color(c),
                        selected: vm.color == c,
                        onTap: () => vm.selectColor(c),
                      ),
                  if (vm.tool == StrokeTool.pen) ...[
                    const SizedBox(width: 8),
                    for (var i = 0; i < penWidths.length; i++)
                      _WidthDot(
                        size: 6.0 + i * 5,
                        selected: vm.penWidthIndex == i,
                        onTap: () => vm.selectPenWidth(i),
                      ),
                  ],
                  if (!showColors)
                    Text(
                      'Silmek istediğin yerin üzerinden geç',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Renk',
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                // Koyu temada siyah daire zeminde kaybolmasın: her zaman görünür kenar.
                color: selected ? outline : NotesPalette.of(context).inkMuted,
                width: selected ? 3 : 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WidthDot extends StatelessWidget {
  const _WidthDot({
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Kalınlık',
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? colors.secondaryContainer : null,
          ),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: colors.onSurface,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
