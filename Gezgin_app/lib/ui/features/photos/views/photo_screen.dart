import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/photo_repository.dart';
import '../../../../domain/models/photo.dart';
import '../../../core/themes/app_theme.dart';

/// Tam ekran fotoğraflar (yana kaydırılır) + ML Kit etiketleri.
/// En az bir fotoğraf silindiyse `true` ile kapanır.
class PhotoScreen extends StatefulWidget {
  const PhotoScreen({super.key, required this.photos, this.initialIndex = 0});

  final List<Photo> photos;
  final int initialIndex;

  @override
  State<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends State<PhotoScreen> {
  late final List<Photo> _photos = [...widget.photos];
  late int _index = widget.initialIndex;
  late final _pages = PageController(initialPage: widget.initialIndex);
  bool _deletedAny = false;

  Photo get _current => _photos[_index];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final repo = context.read<PhotoRepository>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Fotoğraf silinsin mi?'),
        content: const Text(
          'Haritadaki iğnesiyle birlikte kalıcı olarak silinir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await repo.delete(_current);
    _deletedAny = true;
    if (!mounted) return;
    if (_photos.length == 1) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _photos.removeAt(_index);
      if (_index >= _photos.length) _index = _photos.length - 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    final photo = _current;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _deletedAny);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            DateFormat('d MMMM y, HH:mm', 'tr').format(photo.takenAt),
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            if (_photos.length > 1)
              Center(
                child: Text(
                  '${_index + 1} / ${_photos.length}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            IconButton(
              tooltip: 'Sil',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _photos.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Image.file(
                      File(_photos[i].path),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              color: p.panel,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_awesome, size: 16, color: p.trail),
                          const SizedBox(width: 6),
                          Text(
                            'Cihazda tanınanlar',
                            style: TextStyle(
                              color: p.inkSoft,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (photo.labels.isEmpty)
                        Text(
                          'Tanıdık bir şey bulunamadı.',
                          style: TextStyle(color: p.inkSoft),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final l in photo.labels) LabelChip(label: l),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mürekkep çerçeveli etiket.
class LabelChip extends StatelessWidget {
  const LabelChip({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = GezginPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.ink.withValues(alpha: 0.3)),
      ),
      child: Text(label, style: TextStyle(color: p.ink)),
    );
  }
}
