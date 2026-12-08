import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../domain/calendar.dart' show monthNames;
import '../../../../domain/posting.dart';
import '../../../../domain/tax_rules.dart';
import '../../../core/themes/app_theme.dart';
import '../../advisor/views/team_screen.dart';
import '../../start/views/company_form_screen.dart';
import '../../start/views/invite_sheets.dart';
import '../../start/views/welcome_screen.dart' show LeftoverPanel;
import 'privacy_screen.dart';

Future<void> showSettings(BuildContext context) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _SettingsSheet());

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  Future<void> _reset(BuildContext context) async {
    final ledger = context.read<Ledger>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Her şey silinsin mi?'),
        content: Text(
          [
            'Firmalar, belgeler ve ayarlar silinir.',
            if (ledger.leftover case final left?) 'Hesabının gönderilmemiş ${left.count} değişikliği de silinir.',
            'Bu işlem geri alınamaz.',
          ].join(' '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await ledger.reset();
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.watch<Ledger>();
    final advisor = ledger.role == Role.advisor;
    final cfg = ledger.posting;
    final rules = TaxRules.forDate(DateTime.now());

    Widget row(String title, String text, VoidCallback onTap, {Color? tone}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 13, 24, 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.row.copyWith(color: tone ?? p.ink, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    text,
                    style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    Widget accounts(String label, String value, List<String> options, PostingConfig Function(String) make) => Padding(
      padding: const EdgeInsets.fromLTRB(28, 8, 24, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppText.row.copyWith(color: p.ink, fontSize: 15)),
          ),
          SegmentedButton<String>(
            segments: [for (final o in options) ButtonSegment(value: o, label: Text(o))],
            selected: {value},
            showSelectedIcon: false,
            onSelectionChanged: (s) => ledger.setPosting(make(s.first)),
          ),
        ],
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ayarlar',
              textAlign: TextAlign.center,
              style: AppText.title.copyWith(color: p.ink, fontSize: 19),
            ),
            const SizedBox(height: 8),
            // Demo ya da hesapsız kip açıkken oturum düşerse hoş geldin ekranı görünmez; bekleyenler burada.
            if (ledger.leftover case final left?) ...[LeftoverPanel(email: left.email, count: left.count), const SizedBox(height: 8)],
            if (!advisor && ledger.myCompany != null)
              row('Firma bilgisi', '${ledger.myCompany!.name} · ${ledger.myCompany!.bookType.label}', () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CompanyFormScreen(company: ledger.myCompany, mine: true)));
              }),
            if (advisor) ...[
              accounts('KKEG hesabı', cfg.kkegAccount, const [
                '689',
                '900',
              ], (v) => PostingConfig(kkegAccount: v, cardAccount: cfg.cardAccount)),
              accounts('Kredi kartı hesabı', cfg.cardAccount, const [
                '300',
                '309',
              ], (v) => PostingConfig(kkegAccount: cfg.kkegAccount, cardAccount: v)),
            ],
            if (advisor && ledger.api)
              row('Büro ekibi', 'Çalışan davet et, bürodan çıkar', () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TeamScreen()));
              }),
            if (ledger.cloud && !advisor && ledger.myCompany != null)
              ledger.myCompany!.advisorUid == null
                  ? row('Müşavirimi bağla', 'Kod üret, müşavirine ver', () {
                      Navigator.pop(context);
                      showInvite(context, ledger.myCompany!.id!, InviteRole.advisor);
                    })
                  : row('Müşavir bağlı', 'Gönderdiğin belgeler müşavirinin kuyruğuna düşer', () {}),
            if (!ledger.cloud)
              row(advisor ? 'Mükellef gözüyle bak' : 'Müşavir gözüyle bak', 'Hesapsız kipte iki rol aynı telefonda çalışır', () {
                Navigator.pop(context);
                ledger.setRole(advisor ? Role.client : Role.advisor);
              }),
            _RemindersRow(ledger: ledger),
            row('Aydınlatma metni', 'Kişisel verilerin nasıl işlendiği', () {
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()));
            }),
            if (ledger.cloud) ...[
              row('Çıkış yap', ledger.email ?? '', () => signOutFlow(context), tone: p.err),
              row('Hesabı sil', 'Giriş hesabın ve üyeliklerin kalıcı olarak silinir', () => deleteAccountFlow(context), tone: p.err),
            ] else
              row(ledger.isDemo ? 'Örnek veriyi sil' : 'Her şeyi sil', 'Baştan başla', () => _reset(context), tone: p.err),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 16),
              child: Text(
                '${rules.year} kuralları: fatura sınırı ${tl0(rules.invoiceLimit)}, doğrudan gider sınırı ${tl0(rules.fixtureLimit)}, '
                'binek araç gideri %${(rules.carExpenseRatio * 100).round()}.',
                style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kuruşsuz tutar: ₺12.000
String tl0(double v) {
  final s = v.round().toString();
  final b = StringBuffer('₺');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Buluttan çıkış. Gönderilmemiş değişiklik varsa önce sorar; çıkınca telefondaki bulut önbelleği silinir.
Future<void> signOutFlow(BuildContext context) async {
  final ledger = context.read<Ledger>();
  final nav = Navigator.of(context);
  if (!await ledger.signOut()) {
    if (!context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Gönderilmemiş değişiklikler var'),
        content: const Text(
          'Bazı değişiklikler henüz buluta ulaşmadı. İnternete bağlanıp tekrar dene; yine de çıkarsan bu değişiklikler kaybolur.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yine de çık')),
        ],
      ),
    );
    if (go != true) return;
    await ledger.signOut(force: true);
  }
  nav.popUntil((r) => r.isFirst);
}

/// Hesap silme: ne silinip ne kaldığını anlatır, şifreyle onaylatır.
Future<void> deleteAccountFlow(BuildContext context) async {
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final done = await showDialog<bool>(context: context, builder: (_) => const _DeleteAccountDialog());
  if (done != true) return;
  nav.popUntil((r) => r.isFirst);
  messenger.showSnackBar(const SnackBar(content: Text('Hesabın silindi.')));
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<Ledger>().deleteAccount(_password.text);
    if (!mounted) return;
    if (err == null) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return AlertDialog(
      title: const Text('Hesap silinsin mi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Giriş hesabın, ayarların ve firmalardaki üyeliğin silinir; geri alınamaz.\n\n'
            'Firmaya gönderdiğin belgeler firmanın muhasebe kaydıdır ve yasal saklama süresince firmada kalır.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            enabled: !_busy,
            decoration: InputDecoration(labelText: 'Şifren', errorText: _error, errorMaxLines: 4),
            onSubmitted: (_) => _delete(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        TextButton(
          onPressed: _busy ? null : _delete,
          style: TextButton.styleFrom(foregroundColor: p.err),
          child: Text(_busy ? 'Siliniyor' : 'Hesabı sil'),
        ),
      ],
    );
  }
}

/// Hatırlatma anahtarı; açıkken sıradaki hatırlatmayı gösterir.
class _RemindersRow extends StatelessWidget {
  const _RemindersRow({required this.ledger});
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final next = ledger.reminders(DateTime.now()).firstOrNull;
    final text = !ledger.remindersOn
        ? 'Kapalı'
        : next == null
        ? 'Yakında hatırlatma yok'
        : 'Sıradaki: ${next.at.day} ${monthNames[next.at.month - 1]} · ${next.title}';
    return MergeSemantics(
      child: InkWell(
        onTap: () => ledger.setRemindersOn(!ledger.remindersOn),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 18, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hatırlatmalar',
                      style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      text,
                      style: AppText.reason.copyWith(color: p.muted, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              Switch(value: ledger.remindersOn, onChanged: ledger.setRemindersOn),
            ],
          ),
        ),
      ),
    );
  }
}
