import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../domain/ids.dart';
import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/api_client.dart' show ApiException;
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/fields.dart';

/// Davet kodu üretip gösterir. [role] kodu kimin kullanacağı; [InviteRole.staff] için [companyId] büronun kimliği.
Future<void> showInvite(BuildContext context, String companyId, InviteRole role) => showModalBottomSheet<void>(
  context: context,
  builder: (_) => _InviteSheet(companyId: companyId, role: role),
);

/// Kod girip firmaya katılır. Başarılıysa true.
Future<bool?> showJoin(BuildContext context) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => const _JoinSheet());

class _InviteSheet extends StatefulWidget {
  const _InviteSheet({required this.companyId, required this.role});
  final String companyId;
  final InviteRole role;

  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  late final Future<String?> _code = context.read<Ledger>().invite(widget.companyId, widget.role);

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final (title, text) = switch (widget.role) {
      InviteRole.advisor => ('Müşavirini bağla', 'Bu kodu müşavirine ver. Mizan\'da "Mükellefin kodunu gir" ile firmanı üstlenir.'),
      InviteRole.member => ('Mükellefi davet et', 'Bu kodu mükellefe ver. Mizan\'da hesap açıp "Müşavirimin kodunu gir" ile katılır.'),
      InviteRole.staff => (
        'Çalışan davet et',
        'Bu kodu çalışanına ver. Mizan\'da bu kodla hesap açar (hesabı varsa kodu girer) ve büroya katılır.',
      ),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
        child: FutureBuilder<String?>(
          future: _code,
          builder: (context, s) {
            final code = s.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppText.title.copyWith(color: p.ink, fontSize: 19),
                ),
                const SizedBox(height: 8),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: p.ink2),
                ),
                const SizedBox(height: 18),
                if (s.hasError)
                  Text(
                    switch (s.error) {
                      final ApiException e => e.message,
                      _ => 'Kod üretilemedi. İnternet bağlantısını kontrol et.',
                    },
                    textAlign: TextAlign.center,
                    style: AppText.body.copyWith(color: p.err),
                  )
                else if (code == null)
                  Center(
                    child: SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3, color: p.accent)),
                  )
                else ...[
                  SelectableText(
                    code,
                    textAlign: TextAlign.center,
                    style: AppText.big.copyWith(color: p.ink, fontSize: 38, letterSpacing: 6),
                  ),
                  Text(
                    '7 gün geçerli',
                    textAlign: TextAlign.center,
                    style: AppText.reason.copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: code));
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kod kopyalandı')));
                          },
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), foregroundColor: p.accent),
                          child: const Text('Kopyala'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => SharePlus.instance.share(ShareParams(text: 'Mizan davet kodu: $code')),
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: p.accent),
                          child: const Text('Paylaş'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet();

  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<Ledger>().join(_code.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.read<Ledger>();
    final advisor = ledger.role == Role.advisor;
    // Sunucunun kodu 10 karakter ve L harfi içermez; Firebase kodu 8 karakter.
    final length = ledger.api ? apiInviteLength : inviteLength;
    final valid = ledger.api ? isApiInviteCode : isInviteCode;
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 0, 28, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            advisor ? 'Mükellefin kodunu gir' : 'Müşavirinin kodunu gir',
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: p.ink, fontSize: 19),
          ),
          const SizedBox(height: 8),
          LabeledField(
            label: 'DAVET KODU',
            controller: _code,
            hint: '$length karakter',
            error: _error == null ? null : 'OLMADI',
            formatters: [LengthLimitingTextInputFormatter(length), UpperCaseText()],
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) Text(_error!, style: AppText.reason.copyWith(color: p.err)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy || !valid(_code.text.trim()) ? null : _join,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: p.accent),
            child: Text(_busy ? 'Bekle…' : 'Katıl', style: AppText.button.copyWith(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
