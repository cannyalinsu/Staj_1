import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../data/services/image_storage_service.dart';

/// Nota eklenmiş bir fotoğrafı dosya adından gösterir.
///
/// Dosya bulunamazsa (ör. silinmişse) çökmek yerine bir simge gösterir.
class NoteImage extends StatelessWidget {
  const NoteImage({
    super.key,
    required this.name,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final String name;
  final BoxFit fit;

  /// Küçük önizlemelerde fotoğrafı tam boyutta belleğe yüklememek için.
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final file = context.read<ImageStorageService>().file(name);
    return Image.file(
      file,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (context, _, _) => ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}
