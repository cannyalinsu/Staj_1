import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/auth_service.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import '../../settings/views/settings_sheet.dart' show signOutFlow;
import 'auth_screen.dart';

/// İlk açılış: rol seçimi ya da örnek verilerle deneme.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 48, 0, 32),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MİZAN', style: AppText.label.copyWith(color: p.accent, fontSize: 13, letterSpacing: 2)),
                const SizedBox(height: 10),
                Text('Fişi çek,\nmüşavirin onaylasın.', style: AppText.big.copyWith(color: p.ink, height: 1.15)),
                const SizedBox(height: 12),
                Text(
                  'Fiş ve faturaları telefonda okur, KDV\'yi ayırır, hataları gösterir. Müşavir kontrol eder, kayda hazır hâle getirir.',
                  style: AppText.body.copyWith(color: p.ink2),
                ),
              ],
            ),
          ),
          if (context.watch<Ledger>().leftover case final left?) LeftoverPanel(email: left.email, count: left.count),
          const SectionLabel('BAŞLA'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              children: [
                if (context.read<AuthService?>() != null)
                  _RoleRow(
                    title: 'Hesapla giriş yap',
                    text: 'Mükellef ve müşavir kendi telefonundan aynı firmayı görür.',
                    onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AuthScreen())),
                  )
                else
                  _RoleRow(
                    title: 'Bulut şu an kullanılamıyor',
                    text: kIsWeb
                        ? 'Bu web adresi henüz hesaplara bağlanmadı. Örnek verilerle deneyebilirsin.'
                        : 'Uygulama yalnız bu telefonda çalışıyor. Uygulamayı güncelleyip yeniden açınca hesapla girebilirsin.',
                    onTap: null,
                  ),
                Divider(height: 1, indent: 16, endIndent: 16, color: p.line),
                _RoleRow(
                  title: 'Örnek verilerle dene',
                  text: 'Hesap gerekmez; üç örnek firma bu telefona yüklenir.',
                  onTap: () => _demo(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RoleScreen())),
              style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 48)),
              child: Text('Hesapsız, yalnız bu telefonda kullan', style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 20, 40, 0),
            child: Text(
              'Fiş görüntüleri telefonda okunur. Hesapla kullanınca belgeler yalnız firmanın müşaviriyle paylaşılır.',
              textAlign: TextAlign.center,
              style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _demo(BuildContext context) async {
    // Örnek veriler telefondaki her şeyin yerine geçer: bekleyen değişiklikler de silinir.
    if (context.read<Ledger>().leftover case final left?) {
      if (!await confirmDiscard(context, left.count)) return;
      if (!context.mounted) return;
    }
    // Web paneli müşavir içindir; fiş çekmek telefonda.
    if (kIsWeb) return context.read<Ledger>().startDemo(Role.advisor);
    final role = await showModalBottomSheet<Role>(
      context: context,
      builder: (c) {
        final p = MizanPalette.of(c);
        Widget row(Role r, String t, String s) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 4),
          title: Text(t, style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700)),
          subtitle: Text(s, style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500)),
          onTap: () => Navigator.pop(c, r),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Hangi gözle bakalım?', style: AppText.title.copyWith(color: p.ink, fontSize: 19)),
              const SizedBox(height: 8),
              row(Role.client, 'Mükellef', 'Yılmaz Gıda Ltd. olarak belgelerini gör.'),
              row(Role.advisor, 'Mali müşavir', 'Üç mükellefin kontrol kuyruğunu gör.'),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
    if (role != null && context.mounted) await context.read<Ledger>().startDemo(role);
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({required this.title, required this.text, required this.onTap});
  final String title;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 8, 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.row.copyWith(color: p.ink, fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(text, style: AppText.body.copyWith(color: p.ink2, fontSize: 14)),
                ],
              ),
            ),
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: p.badge),
          ],
        ),
      ),
    );
  }
}

/// Rol seçimi: hesapla girişten sonra ya da hesapsız kullanımda.
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});

  Future<void> _pick(BuildContext context, Role r) async {
    await context.read<Ledger>().setRole(r);
    if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: 'Kimsin?',
            subtitle: ledger.cloud ? '${ledger.email} ile giriş yapıldı.' : 'Veriler yalnız bu telefonda tutulur.',
            back: !ledger.cloud,
          ),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              children: [
                if (!kIsWeb) ...[
                  _RoleRow(
                    title: 'Mükellefim',
                    text: 'Fiş ve faturalarımı çekip müşavirime gönderirim.',
                    onTap: () => _pick(context, Role.client),
                  ),
                  Divider(height: 1, indent: 16, endIndent: 16, color: p.line),
                ],
                _RoleRow(
                  title: 'Mali müşavirim',
                  text: 'Mükelleflerimin belgelerini kontrol edip onaylarım.',
                  onTap: () => _pick(context, Role.advisor),
                ),
              ],
            ),
          ),
          if (kIsWeb)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
              child: Text(
                'Web sürümü müşavir masasıdır. Mükellef fişlerini telefon uygulamasından gönderir.',
                textAlign: TextAlign.center,
                style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
              ),
            ),
          if (ledger.cloud)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextButton(
                onPressed: () => signOutFlow(context),
                style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 48)),
                child: Text('Başka hesapla gir', style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }
}

Future<bool> confirmDiscard(BuildContext context, int count) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Gönderilmemiş değişiklikler silinsin mi?'),
        content: Text('$count değişiklik müşavirine hiç ulaşmayacak. Göndermek için aynı hesapla giriş yap.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    ) ==
    true;

/// Oturumu kapanan hesabın telefonda bekleyen değişiklikleri: aynı hesapla girilince gönderilir.
class LeftoverPanel extends StatelessWidget {
  const LeftoverPanel({super.key, required this.email, required this.count});
  final String email;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final who = email.isEmpty ? 'Önceki hesabının' : '$email hesabının';
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$count değişiklik gönderilmedi', style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '$who oturumu kapandı. Değişiklikler bu telefonda bekliyor; aynı hesapla girince gönderilir. '
              'Başka hesapla girersen silinir.',
              style: AppText.body.copyWith(color: p.ink2, fontSize: 14),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () async {
                    final ledger = context.read<Ledger>();
                    if (await confirmDiscard(context, count)) await ledger.discardLeftover();
                  },
                  style: TextButton.styleFrom(foregroundColor: p.err, minimumSize: const Size(48, 48)),
                  child: const Text('Sil'),
                ),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AuthScreen())),
                  style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 48)),
                  child: const Text('Giriş yap'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
