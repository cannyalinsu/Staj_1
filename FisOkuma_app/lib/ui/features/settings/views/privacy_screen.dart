import 'package:material_ui/material_ui.dart';

import '../../../../data/services/api_client.dart' show apiBaseUrl;
import '../../../../domain/privacy_text.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';

/// KVKK aydınlatma metni; kayıt ekranından ve ayarlardan açılır.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: Column(
        children: [
          const TopBar(title: 'Aydınlatma metni', subtitle: 'Kişisel verilerin nasıl işlendiği'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
              children: [
                for (final (title, body) in privacySectionsFor(server: apiBaseUrl.isNotEmpty)) ...[
                  const SizedBox(height: 18),
                  Text(title, style: AppText.title.copyWith(color: p.ink, fontSize: 18)),
                  const SizedBox(height: 6),
                  Text(body, style: AppText.body.copyWith(color: p.ink2, height: 1.45)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
