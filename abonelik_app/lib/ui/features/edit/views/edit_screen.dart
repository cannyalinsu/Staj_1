import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/services/reminder_service.dart';
import '../../../../domain/models/subscription.dart';
import '../../../../l10n/app_strings.dart';
import '../../../core/themes/app_theme.dart';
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
  }

  @override
  void dispose() {
    _vm.removeListener(_fillOnce);
    _vm.dispose();
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final reminders = context.read<ReminderService>();
    final wantsReminder = _vm.remindDaysBefore != null;
    if (!await _vm.save()) return;
    if (wantsReminder) await reminders.requestPermission();
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    final s = AppStrings.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteTitle),
        content: Text(s.deleteBody(_vm.name.trim())),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: SubPalette.of(context).danger,
            ),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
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
              child: Text(
                s.currency,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final code in supportedCurrencies)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(code),
                trailing: Text(switch (NumberFormat.simpleCurrency(
                  locale: s.localeName,
                  name: code,
                ).currencySymbol) {
                  final symbol when symbol != code => symbol,
                  _ => '',
                }),
                selected: code == _vm.currency,
                onTap: () => Navigator.pop(context, code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) _vm.setCurrency(picked);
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
        return Scaffold(
          appBar: AppBar(
            title: Text(_vm.isNew ? s.newSubscription : s.editSubscription),
            actions: [
              if (!_vm.isNew && !_vm.missing)
                IconButton(
                  tooltip: s.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _delete,
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: _vm.loading ? const SizedBox.shrink() : _form(context, s),
          bottomNavigationBar: _vm.loading || _vm.missing
              ? null
              : SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      8,
                      20,
                      12 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: FilledButton(
                      onPressed: _vm.saving ? null : _save,
                      child: Text(s.save),
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _form(BuildContext context, AppStrings s) {
    final palette = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final dateFormat = DateFormat.yMMMMd(s.localeName);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        // Tutar: ekranın en büyük öğesi.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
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
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  errorText: _vm.amountError != null ? s.amountRequired : null,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ActionChip(
              onPressed: _pickCurrency,
              avatar: Icon(Icons.expand_more, color: palette.ink, size: 18),
              label: Text(_vm.currency),
            ),
          ],
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _name,
          onChanged: (v) {
            _vm.setName(v);
            setState(() {}); // Karo harfi güncellensin.
          },
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: s.nameHint,
            labelText: s.name,
            errorText: _vm.nameError != null ? s.nameRequired : null,
            prefixIcon: Padding(
              padding: const EdgeInsets.all(10),
              child: Monogram(
                name: _name.text,
                colorIndex: _vm.colorIndex,
                category: _vm.category,
                size: 32,
              ),
            ),
          ),
        ),
        _Label(s.cycle),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in CyclePreset.values)
              ChoiceChip(
                label: Text(switch (p) {
                  CyclePreset.weekly => s.weekly,
                  CyclePreset.monthly => s.monthly,
                  CyclePreset.yearly => s.yearly,
                  CyclePreset.custom => s.custom,
                }),
                selected: _vm.preset == p,
                onSelected: (_) => _vm.setPreset(p),
              ),
          ],
        ),
        if (_vm.preset == CyclePreset.custom) ...[
          const SizedBox(height: 12),
          _CustomCycle(vm: _vm, strings: s),
        ],
        _Label(s.firstPayment),
        Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.event_outlined),
            title: Text(dateFormat.format(_vm.startDate)),
            subtitle: Text(
              s.nextPaymentOn(dateFormat.format(_vm.nextPayment)),
              style: text.bodySmall?.copyWith(color: palette.accentInk),
            ),
            onTap: _pickDate,
          ),
        ),
        _Label(s.reminder),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final days in const <int?>[null, 0, 1, 3, 7])
              ChoiceChip(
                label: Text(switch (days) {
                  null => s.reminderOff,
                  0 => s.reminderSameDay,
                  _ => s.reminderDaysBefore(days),
                }),
                selected: _vm.remindDaysBefore == days,
                onSelected: (_) => _vm.setReminder(days),
              ),
          ],
        ),
        _Label(s.category),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in SubscriptionCategory.values)
              ChoiceChip(
                avatar: Icon(
                  categoryIcon(c),
                  size: 18,
                  color: _vm.category == c
                      ? palette.onAccent
                      : palette.inkMuted,
                ),
                label: Text(s.categoryName(c)),
                selected: _vm.category == c,
                onSelected: (_) => _vm.setCategory(c),
              ),
          ],
        ),
        _Label(s.color),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < palette.tiles.length; i++)
              _ColorDot(
                color: palette.tile(i),
                selected: _vm.colorIndex == i,
                ring: palette.ink,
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
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Text(
        AppStrings.of(context).upper(text),
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }
}

class _CustomCycle extends StatelessWidget {
  const _CustomCycle({required this.vm, required this.strings});

  final EditViewModel vm;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final palette = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Text(strings.every, style: text.titleMedium),
          const Spacer(),
          IconButton(
            onPressed: vm.cycleCount > 1
                ? () => vm.setCycleCount(vm.cycleCount - 1)
                : null,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '${vm.cycleCount}',
              textAlign: TextAlign.center,
              style: AppTheme.amount(text.titleMedium),
            ),
          ),
          IconButton(
            onPressed: () => vm.setCycleCount(vm.cycleCount + 1),
            icon: const Icon(Icons.add),
          ),
          DropdownButton<CycleUnit>(
            value: vm.cycleUnit,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(14),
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

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.ring,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color ring;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? ring : Colors.transparent,
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}
