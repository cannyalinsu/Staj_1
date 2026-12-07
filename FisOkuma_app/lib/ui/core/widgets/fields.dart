import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../themes/app_theme.dart';

/// Üstte etiket, altında çizgi olan sade alan. [warn] okumada emin olunmayan alan.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.warn = false,
    this.error,
    this.keyboardType,
    this.formatters,
    this.onChanged,
    this.align = TextAlign.start,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool warn;
  final String? error;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final ValueChanged<String>? onChanged;
  final TextAlign align;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final tone = error != null ? p.err : (warn ? p.warn : null);
    const none = InputBorder.none;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: AppText.label.copyWith(color: p.muted))),
              if (tone != null) Text(error ?? 'KONTROL ET', style: AppText.label.copyWith(color: tone)),
            ],
          ),
          TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            inputFormatters: formatters,
            onChanged: onChanged,
            textAlign: align,
            style: AppText.row.copyWith(color: p.ink, fontSize: 17),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              hintStyle: AppText.row.copyWith(color: p.badge, fontSize: 17),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              border: none,
              enabledBorder: none,
              focusedBorder: none,
              disabledBorder: none,
            ),
          ),
          Container(height: tone != null ? 2 : 1, color: tone ?? p.line),
        ],
      ),
    );
  }
}

/// Tek seçimli satırlar (radyo yerine sade tik).
class ChoiceRows<T> extends StatelessWidget {
  const ChoiceRows({super.key, required this.values, required this.value, required this.label, required this.onChanged, this.detail});

  final List<T> values;
  final T value;
  final String Function(T) label;
  final String Function(T)? detail;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Column(
      children: [
        for (final v in values)
          InkWell(
            onTap: () => onChanged(v),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label(v), style: AppText.row.copyWith(color: p.ink, fontWeight: v == value ? FontWeight.w700 : FontWeight.w500)),
                        if (detail != null) Text(detail!(v), style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  Icon(v == value ? Icons.check_circle_rounded : Icons.circle_outlined, color: v == value ? p.accent : p.badge),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Kodlar büyük harfle yazılır (davet kodu).
class UpperCaseText extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}
