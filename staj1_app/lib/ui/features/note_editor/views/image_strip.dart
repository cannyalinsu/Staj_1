import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/note_image.dart';

/// Nottaki fotoğrafların yatay küçük resim şeridi.
class ImageStrip extends StatelessWidget {
  const ImageStrip({
    super.key,
    required this.images,
    required this.onOpen,
    required this.onRemove,
  });

  final List<String> images;
  final ValueChanged<int> onOpen;
  final ValueChanged<String> onRemove;

  static const _size = 112.0;

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      height: _size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: images.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final name = images[index];
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.square(
                  dimension: _size,
                  child: Material(
                    child: InkWell(
                      onTap: () => onOpen(index),
                      child: Semantics(
                        label: 'Fotoğraf ${index + 1}. Büyütmek için dokun.',
                        child: NoteImage(
                          name: name,
                          cacheWidth: (_size * pixelRatio).round(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  tooltip: 'Fotoğrafı kaldır',
                  icon: const Icon(Icons.close),
                  onPressed: () => onRemove(name),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
