
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/local_files.dart';

import '../../../../domain/checks.dart';
import '../../../../domain/models/document.dart';
import '../../../../domain/money.dart';
import '../../../../domain/posting.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';

class StatusLine extends StatelessWidget {
  const StatusLine({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Container(
      width: double.infinity,
      color: p.card,
      padding: EdgeInsets.fromLTRB(24, 18, 24, 18 + MediaQuery.paddingOf(context).bottom),
      child: Text(text, textAlign: TextAlign.center, style: AppText.row.copyWith(color: p.ok, fontWeight: FontWeight.w700)),
    );
  }
}

/// Müşavirin sorusu ya da ret nedeni.
class AdvisorNote extends StatelessWidget {
  const AdvisorNote({super.key, required this.text, required this.rejected});
  final String text;
  final bool rejected;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final tone = rejected ? p.err : p.warn;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: rejected ? p.errSoft : p.warnSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: tone, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rejected ? 'MÜŞAVİR REDDETTİ' : 'MÜŞAVİRİN SORUSU', style: AppText.label.copyWith(color: tone)),
          const SizedBox(height: 4),
          Text(text, style: AppText.body.copyWith(color: p.ink)),
        ],
      ),
    );
  }
}

/// Belge görüntüsü; bu telefonda yoksa buluttan gelir. Dokununca yakınlaştırılabilir tam ekran.
class DocThumb extends StatefulWidget {
  const DocThumb({super.key, required this.doc});
  final Doc doc;

  @override
  State<DocThumb> createState() => _DocThumbState();
}

class _DocThumbState extends State<DocThumb> {
  late final String? _path = widget.doc.imagePath;
  late final bool _local = _path != null && fileExists(_path);
  late final Future<Uint8List?> _remote = _local ? Future.value(null) : context.read<Ledger>().image(widget.doc);

  ImageProvider? _provider(Uint8List? bytes) => _local ? fileImage(_path!) : (bytes == null ? null : MemoryImage(bytes));

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return FutureBuilder<Uint8List?>(
      future: _remote,
      builder: (context, s) {
        final image = _provider(s.data);
        if (image == null) {
          final waiting = s.connectionState != ConnectionState.done;
          return Panel(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            padding: const EdgeInsets.all(18),
            child: Text(waiting ? 'Görüntü yükleniyor…' : 'Görüntü bu telefonda yok.', style: AppText.body.copyWith(color: p.muted)),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  backgroundColor: Colors.black,
                  appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                  body: InteractiveViewer(maxScale: 6, child: Center(child: Image(image: image))),
                ),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image(
                image: ResizeImage.resizeIfNeeded(900, null, image),
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
            ),
          ),
        );
      },
    );
  }
}

class IssueList extends StatelessWidget {
  const IssueList({super.key, required this.issues, this.duplicate, this.onDuplicate});
  final List<Issue> issues;
  final Doc? duplicate;
  final VoidCallback? onDuplicate;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (issues.isEmpty) Text('Sorun bulunmadı', style: AppText.row.copyWith(color: p.ok, fontWeight: FontWeight.w600)),
          for (final i in issues)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: levelColor(i.level, p), shape: BoxShape.circle)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(i.text, style: AppText.row.copyWith(color: p.ink, fontSize: 15))),
                ],
              ),
            ),
          if (duplicate != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onDuplicate,
                style: TextButton.styleFrom(foregroundColor: p.accent, padding: const EdgeInsets.only(left: 20)),
                child: Text(
                  'Benzer belgeyi aç${duplicate!.date == null ? '' : ' · ${dotDate(duplicate!.date!)}'}',
                  style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DateRow extends StatelessWidget {
  const DateRow({super.key, required this.date, required this.warn, required this.onTap});
  final DateTime? date;
  final bool warn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('TARİH', style: AppText.label.copyWith(color: p.muted))),
                if (warn) Text('KONTROL ET', style: AppText.label.copyWith(color: p.warn)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                date == null ? 'Seç' : dotDate(date!),
                style: AppText.row.copyWith(color: date == null ? p.badge : p.ink, fontSize: 17),
              ),
            ),
            Container(height: warn ? 2 : 1, color: warn ? p.warn : p.line),
          ],
        ),
      ),
    );
  }
}

class VatTable extends StatelessWidget {
  const VatTable({super.key, required this.doc, required this.sum, required this.warn, required this.onTap});
  final Doc doc;
  final double sum;
  final bool warn;
  final void Function(int index)? onTap;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final head = AppText.label.copyWith(color: p.muted);
    final num = AppText.amount.copyWith(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600);
    Widget row(Widget a, Widget b, Widget c) => Row(
      children: [
        SizedBox(width: 56, child: a),
        Expanded(child: Align(alignment: Alignment.centerRight, child: b)),
        Expanded(child: Align(alignment: Alignment.centerRight, child: c)),
      ],
    );
    final matches = doc.total == null || doc.type == DocType.freelance || near(sum, doc.total!);
    final String note;
    if (!matches) {
      note = 'Toplamdan ${tl((sum - doc.total!).abs())} farklı';
    } else if (warn) {
      note = 'Oranları fişle karşılaştır';
    } else {
      note = doc.lines.isEmpty ? '' : 'Toplamla tutuyor';
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
      child: Column(
        children: [
          row(Text('ORAN', style: head), Text('MATRAH', style: head), Text('KDV', style: head)),
          const SizedBox(height: 6),
          if (doc.lines.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('Oran okunamadı. "oran ekle" ile gir.', style: AppText.body.copyWith(color: p.warn)),
            ),
          for (final (i, l) in doc.lines.indexed)
            InkWell(
              onTap: onTap == null ? null : () => onTap!(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: row(
                  Text('%${l.rate}', style: num.copyWith(fontWeight: FontWeight.w700)),
                  Text(tl(l.base, symbol: false), style: num),
                  Text(tl(l.vat, symbol: false), style: num),
                ),
              ),
            ),
          Container(height: 1, color: p.line, margin: const EdgeInsets.symmetric(vertical: 6)),
          Row(
            children: [
              Expanded(child: Text(note, style: AppText.reason.copyWith(color: !matches ? p.err : (warn ? p.warn : p.ok)))),
              Text(tl(sum), style: AppText.amount.copyWith(color: p.ink)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tek seçimli çipler; [onChanged] yoksa yalnız seçili olan görünür.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({super.key, required this.values, required this.value, required this.label, required this.onChanged});
  final List<T> values;
  final T value;
  final String Function(T) label;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in values)
          if (onChanged != null || v == value)
            Material(
              color: v == value ? p.accent : p.bg,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onChanged == null ? null : () => onChanged!(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Text(label(v), style: AppText.reason.copyWith(fontSize: 14, color: v == value ? p.onAccent : p.ink2)),
                ),
              ),
            ),
      ],
    );
  }
}

/// Önerilen yevmiye kaydı tablosu.
class EntryTable extends StatelessWidget {
  const EntryTable({super.key, required this.entries});
  final List<Entry> entries;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    if (entries.isEmpty) {
      return Panel(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Text('KDV ayrımı girilince kayıt önerilir.', style: AppText.body.copyWith(color: p.ink2)),
      );
    }
    final head = AppText.label.copyWith(color: p.muted);
    final num = AppText.amount.copyWith(color: p.ink, fontSize: 15, fontWeight: FontWeight.w600);
    final debit = entries.fold(0.0, (a, e) => a + e.debit), credit = entries.fold(0.0, (a, e) => a + e.credit);
    final balanced = near(debit, credit, tol: 0.001);
    Widget row(Widget a, Widget b, Widget c) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 5, child: a),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: b)),
        Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: c)),
      ],
    );
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Column(
        children: [
          row(Text('HESAP', style: head), Text('BORÇ', style: head), Text('ALACAK', style: head)),
          const SizedBox(height: 6),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: row(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.account, style: num.copyWith(fontWeight: FontWeight.w800)),
                    Text(
                      e.note == null ? e.name : '${e.name} · ${e.note}',
                      style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                Text(e.debit == 0 ? '' : tl(e.debit, symbol: false), style: num),
                Text(e.credit == 0 ? '' : tl(e.credit, symbol: false), style: num),
              ),
            ),
          Container(height: 1, color: p.line, margin: const EdgeInsets.symmetric(vertical: 6)),
          row(
            Text(balanced ? 'Borç = alacak' : 'Denk değil', style: AppText.reason.copyWith(color: balanced ? p.ok : p.err)),
            Text(tl(debit, symbol: false), style: num.copyWith(fontWeight: FontWeight.w800)),
            Text(tl(credit, symbol: false), style: num.copyWith(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

/// Müşavirin sorusu ya da ret nedeni için alt sayfa.
class NoteSheet extends StatefulWidget {
  const NoteSheet({super.key, required this.reject});
  final bool reject;

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final quick = widget.reject
        ? const ['Belge bu firmaya ait değil', 'Kişisel harcama', 'Okunaksız, yeniden çek']
        : const ['Hangi işle ilgili?', 'Fatura alınabilir mi?', 'Tutar fişle tutmuyor'];
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.reject ? 'Neden reddediyorsun?' : 'Mükellefe sor',
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: p.ink, fontSize: 19),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in quick)
                ActionChip(
                  label: Text(q),
                  labelStyle: AppText.reason.copyWith(fontSize: 13.5, color: p.ink2),
                  backgroundColor: p.bg,
                  side: BorderSide.none,
                  onPressed: () => setState(() => _c.text = q),
                ),
            ],
          ),
          LabeledField(label: 'NOT', controller: _c, hint: 'Kısa yaz', onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _c.text.trim().isEmpty ? null : () => Navigator.pop(context, _c.text.trim()),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
            child: Text(widget.reject ? 'Reddet' : 'Gönder', style: AppText.button.copyWith(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
