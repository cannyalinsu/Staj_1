import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';
import '../../../../utils/date_format.dart';
import '../../../core/widgets/drawing_preview.dart';
import '../../../core/widgets/note_image.dart';

/// Not listesindeki tek bir notun kartı.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    this.onLongPress,
    this.folderName,
  });

  final Note note;
  final VoidCallback onTap;

  /// Uzun basınca (sabitle / sil menüsü).
  final VoidCallback? onLongPress;

  /// "Tüm notlar" görünümünde notun hangi klasörde olduğunu göstermek için.
  final String? folderName;

  static const _maxChecklistPreview = 3;
  static const _maxImagePreview = 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final title = note.title.trim();
    final content = note.content.trim();
    final checklist = note.checklist.where((i) => i.text.trim().isNotEmpty).toList();

    return Card(
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title.isEmpty ? 'Başlıksız not' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: title.isEmpty ? muted : null,
                        fontStyle: title.isEmpty ? FontStyle.italic : null,
                      ),
                    ),
                  ),
                  if (note.isPinned)
                    Icon(
                      Icons.push_pin,
                      size: 18,
                      color: theme.colorScheme.primary,
                      semanticLabel: 'Sabitlenmiş',
                    ),
                ],
              ),
              if (content.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ],
              if (checklist.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final item in checklist.take(_maxChecklistPreview))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      children: [
                        Icon(
                          item.done ? Icons.check_box : Icons.check_box_outline_blank,
                          size: 16,
                          color: item.done ? theme.colorScheme.primary : muted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: muted,
                              decoration: item.done ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (checklist.length > _maxChecklistPreview)
                  Text(
                    '+${checklist.length - _maxChecklistPreview} madde daha',
                    style: theme.textTheme.labelSmall?.copyWith(color: muted),
                  ),
              ],
              if (note.images.isNotEmpty) ...[
                const SizedBox(height: 8),
                _ImageRow(images: note.images.take(_maxImagePreview).toList(),
                    extra: note.images.length - _maxImagePreview),
              ],
              if (note.drawing case final drawing? when !drawing.isEmpty) ...[
                const SizedBox(height: 8),
                DrawingPreview(drawing: drawing, maxHeight: 120),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    formatNoteDate(note.updatedAt),
                    style: theme.textTheme.labelSmall?.copyWith(color: muted),
                  ),
                  if (note.pdf case final pdf?)
                    _Meta(
                      icon: Icons.picture_as_pdf_outlined,
                      text: pdf.title,
                      color: theme.colorScheme.error,
                    ),
                  if (note.checklist.isNotEmpty)
                    _Meta(
                      icon: Icons.checklist,
                      text: '${note.checklistDone}/${note.checklist.length}',
                      color: muted,
                    ),
                  if (folderName != null)
                    _Meta(
                      icon: Icons.folder_outlined,
                      text: folderName!,
                      color: theme.colorScheme.primary,
                    ),
                  for (final tag in note.tags)
                    Text(
                      '#$tag',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.tertiary,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// Karttaki küçük fotoğraf önizlemeleri.
class _ImageRow extends StatelessWidget {
  const _ImageRow({required this.images, required this.extra});

  final List<String> images;

  /// Gösterilemeyen fotoğraf sayısı ("+2").
  final int extra;

  static const _size = 72.0;

  @override
  Widget build(BuildContext context) {
    final cacheWidth = (_size * MediaQuery.devicePixelRatioOf(context)).round();
    return Row(
      children: [
        for (var i = 0; i < images.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox.square(
                dimension: _size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NoteImage(name: images[i], cacheWidth: cacheWidth),
                    if (extra > 0 && i == images.length - 1)
                      ColoredBox(
                        color: Colors.black54,
                        child: Center(
                          child: Text(
                            '+$extra',
                            style: const TextStyle(color: Colors.white, fontSize: 18),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
