import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../domain/invite_code.dart';
import '../../../../domain/models/home.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../../session/view_models/session_view_model.dart';

/// Evin kapısı: ev arkadaşları ve davet kağıdı.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.session, required this.home});

  final SessionViewModel session;
  final Home home;

  Future<void> _leave(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final last = home.members.length == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Evden ayrıl'),
        content: Text(
          last
              ? 'Evdeki son kişisin. Ayrılırsan ev kalıcı olarak silinir.'
              : 'Geri dönmek için davet kodu gerekir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ayrıl'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!await session.leaveHome()) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Ayrılamadın. İnternetini kontrol edip tekrar dene.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return Door(
      trailing: PopupMenuButton<VoidCallback>(
        tooltip: 'Menü',
        icon: Icon(Icons.more_vert, color: p.onDoor),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => _leave(context),
            child: const Text('Evden ayrıl'),
          ),
          PopupMenuItem(value: session.signOut, child: const Text('Çıkış yap')),
        ],
      ),
      children: [
        MagnetLetters(home.name, size: 44),
        const SizedBox(height: 24),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final m in home.members)
              _MemberMagnet(member: m, isMe: m.id == session.user?.id),
          ],
        ),
        const SizedBox(height: 32),
        _InvitePaper(home: home),
      ],
    );
  }
}

class _MemberMagnet extends StatelessWidget {
  const _MemberMagnet({required this.member, required this.isMe});

  final Member member;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final first = member.name.split(' ').first;
    return SizedBox(
      width: 80,
      child: Column(
        children: [
          ExcludeSemantics(
            child: Magnet(
              color: p.magnets[member.color],
              label: first.isEmpty ? '?' : first.characters.first,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isMe ? 'Sen' : first,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.onDoor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InvitePaper extends StatelessWidget {
  const _InvitePaper({required this.home});

  final Home home;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final code = home.inviteCode;
    return PinnedPaper(
      magnet: 2,
      angle: -0.015,
      child: Column(
        children: [
          const Text(
            'Ev arkadaşını çağır',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          QrImageView(
            data: InviteCode.toQr(code),
            size: 168,
            padding: EdgeInsets.zero,
            semanticsLabel: 'Davet QR kodu',
            eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: p.ink),
            dataModuleStyle: QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: code));
              messenger.showSnackBar(
                const SnackBar(content: Text('Kod kopyalandı')),
              );
            },
            style: TextButton.styleFrom(foregroundColor: p.ink),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.copy, size: 20, semanticLabel: 'Kopyala'),
            label: Text(
              code,
              style: const TextStyle(
                fontFamily: AppTheme.display,
                fontSize: 30,
                letterSpacing: 4,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          MagnetButton(
            label: 'Daveti paylaş',
            icon: Icons.share,
            color: 2,
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'Roomies\'te "${home.name}" evine katıl. Davet kodu: $code',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
