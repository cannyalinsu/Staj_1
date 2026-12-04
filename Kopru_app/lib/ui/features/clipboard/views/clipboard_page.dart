import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/clipboard_view_model.dart';

/// Pano: son eşitlenen metin, telefon panosunu gönderme ve oturum geçmişi.
class ClipboardPage extends ConsumerWidget {
  const ClipboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final s = ref.watch(clipboardViewModelProvider);
    final vm = ref.read(clipboardViewModelProvider.notifier);
    final latest = s.items.firstOrNull;
    final older = s.items.skip(1).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      children: [
        Row(
          children: [
            const SectionLabel('Pano'),
            const Spacer(),
            _AutoToggle(on: s.autoReceive, onTap: vm.toggleAutoReceive),
          ],
        ),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          ),
          child: latest == null
              ? const _EmptyPanel(key: ValueKey('empty'))
              : _LatestPanel(
                  latest,
                  key: ValueKey(latest.at),
                  copied: latest.onPhone,
                  onCopy: () => vm.copyToPhone(latest),
                ),
        ),
        const SizedBox(height: 14),
        _SendPanel(onTap: vm.sendPhoneClipboard),
        if (older.isNotEmpty) ...[
          const SizedBox(height: 28),
          Row(
            children: [
              SectionLabel('Geçmiş', size: 12, color: p.muted),
              const Spacer(),
              TextButton(
                onPressed: vm.clear,
                child: Text(
                  'TEMİZLE',
                  style: AppTheme.label(p, size: 12, color: p.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in older)
            _HistoryRow(
              item,
              onTap: () => vm.copyToPhone(item),
              onSend: () => vm.sendItem(item),
            ),
        ],
        const SizedBox(height: 18),
        Text(
          'Geçmiş yalnız bu oturumda, bellekte tutulur. Başka bir uygulamada '
          'Paylaş menüsünden Köprü\'yü seçince metin doğrudan bilgisayar '
          'panosuna gider.',
          style: TextStyle(color: p.muted, fontSize: 14, height: 1.4),
        ),
      ],
    );
  }
}

/// "Otomatik al" hapı: açıkken bilgisayardan gelen metin telefon panosuna
/// kendiliğinden yazılır.
class _AutoToggle extends StatelessWidget {
  const _AutoToggle({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: p.panelHigh,
      shape: StadiumBorder(side: BorderSide(color: p.stroke)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? p.electric : p.track,
                  boxShadow: on
                      ? [
                          BoxShadow(
                            color: p.electric.withValues(alpha: 0.6),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                on ? 'OTOMATİK AL' : 'ELLE AL',
                style: AppTheme.label(
                  p,
                  size: 12,
                  color: on ? p.text : p.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Direction extends StatelessWidget {
  const _Direction(this.fromComputer);
  final bool fromComputer;
  static const size = 12.0;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final c = fromComputer ? p.electric : p.indigo;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          fromComputer ? Icons.south_west_rounded : Icons.north_east_rounded,
          size: size + 4,
          color: c,
        ),
        const SizedBox(width: 6),
        Text(
          fromComputer ? 'BİLGİSAYARDAN' : 'TELEFONDAN',
          style: AppTheme.label(p, size: size, color: c),
        ),
      ],
    );
  }
}

class _LatestPanel extends StatelessWidget {
  const _LatestPanel(
    this.item, {
    super.key,
    required this.copied,
    required this.onCopy,
  });

  final ClipItem item;

  /// Metin telefon panosunda mı (otomatik alındı ya da buradan gitti).
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      tint: item.fromComputer ? p.electric : p.indigo,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Direction(item.fromComputer),
              const Spacer(),
              Text(
                ago(item.at),
                style: TextStyle(color: p.muted, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SelectableText(
            item.text,
            maxLines: 7,
            minLines: 1,
            style: const TextStyle(fontSize: 19, height: 1.35),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '${item.text.length}',
                style: AppTheme.number(p, 20, color: p.muted),
              ),
              const SizedBox(width: 6),
              SectionLabel('karakter', size: 11, color: p.faint),
              const Spacer(),
              if (copied)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.check_rounded, size: 18, color: p.muted),
                      const SizedBox(width: 6),
                      SectionLabel('Telefonda', size: 12, color: p.muted),
                    ],
                  ),
                )
              else
                TextButton.icon(
                  onPressed: onCopy,
                  icon: Icon(Icons.copy_rounded, size: 18, color: p.text),
                  label: Text('KOPYALA', style: AppTheme.label(p, size: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(22, 30, 22, 30),
      child: Column(
        children: [
          Icon(Icons.content_paste_rounded, size: 40, color: p.faint),
          const SizedBox(height: 14),
          Text(
            'Bilgisayarda bir şey kopyala,\nburada belirir.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 16, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Büyük gönderme alanı: telefon panosundaki metin bilgisayar panosuna.
class _SendPanel extends StatelessWidget {
  const _SendPanel({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.indigo, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: p.indigo.withValues(alpha: 0.3),
                  blurRadius: 16,
                ),
              ],
            ),
            child: Icon(Icons.north_east_rounded, color: p.text, size: 26),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionLabel('Telefon panosunu gönder', size: 14),
                const SizedBox(height: 4),
                Text(
                  'Bilgisayarda Ctrl+V ile yapıştır.',
                  style: TextStyle(color: p.muted, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.item, {required this.onTap, required this.onSend});

  final ClipItem item;
  final VoidCallback onTap;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: p.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.stroke),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
            child: Row(
              children: [
                Icon(
                  item.fromComputer
                      ? Icons.south_west_rounded
                      : Icons.north_east_rounded,
                  size: 16,
                  color: item.fromComputer ? p.electric : p.indigo,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.text.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16),
                      ),
                      Text(
                        ago(item.at),
                        style: TextStyle(color: p.faint, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Bilgisayara gönder',
                  onPressed: onSend,
                  icon: Icon(Icons.upload_rounded, color: p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
