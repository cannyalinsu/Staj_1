import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/expense.dart';
import '../../../../domain/models/home.dart';
import '../../../../domain/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../view_models/expenses_view_model.dart';
import '../view_models/sync_view_model.dart';

/// Masraf sekmesi: kim kime borçlu ve masraf listesi.
class ExpensesSection extends StatefulWidget {
  const ExpensesSection({
    super.key,
    required this.viewModel,
    required this.home,
    required this.userId,
    required this.sync,
  });

  final ExpensesViewModel viewModel;
  final Home home;
  final String userId;
  final SyncViewModel sync;

  @override
  State<ExpensesSection> createState() => _ExpensesSectionState();
}

class _ExpensesSectionState extends State<ExpensesSection> {
  static const _shown = 20;
  bool _all = false;

  ExpensesViewModel get vm => widget.viewModel;

  Member? _member(String id) {
    for (final m in widget.home.members) {
      if (m.id == id) return m;
    }
    return null;
  }

  String _name(String id) => id == widget.userId
      ? 'Sen'
      : _member(id)?.name.split(' ').first ?? 'Eski ev arkadaşı';

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _settle(Debt debt) async {
    final amount = Money.format(debt.amount);
    final ok = await _confirm(
      'Ödendi mi?',
      debt.from == widget.userId
          ? '${_name(debt.to)} adlı kişiye $amount ödediğin kaydedilecek.'
          : '${_name(debt.from)} adlı kişinin sana $amount ödediği '
                'kaydedilecek.',
      'Kaydet',
    );
    if (ok) vm.settle(debt);
  }

  Future<void> _delete(Expense e) async {
    final ok = await _confirm(
      'Kaydı sil',
      '"${e.title}" (${Money.format(e.amount)}) silinir ve borçlar yeniden '
          'hesaplanır.',
      'Sil',
    );
    if (ok) vm.delete(e);
  }

  void _openAdd() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AddExpenseSheet(
      viewModel: vm,
      home: widget.home,
      userId: widget.userId,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final mine = vm.myBalance;
    final shown = _all ? vm.expenses : vm.expenses.take(_shown).toList();
    final hidden = vm.expenses.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PinnedPaper(
          magnet: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mine > 0
                    ? 'Alacağın var'
                    : mine < 0
                    ? 'Borcun var'
                    : 'Hesabın kapalı',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (mine != 0)
                Text(
                  Money.format(mine.abs()),
                  style: TextStyle(
                    fontSize: 38,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: mine > 0 ? p.magnets[2] : p.error,
                  ),
                ),
              if (vm.loaded && vm.debts.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Kimsenin kimseye borcu yok.',
                    style: TextStyle(fontSize: 16, color: p.inkSoft),
                  ),
                ),
              for (final debt in vm.debts)
                _DebtRow(
                  debt: debt,
                  fromColor: p.magnets[_member(debt.from)?.color ?? 0],
                  from: _name(debt.from),
                  to: _name(debt.to),
                  onSettle: vm.canSettle(debt) ? () => _settle(debt) : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        PinnedPaper(
          magnet: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Masraflar',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (vm.loaded && vm.expenses.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Fatura, market, pizza... İlk masrafı ekle.',
                    style: TextStyle(fontSize: 16, color: p.inkSoft),
                  ),
                ),
              for (final e in shown)
                _ExpenseRow(
                  key: ValueKey(e.id),
                  expense: e,
                  caption: _caption(e),
                  color: switch (_member(e.paidBy)) {
                    final m? => p.magnets[m.color],
                    null => p.inkSoft,
                  },
                  onDelete: vm.canDelete(e) ? () => _delete(e) : null,
                ),
              if (hidden > 0)
                TextButton(
                  onPressed: () => setState(() => _all = true),
                  style: TextButton.styleFrom(
                    foregroundColor: p.ink,
                    minimumSize: const Size(0, 48),
                  ),
                  child: Text('Daha eski $hidden kaydı göster'),
                ),
              const SizedBox(height: 12),
              MagnetButton(
                label: 'Masraf ekle',
                icon: Icons.add,
                color: 0,
                onPressed: _openAdd,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _caption(Expense e) {
    final waiting = e.pending && !widget.sync.online ? ' · gönderilecek' : '';
    if (e.kind == ExpenseKind.payment) {
      final to = e.shares.isEmpty ? '?' : _name(e.shares.first);
      return '${_name(e.paidBy)} → $to$waiting';
    }
    final paid = e.paidBy == widget.userId
        ? 'Sen ödedin'
        : '${_name(e.paidBy)} ödedi';
    final share = e.shareOf(widget.userId);
    final mine = share > 0 ? 'payın ${Money.format(share)}' : 'payın yok';
    return '$paid · $mine$waiting';
  }
}

class _DebtRow extends StatelessWidget {
  const _DebtRow({
    required this.debt,
    required this.fromColor,
    required this.from,
    required this.to,
    required this.onSettle,
  });

  final Debt debt;
  final Color fromColor;
  final String from;
  final String to;
  final VoidCallback? onSettle;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Magnet(
              color: fromColor,
              size: 40,
              label: from.isEmpty ? '?' : from.characters.first,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$from → $to',
                  semanticsLabel: '$from, $to kişisine borçlu',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  Money.format(debt.amount),
                  style: TextStyle(fontSize: 15, color: p.inkSoft),
                ),
              ],
            ),
          ),
          if (onSettle != null)
            OutlinedButton(
              onPressed: onSettle,
              style: OutlinedButton.styleFrom(
                foregroundColor: p.ink,
                side: BorderSide(color: p.ink),
                minimumSize: const Size(0, 48),
              ),
              child: const Text('Ödendi'),
            ),
        ],
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    super.key,
    required this.expense,
    required this.caption,
    required this.color,
    required this.onDelete,
  });

  final Expense expense;
  final String caption;
  final Color color;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final payment = expense.kind == ExpenseKind.payment;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.title,
                  style: TextStyle(
                    fontFamily: AppTheme.hand,
                    fontSize: 26,
                    height: 1.05,
                    fontWeight: FontWeight.w600,
                    color: payment ? p.inkSoft : p.ink,
                  ),
                ),
                Text(
                  Money.format(expense.amount),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  caption,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          if (onDelete != null)
            IconButton(
              tooltip: '${expense.title}: sil',
              onPressed: onDelete,
              color: p.inkSoft,
              icon: const Icon(Icons.close, size: 20),
            ),
        ],
      ),
    );
  }
}

class _AddExpenseSheet extends StatefulWidget {
  const _AddExpenseSheet({
    required this.viewModel,
    required this.home,
    required this.userId,
  });

  final ExpensesViewModel viewModel;
  final Home home;
  final String userId;

  @override
  State<_AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<_AddExpenseSheet> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late String _paidBy = widget.userId;
  late final Set<String> _shares = {for (final m in widget.home.members) m.id};
  AddExpenseError? _error;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final error = widget.viewModel.add(
      title: _title.text,
      amount: _amount.text,
      paidBy: _paidBy,
      // Kalan kuruş hep aynı sırayla dağılsın.
      shares: [
        for (final m in widget.home.members)
          if (_shares.contains(m.id)) m.id,
      ],
    );
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _error = error);
    }
  }

  String _label(Member m) =>
      m.id == widget.userId ? 'Ben' : m.name.split(' ').first;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final amount = Money.parse(_amount.text);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: PinnedPaper(
        magnet: 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaperField(
              controller: _title,
              label: 'Ne için?',
              maxLength: ExpensesViewModel.maxTitle,
            ),
            const SizedBox(height: 8),
            PaperField(
              controller: _amount,
              label: 'Tutar (₺)',
              maxLength: 14,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            label('Kim ödedi?'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final m in widget.home.members)
                  PaperChip(
                    label: _label(m),
                    selected: _paidBy == m.id,
                    onTap: () => setState(() => _paidBy = m.id),
                  ),
              ],
            ),
            label('Kimler paylaşıyor?'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final m in widget.home.members)
                  PaperChip(
                    label: _label(m),
                    selected: _shares.contains(m.id),
                    onTap: () => setState(
                      () => _shares.contains(m.id)
                          ? _shares.remove(m.id)
                          : _shares.add(m.id),
                    ),
                  ),
              ],
            ),
            if (amount != null && _shares.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Kişi başı ${amount % _shares.length == 0 ? '' : 'yaklaşık '}'
                  '${Money.format((amount / _shares.length).round())}',
                  style: TextStyle(color: p.inkSoft),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(switch (_error!) {
                  AddExpenseError.title => 'Ne için olduğunu yaz.',
                  AddExpenseError.amount =>
                    'Tutarı 1.250,50 gibi yaz (en çok 1.000.000).',
                  AddExpenseError.shares => 'En az bir kişi seç.',
                }, style: TextStyle(color: p.error)),
              ),
            const SizedBox(height: 24),
            MagnetButton(label: 'Ekle', color: 0, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
