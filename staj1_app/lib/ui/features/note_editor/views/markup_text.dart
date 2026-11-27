import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../utils/note_markup.dart';
import '../../../core/themes/app_theme.dart';

/// Yazarken biçimi gösteren metin denetleyicisi: işaretler soluk kalır,
/// başlık serif ve büyük, kalın/italik anında uygulanır.
class MarkupTextController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final p = NotesPalette.of(context);
    final marker = base.copyWith(color: p.inkMuted.withValues(alpha: 0.55));
    final heading = base.copyWith(
      fontFamily: AppTheme.serif,
      fontSize: (base.fontSize ?? 16) * 1.3,
      fontWeight: FontWeight.w600,
    );

    final children = <InlineSpan>[];
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      var lineStyle = base;
      if (line.startsWith(headingPrefix)) {
        children.add(TextSpan(text: headingPrefix, style: marker));
        line = line.substring(headingPrefix.length);
        lineStyle = heading;
      } else if (line.startsWith(bulletPrefix)) {
        children.add(
          TextSpan(
            text: bulletPrefix,
            style: base.copyWith(
              color: p.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
        line = line.substring(bulletPrefix.length);
      }
      _addInline(children, line, lineStyle, marker);
      if (i < lines.length - 1) children.add(TextSpan(text: '\n', style: base));
    }
    return TextSpan(style: base, children: children);
  }

  void _addInline(
    List<InlineSpan> out,
    String line,
    TextStyle style,
    TextStyle marker,
  ) {
    var last = 0;
    for (final m in inlineMarkup.allMatches(line)) {
      if (m.start > last) {
        out.add(TextSpan(text: line.substring(last, m.start), style: style));
      }
      final bold = m[1] != null;
      final mark = bold ? '**' : '*';
      out
        ..add(TextSpan(text: mark, style: marker))
        ..add(
          TextSpan(
            text: m[1] ?? m[2],
            style: bold
                ? style.copyWith(fontWeight: FontWeight.w700)
                : style.copyWith(fontStyle: FontStyle.italic),
          ),
        )
        ..add(TextSpan(text: mark, style: marker));
      last = m.end;
    }
    if (last < line.length) {
      out.add(TextSpan(text: line.substring(last), style: style));
    }
  }

  /// Seçimi [mark] ile sarar; seçim yoksa imlece boş işaret çifti koyar.
  void wrapSelection(String mark) {
    final sel = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final picked = sel.textInside(text);
    value = TextEditingValue(
      text: sel.textBefore(text) + mark + picked + mark + sel.textAfter(text),
      selection: picked.isEmpty
          ? TextSelection.collapsed(offset: sel.start + mark.length)
          : TextSelection(
              baseOffset: sel.start + mark.length,
              extentOffset: sel.end + mark.length,
            ),
    );
  }

  /// İmlecin olduğu satırda [prefix]'i açar/kapatır (başlık ya da madde).
  void toggleLinePrefix(String prefix) {
    final at = selection.isValid ? selection.start : text.length;
    final lineStart = text.lastIndexOf('\n', at - 1 < 0 ? 0 : at - 1) + 1;
    final rest = text.substring(lineStart);
    final other = prefix == headingPrefix ? bulletPrefix : headingPrefix;

    var removed = 0;
    var added = prefix;
    if (rest.startsWith(prefix)) {
      removed = prefix.length;
      added = '';
    } else if (rest.startsWith(other)) {
      removed = other.length;
    }
    value = TextEditingValue(
      text:
          text.substring(0, lineStart) +
          added +
          text.substring(lineStart + removed),
      selection: TextSelection.collapsed(
        offset: (at - removed + added.length).clamp(lineStart, 1 << 30),
      ),
    );
  }
}

/// Madde satırında Enter'a basınca yeni maddeyi başlatır;
/// boş maddede Enter'a basınca listeyi bitirir.
class ListContinuationFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final at = newValue.selection.baseOffset;
    final inserted = newValue.text.length - oldValue.text.length == 1;
    if (!inserted || at < 1 || newValue.text[at - 1] != '\n') {
      return newValue;
    }
    final prevStart = newValue.text.lastIndexOf('\n', at - 2) + 1;
    final prevLine = newValue.text.substring(prevStart, at - 1);
    if (!prevLine.startsWith(bulletPrefix)) return newValue;

    if (prevLine == bulletPrefix) {
      // Boş madde: işareti ve yeni satırı sil, listeden çık.
      final text =
          newValue.text.substring(0, prevStart) + newValue.text.substring(at);
      return TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: prevStart),
      );
    }
    final text =
        newValue.text.substring(0, at) +
        bulletPrefix +
        newValue.text.substring(at);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at + bulletPrefix.length),
    );
  }
}

/// Metin kutusunun üstündeki küçük biçim düğmeleri.
class MarkupToolbar extends StatelessWidget {
  const MarkupToolbar({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final MarkupTextController controller;

  /// Düğme metni değiştirince çağrılır (not kaydedilsin diye).
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(String tooltip, IconData icon, VoidCallback onTap) =>
        IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon, size: 20),
          onPressed: () {
            onTap();
            onChanged(controller.text);
          },
        );
    return Row(
      children: [
        button(
          'Başlık',
          Icons.title,
          () => controller.toggleLinePrefix(headingPrefix),
        ),
        button(
          'Kalın',
          Icons.format_bold,
          () => controller.wrapSelection('**'),
        ),
        button(
          'İtalik',
          Icons.format_italic,
          () => controller.wrapSelection('*'),
        ),
        button(
          'Madde işareti',
          Icons.format_list_bulleted,
          () => controller.toggleLinePrefix(bulletPrefix),
        ),
      ],
    );
  }
}
