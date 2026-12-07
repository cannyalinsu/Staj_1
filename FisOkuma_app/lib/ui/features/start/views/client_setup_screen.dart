import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import 'company_form_screen.dart';
import 'invite_sheets.dart';

/// Hesaplı mükellefin ilk adımı: müşavirin kodu ya da firmayı kendisi tanımlar.
class ClientSetupScreen extends StatelessWidget {
  const ClientSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final ledger = context.read<Ledger>();
    Widget row(String title, String text, VoidCallback onTap) => InkWell(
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
            Icon(Icons.chevron_right_rounded, color: p.badge),
          ],
        ),
      ),
    );
    return Scaffold(
      body: Column(
        children: [
          TopBar(
            title: 'Firman',
            subtitle: 'Müşavirin seni davet ettiyse kodunu gir. Etmediyse firmanı tanımla, sonra müşavirini bağla.',
            leading: IconButton(
              tooltip: 'Rol seçimine dön',
              onPressed: () => ledger.setRole(null),
              icon: Icon(Icons.arrow_back_rounded, color: p.ink),
            ),
          ),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              children: [
                row('Müşavirimin kodunu gir', 'Firma bilgisi müşavirden gelir.', () => showJoin(context)),
                // Mizan sunucusunda firmayı müşavir tanımlar.
                if (!ledger.api) ...[
                Divider(height: 1, indent: 16, endIndent: 16, color: p.line),
                row(
                  'Firmamı tanımla',
                  'Ünvan, vergi no, defter türü.',
                  () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const CompanyFormScreen(mine: true))),
                ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
