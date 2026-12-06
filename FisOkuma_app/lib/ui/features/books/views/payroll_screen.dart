import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/pdf_service.dart';
import '../../../../domain/models/employee.dart';
import '../../../../domain/money.dart';
import '../../../../domain/payroll.dart';
import '../../../../domain/tax_ids.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';
import '../../../core/widgets/parts.dart';
import 'books_parts.dart';

/// Aylık ücret bordrosu ve personel kartları.
class PayrollScreen extends StatefulWidget {
  const PayrollScreen({super.key, required this.companyId});
  final String companyId;

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final company = ledger.company(widget.companyId);
    final staff = ledger.employeesOf(widget.companyId);
    final slips = payroll(staff, _month.year, _month.month);
    double sum(double Function(Payslip) f) => r2(slips.fold(0.0, (a, s) => a + f(s)));
    final bySlip = {for (final s in slips) s.employee.id: s};
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: 'Bordro',
            subtitle: company.name,
            trailing: slips.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Bordroyu PDF paylaş',
                    onPressed: () async => shareFile(
                      await payrollPdf(slips, company, monthYear(_month)),
                      'bordro_${_month.year}_${_month.month}.pdf',
                      'application/pdf',
                      title: 'Bordro ${monthYear(_month)}',
                    ),
                    icon: Icon(Icons.ios_share_rounded, color: p.ink),
                  ),
          ),
          MonthSwitcher(value: _month, onChanged: (v) => setState(() => _month = v)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ÖDENECEK NET ÜCRET', style: AppText.label.copyWith(color: p.muted)),
                      const SizedBox(height: 4),
                      Text(tl(sum((s) => s.net)), style: AppText.big.copyWith(color: p.ink)),
                      Text('${slips.length} çalışan · ${slips.fold(0, (a, s) => a + s.days)} prim günü', style: AppText.body.copyWith(color: p.ink2, fontSize: 14)),
                      const SizedBox(height: 8),
                      AmountRow('Brüt ücret', sum((s) => s.gross)),
                      AmountRow('Gelir ve damga vergisi', sum((s) => s.incomeTax + s.stamp), detail: 'Muhtasarla ödenir'),
                      AmountRow('SGK primi (işçi + işveren)', sum((s) => s.sgkTotal), detail: 'Teşvik indirimi ${tl(sum((s) => s.incentive))}'),
                      const Rule(),
                      AmountRow('İşverene maliyet', sum((s) => s.cost), strong: true),
                    ],
                  ),
                ),
                const SectionLabel('PERSONEL'),
                if (staff.isEmpty)
                  const EmptyNote(title: 'Personel yok', text: 'Kart açınca bordro, muhtasar taslağı ve ay sonu kaydı kendiliğinden hesaplanır.')
                else
                  Panel(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                    child: Column(
                      children: [
                        for (final e in staff)
                          InkWell(
                            onTap: () => bySlip[e.id] == null
                                ? showEmployeeSheet(context, companyId: widget.companyId, employee: e)
                                : _slip(bySlip[e.id]!),
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(e.name, style: AppText.row.copyWith(color: p.ink)),
                                        Text(
                                          [if (e.title.isNotEmpty) e.title, 'brüt ${tl(e.gross)}', if (bySlip[e.id] case final s? when s.days < 30) '${s.days} gün']
                                              .join(' · '),
                                          style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                                        ),
                                      ],
                                    ),
                                  ),
                                  bySlip[e.id] == null
                                      ? Text('çalışmadı', style: AppText.reason.copyWith(color: p.muted))
                                      : Text(tl(bySlip[e.id]!.net), style: AppText.amount.copyWith(color: p.ink)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                FootNote(
                  '${_month.year} parametreleri: asgari ücret brüt ${tl(PayrollRules.forYear(_month.year).minGross)}, SGK tavanı ${tl(PayrollRules.forYear(_month.year).ceiling)}. '
                  'Gelir ve damga vergisinden asgari ücret istisnası düşülür. İşveren prim ve teşvik oranları müşavirce teyit edilmeli. '
                  'Ay sonunda 770 / 335, 360, 361 kaydı mizana girer.',
                ),
              ],
            ),
          ),
          BottomBar(label: 'Personel ekle', onPressed: () => showEmployeeSheet(context, companyId: widget.companyId)),
        ],
      ),
    );
  }

  void _slip(Payslip s) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final p = MizanPalette.of(context);
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.employee.name, textAlign: TextAlign.center, style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
              Text('${monthYear(DateTime(s.year, s.month))} · ${s.days} gün', textAlign: TextAlign.center, style: AppText.reason.copyWith(color: p.muted)),
              const SizedBox(height: 8),
              AmountRow('Brüt ücret', s.gross),
              AmountRow('SGK işçi payı %14', -s.employeeSgk),
              AmountRow('İşsizlik işçi payı %1', -s.employeeUnemployment),
              AmountRow('Gelir vergisi', -s.incomeTax, detail: 'Hesaplanan ${tl(s.grossTax)} − istisna ${tl(s.taxExemption)} · kümülatif matrah ${tl(s.cumulativeBase)}'),
              AmountRow('Damga vergisi', -s.stamp),
              const Rule(),
              AmountRow('Net ücret', s.net, strong: true),
              const SizedBox(height: 8),
              AmountRow('İşveren SGK + işsizlik', s.employerSgk + s.employerUnemployment),
              AmountRow('Teşvik indirimi', -s.incentive),
              AmountRow('İşverene maliyet', s.cost, strong: true),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  showEmployeeSheet(context, companyId: widget.companyId, employee: s.employee);
                },
                child: const Text('Kartı düzenle'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Personel kartı ekle / düzenle.
Future<void> showEmployeeSheet(BuildContext context, {required String companyId, Employee? employee}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EmployeeSheet(companyId: companyId, employee: employee),
    );

class _EmployeeSheet extends StatefulWidget {
  const _EmployeeSheet({required this.companyId, this.employee});
  final String companyId;
  final Employee? employee;

  @override
  State<_EmployeeSheet> createState() => _EmployeeSheetState();
}

class _EmployeeSheetState extends State<_EmployeeSheet> {
  late final Employee? _e = widget.employee;
  late final _name = TextEditingController(text: _e?.name);
  late final _tckn = TextEditingController(text: _e?.tckn);
  late final _title = TextEditingController(text: _e?.title);
  late final _gross = TextEditingController(text: _e == null ? '' : tl(_e.gross, symbol: false));
  late DateTime _start = _e?.start ?? DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime? _end = _e?.end;
  late Incentive _incentive = _e?.incentive ?? Incentive.standard;

  @override
  void dispose() {
    for (final c in [_name, _tckn, _title, _gross]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial) =>
      showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(DateTime.now().year + 1, 12, 31));

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final gross = parseAmount(_gross.text);
    final min = PayrollRules.forYear(DateTime.now().year).minGross;
    final t = _tckn.text.trim();
    final tcknError = t.isNotEmpty && !isValidTckn(t) ? 'GEÇERSİZ' : null;
    final ok = _name.text.trim().isNotEmpty && gross != null && gross > 0 && tcknError == null;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_e == null ? 'Personel kartı' : _e.name, textAlign: TextAlign.center, style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
            LabeledField(label: 'AD SOYAD', controller: _name, onChanged: (_) => setState(() {})),
            LabeledField(
              label: 'T.C. KİMLİK NO',
              controller: _tckn,
              keyboardType: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
              error: tcknError,
              onChanged: (_) => setState(() {}),
            ),
            LabeledField(label: 'GÖREVİ', controller: _title, hint: 'Örn. Satış elemanı'),
            LabeledField(
              label: 'AYLIK BRÜT ÜCRET',
              controller: _gross,
              hint: tl(min, symbol: false),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              warn: gross != null && gross < min,
              onChanged: (_) => setState(() {}),
            ),
            if (gross != null && gross < min)
              Text('Asgari ücretin altında; SGK tabandan hesaplanır.', style: AppText.reason.copyWith(color: p.warn)),
            TextButton(
              onPressed: () async {
                final d = await _pick(_start);
                if (d != null) setState(() => _start = d);
              },
              child: Text('İşe giriş ${dotDate(_start)}'),
            ),
            TextButton(
              onPressed: () async {
                final d = await _pick(_end ?? DateTime.now());
                setState(() => _end = d);
              },
              child: Text(_end == null ? 'Çıkış tarihi yok (seç)' : 'İşten çıkış ${dotDate(_end!)}'),
            ),
            Text('İşveren prim indirimi', style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
            const SizedBox(height: 6),
            SegmentedButton<Incentive>(
              segments: [for (final i in Incentive.values) ButtonSegment(value: i, label: Text(i.label))],
              selected: {_incentive},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _incentive = v.first),
            ),
            Text('2026: imalat işyerlerinde 5 puan, diğerlerinde 2 puan; SGK borcu varsa yok.',
                style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: ok
                  ? () async {
                      await context.read<Ledger>().saveEmployee(Employee(
                        id: _e?.id,
                        companyId: widget.companyId,
                        name: _name.text.trim(),
                        tckn: t,
                        title: _title.text.trim(),
                        gross: gross,
                        start: _start,
                        end: _end,
                        incentive: _incentive,
                      ));
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
              child: Text('Kaydet', style: AppText.button.copyWith(fontSize: 16)),
            ),
            if (_e != null)
              TextButton(
                onPressed: () async {
                  await context.read<Ledger>().deleteEmployee(_e);
                  if (context.mounted) Navigator.pop(context);
                },
                style: TextButton.styleFrom(foregroundColor: p.err),
                child: const Text('Kartı sil'),
              ),
          ],
        ),
      ),
    );
  }
}
