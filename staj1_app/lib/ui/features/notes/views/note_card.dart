import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';
import '../../../../utils/date_format.dart';
import '../../../../utils/note_markup.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/drawing_preview.dart';
import '../../../core/widgets/note_image.dart';

/// Listede tek bir not: kart yerine ince çizgiyle ayrılan bir satır.
/// Solda başlık, özet ve bilgiler; sağda varsa fotoğraf/çizim küçük resmi.
class NoteRow extends StatelessWidget {
  const NoteRow({
    super.key,
    required this.note,
    required this.onTap,
    this.onLongPress,
    this.folderName,
  });

  final Note note;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// "Tüm notlar" görünümünde notun hangi klasörde olduğunu göstermek için.
  final String? folderName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = NotesPalette.of(context);
    final (title, snippet) = NoteRow.titleAndSnippet(note);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title ?? NoteRow.fallbackTitle(note),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: title == null ? p.inkMuted : p.ink,
                      fontStyle: title == null ? FontStyle.italic : null,
                    ),
                  ),
                  if (snippet.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      snippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: p.inkMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _MetaLine(note: note, folderName: folderName),
                ],
              ),
            ),
            if (_hasThumbnail(note)) ...[
              const SizedBox(width: 16),
              _Thumbnail(note: note),
            ],
          ],
        ),
      ),
    );
  }

  static bool _hasThumbnail(Note n) =>
      n.images.isNotEmpty || (n.drawing != null && !n.drawing!.isEmpty);

  /// Notun tüm metni: yazı varsa yazı, yoksa yapılacak maddeleri.
  static String _body(Note n) {
    final content = stripMarkup(n.content).trim();
    if (content.isNotEmpty) return content;
    return n.checklist
        .where((i) => i.text.trim().isNotEmpty)
        .map((i) => '${i.done ? '☑' : '☐'} ${i.text.trim()}')
        .join('   ');
  }

  /// Gösterilecek başlık ve özet. Başlık yoksa metnin ilk satırı başlık
  /// olur (her satırda "Başlıksız not" yazması listeyi tekdüze yapıyordu).
  /// Hiç metin yoksa başlık `null` döner.
  /// Hiç yazısı olmayan not için içeriğini anlatan başlık (soluk ve italik
  /// gösterilir); her satırda "Başlıksız not" yazmasın diye.
  static String fallbackTitle(Note n) {
    if (n.pdf case final pdf?) return pdf.title;
    if (n.drawing case final d? when !d.isEmpty) return 'El yazısı';
    if (n.images.isNotEmpty) {
      return n.images.length == 1 ? 'Fotoğraf' : '${n.images.length} fotoğraf';
    }
    if (n.checklist.isNotEmpty) return 'Yapılacaklar';
    return 'Başlıksız not';
  }

  static (String? title, String snippet) titleAndSnippet(Note n) {
    final title = n.title.trim();
    final body = _body(n);
    if (title.isNotEmpty) return (title, body);
    final lines = body.split('\n');
    final first = lines.first.trim();
    if (first.isEmpty) return (null, '');
    return (first, lines.skip(1).join('\n').trim());
  }
}

/// Tarih ve notun içerdiği şeyler: tek satır, sakin bilgi metni.
class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.note, this.folderName});

  static const _maxTags = 2;

  final Note note;
  final String? folderName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = NotesPalette.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(color: p.inkMuted);

    Widget item(IconData icon, String text, {Color? color}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color ?? p.inkMuted),
        const SizedBox(width: 3),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(color: color),
          ),
        ),
      ],
    );

    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(formatNoteDate(note.updatedAt), style: style),
        if (note.reminderAt case final at? when at.isAfter(DateTime.now()))
          item(Icons.alarm, formatReminder(at), color: p.accentText),
        if (folderName != null) item(Icons.folder_outlined, folderName!),
        if (note.checklist.isNotEmpty)
          item(
            Icons.check_box_outlined,
            '${note.checklistDone}/${note.checklist.length}',
          ),
        if (note.pdf case final pdf?)
          item(Icons.picture_as_pdf_outlined, pdf.title),
        // Çok etiketli not satırı uzamasın: ilk ikisi + "+N".
        for (final tag in note.tags.take(_maxTags))
          Text(
            '#$tag',
            style: style?.copyWith(
              color: p.accentText,
              fontWeight: FontWeight.w600,
            ),
          ),
        if (note.tags.length > _maxTags)
          Text('+${note.tags.length - _maxTags}', style: style),
      ],
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.note});

  final Note note;
  static const _size = 64.0;

  @override
  Widget build(BuildContext context) {
    final p = NotesPalette.of(context);
    final cacheWidth = (_size * MediaQuery.devicePixelRatioOf(context)).round();
    final extra = note.images.length - 1;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(border: Border.all(color: p.hairline)),
        child: note.images.isNotEmpty
            ? Stack(
                fit: StackFit.expand,
                children: [
                  NoteImage(name: note.images.first, cacheWidth: cacheWidth),
                  if (extra > 0)
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        margin: const EdgeInsets.all(4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: p.ink.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$extra',
                          style: TextStyle(
                            color: p.paper,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              )
            : DrawingPreview(drawing: note.drawing!, maxHeight: _size),
      ),
    );
  }
}

/// Sabitlenmiş not: fosforlu sarı yapışkan not kağıdı.
class PinnedNote extends StatelessWidget {
  const PinnedNote({
    super.key,
    required this.note,
    required this.onTap,
    this.onLongPress,
  });

  final Note note;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = NotesPalette.of(context);
    final (title, snippet) = NoteRow.titleAndSnippet(note);

    return Material(
      color: p.highlighter,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(4),
        topRight: Radius.circular(4),
        bottomLeft: Radius.circular(4),
        // Kıvrılmış köşe hissi.
        bottomRight: Radius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 168,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ?? NoteRow.fallbackTitle(note),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: AppTheme.serif,
                          fontWeight: FontWeight.w700,
                          color: p.onHighlighter,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.push_pin,
                      size: 14,
                      color: p.onHighlighter,
                      semanticLabel: 'Sabitlenmiş',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Text(
                    snippet,
                    overflow: TextOverflow.fade,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: p.onHighlighter.withValues(alpha: 0.8),
                      height: 1.35,
                    ),
                  ),
                ),
                Text(
                  formatNoteDate(note.updatedAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: p.onHighlighter.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
