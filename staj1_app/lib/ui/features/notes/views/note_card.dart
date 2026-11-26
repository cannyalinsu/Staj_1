import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';
import '../../../../utils/date_format.dart';
import '../../../core/widgets/drawing_preview.dart';

/// Not listesindeki tek bir notun kartı.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    this.folderName,
  });

  final Note note;
  final VoidCallback onTap;

  /// "Tüm notlar" görünümünde notun hangi klasörde olduğunu göstermek için.
  final String? folderName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = note.title.trim();
    final content = note.content.trim();

    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.isEmpty ? 'Başlıksız not' : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: title.isEmpty ? theme.colorScheme.onSurfaceVariant : null,
                  fontStyle: title.isEmpty ? FontStyle.italic : null,
                ),
              ),
              if (content.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (note.drawing case final drawing? when !drawing.isEmpty) ...[
                const SizedBox(height: 8),
                DrawingPreview(drawing: drawing, maxHeight: 120),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    formatNoteDate(note.updatedAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (folderName != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.folder_outlined,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        folderName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
