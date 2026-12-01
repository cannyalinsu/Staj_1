import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/chore.dart';
import '../../../../domain/models/home.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../view_models/chores_view_model.dart';
import '../view_models/sync_view_model.dart';

const _frequencies = {
  1: 'Her gün',
  2: '2 günde bir',
  3: '3 günde bir',
  7: 'Haftada bir',
  14: '2 haftada bir',
  30: '30 günde bir',
};

/// Ev işleri sekmesi: sıra kağıdı ve son 30 günün geçmişi.
class ChoresSection extends StatelessWidget {
  const ChoresSection({
    super.key,
    required this.viewModel,
    required this.home,
    required this.userId,
    required this.sync,
  });

  final ChoresViewModel viewModel;
  final Home home;
  final String userId;
  final SyncViewModel sync;

  void _complete(BuildContext context, Chore chore) {
    viewModel.complete(chore, home);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('${chore.title} tamam'),
          persist: false,
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () => viewModel.undo(chore, home),
          ),
        ),
      );
  }

  Future<void> _delete(BuildContext context, Chore chore) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ev işini sil'),
        content: Text('"${chore.title}" herkesin listesinden silinir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true) viewModel.delete(chore);
  }

  void _openAdd(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _AddChoreSheet(viewModel: viewModel, home: home, userId: userId),
  );

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PinnedPaper(
          magnet: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sıra kimde?',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (viewModel.loaded && viewModel.chores.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Bulaşık, çöp, banyo... İlk işi ekle, sıra kendi dönsün.',
                    style: TextStyle(fontSize: 16, color: p.inkSoft),
                  ),
                ),
              for (final chore in viewModel.chores)
                _ChoreRow(
                  key: ValueKey(chore.id),
                  chore: chore,
                  turn: viewModel.turnOf(chore, home),
                  mine: viewModel.isMine(chore, home),
                  daysLeft: viewModel.daysLeft(chore),
                  waiting: chore.pending && !sync.online,
                  onDone: () => _complete(context, chore),
                  onDelete: () => _delete(context, chore),
                ),
              const SizedBox(height: 12),
              MagnetButton(
                label: 'Ev işi ekle',
                icon: Icons.add,
                color: 3,
                onPressed: () => _openAdd(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (viewModel.log.isNotEmpty)
          _HistoryPaper(viewModel: viewModel, home: home, userId: userId),
      ],
    );
  }
}

class _ChoreRow extends StatelessWidget {
  const _ChoreRow({
    super.key,
    required this.chore,
    required this.turn,
    required this.mine,
    required this.daysLeft,
    required this.waiting,
    required this.onDone,
    required this.onDelete,
  });

  final Chore chore;
  final Member turn;
  final bool mine;
  final int daysLeft;
  final bool waiting;
  final VoidCallback onDone;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final first = turn.name.split(' ').first;
    final when = switch (daysLeft) {
      < 0 => '${-daysLeft} gün gecikti',
      0 => 'bugün',
      1 => 'yarın',
      _ => '$daysLeft gün sonra',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Magnet(
              color: p.magnets[turn.color],
              size: 44,
              label: first.isEmpty ? '?' : first.characters.first,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chore.title,
                  style: const TextStyle(
                    fontFamily: AppTheme.hand,
                    fontSize: 26,
                    height: 1.05,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  mine ? 'Sıra sende · $when' : 'Sıra: $first · $when',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: daysLeft < 0 ? p.error : p.magnets[turn.color],
                  ),
                ),
                Text(
                  '${_frequencies[chore.everyDays] ?? '${chore.everyDays} günde bir'}'
                  '${waiting ? ' · gönderilecek' : ''}',
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '${chore.title}: yapıldı',
            onPressed: onDone,
            color: p.ink,
            icon: const Icon(Icons.check_circle_outline, size: 30),
          ),
          IconButton(
            tooltip: '${chore.title}: sil',
            onPressed: onDelete,
            color: p.inkSoft,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }
}

class _HistoryPaper extends StatelessWidget {
  const _HistoryPaper({
    required this.viewModel,
    required this.home,
    required this.userId,
  });

  static const _shown = 15;

  final ChoresViewModel viewModel;
  final Home home;
  final String userId;

  String _name(String id) {
    if (id == userId) return 'Sen';
    for (final m in home.members) {
      if (m.id == id) return m.name.split(' ').first;
    }
    return 'Eski ev arkadaşı';
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final counts = {
      for (final m in home.members) m.id: viewModel.doneCount(m.id),
    };
    final best = counts.values.fold(1, (a, b) => a > b ? a : b);
    return PinnedPaper(
      magnet: 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Son ${ChoresViewModel.logDays} gün',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          for (final m in home.members)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_name(m.id)}: ${counts[m.id]} iş',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FractionallySizedBox(
                    // Sıfırda da ince bir iz kalsın.
                    widthFactor: (counts[m.id]! / best).clamp(0.02, 1.0),
                    child: Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: p.magnets[m.color],
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Divider(color: p.inkSoft.withValues(alpha: 0.4)),
          for (final entry in viewModel.log.take(_shown))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${_name(entry.doneBy)} · ${entry.title} · '
                '${switch (viewModel.daysAgo(entry)) {
                  <= 0 => 'bugün',
                  1 => 'dün',
                  final d => '$d gün önce',
                }}',
                style: TextStyle(fontSize: 15, color: p.inkSoft),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddChoreSheet extends StatefulWidget {
  const _AddChoreSheet({
    required this.viewModel,
    required this.home,
    required this.userId,
  });

  final ChoresViewModel viewModel;
  final Home home;
  final String userId;

  @override
  State<_AddChoreSheet> createState() => _AddChoreSheetState();
}

class _AddChoreSheetState extends State<_AddChoreSheet> {
  final _title = TextEditingController();
  late String _turn = widget.userId;
  int _every = 7;
  bool _empty = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final ok = widget.viewModel.add(
      title: _title.text,
      everyDays: _every,
      turn: _turn,
    );
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _empty = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: p.paper,
      selectedColor: p.ink,
      side: BorderSide(color: p.ink),
      labelStyle: TextStyle(
        fontFamily: AppTheme.display,
        fontWeight: FontWeight.w600,
        color: selected ? p.paper : p.ink,
      ),
    );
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
        magnet: 3,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaperField(
              controller: _title,
              label: 'Hangi iş?',
              maxLength: ChoresViewModel.maxTitle,
            ),
            if (_empty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'İşin adını yaz.',
                  style: TextStyle(color: p.error),
                ),
              ),
            label('Ne sıklıkla?'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final MapEntry(key: days, value: text)
                    in _frequencies.entries)
                  chip(
                    text,
                    _every == days,
                    () => setState(() => _every = days),
                  ),
              ],
            ),
            label('Kim başlıyor?'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final m in widget.home.members)
                  chip(
                    m.id == widget.userId ? 'Ben' : m.name.split(' ').first,
                    _turn == m.id,
                    () => setState(() => _turn = m.id),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            MagnetButton(label: 'Ekle', color: 3, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
