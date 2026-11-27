import 'note_markup.dart';
import '../domain/models/note.dart';

/// Notu başka bir uygulamaya göndermek için düz metne çevirir:
/// başlık, yazı, yapılacaklar (☑/☐) ve etiketler.
String noteToShareText(Note note) {
  final parts = <String>[];
  final title = note.title.trim();
  if (title.isNotEmpty) parts.add(title);
  final content = stripMarkup(note.content).trim();
  if (content.isNotEmpty) parts.add(content);
  final items = [
    for (final i in note.checklist)
      if (i.text.trim().isNotEmpty) '${i.done ? '☑' : '☐'} ${i.text.trim()}',
  ];
  if (items.isNotEmpty) parts.add(items.join('\n'));
  if (note.tags.isNotEmpty) {
    parts.add(note.tags.map((t) => '#$t').join(' '));
  }
  return parts.join('\n\n');
}
