import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/catalog/popular_services.dart';
import '../../../../data/services/reminder_service.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';
import '../../../../routing/routes.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/monogram.dart';
import '../view_models/edit_view_model.dart';

class EditScreen extends StatefulWidget {
  const EditScreen({super.key, required this.createViewModel});

  final EditViewModel Function() createViewModel;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  late final EditViewModel _vm = widget.createViewModel();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _cancelUrl = TextEditingController();
  bool _filled = false;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_fillOnce);
  }

  /// Düzenlemede kayıt yüklenince alanları bir kez doldurur.
  void _fillOnce() {
    if (_filled || _vm.loading) return;
    _filled = true;
    _name.text = _vm.initialName;
    _amount.text = _vm.initialAmount;
    _note.text = _vm.initialNote;
    _cancelUrl.text = _vm.initialCancelUrl;
  }

  @override
  void dispose() {
    _vm.removeListener(_fillOnce);
    _vm.dispose();
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    _cancelUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final reminders = context.read<ReminderService>();
    final wantsReminder = _vm.remindDaysBefore != null && !_vm.isCancelled;
    if (!await _vm.save()) return;
    if (wantsReminder) await reminders.requestPermission();
    if (mounted) context.pop();
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _markCancelled() async {
    final s = AppStrings.of(context);
    final amount = parseMoney(_vm.amountText);
    final yearly = amount == null
        ? ''
        : formatMoneyShort(
            Subscription(
              name: '',
              amountMinor: amount,
              currency: _vm.currency,
              cycleUnit: _vm.cycleUnit,
              cycleCount: _vm.cycleCount,
              startDate: _vm.startDate,
            ).yearlyCostMinor,
            _vm.currency,
            s.localeName,
          );
    final ok = await _confirm(
      title: s.markCancelledTitle,
      body: s.markCancelledBody(_vm.name.trim(), yearly),
      action: s.markCancelled,
    );
    if (!ok) return;
    if (await _vm.markCancelled() && mounted) context.pop();
  }

  Future<void> _reactivate() async {
    if (await _vm.reactivate() && mounted) context.pop();
  }

  Future<void> _delete() async {
    final s = AppStrings.of(context);
    final ok = await _confirm(
      title: s.deleteTitle,
      body: s.deleteBody(_vm.name.trim()),
      action: s.delete,
    );
    if (!ok) return;
    await _vm.delete();
    if (mounted) context.pop();
  }

  Future<void> _pickCurrency() async {
    final s = AppStrings.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: MonoLabel(s.currency),
            ),
            for (final code in supportedCurrencies)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(code, style: AppTheme.monoStyle(context, size: 15)),
                trailing: Text(currencySymbol(code, s.localeName)),
                selected: code == _vm.currency,
                onTap: () => Navigator.pop(context, code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) _vm.setCurrency(picked);
  }

  void _applyService(PopularService service) {
    _vm.applyService(service);
    _name.text = service.name;
    _cancelUrl.text = service.cancelUrl;
    setState(() {});
  }

  Future<void> _pickCommitment() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate:
          _vm.commitmentEnd ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _vm.setCommitmentEnd(picked);
  }

  /// Taahhüt bitişi, bildirim süresi, uzama ve iptal bağlantısı.
  Widget _contract(BuildContext context, AppStrings s, DateFormat dateFormat) {
    final p = SubPalette.of(context);
    final end = _vm.commitmentEnd;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BrutalBox(
          onTap: _pickCommitment,
          semanticLabel: s.commitmentEnd,
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(
            children: [
              Icon(Icons.gavel_sharp, color: p.ink),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  end == null
                      ? s.noCommitment
                      : '${s.commitmentEnd}: ${dateFormat.format(end)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (end != null)
                IconButton(
                  tooltip: s.remove,
                  icon: const Icon(Icons.close_sharp),
                  onPressed: () => _vm.setCommitmentEnd(null),
                )
              else
                const SizedBox(height: 48),
            ],
          ),
        ),
        if (end != null) ...[
          const SizedBox(height: 16),
          MonoLabel(s.noticePeriod, size: 11, color: p.inkMuted),
          const SizedBox(height: 8),
          ChoiceGroup(
            options: [
              for (final (days, label) in [
                (0, s.noticeNone),
                (14, s.noticeDaysLabel(14)),
                (30, s.noticeMonthsLabel(1)),
                (90, s.noticeMonthsLabel(3)),
              ])
                ChoiceOption(
                  label: label,
                  selected: _vm.noticeDays == days,
                  onTap: () => _vm.setNoticeDays(days),
                ),
            ],
          ),
          const SizedBox(height: 16),
          MonoLabel(s.renewal, size: 11, color: p.inkMuted),
          const SizedBox(height: 8),
          ChoiceGroup(
            options: [
              for (final (months, label) in [
                (null, s.renewNone),
                (1, s.renewMonthly),
                (12, s.renewYearly),
              ])
                ChoiceOption(
                  label: label,
                  selected: _vm.renewMonths == months,
                  onTap: () => _vm.setRenewMonths(months),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _cancelUrl,
          onChanged: _vm.setCancelUrl,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: s.cancelUrlLabel,
            hintText: 'https://',
          ),
        ),
      ],
    );
  }

  /// Değişken faturanın gerçek tutarını ve dönemini sorar, kaydeder.
  Future<void> _enterBill() async {
    final s = AppStrings.of(context);
    final result = await showModalBottomSheet<(int, DateTime)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BillForm(strings: s, currency: _vm.currency),
    );
    if (result == null) return;
    await _vm.recordBill(result.$1, result.$2);
    if (mounted) _amount.text = _vm.amountText;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _vm.startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _vm.setStartDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final showBar = !_vm.loading && !_vm.missing;
        return Scaffold(
          appBar: AppBar(
            title: Text(_vm.isNew ? s.newSubscription : s.editSubscription),
            actions: [
              if (!_vm.isNew && !_vm.missing)
                IconButton(
                  tooltip: s.delete,
                  icon: const Icon(Icons.delete_outline_sharp),
                  onPressed: _delete,
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: _vm.loading ? const SizedBox.shrink() : _form(context, s),
          bottomNavigationBar: showBar ? _actions(context, s) : null,
        );
      },
    );
  }

  Widget _actions(BuildContext context, AppStrings s) {
    final p = SubPalette.of(context);
    final save = BrutalButton(
      label: s.save,
      onPressed: _vm.saving ? null : _save,
    );
    final Widget? secondary = _vm.isNew
        ? null
        : _vm.isCancelled
        ? BrutalButton(
            label: s.reactivate,
            color: p.paper,
            onPressed: _vm.saving ? null : _reactivate,
          )
        : BrutalButton(
            label: s.markCancelled,
            icon: Icons.close_sharp,
            color: p.warn,
            onPressed: _vm.saving ? null : _markCancelled,
          );
    return Container(
      decoration: BoxDecoration(
        color: p.ground,
        border: Border(
          top: BorderSide(color: p.edge, width: Brutal.border),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            24,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Row(
            children: [
              if (secondary != null) ...[
                Expanded(child: secondary),
                const SizedBox(width: 14),
              ],
              Expanded(child: save),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, AppStrings s) {
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final dateFormat = DateFormat.yMMMMd(s.localeName);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 24, 28),
      children: [
        if (_vm.isCancelled)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Stamp(s.stampCancelled.replaceAll('\n', ' '), size: 15),
            ),
          ),
        if (_vm.isNew) ...[
          MonoLabel(s.quickAdd),
          const SizedBox(height: 10),
          _QuickAdd(onPick: _applyService),
          const SizedBox(height: 22),
        ],
        // Tutar: ekranın en büyük öğesi.
        BrutalBox(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amount,
                  onChanged: _vm.setAmount,
                  autofocus: _vm.isNew,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: text.displaySmall,
                  decoration: InputDecoration(
                    hintText: '0',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    errorText: _vm.amountError != null
                        ? s.amountRequired
                        : null,
                    errorStyle: TextStyle(color: p.stamp),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              BrutalBox(
                color: p.ink,
                shadow: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onTap: _pickCurrency,
                semanticLabel: '${s.currency}: ${_vm.currency}',
                child: SizedBox(
                  height: 44,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _vm.currency,
                        style: AppTheme.monoStyle(
                          context,
                          size: 15,
                          color: p.ground,
                        ),
                      ),
                      Icon(Icons.expand_more_sharp, color: p.ground, size: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_vm.isVariable)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: MonoLabel(s.estimated, size: 11, color: p.inkMuted),
          ),
        const SizedBox(height: 18),
        TextField(
          controller: _name,
          onChanged: (v) {
            _vm.setName(v);
            setState(() {}); // Karo harfi güncellensin.
          },
          textCapitalization: TextCapitalization.sentences,
          style: text.titleMedium,
          decoration: InputDecoration(
            hintText: s.nameHint,
            labelText: s.name,
            errorText: _vm.nameError != null ? s.nameRequired : null,
            errorStyle: TextStyle(color: p.stamp),
            prefixIcon: Padding(
              padding: const EdgeInsets.all(10),
              child: Monogram(
                name: _name.text,
                colorIndex: _vm.colorIndex,
                category: _vm.category,
                size: 34,
              ),
            ),
          ),
        ),
        if (!_vm.isNew && !_vm.isCancelled) ...[
          const SizedBox(height: 18),
          BrutalButton(
            label: s.howToCancel,
            icon: Icons.help_outline_sharp,
            color: p.paper,
            height: 48,
            onPressed: () => context.push(Routes.cancel(_vm.subscriptionId!)),
          ),
        ],
        _Label(s.cycle),
        ChoiceGroup(
          options: [
            for (final preset in CyclePreset.values)
              ChoiceOption(
                label: switch (preset) {
                  CyclePreset.weekly => s.weekly,
                  CyclePreset.monthly => s.monthly,
                  CyclePreset.yearly => s.yearly,
                  CyclePreset.custom => s.custom,
                },
                selected: _vm.preset == preset,
                onTap: () => _vm.setPreset(preset),
              ),
          ],
        ),
        if (_vm.preset == CyclePreset.custom) ...[
          const SizedBox(height: 14),
          _CustomCycle(vm: _vm, strings: s),
        ],
        const SizedBox(height: 16),
        _Toggle(
          label: s.variableLabel,
          value: _vm.isVariable,
          onChanged: _vm.setVariable,
        ),
        _Toggle(
          label: s.installmentLabel,
          value: _vm.installments != null,
          onChanged: (on) => _vm.setInstallments(on ? 12 : null),
        ),
        if (_vm.installments != null) ...[
          const SizedBox(height: 10),
          MonoLabel(s.installmentCount, size: 11, color: p.inkMuted),
          const SizedBox(height: 8),
          ChoiceGroup(
            options: [
              for (final n in const [2, 3, 6, 9, 12, 18, 24, 36])
                ChoiceOption(
                  label: '$n',
                  selected: _vm.installments == n,
                  onTap: () => _vm.setInstallments(n),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            [
              s.installmentAmountHint,
              if (parseMoney(_vm.amountText) case final per?)
                s.installmentTotal(
                  formatMoney(
                    per * _vm.installments!,
                    _vm.currency,
                    s.localeName,
                  ),
                ),
            ].join(' '),
            style: text.bodySmall?.copyWith(color: p.inkMuted),
          ),
        ],
        _Label(_vm.isTrial ? s.trialEnds : s.firstPayment),
        if (!_vm.isCancelled &&
            !_vm.isVariable &&
            _vm.installments == null) ...[
          _Toggle(
            label: s.trialLabel,
            value: _vm.isTrial,
            onChanged: _vm.setTrial,
          ),
          const SizedBox(height: 14),
        ],
        BrutalBox(
          onTap: _pickDate,
          semanticLabel: s.firstPayment,
          child: Row(
            children: [
              Icon(Icons.event_sharp, color: p.ink),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateFormat.format(_vm.startDate),
                      style: text.titleMedium,
                    ),
                    if (!_vm.isCancelled) ...[
                      const SizedBox(height: 2),
                      Text(
                        s.upper(
                          s.nextPaymentOn(dateFormat.format(_vm.nextPayment)),
                        ),
                        style: AppTheme.monoStyle(
                          context,
                          size: 11,
                          color: p.inkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!_vm.isNew && (_vm.history.length > 1 || _vm.isVariable)) ...[
          _Label(s.amountHistoryTitle),
          _History(vm: _vm, onEnterBill: _enterBill),
        ],
        if (!_vm.isCancelled) ...[
          _Label(s.reminder),
          ChoiceGroup(
            options: [
              for (final days in const <int?>[null, 0, 1, 3, 7])
                ChoiceOption(
                  label: switch (days) {
                    null => s.reminderOff,
                    0 => s.reminderSameDay,
                    _ => s.reminderDaysBefore(days),
                  },
                  selected: _vm.remindDaysBefore == days,
                  onTap: () => _vm.setReminder(days),
                ),
            ],
          ),
        ],
        if (!_vm.isCancelled) ...[
          _Label(s.contractSection),
          _contract(context, s, dateFormat),
        ],
        _Label(s.category),
        ChoiceGroup(
          options: [
            for (final c in SubscriptionCategory.values)
              ChoiceOption(
                label: s.categoryName(c),
                icon: categoryIcon(c),
                selected: _vm.category == c,
                onTap: () => _vm.setCategory(c),
              ),
          ],
        ),
        _Label(s.color),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < p.tiles.length; i++)
              _ColorSwatch(
                color: p.tile(i),
                selected: _vm.colorIndex == i,
                onTap: () => _vm.setColor(i),
              ),
          ],
        ),
        _Label(s.note),
        TextField(
          controller: _note,
          onChanged: _vm.setNote,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 12),
      child: MonoLabel(text),
    );
  }
}

class _CustomCycle extends StatelessWidget {
  const _CustomCycle({required this.vm, required this.strings});

  final EditViewModel vm;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return BrutalBox(
      shadow: 0,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          const SizedBox(width: 6),
          Text(strings.every, style: text.titleMedium),
          const Spacer(),
          IconButton(
            onPressed: vm.cycleCount > 1
                ? () => vm.setCycleCount(vm.cycleCount - 1)
                : null,
            icon: const Icon(Icons.remove_sharp),
          ),
          SizedBox(
            width: 30,
            child: Text(
              '${vm.cycleCount}',
              textAlign: TextAlign.center,
              style: AppTheme.monoStyle(context, size: 16),
            ),
          ),
          IconButton(
            onPressed: () => vm.setCycleCount(vm.cycleCount + 1),
            icon: const Icon(Icons.add_sharp),
          ),
          DropdownButton<CycleUnit>(
            value: vm.cycleUnit,
            underline: const SizedBox.shrink(),
            dropdownColor: p.paper,
            onChanged: (u) {
              if (u != null) vm.setCycleUnit(u);
            },
            items: [
              for (final u in CycleUnit.values)
                DropdownMenuItem(
                  value: u,
                  child: Text(strings.unitName(u, vm.cycleCount)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color,
            border: Border.all(color: p.edge, width: selected ? 4 : 2),
            boxShadow: selected
                ? [BoxShadow(color: p.edge, offset: const Offset(3, 3))]
                : null,
          ),
          child: selected
              ? const Icon(Icons.check_sharp, color: SubPalette.onColor)
              : null,
        ),
      ),
    );
  }
}

/// Yeni abonelikte popüler servisler şeridi: dokununca ad, kategori, renk ve
/// iptal bağlantısı dolar; tutarı kullanıcı yazar.
class _QuickAdd extends StatelessWidget {
  const _QuickAdd({required this.onPick});

  final ValueChanged<PopularService> onPick;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme.labelLarge;
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: popularServices.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final service = popularServices[i];
          return Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(service),
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                decoration: BoxDecoration(
                  color: p.paper,
                  border: Border.all(color: p.edge, width: Brutal.border),
                ),
                child: Row(
                  children: [
                    Monogram(
                      name: service.name,
                      colorIndex: service.colorIndex,
                      category: service.category,
                      size: 32,
                    ),
                    const SizedBox(width: 8),
                    Text(service.name, style: text),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Brütalist onay kutusu satırı.
class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = SubPalette.of(context);
    return Semantics(
      checked: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: value ? p.ink : p.paper,
                  border: Border.all(color: p.edge, width: Brutal.border),
                ),
                child: value
                    ? Icon(Icons.check_sharp, size: 20, color: p.accent)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tutar geçmişi fişi: her satırda tarih, tutar ve bir öncekine göre fark.
/// Değişken faturalarda "Fatura tutarı gir" düğmesi.
class _History extends StatelessWidget {
  const _History({required this.vm, required this.onEnterBill});

  final EditViewModel vm;
  final VoidCallback onEnterBill;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = SubPalette.of(context);
    final history = vm.history;
    final dateFormat = DateFormat.yMMMd(s.localeName);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (history.isNotEmpty)
          ReceiptPaper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, e) in history.indexed) ...[
                  LeaderRow(
                    left: dateFormat.format(e.date),
                    right: formatMoney(
                      e.amountMinor,
                      vm.currency,
                      s.localeName,
                    ),
                    bold: i == 0,
                  ),
                  if (i + 1 < history.length && history[i + 1].amountMinor > 0)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        s.percent(
                          (e.amountMinor - history[i + 1].amountMinor) /
                              history[i + 1].amountMinor *
                              100,
                        ),
                        style: AppTheme.monoStyle(
                          context,
                          size: 11,
                          color: e.amountMinor > history[i + 1].amountMinor
                              ? p.stamp
                              : p.inkMuted,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        if (vm.isVariable) ...[
          const SizedBox(height: 16),
          BrutalButton(
            label: s.enterBill,
            icon: Icons.receipt_long_sharp,
            color: p.paper,
            height: 48,
            onPressed: onEnterBill,
          ),
        ],
      ],
    );
  }
}

/// Fatura tutarı ve dönemi formu; (kuruş, tarih) döndürür.
class _BillForm extends StatefulWidget {
  const _BillForm({required this.strings, required this.currency});

  final AppStrings strings;
  final String currency;

  @override
  State<_BillForm> createState() => _BillFormState();
}

class _BillFormState extends State<_BillForm> {
  final _amount = TextEditingController();
  DateTime _date = DateTime.now();
  bool _invalid = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    final amount = parseMoney(_amount.text);
    if (amount == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, (amount, DateUtils.dateOnly(_date)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final p = SubPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MonoLabel(s.enterBill),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: widget.currency,
              errorText: _invalid ? s.amountRequired : null,
            ),
          ),
          const SizedBox(height: 12),
          BrutalBox(
            onTap: _pickDate,
            semanticLabel: s.billDate,
            child: Row(
              children: [
                Icon(Icons.event_sharp, color: p.ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${s.billDate}: '
                    '${DateFormat.yMMMd(s.localeName).format(_date)}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          BrutalButton(label: s.save, onPressed: _submit),
        ],
      ),
    );
  }
}
