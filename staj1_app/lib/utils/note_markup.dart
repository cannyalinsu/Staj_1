/// Not metnindeki hafif biçim işaretleri:
/// `# başlık`, `- madde`, `**kalın**`, `*italik*`.
///
/// Metin düz yazı olarak saklanır; ekranda biçimli gösterilir.
library;

/// Satır içi kalın / italik işaretlerini bulur.
final inlineMarkup = RegExp(r'\*\*(.+?)\*\*|\*(?!\s)([^*\n]+?)\*');

/// Satır başı işaretleri.
const headingPrefix = '# ';
const bulletPrefix = '- ';

/// İşaretleri temizlenmiş düz metin (kart önizlemesi, paylaşım, arama için).
String stripMarkup(String text) {
  return text
      .split('\n')
      .map((line) {
        if (line.startsWith(headingPrefix)) {
          line = line.substring(headingPrefix.length);
        } else if (line.startsWith(bulletPrefix)) {
          line = '• ${line.substring(bulletPrefix.length)}';
        }
        return line.replaceAllMapped(
          inlineMarkup,
          (m) => m[1] ?? m[2] ?? '',
        );
      })
      .join('\n');
}
