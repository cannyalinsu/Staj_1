import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/file_names.dart';
import '../../../../domain/models/transfer.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/ring_gauge.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/transfer_view_model.dart';

/// Dosyalar: süren aktarımın halkası, gönder düğmesi, aktarım listesi.
class FilesPage extends ConsumerWidget {
  const FilesPage({super.key, required this.header});

  final Widget header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final s = ref.watch(transferViewModelProvider);
    final vm = ref.read(transferViewModelProvider.notifier);
    final live = s.live;
    final rest = [
      for (final t in s.transfers)
        if (t.key != live?.key) t,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      children: [
        Align(alignment: Alignment.centerLeft, child: header),
        const SizedBox(height: 18),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          child: live == null
              ? const _Idle(key: ValueKey('idle'))
              : _LivePanel(
                  live,
                  key: ValueKey(live.key),
                  onCancel: () => vm.cancel(live),
                ),
        ),
        const SizedBox(height: 14),
        ActionPanel(
          icon: Icons.upload_rounded,
          title: 'Dosya gönder',
          subtitle: 'Bilgisayarda İndirilenler\\Köprü klasörüne gider.',
          onTap: vm.pickAndSend,
        ),
        if (s.queued.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            '${s.queued.length} dosya bağlantı bekliyor.',
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
        ],
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 28),
          Row(
            children: [
              SectionLabel('Aktarımlar', size: 12, color: p.muted),
              const Spacer(),
              TextButton(
                onPressed: vm.clearFinished,
                child: Text(
                  'TEMİZLE',
                  style: AppTheme.label(p, size: 12, color: p.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final t in rest)
            _TransferRow(
              t,
              onOpen: () => vm.open(t),
              onCancel: () => vm.cancel(t),
            ),
        ],
        const SizedBox(height: 18),
        Text(
          'Başka bir uygulamada Paylaş menüsünden Köprü\'yü seçerek de dosya '
          'gönderebilirsin. Aktarım uçtan uca şifrelidir.',
          style: TextStyle(color: p.muted, fontSize: 14, height: 1.4),
        ),
      ],
    );
  }
}

class _Idle extends StatelessWidget {
  const _Idle({super.key});

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(22, 30, 22, 30),
      child: Column(
        children: [
          Icon(Icons.swap_vert_rounded, size: 40, color: p.faint),
          const SizedBox(height: 14),
          Text(
            'Bilgisayarda Köprü penceresine dosya\nsürükle; buraya gelir.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 16, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Süren aktarım: yüzde halkası, hız ve kalan süre.
class _LivePanel extends StatelessWidget {
  const _LivePanel(this.t, {super.key, required this.onCancel});

  final Transfer t;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final color = t.outgoing ? p.indigo : p.electric;
    final speed = t.speed();
    final left = speed == null || speed <= 0
        ? null
        : Duration(seconds: ((t.size - t.bytes) / speed).ceil());
    return Panel(
      tint: color,
      padding: const EdgeInsets.fromLTRB(18, 22, 22, 14),
      child: Column(
        children: [
          Row(
            children: [
              RingGauge(
                size: 124,
                value: t.progress,
                display: '${(t.progress * 100).floor()}',
                unit: '%',
                label: speed == null
                    ? 'Başlıyor'
                    : '${fileSize(speed.round())}/s',
                color: color,
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionLabel(
                      t.outgoing ? 'Bilgisayara' : 'Bilgisayardan',
                      size: 12,
                      color: color,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${fileSize(t.bytes)} / ${fileSize(t.size)}',
                      style: AppTheme.number(p, 18, color: p.muted),
                    ),
                    if (left != null)
                      Text(
                        '${clock(left)} kaldı',
                        style: TextStyle(color: p.faint, fontSize: 14),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onCancel,
              child: Text(
                'DURDUR',
                style: AppTheme.label(p, size: 12, color: p.danger),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow(this.t, {required this.onOpen, required this.onCancel});

  final Transfer t;
  final VoidCallback onOpen;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final ok = t.status == TransferStatus.done;
    final canOpen = ok && !t.outgoing;
    final status = switch (t.status) {
      TransferStatus.waiting => 'Sırada',
      TransferStatus.running => '%${(t.progress * 100).floor()}',
      TransferStatus.done => ago(t.endedAt ?? DateTime.now()),
      _ => t.error ?? 'Yarım kaldı',
    };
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
          onTap: canOpen ? onOpen : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
            child: Row(
              children: [
                Icon(
                  t.outgoing
                      ? Icons.north_east_rounded
                      : Icons.south_west_rounded,
                  size: 16,
                  color: t.outgoing ? p.indigo : p.electric,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16),
                      ),
                      Text(
                        '${fileSize(t.size)} · $status',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ok || t.active ? p.faint : p.danger,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (t.active)
                  IconButton(
                    tooltip: 'Durdur',
                    onPressed: onCancel,
                    icon: Icon(Icons.close_rounded, color: p.muted),
                  )
                else if (canOpen)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(Icons.open_in_new_rounded, color: p.muted),
                  )
                else
                  const SizedBox(height: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
