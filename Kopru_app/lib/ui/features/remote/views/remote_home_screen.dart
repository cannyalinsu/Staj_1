import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/paired_device.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/connect_beam.dart';
import '../../../core/widgets/ring_gauge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../clipboard/view_models/clipboard_view_model.dart';
import '../../control/views/control_shell.dart';
import '../../mirror/view_models/mirror_view_model.dart';
import '../../mirror/views/mirror_panel.dart';
import '../../transfer/view_models/transfer_view_model.dart';
import '../view_models/remote_view_model.dart';
import 'manual_pair_sheet.dart';
import 'pair_screen.dart';

/// Telefonun tek ekranı: duruma göre karşılama, bağlanma, kutlama ya da
/// bağlantı panosu.
class RemoteHomeScreen extends ConsumerWidget {
  const RemoteHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(remoteViewModelProvider);
    // Pano her zaman dinlesin (paylaşılan metin, gelen pano); bilgileri
    // hangi sekmede olursa olsun alt şeritte göster.
    void notify(String text) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            duration: const Duration(seconds: 2),
            // Bağlıyken alttaki yüzen menünün üstünde dursun.
            margin:
                ref.read(remoteViewModelProvider).phase == LinkPhase.connected
                ? const EdgeInsets.fromLTRB(16, 0, 16, 104)
                : null,
          ),
        );
    }

    ref
      // Bildirim yansıtma uygulama açıldığından beri dinlesin.
      ..listen(mirrorViewModelProvider, (_, _) {})
      ..listen(clipboardViewModelProvider, (before, now) {
        if (now.notice != null && now.noticeId != before?.noticeId) {
          notify(now.notice!);
        }
      })
      ..listen(transferViewModelProvider, (before, now) {
        if (now.notice != null && now.noticeId != before?.noticeId) {
          notify(now.notice!);
        }
      });
    final Widget body;
    if (s.phase == LinkPhase.connected && !s.justPaired) {
      body = ControlShell(
        key: const ValueKey('dash'),
        dashboard: _Dashboard(s),
        keyboardOpen: MediaQuery.viewInsetsOf(context).bottom > 0,
      );
    } else if (s.busy || s.justPaired || s.phase == LinkPhase.failed) {
      // Aynı anahtar: bağlanma → kutlama geçişinde ışın animasyonu sürer.
      body = _LinkView(s, key: const ValueKey('link'));
    } else if (s.hosts.isEmpty) {
      body = const _Welcome(key: ValueKey('welcome'));
    } else {
      body = _HostList(s, key: const ValueKey('hosts'));
    }

    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          child: Column(
            children: [
              _TopBar(s),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  child: body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar(this.s);
  final RemoteState s;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final (text, color) = switch (s.phase) {
      LinkPhase.connected => (
        s.viaRelay ? 'İnternetten bağlı' : 'Bağlı',
        p.live,
      ),
      LinkPhase.connecting || LinkPhase.reconnecting => ('Bağlanıyor', p.steel),
      LinkPhase.verifying => ('Doğrulama', p.indigo),
      LinkPhase.failed => ('Bağlanamadı', p.danger),
      LinkPhase.idle => ('Bağlı değil', p.faint),
    };
    final linked = s.phase == LinkPhase.connected;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: [
          const KopruMark(size: 34),
          Expanded(
            child: Center(
              child: StatusPill(text: text, color: color),
            ),
          ),
          // Bilgisayar simgesi; bağlıyken yanında yeşil nokta.
          SizedBox(
            width: 34,
            height: 34,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.desktop_windows_outlined,
                  size: 28,
                  color: linked ? p.text : p.faint,
                ),
                if (linked)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: p.live,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pano

class _Dashboard extends ConsumerWidget {
  const _Dashboard(this.s);
  final RemoteState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final host = s.target!;
    final others = s.hosts.where((h) => h.id != host.id).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
      children: [
        Center(
          child: Text(
            upperTr(host.name),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w500,
              letterSpacing: 7,
              color: p.text,
            ),
          ),
        ),
        const SizedBox(height: 30),
        _Rings(s),
        const SizedBox(height: 34),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Fact(
                title: 'Adres',
                badge: Icons.wifi_rounded,
                value: host.addresses.isEmpty ? '–' : host.addresses.first,
                note: 'Port ${host.port ?? '–'}',
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: _Fact(
                title: 'Şifreleme',
                badgeText: '256',
                value: 'AES-GCM',
                note: 'X25519',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Panel(
          tint: p.live,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel('Bilgisayar kimliği'),
              const SizedBox(height: 16),
              Text(
                fingerprint(host.id),
                style: AppTheme.number(p, 30).copyWith(letterSpacing: 2),
              ),
              const SizedBox(height: 12),
              Text(
                'Bu bilgisayar eşleşirken doğrulandı. Kimliği değişirse '
                'Köprü bağlanmayı reddeder.',
                style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const MirrorPanel(),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 34),
          Text(
            'Diğer bilgisayarlar',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: 14),
          for (final h in others) ...[_HostTile(h), const SizedBox(height: 12)],
        ],
        const SizedBox(height: 26),
        PillButton(
          label: 'Bağlantıyı kes',
          onPressed: ref.read(remoteViewModelProvider.notifier).disconnect,
        ),
      ],
    );
  }
}

/// Üç halka: gecikme, kararlılık, oturum süresi.
class _Rings extends StatelessWidget {
  const _Rings(this.s);
  final RemoteState s;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    final latency = s.latency;
    return LayoutBuilder(
      builder: (context, c) {
        final size = math.min(112.0, (c.maxWidth - 32) / 3);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            RingGauge(
              size: size,
              // 0 ms dolu, 250 ms ve üstü neredeyse boş.
              value: latency == null ? 0 : math.max(0.04, 1 - latency / 250),
              display: latency == null ? '–' : '$latency',
              unit: latency == null ? null : 'ms',
              label: 'Gecikme',
              color: p.steel,
            ),
            RingGauge(
              size: size,
              value: s.stability,
              display: '${(s.stability * 100).round()}',
              unit: '%',
              label: 'Kararlılık',
              color: p.muted,
            ),
            StreamBuilder(
              stream: Stream.periodic(const Duration(seconds: 1)),
              builder: (context, _) {
                final d = DateTime.now().difference(s.since ?? DateTime.now());
                return RingGauge(
                  size: size,
                  // Her saat başı tur tamamlanır.
                  value: d.inSeconds.remainder(3600) / 3600,
                  display: clock(d),
                  label: 'Oturum',
                  color: p.electric,
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.title,
    required this.value,
    required this.note,
    this.badge,
    this.badgeText,
  });

  final String title;
  final String value;
  final String note;
  final IconData? badge;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 22, 16, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(title, size: 12),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.track,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: badge != null
                    ? Icon(badge, size: 20, color: p.text)
                    : Text(badgeText!, style: AppTheme.number(p, 18)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.label(p, size: 13),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bağlanma, doğrulama, kutlama, hata

class _LinkView extends ConsumerWidget {
  const _LinkView(this.s, {super.key});
  final RemoteState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(remoteViewModelProvider.notifier);
    final plain = s.target?.name ?? 'Bilgisayar';
    final name = upperTr(plain);
    final beam = switch (s.phase) {
      LinkPhase.failed => BeamState.failed,
      LinkPhase.connected => BeamState.connected,
      _ => BeamState.searching,
    };
    final (title, note) = switch (s.phase) {
      LinkPhase.connected => (
        '$name\nBAĞLANDI',
        'Telefonun artık bu bilgisayarın kumandası.',
      ),
      LinkPhase.verifying => (
        'DOĞRULAMA KODU',
        'Bilgisayarda aynı kod görünüyorsa orada ONAYLA\'ya bas.',
      ),
      LinkPhase.reconnecting => (
        'YENİDEN BAĞLANIYOR',
        '$plain ile bağlantı koptu. Tekrar deneniyor.',
      ),
      LinkPhase.failed => ('BAĞLANAMADI', s.error ?? 'Bilinmeyen hata.'),
      _ => ('$name\nARANIYOR', 'Şifreli bağlantı kuruluyor.'),
    };

    final retryable = s.target != null && s.target!.id.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        children: [
          const Spacer(flex: 2),
          ConnectBeam(state: beam),
          const SizedBox(height: 44),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTheme.label(p, size: 21),
          ),
          if (s.phase == LinkPhase.verifying && s.verification != null) ...[
            const SizedBox(height: 22),
            Text(
              groupCode(s.verification!),
              style: AppTheme.number(p, 64).copyWith(letterSpacing: 6),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            note,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 17, height: 1.4),
          ),
          const Spacer(flex: 3),
          if (s.phase == LinkPhase.connected)
            SizedBox(
              width: double.infinity,
              child: PillButton(label: 'Devam', onPressed: vm.dismissPaired),
            )
          else if (s.phase == LinkPhase.failed) ...[
            SizedBox(
              width: double.infinity,
              child: PillButton(
                label: retryable ? 'Tekrar dene' : 'Yeniden okut',
                solid: true,
                onPressed: retryable
                    ? () => vm.connect(s.target!)
                    : () => openScanner(context),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: PillButton(label: 'Vazgeç', onPressed: vm.cancel),
            ),
          ] else
            TextButton(
              onPressed: vm.cancel,
              child: Text(
                'VAZGEÇ',
                style: AppTheme.label(p, size: 14, color: p.muted),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Karşılama ve bilgisayar listesi

class _Welcome extends StatelessWidget {
  const _Welcome({super.key});

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        children: [
          const Spacer(flex: 2),
          const ConnectBeam(state: BeamState.searching),
          const SizedBox(height: 44),
          Text(
            'BİLGİSAYARINA BAĞLAN',
            textAlign: TextAlign.center,
            style: AppTheme.label(p, size: 21),
          ),
          const SizedBox(height: 16),
          Text(
            'Bilgisayarda Köprü\'de "Telefon ekle"ye bas. Çıkan QR kodu '
            'okut ya da 6 haneli kodu gir.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 17, height: 1.4),
          ),
          const Spacer(flex: 3),
          const _PairButtons(),
        ],
      ),
    );
  }
}

class _PairButtons extends StatelessWidget {
  const _PairButtons();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        width: double.infinity,
        child: PillButton(
          label: 'QR kodu okut',
          icon: Icons.qr_code_scanner_rounded,
          solid: true,
          onPressed: () => openScanner(context),
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: PillButton(
          label: 'Kodla bağlan',
          onPressed: () => showManualPairSheet(context),
        ),
      ),
    ],
  );
}

class _HostList extends StatelessWidget {
  const _HostList(this.s, {super.key});
  final RemoteState s;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Bilgisayarlar',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
            ),
            _AddButton(onTap: () => _choosePairing(context)),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Bağlanmak için dokun, unutmak için basılı tut.',
          style: TextStyle(color: p.muted, fontSize: 15),
        ),
        const SizedBox(height: 20),
        for (final h in s.hosts) ...[_HostTile(h), const SizedBox(height: 12)],
      ],
    );
  }

  void _choosePairing(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => const Padding(
      padding: EdgeInsets.fromLTRB(24, 4, 24, 28),
      child: _PairButtons(),
    ),
  );
}

/// WHOOP'taki beyaz kare + butonu.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = KopruPalette.of(context);
    return Material(
      color: p.text,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 60,
          child: Icon(Icons.add_rounded, size: 34, color: p.bgBottom),
        ),
      ),
    );
  }
}

class _HostTile extends ConsumerWidget {
  const _HostTile(this.host);
  final PairedDevice host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = KopruPalette.of(context);
    final vm = ref.read(remoteViewModelProvider.notifier);
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 18, 12, 18),
      onTap: () => vm.connect(host),
      onLongPress: () => _confirmForget(context, vm),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.muted, width: 1.4),
            ),
            child: Icon(
              Icons.desktop_windows_outlined,
              size: 22,
              color: p.text,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel(host.name, size: 14),
                const SizedBox(height: 4),
                Text(
                  'Son bağlantı ${ago(host.lastSeen)}',
                  style: TextStyle(color: p.muted, fontSize: 15),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.muted, size: 28),
        ],
      ),
    );
  }

  Future<void> _confirmForget(BuildContext context, RemoteViewModel vm) async {
    final p = KopruPalette.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${host.name} unutulsun mu?'),
        content: Text(
          'Tekrar bağlanmak için bilgisayardaki QR kodu yeniden okutman gerekir.',
          style: TextStyle(color: p.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Unut', style: TextStyle(color: p.danger)),
          ),
        ],
      ),
    );
    if (ok == true) vm.forget(host);
  }
}
