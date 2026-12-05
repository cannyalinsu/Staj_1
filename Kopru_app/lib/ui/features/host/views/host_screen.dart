import 'dart:async';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../domain/file_names.dart';
import '../../../../domain/models/transfer.dart';
import '../../../../domain/protocol/packet.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/connect_beam.dart';
import '../../../core/widgets/surfaces.dart';
import '../view_models/host_view_model.dart';

/// Bilgisayar penceresi: solda eşleşme QR'ı ve kodu, sağda bağlantı ve
/// eşleşmiş telefonlar.
class HostScreen extends ConsumerStatefulWidget {
  const HostScreen({super.key});

  @override
  ConsumerState<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends ConsumerState<HostScreen> {
  var _dialogOpen = false;
  var _dragging = false;

  /// Pencereye bırakılan dosyalar bağlı telefona gider.
  void _onDrop(DropDetails d) {
    setState(() => _dragging = false);
    final paths = [
      for (final item in d.items)
        if (item is DropFileItem && item.localPath != null) item.localPath!,
    ];
    ref.read(hostViewModelProvider.notifier).sendFiles(paths);
  }

  void _onPending(PendingPairing? before, PendingPairing? now) {
    if (now != null && !_dialogOpen) {
      _dialogOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ConfirmDialog(now),
      ).whenComplete(() => _dialogOpen = false);
    } else if (now == null && _dialogOpen) {
      // Süre doldu ya da telefon vazgeçti.
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  var _screenDialog = false;

  void _onScreenAsk(String? before, String? now) {
    if (now != null && !_screenDialog) {
      _screenDialog = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ScreenAskDialog(now),
      ).whenComplete(() => _screenDialog = false);
    } else if (now == null && _screenDialog) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PendingPairing?>(
      hostViewModelProvider.select((s) => s.pending),
      _onPending,
    );
    ref.listen<String?>(
      hostViewModelProvider.select((s) => s.screenAsk),
      _onScreenAsk,
    );
    final s = ref.watch(hostViewModelProvider);
    final p = KopruPalette.of(context);
    final canDrop = s.connected != null;
    return Scaffold(
      body: DropTarget(
        enabled: canDrop,
        acceptedKinds: const {DropItemKind.file},
        onEnter: (_) => setState(() => _dragging = true),
        onLeave: () => setState(() => _dragging = false),
        onDrop: _onDrop,
        child: Stack(
          children: [
            Positioned.fill(child: _body(s, p)),
            if (_dragging) Positioned.fill(child: _DropVeil(s.connected!.name)),
          ],
        ),
      ),
    );
  }

  Widget _body(HostState s, KopruPalette p) {
    return Backdrop(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 26, 32, 32),
        child: Column(
          children: [
            Row(
              children: [
                const KopruMark(size: 34),
                const SizedBox(width: 14),
                Text(
                  'KÖPRÜ',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 7,
                    color: p.text,
                  ),
                ),
                const Spacer(),
                StatusPill(
                  text: s.connected == null
                      ? 'Telefon bekleniyor'
                      : s.viaRelay
                      ? '${s.connected!.name} · internetten'
                      : '${s.connected!.name} bağlı',
                  color: s.connected == null ? p.faint : p.live,
                ),
              ],
            ),
            const SizedBox(height: 26),
            if (s.screenSharing && s.connected != null) ...[
              _SharingBanner(s.connected!.name),
              const SizedBox(height: 20),
            ],
            if (s.error != null) ...[
              Panel(
                tint: p.danger,
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: p.danger),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        s.error!,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Kısa pencerede QR ve kod kaydırılır.
                  SizedBox(
                    width: 360,
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _InvitePanel(s),
                          if (s.relayAvailable) ...[
                            const SizedBox(height: 20),
                            _RemotePanel(s),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: ListView(
                      children: [
                        _LinkPanel(s),
                        if (s.phoneMedia?.title != null) ...[
                          const SizedBox(height: 20),
                          _PhoneMediaPanel(s.phoneMedia!),
                        ],
                        if (s.connected != null || s.notices.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          _NoticesPanel(s),
                        ],
                        if (s.connected != null || s.transfers.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          _FilesPanel(s),
                        ],
                        if (s.clip != null) ...[
                          const SizedBox(height: 20),
                          _ClipPanel(s.clip!),
                        ],
                        const SizedBox(height: 20),
                        _DevicesPanel(s),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dosya pencerenin üstündeyken: "telefona bırak" perdesi.
class _DropVeil extends StatelessWidget {
  const _DropVeil(this.phone);
  final String phone;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return IgnorePointer(
      child: Container(
        color: p.bgBottom.withValues(alpha: 0.82),
        padding: const EdgeInsets.all(28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: p.electric, width: 2),
            color: p.electric.withValues(alpha: 0.06),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.south_rounded, size: 56, color: p.electric),
                const SizedBox(height: 18),
                Text(
                  '${upperTr(phone)} TELEFONUNA GÖNDER',
                  style: AppTheme.label(p, size: 20),
                ),
                const SizedBox(height: 8),
                Text(
                  'Bırak; İndirilenler/Köprü klasörüne kaydedilir.',
                  style: TextStyle(color: p.muted, fontSize: 15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aktarımlar: gönder düğmesi ve ilerleme çubuklu liste.
class _FilesPanel extends ConsumerWidget {
  const _FilesPanel(this.s);
  final HostState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(hostViewModelProvider.notifier);
    return Panel(
      padding: const EdgeInsets.fromLTRB(26, 24, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel('Dosyalar'),
              const Spacer(),
              if (s.connected != null)
                TextButton.icon(
                  onPressed: vm.pickAndSend,
                  icon: Icon(Icons.upload_rounded, size: 18, color: p.text),
                  label: Text('GÖNDER', style: AppTheme.label(p, size: 13)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (s.transfers.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Dosyaları bu pencereye sürükle; telefona gider. '
                'Telefondan gelenler İndirilenler/Köprü klasörüne kaydedilir.',
                style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
              ),
            ),
          for (final t in s.transfers.take(8))
            _TransferLine(
              t,
              onCancel: () => vm.cancelTransfer(t),
              onOpen: () => vm.openTransfer(t),
            ),
        ],
      ),
    );
  }
}

class _TransferLine extends StatelessWidget {
  const _TransferLine(this.t, {required this.onCancel, required this.onOpen});

  final Transfer t;
  final VoidCallback onCancel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final color = t.outgoing ? p.indigo : p.electric;
    final speed = t.speed();
    final note = switch (t.status) {
      TransferStatus.waiting => 'Sırada',
      TransferStatus.running =>
        '${fileSize(t.bytes)} / ${fileSize(t.size)}'
            '${speed == null ? '' : ' · ${fileSize(speed.round())}/s'}',
      TransferStatus.done => '${fileSize(t.size)} · ${ago(t.endedAt!)}',
      _ => t.error ?? 'Yarım kaldı',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            t.outgoing ? Icons.north_east_rounded : Icons.south_west_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                if (t.status == TransferStatus.running) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: t.progress,
                      minHeight: 5,
                      color: color,
                      backgroundColor: p.track,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  note,
                  style: TextStyle(
                    color:
                        t.status == TransferStatus.failed ||
                            t.status == TransferStatus.canceled
                        ? p.danger
                        : p.muted,
                    fontSize: 14,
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
          else if (t.status == TransferStatus.done && !t.outgoing)
            IconButton(
              tooltip: 'Klasörde göster',
              onPressed: onOpen,
              icon: Icon(Icons.folder_open_rounded, color: p.muted),
            ),
        ],
      ),
    );
  }
}

/// Telefonda çalan medya ve kumandası.
class _PhoneMediaPanel extends ConsumerWidget {
  const _PhoneMediaPanel(this.m);
  final PhoneMedia m;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(hostViewModelProvider.notifier);
    Widget key(IconData icon, String action, String tip) => IconButton(
      tooltip: tip,
      onPressed: () => vm.phoneMedia(action),
      icon: Icon(icon, color: p.text, size: 30),
    );
    return Panel(
      tint: p.indigo,
      padding: const EdgeInsets.fromLTRB(26, 22, 18, 22),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel(
                  m.playing ? 'Telefonda çalıyor' : 'Telefonda duraklatıldı',
                  size: 12,
                  color: p.indigo,
                ),
                const SizedBox(height: 10),
                Text(
                  m.title!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [?m.artist, ?m.app].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 15),
                ),
              ],
            ),
          ),
          key(
            Icons.skip_previous_rounded,
            PhoneMediaCommand.previous,
            'Önceki',
          ),
          key(
            m.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            PhoneMediaCommand.toggle,
            m.playing ? 'Duraklat' : 'Oynat',
          ),
          key(Icons.skip_next_rounded, PhoneMediaCommand.next, 'Sonraki'),
        ],
      ),
    );
  }
}

/// Telefondan yansıyan bildirimler.
class _NoticesPanel extends ConsumerWidget {
  const _NoticesPanel(this.s);
  final HostState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(hostViewModelProvider.notifier);
    return Panel(
      padding: const EdgeInsets.fromLTRB(26, 24, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel('Bildirimler'),
              const Spacer(),
              TextButton.icon(
                onPressed: vm.toggleQuiet,
                icon: Icon(
                  s.quiet
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_active_outlined,
                  size: 18,
                  color: s.quiet ? p.muted : p.text,
                ),
                label: Text(
                  s.quiet ? 'SESSİZ' : 'GÖSTER',
                  style: AppTheme.label(
                    p,
                    size: 13,
                    color: s.quiet ? p.muted : p.text,
                  ),
                ),
              ),
              if (s.notices.isNotEmpty)
                TextButton(
                  onPressed: vm.clearNotices,
                  child: Text(
                    'TEMİZLE',
                    style: AppTheme.label(p, size: 13, color: p.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (s.notices.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Telefona gelen bildirimler burada ve Windows bildirimi olarak '
                'görünür. Telefonda Durum ekranından izin verilir.',
                style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
              ),
            ),
          for (final n in s.notices.take(12))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AppIcon(bytes: s.icons[n.package], name: n.app),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${upperTr(n.app)} · ${clockOf(n.at)}',
                          style: AppTheme.label(p, size: 11, color: p.muted),
                        ),
                        const SizedBox(height: 4),
                        if (n.title.isNotEmpty)
                          Text(
                            n.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (n.text.isNotEmpty)
                          Text(
                            n.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.muted,
                              fontSize: 15,
                              height: 1.35,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Telefonda da kapat',
                    onPressed: () => vm.dismissNotice(n),
                    icon: Icon(Icons.close_rounded, color: p.muted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Uygulama simgesi; yoksa baş harfi.
class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.bytes, required this.name});
  final Uint8List? bytes;
  final String name;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final b = bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: 40,
        child: b != null
            ? Image.memory(b, gaplessPlayback: true)
            : ColoredBox(
                color: p.panelHigh,
                child: Center(
                  child: Text(
                    name.isEmpty ? '?' : upperTr(name.characters.first),
                    style: AppTheme.label(p, size: 16),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Uzaktan erişim: telefon farklı ağdayken internetteki aracı sunucu
/// üstünden bağlanır.
class _RemotePanel extends ConsumerWidget {
  const _RemotePanel(this.s);
  final HostState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    return Panel(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(child: SectionLabel('Uzaktan erişim')),
              TogglePill(
                on: s.relayOn,
                onTap: ref.read(hostViewModelProvider.notifier).toggleRelay,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            s.relayOn
                ? 'Eşleşmiş telefonlar farklı bir ağdayken de internet '
                      'üzerinden bağlanır. Veriler uçtan uca şifreli; aracı '
                      'sunucu içeriği göremez.'
                : 'Kapalı: telefon yalnız aynı Wi-Fi ağındayken bağlanır.',
            style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _InvitePanel extends ConsumerWidget {
  const _InvitePanel(this.s);
  final HostState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final invite = s.invite;
    final vm = ref.read(hostViewModelProvider.notifier);
    if (!s.pairingOpen) {
      // QR ekranda sürekli durmaz: ekran paylaşımında ya da fotoğrafta
      // görünüp başkasının işine yaramasın.
      return Panel(
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionLabel('Telefon ekle'),
            const SizedBox(height: 14),
            Text(
              'Yeni bir telefon eşlemek için aç. QR ve kod 2 dakika geçerli '
              'olur; her yeni telefonu burada ayrıca onaylarsın.',
              style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: PillButton(
                label: 'Telefon ekle',
                solid: true,
                onPressed: vm.openPairing,
              ),
            ),
          ],
        ),
      );
    }
    return Panel(
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SectionLabel('Telefonu eşle'),
              const Spacer(),
              if (s.pairingUntil != null) _Countdown(s.pairingUntil!),
            ],
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.text,
                borderRadius: BorderRadius.circular(22),
              ),
              child: invite == null
                  ? const SizedBox.square(dimension: 240)
                  : QrImageView(
                      data: invite.toUri(),
                      size: 240,
                      padding: EdgeInsets.zero,
                      eyeStyle: QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: p.bgBottom,
                      ),
                      dataModuleStyle: QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.circle,
                        color: p.bgBottom,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Telefonda Köprü\'yü aç ve bu kodu okut.',
            style: TextStyle(color: p.muted, fontSize: 15),
          ),
          const SizedBox(height: 22),
          Divider(color: p.stroke, height: 1),
          const SizedBox(height: 20),
          SectionLabel('Ya da kodu gir', size: 12, color: p.muted),
          const SizedBox(height: 12),
          Text(
            s.code == null ? '––– –––' : groupCode(s.code!),
            style: AppTheme.number(p, 46).copyWith(letterSpacing: 5),
          ),
          const SizedBox(height: 10),
          if (invite != null && invite.addresses.isNotEmpty)
            Text(
              'Adres  ${invite.addresses.first}',
              style: AppTheme.label(p, size: 13, color: p.muted),
            ),
          if (invite != null && invite.addresses.isEmpty)
            Text(
              'Ağ bağlantısı bulunamadı.',
              style: TextStyle(color: p.danger, fontSize: 14),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton.icon(
                onPressed: vm.renewCode,
                icon: Icon(Icons.refresh_rounded, size: 18, color: p.text),
                label: Text('YENİLE', style: AppTheme.label(p, size: 13)),
              ),
              const Spacer(),
              TextButton(
                onPressed: vm.closePairing,
                child: Text(
                  'KAPAT',
                  style: AppTheme.label(p, size: 13, color: p.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Eşleşme penceresinin kalan süresi ("1:42").
class _Countdown extends StatefulWidget {
  const _Countdown(this.until);
  final DateTime until;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late final Timer _tick = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final left = widget.until.difference(DateTime.now());
    final sec = left.isNegative ? 0 : left.inSeconds;
    return Text(
      '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}',
      style: AppTheme.label(p, size: 13, color: p.muted),
    );
  }
}

class _LinkPanel extends ConsumerWidget {
  const _LinkPanel(this.s);
  final HostState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final phone = s.connected;
    return Panel(
      tint: phone == null ? null : p.live,
      padding: const EdgeInsets.fromLTRB(30, 30, 30, 30),
      child: Column(
        children: [
          ConnectBeam(
            state: phone == null ? BeamState.searching : BeamState.connected,
            height: 160,
          ),
          const SizedBox(height: 28),
          Text(
            phone == null
                ? 'TELEFON BEKLENİYOR'
                : '${upperTr(phone.name)}\nBAĞLANDI',
            textAlign: TextAlign.center,
            style: AppTheme.label(p, size: 19),
          ),
          const SizedBox(height: 12),
          if (phone == null)
            Text(
              'Aynı Wi-Fi ağındaki telefon QR kodu okuttuğunda bağlanır.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 15),
            )
          else
            StreamBuilder(
              stream: Stream.periodic(const Duration(seconds: 1)),
              builder: (context, _) => Column(
                children: [
                  Text(
                    'Oturum ${clock(DateTime.now().difference(s.since!))}',
                    style: AppTheme.number(p, 20, color: p.muted),
                  ),
                  if (s.activity != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Son komut: ${s.activity} · ${ago(s.activityAt!)}',
                      style: TextStyle(color: p.muted, fontSize: 14),
                    ),
                  ],
                ],
              ),
            ),
          if (phone != null) ...[
            const SizedBox(height: 22),
            PillButton(
              label: 'Bağlantıyı kes',
              onPressed: ref.read(hostViewModelProvider.notifier).disconnect,
            ),
          ],
        ],
      ),
    );
  }
}

/// Son eşitlenen pano metni ve yönü.
class _ClipPanel extends StatelessWidget {
  const _ClipPanel(this.clip);
  final ClipEntry clip;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel('Pano'),
              const Spacer(),
              Icon(
                clip.incoming
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                size: 16,
                color: p.electric,
              ),
              const SizedBox(width: 6),
              Text(
                clip.incoming ? 'TELEFONDAN' : 'TELEFONA',
                style: AppTheme.label(p, size: 12, color: p.electric),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            clip.text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, height: 1.35),
          ),
          const SizedBox(height: 10),
          Text(
            '${clip.text.length} karakter · ${ago(clip.at)}',
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _DevicesPanel extends ConsumerWidget {
  const _DevicesPanel(this.s);
  final HostState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(hostViewModelProvider.notifier);
    return Panel(
      padding: const EdgeInsets.fromLTRB(26, 24, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Eşleşmiş telefonlar'),
          const SizedBox(height: 14),
          if (s.devices.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Henüz yok. İlk eşleşen telefon burada görünür.',
                style: TextStyle(color: p.muted, fontSize: 15),
              ),
            ),
          for (final d in s.devices)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: s.connected?.id == d.id ? p.live : p.muted,
                        width: 1.4,
                      ),
                    ),
                    child: Icon(
                      Icons.smartphone_rounded,
                      size: 19,
                      color: p.text,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          s.connected?.id == d.id
                              ? 'Şu an bağlı'
                              : 'Son bağlantı ${ago(d.lastSeen)}',
                          style: TextStyle(color: p.muted, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Eşleşmeyi kaldır',
                    onPressed: () => vm.forget(d),
                    icon: Icon(Icons.link_off_rounded, color: p.muted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Ekran paylaşılırken en üstte: kimin gördüğü ve tek tıkla durdurma.
class _SharingBanner extends ConsumerWidget {
  const _SharingBanner(this.phone);
  final String phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    return Panel(
      tint: p.danger,
      padding: const EdgeInsets.fromLTRB(24, 16, 16, 16),
      child: Row(
        children: [
          Icon(Icons.screen_share_outlined, color: p.danger),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Ekran paylaşılıyor', size: 13, color: p.danger),
                const SizedBox(height: 4),
                Text(
                  '$phone ekranını görüyor ve fare ile klavyeyi kullanabilir.',
                  style: TextStyle(color: p.muted, fontSize: 14),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          PillButton(
            label: 'Durdur',
            danger: true,
            onPressed: ref.read(hostViewModelProvider.notifier).stopScreen,
          ),
        ],
      ),
    );
  }
}

/// Telefon ekranı görmek istiyor: her oturumda bir kez sorulur.
class _ScreenAskDialog extends ConsumerWidget {
  const _ScreenAskDialog(this.phone);
  final String phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(hostViewModelProvider.notifier);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionLabel('Ekran isteği', size: 14),
              const SizedBox(height: 16),
              Text(
                '$phone bu bilgisayarın ekranını görmek ve kontrol etmek '
                'istiyor.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 14),
              Text(
                'İzin verirsen ekrandaki her şey (açık pencereler, bildirimler) '
                'telefonda görünür. Paylaşım sürerken burada "Durdur" '
                'düğmesi olur.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: PillButton(
                      label: 'Reddet',
                      danger: true,
                      onPressed: () => vm.answerScreen(false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PillButton(
                      label: 'İzin ver',
                      solid: true,
                      onPressed: () => vm.answerScreen(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmDialog extends ConsumerWidget {
  const _ConfirmDialog(this.pending);
  final PendingPairing pending;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(hostViewModelProvider.notifier);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionLabel('Eşleşme isteği', size: 14),
              const SizedBox(height: 16),
              Text(
                '${pending.deviceName} bu bilgisayara bağlanmak istiyor.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 22),
              Text(
                groupCode(pending.verification),
                style: AppTheme.number(p, 60).copyWith(letterSpacing: 6),
              ),
              const SizedBox(height: 16),
              Text(
                'Telefondaki kodla aynıysa onayla. Farklıysa reddet: araya '
                'başka bir cihaz girmiş olabilir.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: PillButton(
                      label: 'Reddet',
                      danger: true,
                      onPressed: () => vm.answer(false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PillButton(
                      label: 'Onayla',
                      solid: true,
                      onPressed: () => vm.answer(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
