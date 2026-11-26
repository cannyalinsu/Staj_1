import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/note.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/dialogs.dart';
import '../../notes/views/note_card.dart';
import '../view_models/trash_view_model.dart';

/// Silinen notlar: geri getir ya da kalıcı sil.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key, required this.createViewModel});

  final TrashViewModel Function() createViewModel;

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  late final TrashViewModel _vm = widget.createViewModel();

  @override
  void initState() {
    super.initState();
    _vm.load();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _emptyTrash() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Çöp kutusu boşaltılsın mı?',
      message:
          '${_vm.notes.length} not kalıcı olarak silinir. Bu işlem geri alınamaz.',
      confirmLabel: 'Boşalt',
    );
    if (ok) await _vm.emptyTrash();
  }

  Future<void> _deleteForever(Note note) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Kalıcı olarak silinsin mi?',
      message: 'Bu not bir daha geri getirilemez.',
      confirmLabel: 'Sil',
    );
    if (ok) await _vm.deleteForever(note);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Çöp kutusu'),
          actions: [
            TextButton(
              onPressed: _vm.notes.isEmpty ? null : _emptyTrash,
              child: const Text('Boşalt'),
            ),
          ],
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    final p = NotesPalette.of(context);
    final theme = Theme.of(context);
    if (_vm.isLoading) return const Center(child: CircularProgressIndicator());
    if (_vm.notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.delete_outline, size: 56, color: p.inkMuted),
              const SizedBox(height: 16),
              Text(
                'Çöp kutusu boş.\nSildiğin notlar burada '
                '${TrashViewModel.retentionDays} gün durur.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: p.inkMuted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _vm.notes.length + 1,
      separatorBuilder: (_, _) =>
          Divider(indent: 20, endIndent: 20, color: p.hairline),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(
              'Çöpteki notlar ${TrashViewModel.retentionDays} gün sonra '
              'kalıcı olarak silinir.',
              style: theme.textTheme.bodySmall?.copyWith(color: p.inkMuted),
            ),
          );
        }
        final note = _vm.notes[index - 1];
        final (title, snippet) = NoteRow.titleAndSnippet(note);
        final days = TrashViewModel.daysLeft(note);
        return ListTile(
          contentPadding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
          title: Text(
            title ?? NoteRow.fallbackTitle(note),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: title == null ? p.inkMuted : p.ink,
            ),
          ),
          subtitle: Text(
            [
              if (snippet.isNotEmpty) snippet.split('\n').first,
              days == 0 ? 'bugün silinecek' : '$days gün sonra silinir',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Geri getir',
                icon: const Icon(Icons.restore_from_trash_outlined),
                onPressed: () => _vm.restore(note),
              ),
              IconButton(
                tooltip: 'Kalıcı sil',
                icon: const Icon(Icons.delete_forever_outlined),
                onPressed: () => _deleteForever(note),
              ),
            ],
          ),
        );
      },
    );
  }
}
